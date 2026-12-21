--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerNode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats, the bar slots and planConfigClipSize; no building, links or drawing.

-- Joins power graphs with laser links, up to maxNodes of them inside laserRange: placed
-- nodes link themselves, and a tap links or unlinks by hand.
--
-- The translation: the protected statics returnInt, graphs and maxRange are module fields,
-- as statics are. Integer.class and Point2[].class, the config keys, are Block.INTEGER and
-- Block.POINT2_ARRAY (Block's header). makePowerBalance and makeBatteryBalance, upstream's
-- statics, are module functions handing back the bar function Block stores, as Turret's bars
-- are; BeamNode's setBars uses them too.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PowerNodeBuild, upstream's inner class, comes with the buildings, and
--     with it both config handlers, which relink graphs in the world.
--   - The world: getPotentialLinks, getNodeLinks, the overlaps family, linkValid and
--     insulated (its three forms are one dispatching function), which search team building
--     trees and raycast tiles; changePlacementPath, which is Placement's. The private
--     statics drawPlanConfigTop searches plans with come with it.
--   - Rendering: drawPlace, drawLaser (both forms, one function), setupColor and
--     drawPlanConfigTop. UI: the bars' contents error, as every bar's do.
--     The laser regions stay nil, as every block's do.
local Block = require("../../Block")
local Color = require("../../../arc/graphics/Color")
local Env = require("../../meta/Env")
local Layer = require("../../../graphics/Layer")
local Num = require("../../../java/Num")
local ObjectSet = require("../../../arc/struct/ObjectSet")
local Pal = require("../../../graphics/Pal")
local PowerBlock = require("./PowerBlock")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local f32 = Num.f32

local PowerNode = setmetatable({}, PowerBlock)
PowerNode.__index = PowerNode

export type PowerNode = any

PowerNode.returnInt = 0
PowerNode.graphs = ObjectSet.new()
-- The maximum range of all power nodes on the map
PowerNode.maxRange = 0

local function notPorted(what: string): never
	error(`PowerNode: not yet ported ({what})`, 3)
end

function PowerNode.construct(self: PowerNode, name: string)
	PowerBlock.construct(self, name)
	self.laser = nil
	self.laserEnd = nil
	self.laserRange = 6
	self.maxNodes = 3
	self.autolink = true
	self.drawRange = true
	self.sameBlockConnection = false
	self.laserScale = f32(0.25)
	self.useLod = true
	self.powerLayer = Layer.power
	self.laserColor1 = Color.white
	self.laserColor2 = Pal.powerLight

	self.configurable = true
	self.ignoreResizeConfig = true
	self.consumesPower = false
	self.outputsPower = false
	self.canOverdrive = false
	self.swapDiagonalPlacement = true
	self.schematicPriority = -10
	self.drawDisabled = false
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.destructible = true
	self.delayLandingConfig = true
	self.drawCached = true

	--nodes do not even need to update
	self.update = false

	-- Upstream's handlers unlink and reflow the graphs either side of a link, in the world:
	-- they error until the buildings and the world land.
	self:config(Block.INTEGER, function(_entity: any, _value: any)
		notPorted("buildings")
	end)

	self:config(Block.POINT2_ARRAY, function(_tile: any, _value: any)
		notPorted("buildings")
	end)
end

function PowerNode.new(name: string): PowerNode
	local self = setmetatable({}, PowerNode)
	PowerNode.construct(self, name)
	return self
end

function PowerNode.setBars(self: PowerNode)
	Block.setBars(self)
	self:addBar("power", PowerNode.makePowerBalance())
	self:addBar("batteries", PowerNode.makeBatteryBalance())

	self:addBar("connections", function(_entity: any): any
		return notPorted("UI")
	end)
end

function PowerNode.makePowerBalance(): (any) -> any
	return function(_entity: any): any
		return notPorted("UI")
	end
end

function PowerNode.makeBatteryBalance(): (any) -> any
	return function(_entity: any): any
		return notPorted("UI")
	end
end

function PowerNode.setStats(self: PowerNode)
	Block.setStats(self)

	self.stats:add(Stat.powerRange, self.laserRange, StatUnit.blocks)
	self.stats:add(Stat.powerConnections, self.maxNodes, StatUnit.none)
end

function PowerNode.init(self: PowerNode)
	Block.init(self)

	self.clipSize = Num.max(self.clipSize, f32(self.laserRange * Vars.tilesize))
end

function PowerNode.drawPlace(_self: PowerNode, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function PowerNode.changePlacementPath(_self: PowerNode, _points: any, _rotation: number)
	notPorted("Placement")
end

function PowerNode.setupColor(_self: PowerNode, _satisfaction: number)
	notPorted("rendering")
end

-- drawLaser(x1, y1, x2, y2, size1, size2) and the same with a light flag.
function PowerNode.drawLaser(
	_self: PowerNode,
	_x1: number,
	_y1: number,
	_x2: number,
	_y2: number,
	_size1: number,
	_size2: number,
	_light: boolean?
)
	notPorted("rendering")
end

-- The overlaps family: (srcx, srcy, other, otherBlock, range), (srcx, srcy, other, range),
-- (src, other, range) for buildings or tiles, and the public (src, other) at laserRange.
function PowerNode.overlaps(_self: PowerNode, _a: any, _b: any, _c: any?, _d: any?, _e: any?): boolean
	return notPorted("World")
end

function PowerNode.getPotentialLinks(_self: PowerNode, _tile: any, _team: any, _others: (any) -> ())
	notPorted("World")
end

-- Iterates through linked nodes of a block at a tile. All returned buildings are power nodes.
function PowerNode.getNodeLinks(_tile: any, _block: any, _team: any, _others: (any) -> ())
	notPorted("World")
end

function PowerNode.drawPlanConfigTop(_self: PowerNode, _plan: any, _list: any)
	notPorted("rendering")
end

function PowerNode.planConfigClipSize(self: PowerNode): number
	return f32(f32(f32(self.laserRange * Vars.tilesize) * 2) + self.size * Vars.tilesize)
end

-- linkValid(tile, link) and linkValid(tile, link, checkMaxNodes).
function PowerNode.linkValid(_self: PowerNode, _tile: any, _link: any, _checkMaxNodes: boolean?): boolean
	return notPorted("World")
end

-- insulated(tile, other), insulated(building, other) and insulated(x, y, x2, y2).
function PowerNode.insulated(_a: any, _b: any, _c: any?, _d: any?): boolean
	return notPorted("World")
end

-- Whether x is a PowerNode: its class, or a superclass of its class, is PowerNode.
function PowerNode.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerNode then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerNode
