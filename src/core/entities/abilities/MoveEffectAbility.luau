--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/MoveEffectAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the constructors are one new.

-- Shows an effect at an offset while the unit moves.
--
-- The translation: MoveEffectAbility(x, y, color, effect, interval) and MoveEffectAbility() are
-- new(x?, y?, color?, effect?, interval?). Both constructors set display to false.
--
-- On a server update does nothing, as upstream's. On a client it asks the fog of the local player's team.
local Ability = require("./Ability")
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32 = Num.f32

local MoveEffectAbility = setmetatable({}, Ability)
MoveEffectAbility.__index = MoveEffectAbility

export type MoveEffectAbility = any

function MoveEffectAbility.construct(
	self: MoveEffectAbility,
	x: number?,
	y: number?,
	color: any?,
	effect: any?,
	interval: number?
)
	Ability.construct(self)
	self.minVelocity = f32(0.08)
	self.interval = 3
	self.chance = 0
	self.amount = 1
	self.x = 0
	self.y = 0
	self.rotation = 0
	self.rangeX = 0
	self.rangeY = 0
	self.rangeLengthMin = 0
	self.rangeLengthMax = 0
	self.rotateEffect = false
	self.effectParam = 3
	self.teamColor = false
	self.parentizeEffects = false
	self.color = Color.white
	self.effect = Fx.missileTrail

	self.counter = 0

	-- The constructors' bodies: both hide the ability in stats.
	self.display = false
	if x ~= nil then
		self.x = f32(x)
		self.y = f32(y :: number)
		self.color = color
		self.effect = effect
		self.interval = f32(interval :: number)
	end
end

function MoveEffectAbility.new(x: number?, y: number?, color: any?, effect: any?, interval: number?): MoveEffectAbility
	local self = setmetatable({}, MoveEffectAbility)
	MoveEffectAbility.construct(self, x, y, color, effect, interval)
	return self
end

function MoveEffectAbility.update(self: MoveEffectAbility, unit: any)
	if Vars.headless then
		return
	end

	self.counter = f32(self.counter + Time.delta)
	if
		unit.vel:len2() >= f32(self.minVelocity * self.minVelocity)
		and (self.counter >= self.interval or (self.chance > 0 and Mathf.chanceDelta(self.chance)))
		and not unit:inFogTo(Vars.player.team)
	then
		if self.rangeLengthMax > 0 then
			Tmp.v1
				:trns(f32(unit.rotation - 90), self.x, self.y)
				:add(Tmp.v2:rnd(Mathf.random(self.rangeLengthMin, self.rangeLengthMax)))
		else
			local x = f32(self.x + Mathf.range(self.rangeX))
			local y = f32(self.y + Mathf.range(self.rangeY))
			Tmp.v1:trns(f32(unit.rotation - 90), x, y)
		end

		self.counter = f32(math.fmod(self.counter, self.interval))
		for _ = 1, self.amount do
			self.effect:at(
				f32(Tmp.v1.x + unit.x),
				f32(Tmp.v1.y + unit.y),
				f32((if self.rotateEffect then unit.rotation else self.effectParam) + self.rotation),
				if self.teamColor then unit.team.color else self.color,
				if self.parentizeEffects then unit else nil
			)
		end
	end
end

function MoveEffectAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MoveEffectAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MoveEffectAbility
