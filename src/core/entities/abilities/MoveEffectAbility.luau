--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/MoveEffectAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the constructors; no units.

-- Shows an effect at an offset while the unit moves.
--
-- The translation: MoveEffectAbility(x, y, color, effect, interval) and MoveEffectAbility() are
-- new(x?, y?, color?, effect?, interval?). Both constructors set display to false.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (Effect.at, the fog).
local Ability = require("./Ability")
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")

local f32 = Num.f32

local MoveEffectAbility = setmetatable({}, Ability)
MoveEffectAbility.__index = MoveEffectAbility

export type MoveEffectAbility = any

local function notPorted(what: string): never
	error(`MoveEffectAbility: not yet ported ({what})`, 3)
end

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

function MoveEffectAbility.update(_self: MoveEffectAbility, _unit: any)
	notPorted("units (M9)")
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
