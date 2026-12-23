--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/BurstDrill.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the booster stat, the shake and the drawing.

-- A drill that charges along speedCurve and bursts its whole dominant count at once, with
-- a shake and a flash: no hardness scaling, so getDrillTime is drillTime over the item's
-- multiplier alone.
--
-- The translation: speedCurve is an Interp, a function here (Interp's header); a content
-- build's dumped PowIn replaces it with the dump's table, which the content check reads.
-- glowColor copies arrowColor as its initializer runs, after Drill's constructor.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: BurstDrillBuild is whole but for its drawing. Its shake errors
--     where there is a renderer, until Effect.shake is whole.
--     tests/productionreplay.luau holds it to Java, update by update.
--   - Rendering: the regions stay nil; icons hands them back unset, as Drill's does.
--   - Stats: setStats' booster line reads the bundle text, as Drill's does. The sounds
--     are nil, as every block's are.
local Blending = require("../../../arc/graphics/Blending")
local Color = require("../../../arc/graphics/Color")
local ConsumeLiquidBase = require("../../consumers/ConsumeLiquidBase")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Drill = require("./Drill")
local Effect = require("../../../entities/Effect")
local Fx = require("../../../content/Fx")
local Interp = require("../../../arc/math/Interp")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Tmp = require("../../../arc/util/Tmp")

local f32 = Num.f32

local BurstDrill = setmetatable({}, Drill)
BurstDrill.__index = BurstDrill

export type BurstDrill = any

local function notPorted(what: string): never
	error(`BurstDrill: not yet ported ({what})`, 3)
end

function BurstDrill.construct(self: BurstDrill, name: string)
	Drill.construct(self, name)
	self.shake = f32(2)
	self.speedCurve = Interp.pow2In

	self.topInvertRegion = nil
	self.glowRegion = nil
	self.arrowRegion = nil
	self.arrowBlurRegion = nil

	self.invertedTime = f32(200)
	self.arrowSpacing = f32(4)
	self.arrowOffset = f32(0)
	self.arrows = 3
	self.arrowColor = Color.valueOf("feb380")
	self.baseArrowColor = Color.valueOf("6e7080")
	self.glowColor = self.arrowColor:cpy()

	self.drillSound = nil -- Sounds.drillImpact (sounds aren't ported)
	self.drillSoundVolume = f32(0.6)
	self.drillSoundPitchRand = f32(0.1)

	--does not drill in the traditional sense, so this is not even used
	self.hardnessDrillMultiplier = 0
	--generally at center
	self.drillEffectRnd = 0
	self.drillEffect = Fx.shockwave
	self.ambientSoundVolume = f32(0.18)
	self.ambientSound = nil -- Sounds.drillCharge (sounds aren't ported)
end

function BurstDrill.new(name: string): BurstDrill
	local self = setmetatable({}, BurstDrill)
	BurstDrill.construct(self, name)
	return self
end

function BurstDrill.icons(self: BurstDrill): { any }
	return { self.region, self.topRegion }
end

function BurstDrill.getDrillTime(self: BurstDrill, item: any): number
	return f32(self.drillTime / self.drillMultipliers:get(item, 1))
end

function BurstDrill.setStats(self: BurstDrill)
	Drill.setStats(self)

	if self.liquidBoostIntensity ~= 1 then
		local consBase = self:findConsumer(function(f: any): boolean
			return ConsumeLiquidBase.instanceOf(f) and f.booster
		end)
		if consBase ~= nil then
			self.stats:remove(Stat.booster)
			self.stats:add(
				Stat.booster,
				StatValues.speedBoosters(
					"{0}" .. StatUnit.timesSpeed:localized(),
					consBase.amount,
					self.liquidBoostIntensity,
					false,
					function(liquid: any): boolean
						return consBase:consumes(liquid)
					end
				)
			)
		end
	end
end

-- speedCurve.apply(a). A content build's speedCurve is the dump's PowIn, a plain table with its power (the header).
local function applyCurve(curve: any, a: number): number
	if type(curve) == "function" then
		return curve(a)
	end
	if curve["$class"] == "arc.math.Interp$PowIn" then
		return Interp.PowIn.new(curve.power)(a)
	end
	return notPorted(`a dumped {tostring(curve["$class"])}`)
end

-- Java's BurstDrill.BurstDrillBuild.
local DrillBuild = Drill.DrillBuild
local BurstDrillBuild: any = setmetatable({}, DrillBuild)
BurstDrillBuild.__index = BurstDrillBuild
BurstDrill.BurstDrillBuild = BurstDrillBuild
BurstDrill.buildClass = BurstDrillBuild

function BurstDrillBuild.construct(self: any, block: any)
	DrillBuild.construct(self, block)
	--used so the lights don't fade out immediately
	self.smoothProgress = 0
	self.invertTime = 0
end

function BurstDrillBuild.updateTile(self: any)
	local block = self.block
	if self.dominantItem == nil then
		return
	end

	if self.invertTime > 0 then
		self.invertTime = f32(self.invertTime - f32(self:delta() / block.invertedTime))
	end

	if self:timer(block.timerDump, f32(block.dumpTime / self.timeScale)) then
		self:dump(if self.items:has(self.dominantItem) then self.dominantItem else nil)
	end

	local drillTime = block:getDrillTime(self.dominantItem)

	self.smoothProgress = Mathf.lerpDelta(self.smoothProgress, f32(self.progressField / f32(drillTime - 20)), f32(0.1))

	if
		self.items:total() <= block.itemCapacity - self.dominantItems
		and self.dominantItems > 0
		and self.efficiency > 0
	then
		self.warmupField = Mathf.approachDelta(self.warmupField, f32(self.progressField / drillTime), f32(0.01))

		local speed = f32(Mathf.lerp(1, block.liquidBoostIntensity, self.optionalEfficiency) * self.efficiency)

		self.timeDrilled =
			f32(self.timeDrilled + f32(applyCurve(block.speedCurve, f32(self.progressField / drillTime)) * speed))

		self.lastDrillSpeed = f32(f32(f32(1 / drillTime) * speed) * self.dominantItems)
		self.progressField = f32(self.progressField + f32(self:delta() * speed))
	else
		self.warmupField = Mathf.approachDelta(self.warmupField, 0, f32(0.01))
		self.lastDrillSpeed = 0
		return
	end

	if self.dominantItems > 0 and self.progressField >= drillTime and self.items:total() < block.itemCapacity then
		for _ = 1, self.dominantItems do
			self:offload(self.dominantItem)
		end

		self.invertTime = 1
		self.progressField = math.fmod(self.progressField, drillTime)

		if self.wasVisible then
			(Effect :: any).shake(block.shake, block.shake, self)
			local pitch = f32(1 + Mathf.range(block.drillSoundPitchRand))
			if block.drillSound ~= nil then
				block.drillSound:at(self.x, self.y, pitch, block.drillSoundVolume)
			end
			local ex = f32(self.x + Mathf.range(block.drillEffectRnd))
			block.drillEffect:at(ex, f32(self.y + Mathf.range(block.drillEffectRnd)), self.dominantItem.color)
		end
	end
end

function BurstDrillBuild.ambientVolume(self: any): number
	return f32(DrillBuild.ambientVolume(self) * Mathf.pow(self:progress(), 4))
end

function BurstDrillBuild.shouldConsume(self: any): boolean
	return self.items:total() <= self.block.itemCapacity - self.dominantItems and self.enabled
end

function BurstDrillBuild.draw(self: any)
	local block = self.block
	local x, y = self.x, self.y
	Draw.rect(block.region, x, y)
	self:drawDefaultCracks()

	Draw.rect(block.topRegion, x, y)
	if self.invertTime > 0 and block.topInvertRegion:found() then
		Draw.alpha(Interp.pow3Out(self.invertTime))
		Draw.rect(block.topInvertRegion, x, y)
		Draw.color()
	end

	if self.dominantItem ~= nil and block.drawMineItem then
		Draw.color(self.dominantItem.color)
		Draw.rect(block.itemRegion, x, y)
		Draw.color()
	end

	local fract = self.smoothProgress
	Draw.color(block.arrowColor)
	for i = 0, 3 do
		for j = 0, block.arrows - 1 do
			local arrowFract = block.arrows - 1 - j
			local a = Mathf.clamp(f32(f32(fract * block.arrows) - arrowFract))
			Tmp.v1:trns(i * 90 + 45, f32(f32(j * block.arrowSpacing) + block.arrowOffset))

			--TODO maybe just use arrow alpha and draw gray on the base?
			Draw.z(Layer.block)
			Draw.color(block.baseArrowColor, block.arrowColor, a)
			Draw.rect(block.arrowRegion, x + Tmp.v1.x, y + Tmp.v1.y, i * 90)

			Draw.color(block.arrowColor)

			if block.arrowBlurRegion:found() then
				Draw.z(Layer.blockAdditive)
				Draw.blend(Blending.additive)
				Draw.alpha(Mathf.pow(a, 10))
				Draw.rect(block.arrowBlurRegion, x + Tmp.v1.x, y + Tmp.v1.y, i * 90)
				Draw.blend()
			end
		end
	end
	Draw.color()

	if block.glowRegion:found() then
		Drawf.additive(
			block.glowRegion,
			Tmp.c2:set(block.glowColor):aFloat(f32(Mathf.pow(fract, 3) * block.glowColor.a)),
			x,
			y
		)
	end
end

-- Whether x is a BurstDrill: its class, or a superclass of its class, is BurstDrill.
function BurstDrill.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BurstDrill then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BurstDrill
