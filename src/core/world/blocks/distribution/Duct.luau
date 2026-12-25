--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Duct.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but that one that is empty or blocked rests (Idle.luau).

-- Erekir's belt: one item at a time, an item every speed ticks, drawn under what it
-- feeds. An armored one blends only head-on, as an armored conveyor does.
--
-- The translation: Duct implements Autotiler, so it copies its defaults below and
-- defines blends and blendsArmored (Autotiler's header).
local Autotiler = require("../Autotiler")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Blocks = require("../../../content/Blocks")
local Building: any = require("../../../entities/Building")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local DuctBridge = require("./DuctBridge")
local DuctJunction = require("./DuctJunction")
local DuctRest = require("./DuctRest")
local Edges = require("../../Edges")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Idle = require("../../../entities/Idle")
local ItemBridge = require("./ItemBridge")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Neighbors = require("../../../entities/Neighbors")
local Num = require("../../../java/Num")
local Placement = require("../../../input/Placement")
local Point2 = require("../../../arc/math/geom/Point2")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local scratch = buffer.create(4)
-- Num.f32, here so that the compiler puts it in place of its calls.
local function f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end
local tilesize = Vars.tilesize
local SliceMode = Autotiler.SliceMode

local Duct = setmetatable({}, Block)
Duct.__index = Duct

export type Duct = any

function Duct.construct(self: Duct, name: string)
	Block.construct(self, name)
	self.speed = f32(5)
	self.armored = false

	self.topRegions = nil
	self.botRegions = nil
	self.capRegion = nil

	self.bridgeReplacement = nil
	self.junctionReplacement = nil

	self.group = BlockGroup.transportation
	self.update = true
	self.solid = false
	self.hasItems = true
	self.conveyorPlacement = true
	self.unloadable = false
	self.itemCapacity = 1
	self.noUpdateDisabled = true
	self.underBullets = true
	self.rotate = true
	self.noSideBlend = true
	self.isDuct = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))

	self.drawCached = true
	self.buildingCacheLayer = BuildingCacheLayer.under
end

function Duct.new(name: string): Duct
	local self = setmetatable({}, Duct)
	Duct.construct(self, name)
	return self
end

function Duct.setStats(self: Duct)
	Block.setStats(self)

	self.stats:add(Stat.itemsMoved, f32(60 / self.speed), StatUnit.itemsSecond)
end

function Duct.init(self: Duct)
	Block.init(self)

	if
		self.bridgeReplacement == nil
		or not (DuctBridge.instanceOf(self.bridgeReplacement) or ItemBridge.instanceOf(self.bridgeReplacement))
	then
		self.bridgeReplacement = Blocks.ductBridge
	end
	--if(junctionReplacement == null) junctionReplacement = Blocks.ductJunction;
end

