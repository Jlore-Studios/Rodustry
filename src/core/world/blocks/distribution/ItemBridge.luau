--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/ItemBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, positionsValid and the plan-line configs; no building, linking or drawing.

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
--   - The building: ItemBridgeBuild, upstream's inner class, comes with the buildings,
--     and with it the transport. lastBuild, the autolink's, stays nil until then.
--   - The world: linkValid and findLink read tiles, their blocks, teams and builds.
--   - Rendering: drawPlanConfigTop, drawBridge and drawPlace. The regions stay nil.
--     Placement: changePlacementPath, which is Placement's.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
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

function ItemBridge.linkValid(_self: ItemBridge, _tile: any, _other: any, _checkDouble: boolean?): boolean
	return notPorted("World")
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

function ItemBridge.findLink(_self: ItemBridge, _x: number, _y: number): any
	return notPorted("World")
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
