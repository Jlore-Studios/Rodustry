--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Pump.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, canPump, canPlaceOn, setStats, the bar slot and the drawer; no building.

-- A block that pumps the liquid floor under it: its building adds pumpAmount a tile a tick
-- of the one liquid its tiles all drop, and dumps it on.
--
-- The translation: a Tile is read through its ported methods (floor, getLinkedTilesAs), so
-- canPump and canPlaceOn are whole over a tile that has them; the Tiles come with the
-- world. setBars' addLiquidBar(a function of the building) is Block's addLiquidBarFunc.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PumpBuild, upstream's inner class, comes with the buildings.
--   - The drawer: load and icons delegate to it (DrawBlock's header). Rendering: drawPlace.
--   - UI: setBars' liquid bar is stored by Block's addLiquidBarFunc, its
--     contents error, as every bar's do.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local DrawDefault = require("../../draw/DrawDefault")
local DrawMulti = require("../../draw/DrawMulti")
local DrawPumpLiquid = require("../../draw/DrawPumpLiquid")
local Env = require("../../meta/Env")
local LiquidBlock = require("../liquid/LiquidBlock")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local Pump = setmetatable({}, LiquidBlock)
Pump.__index = Pump

export type Pump = any

local function notPorted(what: string): never
	error(`Pump: not yet ported ({what})`, 3)
end

function Pump.construct(self: Pump, name: string)
	LiquidBlock.construct(self, name)
	-- Pump amount per tile.
	self.pumpAmount = f32(0.2)
	-- Interval in-between item consumptions, if applicable.
	self.consumeTime = f32(60 * 5)
	self.warmupSpeed = f32(0.019)
	self.drawer = DrawMulti.new({ DrawDefault.new(), DrawPumpLiquid.new() })

	self.group = BlockGroup.liquids
	self.floating = true
	self.envEnabled = Env.terrestrial
end

function Pump.new(name: string): Pump
	local self = setmetatable({}, Pump)
	Pump.construct(self, name)
	return self
end

function Pump.setStats(self: Pump)
	Block.setStats(self)
	self.stats:add(Stat.output, f32(60 * self.pumpAmount * self.size * self.size), StatUnit.liquidSecond)
end

function Pump.drawPlace(_self: Pump, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function Pump.load(self: Pump)
	Block.load(self)
	self.drawer:load(self)
end

function Pump.icons(self: Pump): { any }
	return self.drawer:finalIcons(self)
end

function Pump.canPlaceOn(self: Pump, tile: any, _team: any, _rotation: number): boolean
	if self:isMultiblock() then
		local last = nil
		for _, other in tile:getLinkedTilesAs(self, Block.tempTiles) do
			if other:floor().liquidDrop == nil then
				continue
			end
			if other:floor().liquidDrop ~= last and last ~= nil then
				return false
			end
			last = other:floor().liquidDrop
		end
		return last ~= nil
	else
		return self:canPump(tile)
	end
end

function Pump.setBars(self: Pump)
	Block.setBars(self)

	--replace dynamic output bar with own custom bar
	self:addLiquidBarFunc(function(build: any): any
		return build.liquidDrop
	end)
end

function Pump.canPump(_self: Pump, tile: any): boolean
	return tile ~= nil and tile:floor().liquidDrop ~= nil
end

-- Whether x is a Pump: its class, or a superclass of its class, is Pump.
function Pump.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Pump then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Pump
