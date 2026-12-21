--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/ForceProjector.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats and the shield bar's slot; no building or drawing.

-- Projects a hexagonal shield that absorbs enemy bullets and explosions until its health runs
-- out; coolant speeds its regrowth, and an item booster widens it and deepens its health.
--
-- The translation:
--   - The boolean field consumeCoolant keeps its name, which the content dump uses (CLAUDE.md
--     rule 3), so on an instance it shadows Block's consumeCoolant builder: call
--     Block.consumeCoolant(self, ...) for that. The constructor's own coolant consumer is made
--     with consume(...):boost():updateBool(false).
--   - The protected statics paramBlock, paramEntity and shieldConsumer are module fields.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ForceBuild comes with the buildings. shieldConsumer runs over its bullets,
--     so it errors until then, and the shield bar, which reads the building, errors until the UI
--     lands, as every bar does. setBars still stores it under its name.
--   - Rendering: drawPlace and the top region. Stats: setStats' item-booster line reads
--     StatUnit.shieldHealth's bundle text, so it errors there beside an item consumer, and
--     its second booster value builds the coolant table, so displaying it errors until the
--     UI lands. The sounds are nil.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local ConsumeCoolant = require("../../consumers/ConsumeCoolant")
local ConsumeItems = require("../../consumers/ConsumeItems")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Vars = require("../../../Vars")

local f32 = Num.f32

local ForceProjector = setmetatable({}, Block)
ForceProjector.__index = ForceProjector

export type ForceProjector = any

local function notPorted(what: string): never
	error(`ForceProjector: not yet ported ({what})`, 3)
end

--lambdas need to be static to prevent GC
--protected static ForceProjector paramBlock and ForceBuild paramEntity (nil until a building sets them)
ForceProjector.shieldConsumer = function(_bullet: any)
	notPorted("buildings")
end

function ForceProjector.construct(self: ForceProjector, name: string)
	Block.construct(self, name)
	self.timerUse = self.timers
	self.timers += 1
	self.phaseUseTime = 350

	self.phaseRadiusBoost = 80
	self.phaseShieldBoost = 400
	self.radius = f32(101.7)
	self.sides = 6
	self.shieldRotation = 0
	self.shieldHealth = 700
	self.cooldownNormal = f32(1.75)
	self.cooldownLiquid = f32(1.5)
	self.cooldownBrokenBase = f32(0.35)
	self.coolantConsumption = f32(0.1)
	self.consumeCoolant = true
	self.crashDamageMultiplier = 2
	self.breakSound = nil -- Sounds.shieldBreak (sounds aren't ported)
	self.hitSound = nil -- Sounds.shieldHit (sounds aren't ported)
	self.hitSoundVolume = f32(0.12)
	self.absorbEffect = Fx.absorb
	self.shieldBreakEffect = Fx.shieldBreak
	self.forceShrinkEffect = Fx.forceShrink
	self.topRegion = nil

	--TODO json support
	self.itemConsumer = nil
	self.coolantConsumer = nil

	self.update = true
	self.solid = true
	self.group = BlockGroup.projectors
	self.hasPower = true
	self.hasLiquids = true
	self.hasItems = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.ambientSound = nil -- Sounds.loopShield (sounds aren't ported)
	self.ambientSoundVolume = f32(0.1)
	self.flags = EnumSet.of(BlockFlag.shield)

	if self.consumeCoolant then
		local coolant = ConsumeCoolant.new(self.coolantConsumption)
		self.coolantConsumer = coolant
		self:consume(coolant):boost():updateBool(false)
	end
end

function ForceProjector.new(name: string): ForceProjector
	local self = setmetatable({}, ForceProjector)
	ForceProjector.construct(self, name)
	return self
end

function ForceProjector.init(self: ForceProjector)
	self:updateClipRadius(f32(f32(self.radius + self.phaseRadiusBoost) + 3))
	Block.init(self)
end

function ForceProjector.setBars(self: ForceProjector)
	Block.setBars(self)
	self:addBar("shield", function(_entity: any): any
		return notPorted("UI")
	end)
end

function ForceProjector.outputsItems(_self: ForceProjector): boolean
	return false
end

function ForceProjector.setStats(self: ForceProjector)
	local consItems = self.itemConsumer ~= nil

	if consItems then
		self.stats.timePeriod = self.phaseUseTime
	end
	Block.setStats(self)
	self.stats:add(Stat.shieldHealth, self.shieldHealth, StatUnit.none)
	self.stats:add(Stat.range, f32(self.radius / Vars.tilesize), StatUnit.blocks)
	self.stats:add(Stat.regenerationRate, f32(self.cooldownNormal * 60), StatUnit.perSecond)
	self.stats:add(
		Stat.cooldownTime,
		Num.toInt(f32(f32(self.shieldHealth / self.cooldownBrokenBase) / 60)),
		StatUnit.seconds
	)

	if consItems and ConsumeItems.instanceOf(self.itemConsumer) then
		local coni = self.itemConsumer
		self.stats:remove(Stat.booster)
		self.stats:add(
			Stat.booster,
			StatValues.itemBoosters(
				"+{0} " .. StatUnit.shieldHealth:localized(),
				self.stats.timePeriod,
				self.phaseShieldBoost,
				self.phaseRadiusBoost,
				coni.items
			)
		)

		-- The second value is a StatValue (a function) over the coolant liquids; displaying
		-- it needs the UI tables, as every StatValue's does.
		self.stats:add(Stat.booster, function(_table: any)
			notPorted("UI")
		end)
	end
end

function ForceProjector.drawPlace(_self: ForceProjector, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

-- Whether x is a ForceProjector: its class, or a superclass of its class, is ForceProjector.
function ForceProjector.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ForceProjector then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ForceProjector
