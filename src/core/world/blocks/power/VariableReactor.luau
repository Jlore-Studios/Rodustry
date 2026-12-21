--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/VariableReactor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats and the instability and heat bar slots; no building or drawing.

-- A reactor fed by heat from its neighbours, cooled in proportion: starved of coolant it
-- grows unstable, and at full instability it goes off.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: VariableReactorBuild, upstream's inner class (a HeatConsumer), comes
--     with the buildings and the heat blocks, and with it the drawing.
--   - Its constructor's explodeEffect, a MultiEffect over a WrapEffect, isn't ported with
--     Effect's subclasses, so it stays nil in a hand-made one; a content build's dumped
--     effect replaces it. UI: setBars' bars are stored, their contents error. The regions
--     stay nil, and the sounds are nil.
-- explosionPuddleLiquid reads Liquids.slag as upstream's constructor does: the holder's
-- field is nil until the liquids load, and a content build's dumped reference replaces it.
local Color = require("../../../arc/graphics/Color")
local Fx = require("../../../content/Fx")
local Liquids = require("../../../content/Liquids")
local Num = require("../../../java/Num")
local PowerGenerator = require("./PowerGenerator")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local f32 = Num.f32

local VariableReactor = setmetatable({}, PowerGenerator)
VariableReactor.__index = VariableReactor

export type VariableReactor = any

local function notPorted(what: string): never
	error(`VariableReactor: not yet ported ({what})`, 3)
end

function VariableReactor.construct(self: VariableReactor, name: string)
	PowerGenerator.construct(self, name)
	self.maxHeat = 100
	-- How quickly instability moves towards 1, per frame.
	self.unstableSpeed = f32(f32(1 / 60) / 3)
	self.warmupSpeed = f32(0.1)
	self.effect = Fx.fluxVapor
	self.effectChance = f32(0.05)
	self.effectColor = Color.valueOf("ffdf9d")

	self.flashThreshold = f32(0.01)
	self.flashAlpha = f32(0.4)
	self.flashSpeed = 7
	self.flashColor1 = Color.red
	self.flashColor2 = Color.valueOf("89e8b6")

	self.lightsRegion = nil

	self.powerProduction = 20
	self.rebuildable = false

	self.explosionRadius = 16
	self.explosionDamage = 1500
	self.explodeEffect = nil -- new MultiEffect(Fx.bigShockwave, new WrapEffect(Fx.titanSmoke, ...)) (Effect's subclasses aren't ported)
	self.explodeSound = nil -- Sounds.explosionReactor2 (sounds aren't ported)

	self.explosionPuddles = 70
	self.explosionPuddleRange = f32(Vars.tilesize * 6)
	self.explosionPuddleLiquid = Liquids.slag
	self.explosionPuddleAmount = 100
end

function VariableReactor.new(name: string): VariableReactor
	local self = setmetatable({}, VariableReactor)
	VariableReactor.construct(self, name)
	return self
end

function VariableReactor.setBars(self: VariableReactor)
	PowerGenerator.setBars(self)

	self:addBar("instability", function(_entity: any): any
		return notPorted("UI")
	end)

	self:addBar("heat", function(_entity: any): any
		return notPorted("UI")
	end)
end

function VariableReactor.setStats(self: VariableReactor)
	PowerGenerator.setStats(self)

	self.stats:add(Stat.input, self.maxHeat, StatUnit.heatUnits)
end

-- Whether x is a VariableReactor: its class, or a superclass of its class, is VariableReactor.
function VariableReactor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == VariableReactor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return VariableReactor