function Duct.drawPlanRegion(self: Duct, plan: any, list: any)
	local bits = self:getTiling(plan, list)

	if bits == nil then
		return
	end

	Draw.scl(bits[2], bits[3])
	Draw.alpha(0.5)
	Draw.rect(self.botRegions[bits[1] + 1], plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.color()
	Draw.rect(self.topRegions[bits[1] + 1], plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.scl()
end

function Duct.blendsArmored(
	_self: Duct,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	if Point2.equals(tile.x + Geometry.d4(rotation).x, tile.y + Geometry.d4(rotation).y, otherx, othery) then
		return true
	end
	-- Past here upstream reads the other block's facing edge, unless the other
	-- block outputs to its rotation, which closes that clause first. Java calls
	-- getFacingEdge twice there; it only reads the grid, so once answers for both.
	if not otherblock:rotatedOutput(otherx, othery, tile) then
		local facing = Edges.getFacingEdge(otherblock, otherx, othery, tile)
		return facing ~= nil and facing:relativeTo(tile) == rotation
	end
	return otherblock.isDuct
		and Point2.equals(otherx + Geometry.d4(otherrot).x, othery + Geometry.d4(otherrot).y, tile.x, tile.y)
end

function Duct.blends(
	self: Duct,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	if not self.armored then
		return (
			otherblock:outputsItems()
			or (self:lookingAt(tile, rotation, otherx, othery, otherblock) and otherblock.hasItems)
		) and self:lookingAtEither(tile, rotation, otherx, othery, otherrot, otherblock)
	else
		return (otherblock:outputsItems() and self:blendsArmored(tile, rotation, otherx, othery, otherrot, otherblock))
			or (self:lookingAt(tile, rotation, otherx, othery, otherblock) and otherblock.hasItems)
	end
end

function Duct.icons(self: Duct): { any }
	return { Core.atlas:find("duct-bottom"), self.topRegions[1] }
end

function Duct.getReplacement(self: Duct, req: any, plans: any): any
	if
		self.junctionReplacement == nil
		or not self.junctionReplacement:unlockedNow()
		or self.junctionReplacement:isHidden()
	then
		return self
	end
	-- Upstream asks for req's block, not the plan's it looks at, so this does too.
	local function cont(p: any): boolean
		return plans:containsBoolf(function(o: any): boolean
			return o.x == req.x + p.x
				and o.y == req.y + p.y
				and (Duct.instanceOf(req.block) or DuctJunction.instanceOf(req.block))
		end)
	end
	if not cont(Geometry.d4(req.rotation)) or not cont(Geometry.d4(req.rotation - 2)) then
		return self
	end
	local tile = req:tile()
	return if tile ~= nil
			and Duct.instanceOf(tile:block())
			and Mathf.modInt(tile.build.rotation - req.rotation, 2) == 1
		then self.junctionReplacement
		else self
end

function Duct.handlePlacementLine(self: Duct, plans: any)
	if self.bridgeReplacement == nil then
		return
	end
	local junctionReplacement = self.junctionReplacement
	local hasJunction = junctionReplacement ~= nil
		and junctionReplacement:unlockedNow()
		and not junctionReplacement:isHidden()
	local bridge = self.bridgeReplacement
	if ItemBridge.instanceOf(bridge) or DuctBridge.instanceOf(bridge) then
		local Conveyor = (require :: any)("./Conveyor")
		local StackConveyor = (require :: any)("./StackConveyor")
		Placement.calculateBridges(plans, bridge, hasJunction, function(b: any): boolean
			return Duct.instanceOf(b) or StackConveyor.instanceOf(b) or Conveyor.instanceOf(b)
		end)
	end
end

-- Autotiler's defaults, the ones this class doesn't define.
Duct.sliced = Autotiler.sliced
Duct.topHalf = Autotiler.topHalf
Duct.botHalf = Autotiler.botHalf
Duct.getTiling = Autotiler.getTiling
Duct.buildBlending = Autotiler.buildBlending
Duct.transformCase = Autotiler.transformCase
Duct.facing = Autotiler.facing
Duct.blendsBuildPlan = Autotiler.blendsBuildPlan
Duct.blendsInt = Autotiler.blendsInt
Duct.notLookingAt = Autotiler.notLookingAt
Duct.lookingAtEither = Autotiler.lookingAtEither
Duct.lookingAt = Autotiler.lookingAt

-- Java's Duct.DuctBuild.
local DuctBuild = setmetatable({}, Building)
DuctBuild.__index = DuctBuild
Duct.DuctBuild = DuctBuild
Duct.buildClass = DuctBuild

function DuctBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.progressField = 0
	self.current = nil
	self.recDir = 0
	self.blendbits = 0
	self.xscl = 0
	self.yscl = 0
	self.blending = 0
	self.next = nil
	self.prev = nil
	self.nextc = nil
	self.capped = false
	self.backCapped = false
end

-- draw() and draw(under), which drawCached calls: drawUnder is the second, drawAt what both call.
function DuctBuild.draw(self: any)
	self:drawUnder(false)
end

function DuctBuild.drawCached(self: any)
	self:drawUnder(true)
end

function DuctBuild.drawUnder(self: any, under: boolean)
	local block, x, y = self.block, self.x, self.y
	local rotation = self:rotdeg()
	local r = self.rotation

	Draw.z(Layer.blockUnder + 0.2)

	--draw extra ducts facing this one for tiling purposes
	for i = 0, 3 do
		if bit32.band(self.blending, bit32.lshift(1, i)) ~= 0 then
			local dir = r - i
			local rot = if i == 0 then rotation else dir * 90
			self:drawAt(
				x + Geometry.d4x(dir) * tilesize * 0.75,
				y + Geometry.d4y(dir) * tilesize * 0.75,
				0,
				rot,
				if i ~= 0 then SliceMode.bottom else SliceMode.top,
				under
			)
		end
	end

	--draw item
	if not under and self.current ~= nil then
		-- One that rests (DuctRest) has its item at the end, however far its progress went on.
		Draw.z(Layer.blockUnder + 0.1)
		Tmp.v1:set(Geometry.d4x(self.recDir) * tilesize / 2, Geometry.d4y(self.recDir) * tilesize / 2):lerp(
			Geometry.d4x(r) * tilesize / 2,
			Geometry.d4y(r) * tilesize / 2,
			Mathf.clamp((self.progressField + 1) / (2 - 1 / block.speed))
		)

		Draw.rect(self.current.fullIcon, x + Tmp.v1.x, y + Tmp.v1.y, Vars.itemSize, Vars.itemSize)
	end

	Draw.scl(self.xscl, self.yscl)
	Draw.z(Layer.blockUnder + 0.2)
	self:drawAt(x, y, self.blendbits, rotation, SliceMode.none, under)
	Draw.reset()

	if not under then
		return
	end

	if self.capped and block.capRegion:found() then
		Draw.rect(block.capRegion, x, y, self:rotdeg())
	end
	if self.backCapped and block.capRegion:found() then
		Draw.rect(block.capRegion, x, y, self:rotdeg() + 180)
	end
end

function DuctBuild.payloadDraw(self: any)
	Draw.rect(self.block.fullIcon, self.x, self.y)
end

function DuctBuild.drawAt(self: any, x: number, y: number, bits: number, rotation: number, slice: any, under: boolean)
	local block = self.block
	if under then
		Draw.rect(block:sliced(block.botRegions[bits + 1], slice), x, y, rotation)
	else
		Draw.rect(block:sliced(block.topRegions[bits + 1], slice), x, y, rotation)
	end
end

function DuctBuild.updateTile(self: any)
	local current = self.current
	if current ~= nil and self.next ~= nil then
		-- edelta() / speed * 2
		local speed = self.block.speed
		local moved = f32(f32(f32(self.efficiency * f32(Time.delta * self.timeScale)) / speed) * 2)
		local progress = f32(self.progressField + moved)
		self.progressField = progress
		if progress >= f32(1 - f32(1 / speed)) and self:moveForward(current) then
			self.items:remove(current, 1)
			self.current = nil
			self.progressField = math.fmod(progress, f32(1 - f32(1 / speed)))
		end
	else
		self.progressField = 0
	end

	if self.current == nil and self.items:total() > 0 then
		self.current = self.items:first()
	end
end

-- One rests that is empty, or whose item nobody takes (Idle.luau).
function DuctBuild.idleFor(self: any): (number, number?, boolean?)
	if
		DuctRest.may(self, DuctBuild.updateTile)
		and (
			(self.current == nil and self.progressField == 0 and self.items.totalField == 0)
			or (self.current ~= nil and self.next == nil)
			or (DuctRest.tried(self) and DuctRest.refused(self, self.next))
		)
	then
		return Idle.steady(self), nil, true
	end
	return 0
end

function DuctBuild.catchUp(self: any, idle: any, from: number, to: number)
	if self.current ~= nil and self.next ~= nil then
		DuctRest.catchUp(self, idle, from, to)
	end
end

function DuctBuild.acceptItem(self: any, source: any, _item: any): boolean
	if self.current ~= nil or self.items:total() ~= 0 then
		return false
	end
	if self.block.armored then
		--armored acceptance
		return (source.block.rotate and source:front() == self and source.block.hasItems and source.block.isDuct)
			or Edges.getFacingEdge(source.tile, self.tile):relativeTo(self.tile) == self.rotation
	end
	--standard acceptance - do not accept from front
	if source.block.rotate and self.next == source then
		return false
	end
	local facing = Edges.getFacingEdge(source.tile, self.tile)
	return facing ~= nil and math.abs(facing:relativeTo(self.tile.x, self.tile.y) - self.rotation) ~= 2
end

Idle.accepting(DuctBuild, Idle.byItems)

function DuctBuild.removeStack(self: any, item: any, amount: number): number
	local removed = Building.removeStack(self, item, amount)
	if item == self.current then
		self.current = nil
	end
	return removed
end

function DuctBuild.handleStack(self: any, item: any, amount: number, source: any)
	Building.handleStack(self, item, amount, source)
	self.current = item
end

function DuctBuild.handleItem(self: any, source: any, item: any)
	Idle.wake(self)
	self.current = item
	self.progressField = -1
	self.recDir = self:relativeToEdge(source.tile)
	self.items:add(item, 1)
	self:noSleep()
end

function DuctBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)
	self:recache()

	local bits = self.block:buildBlending(self.tile, self.rotation, nil, true)
	self.blendbits = bits[1]
	self.xscl = bits[2]
	self.yscl = bits[3]
	self.blending = bits[5]
	local next = self:front()
	self.next = next
	self.nextc = if Building.instanceOf(next, DuctBuild) then next else nil

	local prev = self:back()
	self.prev = prev
	self.capped = next == nil or next.team ~= self.team or not next.block.hasItems
	self.backCapped = self.blendbits == 0 and (prev == nil or prev.team ~= self.team or not prev.block.hasItems)
end
Neighbors.own(DuctBuild.onProximityUpdate)

function DuctBuild.version(_self: any): number
	return 1
end

function DuctBuild.write(self: any, write: any)
	Building.write(self, write)
	write:b(self.recDir)
end

function DuctBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	if revision >= 1 then
		self.recDir = read:b()
	end
	self.current = self.items:first()
end

function DuctBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.progress then
		Idle.settled(self)
		return self.progressField
	end
	return Building.sense(self, sensor)
end

-- Whether x is a Duct: its class, or a superclass of its class, is Duct.
function Duct.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Duct then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Duct
