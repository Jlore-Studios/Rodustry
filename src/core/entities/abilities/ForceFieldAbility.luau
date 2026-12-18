--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/ForceFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, scaledMax, created and checkRadius; no units, drawing, sounds or stats.

-- A polygonal shield around the unit that absorbs bullets and regenerates.
--
-- The translation: ForceFieldAbility(radius, regen, max, cooldown), the six-argument form and the
-- package-private ForceFieldAbility() are new(radius?, regen?, max?, cooldown?, sides?, rotation?).
-- breakSound and hitSound aren't ported (LICENSES.md): the fields stay nil, which the content check skips.
-- The private statics realRad, paramUnit, paramField and shieldConsumer are module locals; checkRadius
-- writes realRad, as upstream's does, and returns it.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update and death (the bullet group, Fx) and displayBars (the UI bars).
--   - Rendering: draw.
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Num = require("../../java/Num")
local Rules = require("../../game/Rules")
local Vars = require("../../Vars")

local f32 = Num.f32

local ForceFieldAbility = setmetatable({}, Ability)
ForceFieldAbility.__index = ForceFieldAbility

export type ForceFieldAbility = any

local realRad = 0

local function notPorted(what: string): never
	error(`ForceFieldAbility: not yet ported ({what})`, 3)
end

function ForceFieldAbility.construct(
	self: ForceFieldAbility,
	radius: number?,
	regen: number?,
	max: number?,
	cooldown: number?,
	sides: number?,
	rotation: number?
)
	Ability.construct(self)
	-- Shield radius.
	self.radius = 60
	-- Shield regen speed in damage/tick.
	self.regen = f32(0.1)
	-- Maximum shield.
	self.max = 200
	-- Cooldown after the shield is broken, in ticks.
	self.cooldown = 300
	-- Sides of shield polygon.
	self.sides = 6
	-- Rotation of shield.
	self.rotation = 0

	self.breakSound = nil
	self.hitSound = nil
	self.hitSoundVolume = f32(0.12)

	-- State.
	self.radiusScale = 0
	self.alpha = 0
	self.wasBroken = true

	-- The constructors' bodies.
	if radius ~= nil then
		self.radius = f32(radius)
		self.regen = f32(regen :: number)
		self.max = f32(max :: number)
		self.cooldown = f32(cooldown :: number)
		if sides ~= nil then
			self.sides = sides
			self.rotation = f32(rotation :: number)
		end
	end
end

function ForceFieldAbility.new(
	radius: number?,
	regen: number?,
	max: number?,
	cooldown: number?,
	sides: number?,
	rotation: number?
): ForceFieldAbility
	local self = setmetatable({}, ForceFieldAbility)
	ForceFieldAbility.construct(self, radius, regen, max, cooldown, sides, rotation)
	return self
end

function ForceFieldAbility.scaledMax(self: ForceFieldAbility, unit: any): number
	return f32(self.max * Rules.unitHealth(Vars.state.rules, unit.team))
end

function ForceFieldAbility.update(_self: ForceFieldAbility, _unit: any)
	notPorted("units (M9)")
end

function ForceFieldAbility.death(_self: ForceFieldAbility, _unit: any)
	notPorted("units (M9)")
end

function ForceFieldAbility.draw(_self: ForceFieldAbility, _unit: any)
	notPorted("rendering")
end

function ForceFieldAbility.displayBars(_self: ForceFieldAbility, _unit: any, _bars: any)
	notPorted("the UI bars")
end

function ForceFieldAbility.created(self: ForceFieldAbility, unit: any)
	unit.shield = self:scaledMax(unit)
end

function ForceFieldAbility.checkRadius(self: ForceFieldAbility, _unit: any): number
	-- timer2 is used to store radius scale as an effect
	realRad = f32(self.radiusScale * self.radius)
	return realRad
end

function ForceFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ForceFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ForceFieldAbility
