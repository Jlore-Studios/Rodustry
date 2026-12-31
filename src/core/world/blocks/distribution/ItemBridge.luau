--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/ItemBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: a building's write writes its bytes at once.

-- A powered bridge: items cross a gap of up to range tiles to a linked bridge, one
-- every transportTime ticks.
--
-- The translation: Point2.class, one config key, is the Point2 module, and
-- Integer.class, the other, is Block.INTEGER (Block's header); the handlers write the
-- building's link as upstream's do, the point2 one relative to the building's tile.
-- linkValid(tile, other) and positionsValid(x1, y1, x2, y2) take their wider forms'
-- last argument as an optional. The statics are module fields, as statics are.
local Angles = require("../../../arc/math/Angles")
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Edges = require("../../Edges")
local Geometry = require("../../../arc/math/geom/Geometry")
local Idle = require("../../../entities/Idle")
local IntSeq = require("../../../arc/struct/IntSeq")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Lod = require("../../../graphics/Lod")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Placement = require("../../../input/Placement")
local Pal = require("../../../graphics/Pal")
local Point2 = require("../../../arc/math/geom/Point2")
local Renderer = require("../../../core/Renderer")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end
local tilesize = Vars.tilesize

local ItemBridge = setmetatable({}, Block)
ItemBridge.__index = ItemBridge

export type ItemBridge = any

-- Counts the changes of any bridge: where it stands, its team, its link (wakeLinked, which Idle.changed calls before each). A
-- bridge that found its links in order needs to look again only when this has moved on (ItemBridgeBuild.checkLinks). So does what
-- else they go by: what is read of a bridge, and a patch of its block, which may change the range.
ItemBridge.changes = 0

ItemBridge.currentFindX = 0
ItemBridge.currentFindY = 0
ItemBridge.currentPlan = nil
ItemBridge.planFinder = function(other: any): boolean
	local currentPlan: any = ItemBridge.currentPlan
	return other.block == currentPlan.block
		and currentPlan ~= other
		and ItemBridge.currentFindX == other.x
		and ItemBridge.currentFindY == other.y
end

function ItemBridge.construct(self: ItemBridge, name: string)
	Block.construct(self, name)
	self.timerCheckMoved = self.timers
	self.timers += 1

	self.range = 0
	self.transportTime = 0
	self.endRegion = nil
	self.bridgeRegion = nil
	self.arrowRegion = nil

	self.fadeIn = true
	self.moveArrows = true
	self.pulse = false
	-- If true, only allows this bridge to link with the same block type. Otherwise this can link with any ItemBridge.
	self.linkSameType = true
	self.arrowSpacing = f32(4)
	self.arrowOffset = f32(2)
	self.arrowPeriod = f32(0.4)
	self.arrowTimeScl = f32(6.2)
	self.bridgeWidth = f32(6.5)
	-- If true, this bridge will not accept items or liquids when disabled.
	self.noAcceptDisabled = false

	--for autolink
	self.lastBuild = nil

	self.update = true
	self.solid = true
	self.underBullets = true
	self.hasPower = true
	self.itemCapacity = 10
	self.configurable = true
	self.hasItems = true
	self.unloadable = false
	self.group = BlockGroup.transportation
	self.noUpdateDisabled = true
	self.allowDiagonal = false
	self.copyConfig = false
	self.ignoreResizeConfig = true
	self.diagonalConfigInventory = true
	self.priority = TargetPriority.transport
	self.delayLandingConfig = true

	--point2 config is relative
	self:config(Point2, function(tile: any, i: any)
		tile.link = Point2.pack(i.x + tile:tileX(), i.y + tile:tileY())
		Idle.changed(tile)
	end)
	--integer is not
	self:config(Block.INTEGER, function(tile: any, i: any)
		tile.link = i
		Idle.changed(tile)
	end)
end

function ItemBridge.new(name: string): ItemBridge
	local self = setmetatable({}, ItemBridge)
	ItemBridge.construct(self, name)
	return self
end

function ItemBridge.setStats(self: ItemBridge)
	Block.setStats(self)
	if self.transportTime ~= 0 then
		self.stats:add(Stat.itemsMoved, f32(60 / self.transportTime), StatUnit.itemsSecond)
	end
end

function ItemBridge.drawPlanConfigTop(self: ItemBridge, plan: any, list: any)
	local p, range = plan.config, self.range
	if
		getmetatable(p) == Point2 :: any
		and (math.abs(p.x) <= range and math.abs(p.y) <= range and (p.x == 0 or p.y == 0))
	then
		-- Upstream's planFinder, currentFindX, currentFindY and currentPlan.
		local findX, findY = plan.x + p.x, plan.y + p.y
		local otherReq = Block.findPlan(list, findX, findY, function(other: any): boolean
			return other.block == plan.block and plan ~= other and findX == other.x and findY == other.y
		end)

		if otherReq ~= nil then
			self:drawBridge(plan, otherReq:drawx(), otherReq:drawy(), 0)
		end
	end
end

function ItemBridge.drawBridge(self: ItemBridge, req: any, ox: number, oy: number, flip: number)
	if Mathf.zero(Renderer.bridgeOpacity) then
		return
	end
	Draw.alpha(Renderer.bridgeOpacity)

	Lines.stroke(self.bridgeWidth)

	Tmp.v1:set(ox, oy):sub(req:drawx(), req:drawy()):setLength(tilesize / 2)

	Lines.line(self.bridgeRegion, req:drawx() + Tmp.v1.x, req:drawy() + Tmp.v1.y, ox - Tmp.v1.x, oy - Tmp.v1.y, false)

	Draw.rect(
		self.arrowRegion,
		(req:drawx() + ox) / 2,
		(req:drawy() + oy) / 2,
		Angles.angle(req:drawx(), req:drawy(), ox, oy) + flip
	)

	Draw.reset()
end

function ItemBridge.drawPlace(self: ItemBridge, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	local link = self:findLink(x, y)

	for i = 0, 3 do
		local d = Geometry.d4(i)
		Drawf.dashLine(
			Pal.placing,
			x * tilesize + d.x * (tilesize / 2 + 2),
			y * tilesize + d.y * (tilesize / 2 + 2),
			x * tilesize + d.x * self.range * tilesize,
			y * tilesize + d.y * self.range * tilesize
		)
	end

	Draw.reset()
	Draw.color(Pal.placing)
	Lines.stroke(1)
	if link ~= nil and math.abs(link.x - x) + math.abs(link.y - y) > 1 then
		local rot = link:absoluteRelativeTo(x, y)
		local w = if link.x == x then tilesize else math.abs(link.x - x) * tilesize - tilesize
		local h = if link.y == y then tilesize else math.abs(link.y - y) * tilesize - tilesize
		Lines.rect((x + link.x) / 2 * tilesize - w / 2, (y + link.y) / 2 * tilesize - h / 2, w, h)

		Draw.rect(
			"bridge-arrow",
			link.x * tilesize + Geometry.d4(rot).x * tilesize,
			link.y * tilesize + Geometry.d4(rot).y * tilesize,
			link:absoluteRelativeTo(x, y) * 90
		)
	end
	Draw.reset()
end

function ItemBridge.linkValid(self: ItemBridge, tile: any, other: any, checkDouble: boolean?): boolean
	if other == nil or tile == nil then
		return false
	end
	local block, otherBlock = tile:block(), other:block()
	local isBridge, otherIsBridge = ItemBridge.instanceOf(block), ItemBridge.instanceOf(otherBlock)
	local linkSameType = self.linkSameType
	if
		not self:positionsValid(
			tile.x,
			tile.y,
			other.x,
			other.y,
			if linkSameType
				then self.range
				else math.max(
					if isBridge then block.range else self.range,
					if otherIsBridge then otherBlock.range else self.range
				)
		)
	then
		return false
	end
	if not linkSameType then
		--false if at least 1 module isn't  shared
		if not (block.hasItems and otherBlock.hasItems) and not (block.hasLiquids and otherBlock.hasLiquids) then
			return false
		end
	end

	return (
		(if linkSameType then otherBlock == block and block == self else otherIsBridge and isBridge)
		or (not isBridge and otherBlock == self)
	)
		and (other:team() == tile:team() or block ~= self)
		and (checkDouble == false or other.build.link ~= tile:pos())
end

function ItemBridge.positionsValid(
	self: ItemBridge,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	baseRange: number?
): boolean
	local range = baseRange or self.range
	if x1 == x2 then
		return math.abs(y1 - y2) <= range
	elseif y1 == y2 then
		return math.abs(x1 - x2) <= range
	else
		return false
	end
end

function ItemBridge.findLink(self: ItemBridge, x: number, y: number): any
	local tile = Vars.world:tile(x, y)
	local lastBuild = self.lastBuild
	if
		tile ~= nil
		and lastBuild ~= nil
		and self:linkValid(tile, lastBuild.tile)
		and lastBuild.tile ~= tile
		and lastBuild.link == -1
	then
		return lastBuild.tile
	end
	return nil
end

function ItemBridge.init(self: ItemBridge)
	Block.init(self)
	self:updateClipRadius(f32((self.range + f32(0.5)) * Vars.tilesize))
end

function ItemBridge.afterPatch(self: ItemBridge)
	Block.afterPatch(self)
	ItemBridge.changes += 1
end

function ItemBridge.handlePlacementLine(self: ItemBridge, plans: any)
	for i = 0, plans.size - 2 do
		local cur = plans:get(i)
		local nxt = plans:get(i + 1)
		if self:positionsValid(cur.x, cur.y, nxt.x, nxt.y) then
			cur.config = Point2.new(nxt.x - cur.x, nxt.y - cur.y)
		end
	end
end

function ItemBridge.changePlacementPath(self: ItemBridge, points: any, rotation: number)
	-- Upstream's overlapper: whether one point reaches the other.
	Placement.calculateNodes(points, self, rotation, function(point: any, other: any): boolean
		return math.max(math.abs(point.x - other.x), math.abs(point.y - other.y)) <= self.range
	end)
end

-- Java's ItemBridge.ItemBridgeBuild.
local ItemBridgeBuild = setmetatable({}, Building)
ItemBridgeBuild.__index = ItemBridgeBuild
ItemBridge.ItemBridgeBuild = ItemBridgeBuild
ItemBridge.buildClass = ItemBridgeBuild

function ItemBridgeBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.link = -1
	self.incoming = IntSeq.new(false, 4)
	self.warmupField = 0
	self.time = -8
	self.timeSpeed = 0
	self.wasMoved = false
	self.moved = false
	self.hadValidLink = false
	self.transportCounter = 0
	-- ItemBridge.changes when checkLinks last looked, and what it found: the building this leads to, or false.
	self.linksAt = -1
	self.linkBuild = false
end

function ItemBridgeBuild.pickedUp(self: any)
	Idle.changed(self)
	self.link = -1
end

function ItemBridgeBuild.playerPlaced(self: any, config: any)
	Building.playerPlaced(self, config)

	local block, tile = self.block, self.tile
	local link = block:findLink(tile.x, tile.y)
	if block:linkValid(tile, link) and self.link ~= link:pos() and not self.proximity:contains(link.build) then
		link.build:configure(tile:pos())
	end

	block.lastBuild = self
end

function ItemBridgeBuild.drawSelect(self: any)
	local world = Vars.world
	if self.block:linkValid(self.tile, world:tile(self.link)) then
		self:drawInput(world:tile(self.link))
	end

	self.incoming:each(function(pos: number)
		self:drawInput(world:tile(pos))
	end)

	Draw.reset()
end

function ItemBridgeBuild.drawInput(self: any, other: any)
	local tile = self.tile
	if not self.block:linkValid(tile, other, false) then
		return
	end
	local linked = other:pos() == self.link

	Tmp.v2:trns(tile:angleTo(other), 2)
	local tx, ty = tile:drawx(), tile:drawy()
	local ox, oy = other:drawx(), other:drawy()
	local alpha = math.abs((if linked then 100 else 0) - math.fmod(f32(Time.time * 2), 100)) / 100
	local x = Mathf.lerp(ox, tx, alpha)
	local y = Mathf.lerp(oy, ty, alpha)

	local otherLink = if linked then other else tile
	local rel = (if linked then tile else other):absoluteRelativeTo(otherLink.x, otherLink.y)

	--draw "background"
	Draw.color(Pal.gray)
	Lines.stroke(2.5)
	Lines.square(ox, oy, 2, 45)
	Lines.stroke(2.5)
	Lines.line(tx + Tmp.v2.x, ty + Tmp.v2.y, ox - Tmp.v2.x, oy - Tmp.v2.y)

	local color = (if linked then Pal.place else Pal.accent):toFloatBits()

	--draw foreground colors
	Draw.color(color)
	Lines.stroke(1)
	Lines.line(tx + Tmp.v2.x, ty + Tmp.v2.y, ox - Tmp.v2.x, oy - Tmp.v2.y)

	Lines.square(ox, oy, 2, 45)
	Draw.mixcol(color)
	Draw.color()
	Draw.rect(self.block.arrowRegion, x, y, rel * 90)
	Draw.mixcol()
end

function ItemBridgeBuild.drawConfigure(self: any)
	local block, tile = self.block, self.tile
	Drawf.select(self.x, self.y, tile:block().size * tilesize / 2 + 2, Pal.accent)

	for i = 1, block.range do
		for j = 0, 3 do
			local other = tile:nearby(Geometry.d4(j).x * i, Geometry.d4(j).y * i)
			if block:linkValid(tile, other) then
				local linked = other:pos() == self.link

				Drawf.select(
					other:drawx(),
					other:drawy(),
					other:block().size * tilesize / 2 + 2 + (if linked then 0 else Mathf.absin(Time.time, 4, 1)),
					if linked then Pal.place else Pal.breakInvalid
				)
			end
		end
	end
end

function ItemBridgeBuild.onConfigureBuildTapped(self: any, other: any): boolean
	--reverse connection
	if Building.instanceOf(other, ItemBridgeBuild) and other.link == self:pos() then
		self:configure(other:pos())
		other:configure(-1)
		return true
	end

	if self.block:linkValid(self.tile, other.tile) then
		if self.link == other:pos() then
			self:configure(-1)
		else
			self:configure(other:pos())
		end
		return false
	end
	return true
end

function ItemBridgeBuild.checkIncoming(self: any)
	local block, tile, incoming = self.block, self.tile, self.incoming
	local idx = 0
	while idx < incoming.size do
		local i = incoming:get(idx)
		local other = Vars.world:tile(i)
		if not block:linkValid(tile, other, false) or other.build.link ~= tile:pos() then
			incoming:removeIndex(idx)
			idx -= 1
			-- one that still leads here puts itself back in its next update
			local from = other ~= nil and other.build
			if from and from.linksAt ~= nil then
				from.linksAt = -1
				if from.pours then
					Idle.wake(from)
				end
			end
		end
		idx += 1
	end
end

-- What upstream asks in each update: which bridges still lead here, whether this one's link holds, and whether the other end
-- knows of it. All of it stays as it is until some bridge changes.
local function checkLinks(self: any): any
	local before, count = self.linkBuild, self.incoming.size
	local again = self.linksAt == -1
	self.linksAt = ItemBridge.changes

	self:checkIncoming()

	local other = Vars.world:tile(self.link)
	local build = if self.block:linkValid(self.tile, other) then other.build else false
	self.linkBuild = build
	if build then
		local inc = build.incoming
		local pos = self.tile:pos()
		if not inc:contains(pos) then
			inc:add(pos)
			-- it asks in its own next update
			build.linksAt = -1
			if build.pours then
				Idle.wake(build)
			end
		end
	end
	if again or build ~= before or self.incoming.size ~= count then
		-- whom it may dump to goes by its links
		self:proximityChanged()
	end
	return build
end

function ItemBridgeBuild.updateTile(self: any)
	local block = self.block
	if self:timer(block.timerCheckMoved, 30) then
		self.wasMoved = self.moved
		self.moved = false
	end

	--smooth out animation, so it doesn't stop/start immediately
	local speed, faster = self.timeSpeed, if self.wasMoved then 1 else 0
	if speed ~= faster then
		speed = Mathf.approachDelta(speed, faster, f32(1 / 60))
		self.timeSpeed = speed
	end

	if speed ~= 0 then
		self.time = f32(self.time + f32(speed * f32(Time.delta * self.timeScale)))
	end

	local other = self.linkBuild
	if self.linksAt ~= ItemBridge.changes then
		other = checkLinks(self)
	end
	self.hadValidLink = other ~= false

	if not other then
		self:doDump()
		self.warmupField = 0
	else
		local warmup, efficiency = self.warmupField, self.efficiency
		if warmup ~= efficiency then
			self.warmupField = Mathf.approachDelta(warmup, efficiency, f32(1 / 30))
		end
		self:updateTransport(other)
	end
end

local isSettled: (self: any, who: any) -> boolean

-- A bridge that moves nothing rests (Idle.luau): one without items, or whose items nobody takes. Its arrows have to have
-- stopped, which takes them a while.
function ItemBridgeBuild.idleFor(self: any, updated: boolean?): number
	if not self.enabled or self.moved or self.wasMoved or self.timeSpeed ~= 0 then
		return 0
	elseif self.efficiency ~= (if self.hadValidLink then self.potentialEfficiency else 0) then
		-- its efficiency goes by whether it had a link in the update before, and changes in the next one
		return 0
	elseif self.hadValidLink then
		return if self.warmupField == self.efficiency
				and self:transportRests(Vars.world:build(self.link), updated)
			then Idle.steady(self)
			else 0
	end
	return if isSettled(self, self) and self:dumpRests(updated) then Idle.steady(self) else 0
end

-- The id of the bridge whose dump ended with nobody who takes anything, in the last update of one that dumps.
local refused = -1

-- Whether a dump ended with nobody who takes anything.
function ItemBridgeBuild.dumped(self: any, vain: boolean)
	refused = if vain then self.id else -1
end

function ItemBridgeBuild.dumpRests(self: any, updated: boolean?): boolean
	if updated and refused == self.id then
		return self:waitsForTakers()
	end
	return self:dumpBlocked()
end

function ItemBridgeBuild.transportRests(self: any, other: any): boolean
	if self.efficiency == 0 or self.items:total() == 0 then
		return true
	end
	for i, count in self.items.items do
		if count > 0 and other:acceptItem(self, Vars.content:item(i - 1)) then
			return false
		end
	end
	return Idle.watchAccept(other, self, self)
end

-- The one it leads to, and those that lead to it.
function ItemBridgeBuild.wakeLinked(self: any)
	ItemBridge.changes += 1
	local world = Vars.world
	local other = world:build(self.link)
	if other ~= nil then
		Idle.wake(other)
	end
	local incoming = self.incoming
	for i = 0, incoming.size - 1 do
		local from = world:build(incoming:get(i))
		if from ~= nil then
			Idle.wake(from)
		end
	end
end

function ItemBridgeBuild.catchUp(self: any, idle: any, from: number, to: number)
	Idle.timer(idle, self, self.block.timerCheckMoved, 30, from, to)
	if self.hadValidLink then
		self:catchUpTransport(idle, from, to)
	else
		self:catchUpDump(idle, from, to)
	end
end

function ItemBridgeBuild.catchUpTransport(self: any, idle: any, from: number, to: number)
	local counter, efficiency = self.transportCounter, self.efficiency
	local times
	counter, times = Idle.counter(idle, counter, self.block.transportTime, self.timeScale, efficiency, from, to)
	self.transportCounter = counter
	self.items:turn(times)
end

function ItemBridgeBuild.catchUpDump(self: any, idle: any, from: number, to: number)
	self.dumpAccum = Idle.counter(idle, self.dumpAccum, 1, self.timeScale, 1, from, to)
end

function ItemBridgeBuild.doDump(self: any)
	--allow dumping multiple times per frame
	local _, vain = self:dumpAccumulate()
	self:dumped(vain)
end

function ItemBridgeBuild.updateTransport(self: any, other: any)
	local items = self.items
	local transportTime = self.block.transportTime
	self.transportCounter = f32(self.transportCounter + f32(self.efficiency * f32(Time.delta * self.timeScale)))
	while self.transportCounter >= transportTime do
		-- Upstream takes it, and gives it back if the other end doesn't.
		local item = items:next()
		if item ~= nil and other:acceptItem(self, item) then
			items:remove(item, 1)
			other:handleItem(self, item)
			self.moved = true
		end
		self.transportCounter = f32(self.transportCounter - transportTime)
	end
end

function ItemBridgeBuild.draw(self: any)
	Building.draw(self)

	Draw.z(Layer.power)

	local block, tile, x, y = self.block, self.tile, self.x, self.y
	local other = Vars.world:tile(self.link)
	if not block:linkValid(tile, other) then
		return
	end

	if Mathf.zero(Renderer.bridgeOpacity) then
		return
	end

	local i = self:relativeTo(other.x, other.y)

	if block.pulse then
		Draw.color(Color.white, Color.black, Mathf.absin(Time.time, 6, 0.07))
	end

	local warmup = if block.hasPower then self.warmupField else 1

	Draw.alpha(f32((if block.fadeIn then math.max(warmup, 0.25) else 1) * Renderer.bridgeOpacity))

	Draw.rect(block.endRegion, x, y, i * 90 + 90)
	Draw.rect(block.endRegion, other:drawx(), other:drawy(), i * 90 + 270)

	Lines.stroke(block.bridgeWidth)

	Tmp.v1:set(x, y):sub(other:worldx(), other:worldy()):setLength(tilesize / 2):scl(-1)

	Lines.line(
		block.bridgeRegion,
		x + Tmp.v1.x,
		y + Tmp.v1.y,
		other:worldx() - Tmp.v1.x,
		other:worldy() - Tmp.v1.y,
		false
	)

	local dist = math.max(math.abs(other.x - tile.x), math.abs(other.y - tile.y)) - 1

	Draw.color()

	if Lod.l1 then
		local arrowSpacing, arrowOffset = block.arrowSpacing, block.arrowOffset
		local arrows = Num.toInt(f32(dist * tilesize / arrowSpacing))
		local dx, dy = Geometry.d4x(i), Geometry.d4y(i)

		for a = 0, arrows - 1 do
			Draw.alpha(
				f32(
					f32(
						f32(Mathf.absin(f32(a - f32(self.time / block.arrowTimeScl)), block.arrowPeriod, 1) * warmup)
							* Renderer.bridgeOpacity
					) * Lod.alpha1
				)
			)
			Draw.rect(
				block.arrowRegion,
				x + dx * (tilesize / 2 + a * arrowSpacing + arrowOffset),
				y + dy * (tilesize / 2 + a * arrowSpacing + arrowOffset),
				i * 90
			)
		end
	end

	Draw.reset()
end

-- checkAccept(source, Vars.world:tile(self.link)), which a building beside it asks in nearly each of its updates. The answers are
-- kept with what BuildingComp keeps of the neighbors, until some bridge changes: ItemBridge.changes at the time, and then
-- for each source the building, where it stood and the answer.
local function accepts(self: any, source: any): boolean
	local near = self.near
	local known: { any } = near and near.accepts
	if not known or known[1] ~= ItemBridge.changes then
		known = BuildingComp.keepNear(self, "accepts", { ItemBridge.changes })
	end
	local tile = source.tile
	for at = 2, #known, 3 do
		if known[at] == source and known[at + 1] == tile then
			return known[at + 2]
		end
	end
	local answer = self:checkAccept(source, Vars.world:tile(self.link))
	if tile ~= nil then
		table.insert(known, source)
		table.insert(known, tile)
		table.insert(known, answer)
	end
	return answer
end
ItemBridge.accepts = accepts

function ItemBridgeBuild.acceptItem(self: any, source: any, _item: any): boolean
	local block = self.block
	return block.hasItems
		and self.team == source.team
		and self.items:total() < block.itemCapacity
		and accepts(self, source)
		and (not block.noAcceptDisabled or self.enabled)
end

-- One for liquids takes none, and any other all.
function ItemBridgeBuild.itemsTaken(self: any): { boolean } | false
	return if self.block.hasItems then false else {}
end

-- Whether `who` can wait for a change of where it leads. A link to something that isn't the other end of a bridge, or that links back, is
-- none until that changes. One to where nothing stands is told by nobody when something does.
function isSettled(self: any, who: any): boolean
	if self.link == -1 then
		return true
	elseif self.linkBuild and self.linksAt == ItemBridge.changes then
		-- the other end, as checkLinks found it
		Idle.follow(self.linkBuild, who)
		return true
	end
	local other = Vars.world:tile(self.link)
	if other == nil then
		return true
	elseif other.build == nil then
		return false
	end
	Idle.follow(other.build, who)
	return true
end

Idle.accepting(ItemBridgeBuild, function(self: any, source: any, who: any, depth: number): boolean
	return isSettled(self, who) and Idle.byItems(self, source, who, depth)
end)

function ItemBridgeBuild.canDumpLiquid(self: any, to: any, _liquid: any): boolean
	return self:checkDump(to)
end

function ItemBridgeBuild.acceptLiquid(self: any, source: any, liquid: any): boolean
	local block, liquids = self.block, self.liquids
	return block.hasLiquids
		and self.team == source.team
		and (not block.noAcceptDisabled or self.enabled)
		and (liquids.currentField == liquid or liquids:get(liquids.currentField) < f32(0.2))
		and accepts(self, source)
end

Idle.acceptingLiquid(ItemBridgeBuild.acceptLiquid, isSettled)

function ItemBridgeBuild.checkAccept(self: any, source: any, link: any): boolean
	if self.tile == nil or self:linked(source) then
		return true
	end

	if self.block:linkValid(self.tile, link) then
		local rel = self:relativeTo(link)
		local facing = Edges.getFacingEdge(source, self)
		local rel2 = if facing == nil then -1 else self:relativeTo(facing)

		-- Upstream leaves a check of the incoming links out here, a bug it keeps for compatibility
		-- (its issue 9257), so this does too.

		return rel ~= rel2
	end

	return false
end

function ItemBridgeBuild.linked(self: any, source: any): boolean
	return Building.instanceOf(source, ItemBridgeBuild)
		and self.block:linkValid(source.tile, self.tile)
		and source.link == self:pos()
end

-- checkDump goes by the links and where both stand (checkLinks).
ItemBridgeBuild.keepsDump = true

function ItemBridgeBuild.canDump(self: any, to: any, _item: any): boolean
	return self:checkDump(to)
end

function ItemBridgeBuild.checkDump(self: any, to: any): boolean
	local other = Vars.world:tile(self.link)
	if not self.block:linkValid(self.tile, other) then
		local edge = Edges.getFacingEdge(to.tile, self.tile)
		local i = self:relativeTo(edge.x, edge.y)

		local incoming = self.incoming
		for j = 0, incoming.size - 1 do
			local v = incoming:get(j)
			if self:relativeTo(Point2.x(v), Point2.y(v)) == i then
				return false
			end
		end
		return true
	end

	local rel = self:relativeTo(other.x, other.y)
	local rel2 = self:relativeTo(to:tileX(), to:tileY())

	return rel ~= rel2
end

function ItemBridgeBuild.shouldConsume(self: any): boolean
	return self.hadValidLink and self.enabled
end

function ItemBridgeBuild.config(self: any): any
	return Point2.unpack(self.link):sub(self.tile.x, self.tile.y)
end

function ItemBridgeBuild.version(_self: any): number
	return 1
end

-- What write makes.
local bytes = buffer.create(64)

function ItemBridgeBuild.write(self: any, write: any)
	Building.write(self, write)
	-- An int, a float, a byte, as many ints as that says, and a boolean, all at once.
	local incoming, warmup = self.incoming, self.warmupField
	local size, items = incoming.size, incoming.items
	if buffer.len(bytes) < 10 + 4 * size then
		bytes = buffer.create(10 + 4 * size)
	end
	buffer.writeu32(bytes, 0, bit32.byteswap(self.link))
	-- as writeFloat, which has one NaN
	buffer.writef32(bytes, 4, warmup)
	buffer.writeu32(bytes, 4, bit32.byteswap(if warmup == warmup then buffer.readu32(bytes, 4) else 0x7fc00000))
	buffer.writeu8(bytes, 8, size)
	for i = 1, size do
		buffer.writeu32(bytes, 5 + 4 * i, bit32.byteswap(items[i]))
	end
	buffer.writeu8(bytes, 9 + 4 * size, if self.wasMoved or self.moved then 1 else 0)
	write:b(bytes, 0, 10 + 4 * size)
end

function ItemBridgeBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.link = read:i()
	self.warmupField = read:f()
	local links = read:b()
	for _ = 1, links do
		self.incoming:add(read:i())
	end
	-- its links are others now, for itself and for those at their other ends
	self.linksAt = -1
	ItemBridge.changes += 1

	if revision >= 1 then
		self.moved = read:bool()
		self.wasMoved = self.moved
	end
end

-- Whether x is an ItemBridge: its class, or a superclass of its class, is ItemBridge.
function ItemBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ItemBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ItemBridge
