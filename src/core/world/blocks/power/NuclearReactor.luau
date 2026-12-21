--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/NuclearReactor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats and the heat bar slot; no building or drawing.

-- A reactor whose output goes by how full of thorium it is, heating as it runs: coolant
-- carries the heat away, and at full heat it melts down.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: NuclearReactorBuild, upstream's inner class (a HeatBlock), comes with
--     the buildings and the heat blocks, and with it the drawing.
--   - Stats: setStats' heat-output line, past its heat and UI guard (Vars.ui is nil in the
--     pure core, as on a headless game): it reads the planet dialog's planet or the game's,
--     and its text is the bundle's. UI: setBars' heat bar is stored under its name, its
--     contents error. The regions stay nil, as every block's do, and the sounds are nil.
-- fuelItem reads Items.thorium as upstream's field initializer does: the holder's field is
-- nil until the items load, and a content build's dumped reference replaces it either way.
local BlockFlag = require("../../meta/BlockFlag")
local Color = require("../../../arc/graphics/Color")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Items = require("../../../content/Items")
local Num = require("../../../java/Num")
local PowerGenerator = require("./PowerGenerator")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local f32 = Num.f32

local NuclearReactor = setmetatable({}, PowerGenerator)
NuclearReactor.__index = NuclearReactor

export type NuclearReactor = any

local function notPorted(what: string): never
	error(`NuclearReactor: not yet ported ({what})`, 3)
end

function NuclearReactor.construct(self: NuclearReactor, name: string)
	PowerGenerator.construct(self, name)
	self.timerFuel = self.timers
	self.timers += 1

	self.lightColor = Color.valueOf("7f19ea")
	self.coolColor = Color.new(1, 1, 1, 0)
	self.hotColor = Color.valueOf("ff9575a3")
	-- ticks to consume 1 fuel
	self.itemDuration = 120
	-- heating per frame * fullness
	self.heating = f32(0.01)
	-- max heat this block can output per side
	self.heatOutput = 8
	-- rate at which heat progress increases
	self.heatWarmupRate = 1
	-- rate at which fuel consumption scales with heat
	self.heatConsumeRate = 10
	-- time taken to cool down if no fuel is inputted even if coolant is not present
	self.ambientCooldownTime = f32(60 * 20)
	-- threshold at which block starts smoking
	self.smokeThreshold = f32(0.3)
	-- heat threshold at which lights start flashing
	self.flashThreshold = f32(0.46)

	-- heat removed per unit of coolant
	self.coolantPower = f32(0.5)

	self.fuelItem = Items.thorium

	self.topRegion = nil
	self.lightsRegion = nil

	self.itemCapacity = 30
	self.liquidCapacity = 30
	self.hasItems = true
	self.hasLiquids = true
	self.rebuildable = false
	self.emitLight = true
	self.flags = EnumSet.of(BlockFlag.reactor, BlockFlag.generator)
	self.schematicPriority = -5
	self.envEnabled = Env.any

	self.explosionShake = 6
	self.explosionShakeDuration = 16

	self.explosionRadius = 19
	self.explosionDamage = 1250 * 4

	self.explodeEffect = Fx.reactorExplosion
	self.explodeSound = nil -- Sounds.explosionReactor (sounds aren't ported)
end

function NuclearReactor.new(name: string): NuclearReactor
	local self = setmetatable({}, NuclearReactor)
	NuclearReactor.construct(self, name)
	return self
end

function NuclearReactor.setStats(self: NuclearReactor)
	self.stats.timePeriod = self.itemDuration
	PowerGenerator.setStats(self)

	-- The value is a StatValue (a function) over the meltdown figures; displaying it needs
	-- the UI tables, as every StatValue's does.
	self.stats:add(Stat.meltdownTime, function(_table: any)
		notPorted("UI")
	end)
	if self.hasItems then
		self.stats:add(Stat.productionTime, f32(self.itemDuration / 60), StatUnit.seconds)
	end
	if self.heatOutput > 0 and Vars.ui ~= nil then
		-- The planet the dialog shows, or the game's, against Planets.erekir (the header).
		notPorted("UI")
	end
end

function NuclearReactor.setBars(self: NuclearReactor)
	PowerGenerator.setBars(self)
	self:addBar("heat", function(_entity: any): any
		return notPorted("UI")
	end)
end

-- Whether x is a NuclearReactor: its class, or a superclass of its class, is NuclearReactor.
function NuclearReactor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == NuclearReactor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return NuclearReactor
