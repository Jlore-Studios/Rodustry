--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/ThermalGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats and the displayed production; no building or placement checks.

-- A generator fed by the ground's heat attribute under it, optionally turning some of it
-- into an output liquid.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ThermalGeneratorBuild, upstream's inner class, comes with the buildings.
--   - The world: canPlaceOn sums the attribute over the tile's linked tiles. Rendering:
--     drawPlace's efficiency text.
local Attribute = require("../../meta/Attribute")
local Block = require("../../Block")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")
local PowerGenerator = require("./PowerGenerator")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")

local f32 = Num.f32

local ThermalGenerator = setmetatable({}, PowerGenerator)
ThermalGenerator.__index = ThermalGenerator

export type ThermalGenerator = any

local function notPorted(what: string): never
	error(`ThermalGenerator: not yet ported ({what})`, 3)
end

function ThermalGenerator.construct(self: ThermalGenerator, name: string)
	PowerGenerator.construct(self, name)
	self.generateEffect = Fx.none
	self.effectChance = f32(0.05)
	self.minEfficiency = 0
	self.displayEfficiencyScale = 1
	self.displayEfficiency = true
	self.outputLiquid = nil
	self.attribute = Attribute.heat

	self.noUpdateDisabled = true
end

function ThermalGenerator.new(name: string): ThermalGenerator
	local self = setmetatable({}, ThermalGenerator)
	ThermalGenerator.construct(self, name)
	return self
end

function ThermalGenerator.getDisplayedPowerProduction(self: ThermalGenerator): number
	return f32(self.powerProduction / self.displayEfficiencyScale)
end

function ThermalGenerator.init(self: ThermalGenerator)
	if self.outputLiquid ~= nil then
		self.outputsLiquid = true
		self.hasLiquids = true
	end
	self.emitLight = true
	Block.init(self)
	--proper light clipping
	self.lightClipSize = Num.max(self.lightClipSize, f32(f32(f32(45 * self.size) * 2) * 2))
end

function ThermalGenerator.afterPatch(self: ThermalGenerator)
	Block.afterPatch(self)
	if self.outputLiquid ~= nil then
		self.outputsLiquid = true
		self.hasLiquids = true
	end
end

function ThermalGenerator.setStats(self: ThermalGenerator)
	PowerGenerator.setStats(self)

	self.stats:add(
		Stat.tiles,
		self.attribute,
		self.floating,
		f32(self.size * self.size * self.displayEfficiencyScale),
		not self.displayEfficiency
	)
	self.stats:remove(self.generationType)
	self.stats:add(
		self.generationType,
		f32(self.powerProduction * 60 / self.displayEfficiencyScale),
		StatUnit.powerSecond
	)

	if self.outputLiquid ~= nil then
		self.stats:add(
			Stat.output,
			StatValues.liquid(
				self.outputLiquid.liquid,
				f32(self.outputLiquid.amount * self.size * self.size * 60),
				true
			)
		)
	end
end

function ThermalGenerator.drawPlace(_self: ThermalGenerator, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function ThermalGenerator.canPlaceOn(_self: ThermalGenerator, _tile: any, _team: any, _rotation: number): boolean
	return notPorted("World")
end

-- Whether x is a ThermalGenerator: its class, or a superclass of its class, is ThermalGenerator.
function ThermalGenerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ThermalGenerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ThermalGenerator
