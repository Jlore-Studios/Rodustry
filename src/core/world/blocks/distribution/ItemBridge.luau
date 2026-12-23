--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/ItemBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the block and its building; no drawing or placement path.

-- A powered bridge: items cross a gap of up to range tiles to a linked bridge, one
-- every transportTime ticks.
--
-- The translation: Point2.class, one config key, is the Point2 module, and
-- Integer.class, the other, is Block.INTEGER (Block's header); the handlers write the
-- building's link as upstream's do, the point2 one relative to the building's tile.
-- linkValid(tile, other) and positionsValid(x1, y1, x2, y2) take their wider forms'
-- last argument as an optional. The statics are module fields, as statics are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: drawPlanConfigTop, drawBridge, drawPlace and the building's drawing.
--     The regions stay nil.
--   - Placement: changePlacementPath, which is Placement's.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Edges = require("../../Edges")
local IntSeq = require("../../../arc/struct/IntSeq")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Point2 = require("../../../arc/math/geom/Point2")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Vars = require("../../../Vars")

local f32 = Num.f32

local ItemBridge = setmetatable({}, Block)
ItemBridge.__index = ItemBridge

export type ItemBridge = any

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

local function notPorted(what: string): never
	error(`ItemBridge: not yet ported ({what})`, 3)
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
	end)
	--integer is not
	self:config(Block.INTEGER, function(tile: any, i: any)
		tile.link = i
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

function ItemBridge.drawPlanConfigTop(_self: ItemBridge, _plan: any, _list: any)
	notPorted("rendering")
end

function ItemBridge.drawBridge(_self: ItemBridge, _req: any, _ox: number, _oy: number, _flip: number)
	notPorted("rendering")
end

function ItemBridge.drawPlace(_self: ItemBridge, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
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

function ItemBridge.handlePlacementLine(self: ItemBridge, plans: any)
	for i = 0, plans.size - 2 do
		local cur = plans:get(i)
		local nxt = plans:get(i + 1)
		if self:positionsValid(cur.x, cur.y, nxt.x, nxt.y) then
			cur.config = Point2.new(nxt.x - cur.x, nxt.y - cur.y)
		end
	end
end

function ItemBridge.changePlacementPath(_self: ItemBridge, _points: any, _rotation: number)
	notPorted("Placement")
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
end

function ItemBridgeBuild.pickedUp(self: any)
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

function ItemBridgeBuild.drawSelect(_self: any)
	notPorted("rendering")
end

function ItemBridgeBuild.drawConfigure(_self: any)
	notPorted("rendering")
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
		end
		idx += 1
	end
end

function ItemBridgeBuild.updateTile(self: any)
	local block, tile = self.block, self.tile
	if self:timer(block.timerCheckMoved, 30) then
		self.wasMoved = self.moved
		self.moved = false
	end

	--smooth out animation, so it doesn't stop/start immediately
	self.timeSpeed = Mathf.approachDelta(self.timeSpeed, if self.wasMoved then 1 else 0, f32(1 / 60))

	self.time = f32(self.time + f32(self.timeSpeed * self:delta()))

	self:checkIncoming()

	local other = Vars.world:tile(self.link)
	self.hadValidLink = block:linkValid(tile, other)

	if not self.hadValidLink then
		self:doDump()
		self.warmupField = 0
	else
		local inc = other.build.incoming
		local pos = tile:pos()
		if not inc:contains(pos) then
			inc:add(pos)
		end

		self.warmupField = Mathf.approachDelta(self.warmupField, self.efficiency, f32(1 / 30))
		self:updateTransport(other.build)
	end
end

function ItemBridgeBuild.doDump(self: any)
	--allow dumping multiple times per frame
	self:dumpAccumulate()
end

function ItemBridgeBuild.updateTransport(self: any, other: any)
	local items = self.items
	local transportTime = self.block.transportTime
	self.transportCounter = f32(self.transportCounter + self:edelta())
	while self.transportCounter >= transportTime do
		local item = items:take()
		if item ~= nil and other:acceptItem(self, item) then
			other:handleItem(self, item)
			self.moved = true
		elseif item ~= nil then
			items:add(item, 1)
			items:undoFlow(item)
		end
		self.transportCounter = f32(self.transportCounter - transportTime)
	end
end

function ItemBridgeBuild.draw(_self: any)
	notPorted("rendering")
end

function ItemBridgeBuild.acceptItem(self: any, source: any, _item: any): boolean
	local block = self.block
	return block.hasItems
		and self.team == source.team
		and self.items:total() < block.itemCapacity
		and self:checkAccept(source, Vars.world:tile(self.link))
		and (not block.noAcceptDisabled or self.enabled)
end

function ItemBridgeBuild.canDumpLiquid(self: any, to: any, _liquid: any): boolean
	return self:checkDump(to)
end

function ItemBridgeBuild.acceptLiquid(self: any, source: any, liquid: any): boolean
	local block, liquids = self.block, self.liquids
	return block.hasLiquids
		and self.team == source.team
		and (not block.noAcceptDisabled or self.enabled)
		and (liquids:current() == liquid or liquids:get(liquids:current()) < f32(0.2))
		and self:checkAccept(source, Vars.world:tile(self.link))
end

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

function ItemBridgeBuild.write(self: any, write: any)
	Building.write(self, write)
	write:i(self.link)
	write:f(self.warmupField)
	local incoming = self.incoming
	write:b(incoming.size)

	for i = 0, incoming.size - 1 do
		write:i(incoming:get(i))
	end

	write:bool(self.wasMoved or self.moved)
end

function ItemBridgeBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.link = read:i()
	self.warmupField = read:f()
	local links = read:b()
	for _ = 1, links do
		self.incoming:add(read:i())
	end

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
