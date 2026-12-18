--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/MoveLightningAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the constructors; no units, drawing, sounds or stats.

-- Fires lightning (and optionally a bullet) from the unit's sides as it moves.
--
-- The translation: the two public constructors and the package-private one are
-- new(damage?, length?, chance?, y?, minSpeed?, maxSpeed?, color?, heatRegion?); the seven-argument form
-- leaves heatRegion at its default. shootSound (Sounds.shootArc) isn't ported (LICENSES.md): the field
-- stays nil, which the content check skips.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (Lightning, Effect.at).
--   - Rendering: draw (the atlas).
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")

local f32 = Num.f32

local MoveLightningAbility = setmetatable({}, Ability)
MoveLightningAbility.__index = MoveLightningAbility

export type MoveLightningAbility = any

local function notPorted(what: string): never
	error(`MoveLightningAbility: not yet ported ({what})`, 3)
end

function MoveLightningAbility.construct(
	self: MoveLightningAbility,
	damage: number?,
	length: number?,
	chance: number?,
	y: number?,
	minSpeed: number?,
	maxSpeed: number?,
	color: any?,
	heatRegion: string?
)
	Ability.construct(self)
	-- Lightning damage
	self.damage = 35
	-- Chance of firing every tick. Set >= 1 to always fire lightning every tick at max speed
	self.chance = f32(0.15)
	-- Length of the lightning. <= 0 to disable
	self.length = 12
	-- Speeds for when to start lightninging and when to stop getting faster
	self.minSpeed = f32(0.8)
	self.maxSpeed = f32(1.2)
	-- Lightning color
	self.color = Color.valueOf("a9d8ff")
	-- Shifts where the lightning spawns along the Y axis
	self.y = 0
	-- Offset along the X axis
	self.x = 0
	-- Whether the spawn side alternates
	self.alternate = true
	-- Jittering heat sprite like the shield on v5 Javelin
	self.heatRegion = "error"
	-- Bullet type that is fired. Can be nil
	self.bullet = nil
	-- Bullet angle parameters
	self.bulletAngle = 0
	self.bulletSpread = 0

	self.shootEffect = Fx.sparkShoot
	self.parentizeEffects = false
	self.shootSound = nil

	self.side = 1

	-- The constructors' bodies.
	if damage ~= nil then
		self.damage = f32(damage)
		self.length = length :: number
		self.chance = f32(chance :: number)
		self.y = f32(y :: number)
		self.minSpeed = f32(minSpeed :: number)
		self.maxSpeed = f32(maxSpeed :: number)
		self.color = color
		if heatRegion ~= nil then
			self.heatRegion = heatRegion
		end
	end
end

function MoveLightningAbility.new(
	damage: number?,
	length: number?,
	chance: number?,
	y: number?,
	minSpeed: number?,
	maxSpeed: number?,
	color: any?,
	heatRegion: string?
): MoveLightningAbility
	local self = setmetatable({}, MoveLightningAbility)
	MoveLightningAbility.construct(self, damage, length, chance, y, minSpeed, maxSpeed, color, heatRegion)
	return self
end

function MoveLightningAbility.update(_self: MoveLightningAbility, _unit: any)
	notPorted("units (M9)")
end

function MoveLightningAbility.draw(_self: MoveLightningAbility, _unit: any)
	notPorted("rendering")
end

function MoveLightningAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MoveLightningAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MoveLightningAbility
