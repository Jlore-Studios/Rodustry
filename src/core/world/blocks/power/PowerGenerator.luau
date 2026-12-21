--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, the displayed production, setStats and the power bar slot; no building or drawer.

-- A block that makes power: powerProduction a tick at full efficiency, and an explosion on
-- destruction shaped by the explosion fields.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: GeneratorBuild, upstream's inner class, comes with the buildings, and
--     with it the explosion itself.
--   - The drawer: DrawDefault (world/draw) isn't ported, so drawer stays nil in a hand-made
--     generator and load, icons and drawPlanRegion error. A content build's dumped drawer
--     replaces it, as RegenProjector's does.
--   - UI: setBars' power bar is stored under its name, its contents error, as every bar's
--     do. The sounds are nil, as every block's are.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local EnumSet = require("../../../arc/struct/EnumSet")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")
local PowerDistributor = require("./PowerDistributor")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local f32 = Num.f32

local PowerGenerator = setmetatable({}, PowerDistributor)
PowerGenerator.__index = PowerGenerator

export type PowerGenerator = any

local function notPorted(what: string): never
	error(`PowerGenerator: not yet ported ({what})`, 3)
end

function PowerGenerator.construct(self: PowerGenerator, name: string)
	PowerDistributor.construct(self, name)
	-- The amount of power produced per tick in case of an efficiency of 1.0, which represents 100%.
	self.powerProduction = 0
	self.generationType = Stat.basePowerGeneration
	self.drawer = nil -- new DrawDefault() (world/draw isn't ported)

	self.explosionRadius = 12
	self.explosionDamage = 0
	self.explodeEffect = Fx.none
	self.explodeSound = nil -- Sounds.none (sounds aren't ported)

	self.explosionPuddles = 10
	self.explosionPuddleRange = f32(Vars.tilesize * 2)
	self.explosionPuddleAmount = 100
	self.explosionPuddleLiquid = nil
	self.explosionMinWarmup = 0

	self.explosionShake = 0
	self.explosionShakeDuration = 6
	self.explosionBreaksProps = true
	-- Size of scorch effect on the ground after explosion. Value from 1-9. < 1 to disable.
	self.explosionScorchSize = 0
	-- Chance for each tile in the explosion radius to catch on fire.
	self.explosionIgnitionChance = 0
	-- If true, the ignition chance decreases with distance.
	self.explosionScaleIgnitionChance = true
	-- The speed at which ignition spreads.
	self.explosionSpeed = f32(0.4)
	-- Extra number of fireballs spawned from explosions.
	self.explosionFireballs = 0

	self.sync = true
	self.baseExplosiveness = 5
	self.flags = EnumSet.of(BlockFlag.generator)
end

function PowerGenerator.new(name: string): PowerGenerator
	local self = setmetatable({}, PowerGenerator)
	PowerGenerator.construct(self, name)
	return self
end

function PowerGenerator.getDisplayedPowerProduction(self: PowerGenerator): number
	return self.powerProduction
end

function PowerGenerator.icons(_self: PowerGenerator): { any }
	return notPorted("drawer")
end

function PowerGenerator.load(_self: PowerGenerator)
	notPorted("drawer")
end

function PowerGenerator.setStats(self: PowerGenerator)
	Block.setStats(self)
	self.stats:add(self.generationType, f32(self.powerProduction * 60), StatUnit.powerSecond)
end

function PowerGenerator.setBars(self: PowerGenerator)
	Block.setBars(self)

	if self.hasPower and self.outputsPower then
		self:addBar("power", function(_entity: any): any
			return notPorted("UI")
		end)
	end
end

function PowerGenerator.drawPlanRegion(_self: PowerGenerator, _plan: any, _list: any)
	notPorted("drawer")
end

function PowerGenerator.outputsItems(_self: PowerGenerator): boolean
	return false
end

-- Whether x is a PowerGenerator: its class, or a superclass of its class, is PowerGenerator.
function PowerGenerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerGenerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerGenerator
