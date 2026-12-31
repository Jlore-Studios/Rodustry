--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Conveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: updateTile written out, for speed; conveyors rest (BeltRest.luau); a host may draw several items as one (rows).

-- The belt everything rides: items move along it to the block it faces, at most
-- capacity of them held itemSpace apart.
--
-- The translation: Conveyor implements Autotiler, so it copies its defaults below and
-- defines blends (Autotiler's header); the private statics itemSpace and capacity are
-- module fields, as statics are.
local Autotiler = require("../Autotiler")
local BeltFlow = require("./BeltFlow")
local BeltRest = require("./BeltRest")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Blocks = require("../../../content/Blocks")
local Building: any = require("../../../entities/Building")
local ChainedBuilding = require("./ChainedBuilding")
local Draw = require("../../../arc/graphics/g2d/Draw")
local DuctBridge = require("./DuctBridge")
local Edges = require("../../Edges")
local Geometry = require("../../../arc/math/geom/Geometry")
local Idle = require("../../../entities/Idle")
local Integer = require("../../../java/Integer")
local Item = require("../../../type/Item")
local ItemBridge = require("./ItemBridge")
local Junction = require("./Junction")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Neighbors = require("../../../entities/Neighbors")
local Num = require("../../../java/Num")
local Placement = require("../../../input/Placement")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

-- Num.f32, in this module so that the compiler inlines it: a tick rounds here thousands of times.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local Conveyor = setmetatable({}, Block)
Conveyor.__index = Conveyor

export type Conveyor = any

Conveyor.itemSpace = f32(0.4)
Conveyor.capacity = 3
-- The port's: a host may draw several of a belt's items as one, on a layer that rises as theirs do (src/view/Rows). It answers with the first and the
-- last of those it drew, or 0, 0, and the others are drawn one by one. What it holds is as in ConveyorBuild.drawHeld.
Conveyor.rows = nil :: ((
	build: any,
	layer: number,
	len: number,
	xs: vector,
	ys: vector,
	one: any,
	two: any,
	three: any
) -> (number, number))?

local itemSpace = Conveyor.itemSpace
local capacity = Conveyor.capacity
local MOVING, FREE = BeltRest.MOVING, BeltRest.FREE
-- An item on a conveyor that isn't beyond this never touches the next one's.
local CLEAR = f32(1 - itemSpace)
-- What updateTile adds to clogHeat a tick, and how close the last item is when a belt is clogged, on a turn.
local CLOG_SPEED = f32(1 / 60)
-- What sideOf answers besides 1 and -1.
local BEHIND, NEVER = 0, 2
local GAP, ROUNDING = BeltRest.GAP, BeltRest.ROUNDING
-- The room an item from the side needs.
local SIDE_SPACE = f32(0.7)
local CLOG_SPACE_TURN = f32(itemSpace + f32(0.3))
local tilesize = Vars.tilesize
local SliceMode = Autotiler.SliceMode

function Conveyor.construct(self: Conveyor, name: string)
	Block.construct(self, name)
	self.regions = nil

	self.speed = 0
	self.displayedSpeed = 0
	self.pushUnits = true

	self.junctionReplacement = nil
	self.bridgeReplacement = nil

	self.rotate = true
	self.update = true
	self.group = BlockGroup.transportation
	self.hasItems = true
	self.itemCapacity = Conveyor.capacity
	self.priority = TargetPriority.transport
	self.conveyorPlacement = true
	self.underBullets = true

	self.ambientSound = Sounds.loopConveyor
	self.ambientSoundVolume = f32(0.0022)
	self.unloadable = false
	self.noUpdateDisabled = false
end

function Conveyor.new(name: string): Conveyor
	local self = setmetatable({}, Conveyor)
	Conveyor.construct(self, name)
	return self
end

function Conveyor.setStats(self: Conveyor)
	Block.setStats(self)

	--have to add a custom calculated speed, since the actual movement speed is apparently not linear
	self.stats:add(Stat.itemsMoved, self.displayedSpeed, StatUnit.itemsSecond)
end

function Conveyor.init(self: Conveyor)
	Block.init(self)

	if self.junctionReplacement == nil then
		self.junctionReplacement = Blocks.junction
	end
	if
		self.bridgeReplacement == nil
		or not (ItemBridge.instanceOf(self.bridgeReplacement) or DuctBridge.instanceOf(self.bridgeReplacement))
	then
		self.bridgeReplacement = Blocks.itemBridge
	end
end

function Conveyor.drawPlanRegion(self: Conveyor, plan: any, list: any)
	local bits = self:getTiling(plan, list)

	if bits == nil then
		return
	end

	local region = self.regions[bits[1] + 1][1]
	Draw.rect(
		region,
		plan:drawx(),
		plan:drawy(),
		region.width * bits[2] * region:scl(),
		region.height * bits[3] * region:scl(),
		plan.rotation * 90
	)
end

function Conveyor.blends(
	self: Conveyor,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	return (
		otherblock:outputsItems()
		or (self:lookingAt(tile, rotation, otherx, othery, otherblock) and otherblock.hasItems)
	) and self:lookingAtEither(tile, rotation, otherx, othery, otherrot, otherblock)
end

local stackConveyorModule: any = nil

--stack conveyors should be bridged over, not replaced
function Conveyor.canReplace(self: Conveyor, other: any): boolean
	if stackConveyorModule == nil then
		stackConveyorModule = (require :: any)("./StackConveyor")
	end
	local StackConveyor = stackConveyorModule
	return Block.canReplace(self, other) and not StackConveyor.instanceOf(other)
end

function Conveyor.handlePlacementLine(self: Conveyor, plans: any)
	if self.bridgeReplacement == nil then
		return
	end
	local hasJuntionReplacement = self.junctionReplacement ~= nil
	local bridge = self.bridgeReplacement
	if DuctBridge.instanceOf(bridge) then
		local Duct = (require :: any)("./Duct")
		Placement.calculateBridges(plans, bridge, hasJuntionReplacement, function(b: any): boolean
			return Duct.instanceOf(b) or Conveyor.instanceOf(b)
		end)
	end
	if ItemBridge.instanceOf(bridge) then
		Placement.calculateBridges(plans, bridge, hasJuntionReplacement, function(b: any): boolean
			return Conveyor.instanceOf(b)
		end)
	end
end

function Conveyor.icons(self: Conveyor): { any }
	return { self.regions[1][1] }
end

function Conveyor.isAccessible(_self: Conveyor): boolean
	return true
end

function Conveyor.getReplacement(self: Conveyor, req: any, plans: any): any
	if self.junctionReplacement == nil then
		return self
	end
	-- Upstream asks for req's block, not the plan's it looks at, so this does too.
	local function cont(p: any): boolean
		return plans:containsBoolf(function(o: any): boolean
			return o.x == req.x + p.x
				and o.y == req.y + p.y
				and (Conveyor.instanceOf(req.block) or Junction.instanceOf(req.block))
		end)
	end
	if not cont(Geometry.d4(req.rotation)) or not cont(Geometry.d4(req.rotation - 2)) then
		return self
	end
	local tile = req:tile()
	return if tile ~= nil
			and Conveyor.instanceOf(tile:block())
			and Mathf.modInt(tile.build.rotation - req.rotation, 2) == 1
		then self.junctionReplacement
		else self
end

-- Autotiler's defaults, the ones this class doesn't define.
Conveyor.sliced = Autotiler.sliced
Conveyor.topHalf = Autotiler.topHalf
Conveyor.botHalf = Autotiler.botHalf
Conveyor.getTiling = Autotiler.getTiling
Conveyor.buildBlending = Autotiler.buildBlending
Conveyor.transformCase = Autotiler.transformCase
Conveyor.facing = Autotiler.facing
Conveyor.blendsBuildPlan = Autotiler.blendsBuildPlan
Conveyor.blendsInt = Autotiler.blendsInt
Conveyor.blendsArmored = Autotiler.blendsArmored
Conveyor.notLookingAt = Autotiler.notLookingAt
Conveyor.lookingAtEither = Autotiler.lookingAtEither
Conveyor.lookingAt = Autotiler.lookingAt

-- Java's Conveyor.ConveyorBuild, a ChainedBuilding.
local ConveyorBuild = setmetatable({}, Building)
ConveyorBuild.__index = ConveyorBuild
ConveyorBuild[ChainedBuilding] = true
Conveyor.ConveyorBuild = ConveyorBuild
Conveyor.buildClass = ConveyorBuild

function ConveyorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	--parallel array data
	self.ids = {}
	self.xs = table.create(capacity, 0)
	self.ys = table.create(capacity, 0)
	--amount of items, always < capacity
	self.len = 0
	--next entity
	self.nextField = nil
	self.nextc = nil
	--whether the next conveyor's rotation == tile rotation
	self.aligned = false

	self.lastInserted = 0
	self.mid = 0
	self.minitem = 1

	self.blendbits = 0
	self.blending = 0
	self.blendsclx = 1
	self.blendscly = 1

	self.clogHeat = 0

	-- Not in upstream: what its last update left, whether that held up the last item, the conveyor behind that goes by that, and
	-- Idle's (BeltRest.luau).
	self.belt = MOVING
	self.held = false
	self.tail = false
	self.trusts = false
	-- And BeltFlow's: where its items are if not here, until which pass they stay here, and whether it is one that only carries.
	self.flow = false
	self.flowSlot = 0
	self.flowAway = 0
	self.flowSuits = nil
	self.openers = false
	self.followers = false
	-- Who was last asked about or gave an item, and from which side (sideOf).
	self.giver = nil
	self.side = NEVER
end

ConveyorBuild.catchUp = BeltRest.catchUp
ConveyorBuild.noSleep = BeltRest.noSleep
ConveyorBuild.wakeLinked = BeltRest.wakeTail
local settle = BeltRest.settle

local ITEM_LAYER = f32(Layer.block - f32(0.1))
-- By rotation, what ConveyorBuild.draw goes by for each item: Tmp.v1.trns(rotation * 90, tilesize, 0), and the two parts of
-- Tmp.v2.trns(rotation * 90, -tilesize / 2, xs * tilesize / 2), the second one a unit long.
type Way = { along: vector, back: vector, sideways: vector }
local ways: { [number]: Way } = {}
local function wayOf(rotation: number): Way
	local radians = f32(rotation * 90 * Mathf.degreesToRadians)
	local cos, sin = Mathf.cos(radians), Mathf.sin(radians)
	local way = {
		along = vector.create(tilesize * cos, tilesize * sin, 0),
		back = vector.create(-tilesize / 2 * cos, -tilesize / 2 * sin, 0),
		sideways = vector.create(-sin, cos, 0),
	}
	ways[rotation] = way
	return way
end

function ConveyorBuild.draw(self: any)
	settle(self)
	local ids, xs, ys = self.ids, self.xs, self.ys
	self:drawHeld(
		self.clogHeat,
		self.len,
		vector.create(xs[1], xs[2], xs[3]),
		vector.create(ys[1], ys[2], ys[3]),
		ids[1],
		ids[2],
		ids[3]
	)
end

-- The same of one that has this clogHeat and holds so many items, `one` the first, with their xs and ys: its own, or what BeltFlow has of it.
function ConveyorBuild.drawHeld(
	self: any,
	clogHeat: number,
	len: number,
	xs: vector,
	ys: vector,
	one: any,
	two: any,
	three: any
)
	local block, x, y, rotation = self.block, self.x, self.y, self.rotation
	local runs = self.enabled and clogHeat <= 0.5 and not Vars.state.rules.editor
	local frame = if runs
		then Num.toInt(math.fmod(f32(f32(f32(f32(Time.time * block.speed) * 8) * self.timeScale) * self.efficiency), 4))
		else 0

	--draw extra conveyors facing this one for non-square tiling purposes
	if self.blending ~= 0 then
		Draw.z(Layer.blockUnder)
	end
	for i = 0, if self.blending == 0 then -1 else 3 do
		if bit32.band(self.blending, bit32.lshift(1, i)) ~= 0 then
			local dir = rotation - i
			local rot = if i == 0 then rotation * 90 else dir * 90

			Draw.rect(
				block:sliced(block.regions[1][frame + 1], if i ~= 0 then SliceMode.bottom else SliceMode.top),
				x + Geometry.d4x(dir) * tilesize * 0.75,
				y + Geometry.d4y(dir) * tilesize * 0.75,
				rot
			)
		end
	end

	Draw.z(Layer.block - 0.2)

	Draw.stand(
		self,
		block.regions[self.blendbits + 1],
		if runs then self.timeScale * self.efficiency else 0,
		frame,
		x,
		y,
		tilesize * self.blendsclx,
		tilesize * self.blendscly,
		rotation * 90
	)

	if len == 0 then
		-- What is drawn next is on this layer, unless it sets another.
		Draw.z(ITEM_LAYER)
		return
	end

	local layer = ITEM_LAYER
	local wwidth, wheight, scaling = Vars.world:unitWidth(), Vars.world:unitHeight(), f32(0.01)
	local way = ways[rotation] or wayOf(rotation)
	local along, back, sideways = way.along, way.back, way.sideways
	local itemSize = Vars.itemSize
	local middle, whole = vector.create(x, y, 0), vector.create(wwidth, wheight, 1)
	local first, last = 0, 0
	local rows = Conveyor.rows
	if rows ~= nil and len > 1 then
		first, last = rows(self, layer, len, xs, ys, one, two, three)
	end

	for i = 1, len do
		if i >= first and i <= last then
			continue
		end
		local item, across, on = one, xs.x, ys.x
		if i == 2 then
			item, across, on = two, xs.y, ys.y
		elseif i == 3 then
			item, across, on = three, xs.z, ys.z
		end
		-- A vector's sums are Java's of floats, each part rounded.
		local place = (middle + along * on) + (back + sideways * (f32(across * tilesize) / 2))
		local part = place / whole

		--keep draw position deterministic.
		Draw.rectAt(
			f32(layer + f32(f32(part.x + part.y) * scaling)),
			item.fullIcon,
			place.x,
			place.y,
			itemSize,
			itemSize
		)
	end
end

function ConveyorBuild.payloadDraw(self: any)
	Draw.rect(self.block.fullIcon, self.x, self.y)
end

function ConveyorBuild.drawCracks(self: any)
	Draw.z(Layer.block - 0.15)
	Building.drawCracks(self)
end

function ConveyorBuild.overwrote(self: any, builds: any)
	local build = builds:first()
	if Building.instanceOf(build, ConveyorBuild) then
		settle(build)
		-- table.clone stops at a hole, and ids past len may be nil: move copies every slot.
		self.ids = table.move(build.ids, 1, capacity, 1, {})
		self.xs = table.clone(build.xs)
		self.ys = table.clone(build.ys)
		self.len = build.len
		self.clogHeat = build.clogHeat
		self.lastInserted = build.lastInserted
		self.mid = build.mid
		self.minitem = build.minitem
		self.items:add(build.items)
	end
end

function ConveyorBuild.shouldAmbientSound(self: any): boolean
	local belt = self.belt
	if belt == BeltRest.STILL then
		-- the heat only rises
		if self.clogHeat <= 0.5 then
			settle(self)
		end
	elseif belt == FREE and self.clogHeat + CLOG_SPACE_TURN / self.block.speed * CLOG_SPEED > 0.5 then
		-- it rises for as long as the last item is that near to the beginning, and no longer
		settle(self)
	end
	return self.clogHeat <= 0.5
end

function ConveyorBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)
	self.giver = nil
	self.flowSuits = nil

	local bits = self.block:buildBlending(self.tile, self.rotation, nil, true)
	self.blendbits = bits[1]
	self.blendsclx = bits[2]
	self.blendscly = bits[3]
	self.blending = bits[5]

	local next = self:front()
	self.nextField = next
	self.nextc = if Building.instanceOf(next, ConveyorBuild) and next.team == self.team then next else nil
	self.aligned = self.nextc ~= nil and self.rotation == next.rotation
end
Neighbors.own(ConveyorBuild.onProximityUpdate)

function ConveyorBuild.unitOn(self: any, unit: any)
	settle(self)
	if not self.block.pushUnits or self.clogHeat > 0.5 or not self.enabled then
		return
	end

	self:noSleep()

	local mspeed = f32(f32(self.block.speed * tilesize) * 55)
	local centerSpeed = f32(0.1)
	local centerDstScl = 3
	local tx, ty = Geometry.d4x(self.rotation), Geometry.d4y(self.rotation)

	local centerx, centery = 0, 0

	if math.abs(tx) > math.abs(ty) then
		local dst = f32(self.y - unit.y)
		centery = Mathf.clamp(f32(dst / centerDstScl), -centerSpeed, centerSpeed)
		if math.abs(dst) < 1 then
			centery = 0
		end
	else
		local dst = f32(self.x - unit.x)
		centerx = Mathf.clamp(f32(dst / centerDstScl), -centerSpeed, centerSpeed)
		if math.abs(dst) < 1 then
			centerx = 0
		end
	end

	if f32(self.len * itemSpace) < f32(0.9) then
		unit:impulse(
			f32(f32(f32(tx * mspeed) + centerx) * self:delta()),
			f32(f32(f32(ty * mspeed) + centery) * self:delta())
		)
	end
end

-- Upstream's, with its small calls written out, since a large map runs it thousands of times a tick: edelta(), noSleep(),
-- Mathf.clamp and Mathf.approach. len, minitem and mid are locals, and the fields are right whenever another building can
-- read them, which is in pass.
function ConveyorBuild.updateTile(self: any)
	local len = self.len

	--skip updates if possible
	if len == 0 and Mathf.equal(self.timeScale, 1) then
		self.minitem = 1
		self.mid = 0
		self.clogHeat = 0
		self.held = false
		if self.followers then
			Idle.tell(self)
		end
		self:sleep()
		BeltRest.after(self, 0, false)
		return
	end

	local minitem, mid = 1, 0
	local ids, xs, ys = self.ids, self.xs, self.ys
	local aligned = self.aligned
	local nextMax = 1
	local moved = f32(self.block.speed * f32(self.efficiency * f32(Time.delta * self.timeScale)))
	local slide = f32(moved * 2)
	if aligned and len > 0 and f32(ys[len] + moved) > CLEAR then
		local nextc = self.nextc
		local least
		if BeltFlow.within(nextc) then
			least = BeltFlow.last(nextc)
		else
			if nextc.belt == FREE then
				settle(nextc)
			end
			least = nextc.minitem
		end
		local over = f32(itemSpace - least)
		if over > 0 then
			nextMax = f32(1 - over)
		end
	end
	-- Whether nothing changes, and where the last item was. One that is turned off, as a ruin, moves nothing.
	local still, last = moved > 0 or not self.enabled, ys[1]
	local minBefore, midBefore = self.minitem, self.mid

	-- i is Java's index, so slot i is ys[i + 1].
	for i = len - 1, 0, -1 do
		local y = ys[i + 1]
		local maxmove = f32(f32((if i == len - 1 then 100 else ys[i + 2]) - itemSpace) - y)
		if maxmove > 0 then
			y = f32(y + (if maxmove < moved then maxmove else moved))
		end
		if y > nextMax then
			y = nextMax
		end
		if y ~= ys[i + 1] then
			ys[i + 1] = y
			still = false
		end
		if y > 0.5 and i > 0 then
			mid = i - 1
		end

		local x = xs[i + 1]
		if x ~= 0 and slide ~= 0 then
			xs[i + 1] = if x > slide then f32(x - slide) elseif x < -slide then f32(x + slide) else 0
			still = false
		end

		if y >= 1 then
			self.minitem = minitem
			self.mid = mid
			if self:pass(ids[i + 1]) then
				--align X position if passing forwards
				if aligned then
					local nextc = self.nextc
					if BeltFlow.within(nextc) then
						BeltFlow.align(nextc, xs[i + 1])
					else
						nextc.xs[nextc.lastInserted + 1] = xs[i + 1]
					end
				end
				--remove last item
				self.items:remove(ids[i + 1], self.len - i)
				len = math.min(i, self.len)
				self.len = len
				still = false
			end
		elseif y < minitem then
			minitem = y
		end
	end
	self.minitem = minitem
	self.mid = mid
	if minitem ~= minBefore or mid ~= midBefore then
		still = false
	end

	if minitem < (if self.blendbits == 1 then CLOG_SPACE_TURN else itemSpace) then
		-- At 1 it would approach 1.
		if self.clogHeat ~= 1 then
			self.clogHeat = Mathf.approachDelta(self.clogHeat, 1, CLOG_SPEED)
		end
	else
		self.clogHeat = 0
	end

	self.sleepTime = 0
	if self.sleeping then
		self:noSleep()
	end

	-- Whoever goes by what it holds (BeltRest.luau).
	local held = minitem < GAP and ys[1] < last + self.block.speed * Time.delta - ROUNDING
	self.held = held
	if held and self.tail then
		BeltRest.wakeTail(self)
	end
	if not still and self.followers then
		Idle.tell(self)
	end
	BeltRest.after(self, len, still)
end

function ConveyorBuild.pass(self: any, item: any): boolean
	local next = self.nextField
	if item ~= nil and next ~= nil and next.team == self.team and next:acceptItem(self, item) then
		next:handleItem(self, item)
		return true
	end
	return false
end

-- Java's private remove(int) is removeInt and add(int) addInt: remove is the entity's own method.
function ConveyorBuild.removeStack(self: any, item: any, amount: number): number
	Idle.changed(self)
	self:noSleep()
	local removed = 0

	for _ = 0, amount - 1 do
		for i = 0, self.len - 1 do
			if self.ids[i + 1] == item then
				self:removeInt(i)
				removed += 1
				break
			end
		end
	end

	self.items:remove(item, removed)
	return removed
end

function ConveyorBuild.getStackOffset(self: any, _item: any, trns: any)
	trns:trns(f32(self:rotdeg() + 180), f32(tilesize / 2))
end

function ConveyorBuild.acceptStack(self: any, _item: any, amount: number, _source: any): number
	settle(self)
	return math.min(Num.toInt(f32(self.minitem / itemSpace)), amount)
end

function ConveyorBuild.handleStack(self: any, item: any, amount: number, _source: any)
	Idle.changed(self)
	amount = math.min(amount, capacity - self.len)

	for i = amount - 1, 0, -1 do
		self:addInt(0)
		self.xs[1] = 0
		self.ys[1] = f32(i * itemSpace)
		self.ids[1] = item
		self.items:add(item, 1)
	end

	self:noSleep()
end

-- From where a source gives: what acceptItem and handleItem ask Edges, which stays the same until a neighbor comes or goes
-- (onProximityUpdate). It is the x of the item, or NEVER if none is taken from there.
local function sideOf(self: any, source: any): number
	local facing = Edges.getFacingEdge(source.tile, self.tile)
	local side = NEVER
	if facing ~= nil and not (source.block.rotate and self.nextField == source) then
		local ang = facing:relativeTo(self.tile.x, self.tile.y) - self.rotation
		side = if ang == 0 then BEHIND elseif ang == -1 or ang == 3 then 1 elseif ang == 1 or ang == -3 then -1 else NEVER
	end
	self.giver, self.side = source, side
	return side
end

function ConveyorBuild.acceptItem(self: any, source: any, _item: any): boolean
	if self.len >= capacity then
		return false
	elseif self.belt == FREE then
		settle(self)
	end
	local minitem = self.minitem
	-- Without itemSpace no side takes an item, so upstream's answer is no wherever the source is.
	if minitem < itemSpace then
		return false
	end
	local side = if self.giver == source then self.side else sideOf(self, source)
	return side == BEHIND or (side ~= NEVER and minitem > SIDE_SPACE)
end

function ConveyorBuild.handleItem(self: any, source: any, item: any)
	if self.len >= capacity then
		return
	end

	local x = if self.giver == source then self.side else NEVER
	local behind = x == BEHIND
	if x == NEVER then
		local ang = Edges.getFacingEdge(source.tile, self.tile):relativeTo(self.tile.x, self.tile.y) - self.rotation
		x = if ang == -1 or ang == 3 then 1 elseif ang == 1 or ang == -3 then -1 else 0
		behind = ang == 0
	end

	-- One whose items all go on does so with this one behind them, if there is room. Any other has its next update.
	local free = self.belt == FREE
	if free then
		settle(self)
	else
		self:noSleep()
	end
	self.items:add(item, 1)

	if behind then --idx = 0
		if self.tail ~= source then
			BeltRest.wakeTail(self)
		end
		self:addInt(0)
		self.xs[1] = x
		self.ys[1] = 0
		self.ids[1] = item
		if free and not BeltRest.fits(self, 1) then
			self:noSleep()
		end
	else --idx = mid
		local mid = self.mid
		self:addInt(mid)
		self.xs[mid + 1] = x
		self.ys[mid + 1] = 0.5
		self.ids[mid + 1] = item
		if free and not BeltRest.fits(self, mid + 1) then
			self:noSleep()
		end
	end
end

-- For whoever rests while it is refused (Idle.luau). One that stands still tells before it takes anything.
function Conveyor.watched(build: any, _source: any, who: any): boolean
	if build.belt == MOVING or build.belt == FREE then
		return false
	end
	Idle.follow(build, who)
	return true
end
Idle.accepting(ConveyorBuild, Conveyor.watched)
Conveyor.sideOf = sideOf
BeltFlow.join(ConveyorBuild, sideOf)

function ConveyorBuild.version(_self: any): number
	return 1
end

function ConveyorBuild.write(self: any, write: any)
	settle(self)
	Building.write(self, write)
	write:i(self.len)

	for i = 1, self.len do
		write:s(self.ids[i].id)
		write:b(Num.int8(Num.toInt(f32(self.xs[i] * 127))))
		write:b(Num.int8(Num.toInt(f32(f32(self.ys[i] * 255) - 128))))
	end
end

function ConveyorBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	local amount = read:i()
	self.len = math.min(amount, capacity)

	for i = 0, amount - 1 do
		local id, x, y

		if revision == 0 then
			local val = read:i()
			id = Integer.band(Num.int8(Integer.shr(val, 24)), 0xff)
			x = f32(Num.int8(Integer.shr(val, 16)) / 127)
			y = f32((Num.int8(Integer.shr(val, 8)) + 128) / 255)
		else
			id = read:s()
			x = f32(read:b() / 127)
			y = f32((read:b() + 128) / 255)
		end

		if i < capacity then
			self.ids[i + 1] = Vars.content:item(id)
			self.xs[i + 1] = x
			self.ys[i + 1] = y
		end
	end

	--this updates some state
	-- As in a world that is being read, it hands nothing on. A client also reads belts that are at work (src/view/Asks), and the next one is told
	-- by the server what it holds: it would have the item twice or not at all.
	local next = self.nextField
	self.nextField = nil
	Idle.aloud(self.updateTile, self)
	self.nextField = next
end

function ConveyorBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.progress then
		if self.len == 0 then
			return 0
		end
		settle(self)
		return self.ys[self.len]
	end
	return Building.sense(self, sensor)
end

function ConveyorBuild.senseObject(self: any, sensor: any): any
	if sensor == LAccess.firstItem and self.len > 0 then
		return self.ids[self.len]
	end
	return Building.senseObject(self, sensor)
end

function ConveyorBuild.setPropContent(self: any, content: any, value: number)
	if Item.instanceOf(content) and self.items ~= nil then
		local amount = math.min(Num.toInt(value), capacity)
		local has = self.items:get(content)
		if has ~= amount then
			if has < amount then
				self:handleStack(content, amount - has, nil)
			elseif amount >= 0 then
				self:removeStack(content, has - amount)
			end
		end
	else
		Building.setPropContent(self, content, value)
	end
end

function ConveyorBuild.addInt(self: any, o: number)
	local ids, xs, ys = self.ids, self.xs, self.ys
	for i = math.max(o + 1, self.len), o + 1, -1 do
		ids[i + 1] = ids[i]
		xs[i + 1] = xs[i]
		ys[i + 1] = ys[i]
	end

	self.len += 1
end

function ConveyorBuild.removeInt(self: any, o: number)
	local ids, xs, ys = self.ids, self.xs, self.ys
	for i = o, self.len - 2 do
		ids[i + 1] = ids[i + 2]
		xs[i + 1] = xs[i + 2]
		ys[i + 1] = ys[i + 2]
	end

	self.len -= 1
end

function ConveyorBuild.next(self: any): any?
	return self.nextc
end

-- Whether x is a Conveyor: its class, or a superclass of its class, is Conveyor.
function Conveyor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Conveyor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Conveyor
