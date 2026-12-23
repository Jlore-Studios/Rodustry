--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/MoveLightningAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the constructors are one new; sounds are nil until there are some.

-- Fires lightning (and optionally a bullet) from the unit's sides as it moves.
--
-- The translation: the two public constructors and the package-private one are
-- new(damage?, length?, chance?, y?, minSpeed?, maxSpeed?, color?, heatRegion?); the seven-argument form
-- leaves heatRegion at its default. shootSound (Sounds.shootArc) isn't ported (LICENSES.md): the field
-- stays nil, which the content check skips.
--
-- The bullet is made with BulletType.create in its longest form, which Java's shorter ones all call.
local Ability = require("./Ability")
local Angles = require("../../arc/math/Angles")
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local f32 = Num.f32

local MoveLightningAbility = setmetatable({}, Ability)
MoveLightningAbility.__index = MoveLightningAbility

export type MoveLightningAbility = any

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

function MoveLightningAbility.addStats(self: MoveLightningAbility, t: any)
	Ability.addStats(self, t)
	t:add(self:abilityStat("minspeed", { Strings.autoFixed(f32(f32(self.minSpeed * 60) / Vars.tilesize), 2) }))
	t:row()
	t:add(Core.bundle:format("bullet.damage", { self.damage }))
end

function MoveLightningAbility.update(self: MoveLightningAbility, unit: any)
	local scl = Mathf.clamp(f32(f32(unit.vel:len() - self.minSpeed) / f32(self.maxSpeed - self.minSpeed)))
	if Mathf.chance(f32(f32(Time.delta * self.chance) * scl)) then
		local side = f32(self.x * self.side)
		local x = f32(unit.x + Angles.trnsx(unit.rotation, self.y, side))
		local y = f32(unit.y + Angles.trnsy(unit.rotation, self.y, side))

		self.shootEffect:at(x, y, unit.rotation, self.color, if self.parentizeEffects then unit else nil)
		if self.shootSound ~= nil then
			self.shootSound:at(x, y)
		end

		if self.length > 0 then
			Needs.Lightning.create(
				unit.team,
				self.color,
				self.damage,
				f32(x + unit.vel.x),
				f32(y + unit.vel.y),
				unit.rotation,
				self.length
			)
		end

		if self.bullet ~= nil then
			local angle = f32(f32(unit.rotation + self.bulletAngle) + Mathf.range(self.bulletSpread))
			self.bullet:create(unit, unit, unit.team, x, y, angle, -1, 1, 1, nil, nil, -1, -1, nil)
		end

		if self.alternate then
			self.side = -self.side
		end
	end
end

function MoveLightningAbility.draw(self: MoveLightningAbility, unit: any)
	local scl = Mathf.clamp(f32(f32(unit.vel:len() - self.minSpeed) / f32(self.maxSpeed - self.minSpeed)))
	local region = Core.atlas:find(self.heatRegion)
	if Core.atlas:isFound(region) and scl > f32(0.00001) then
		Draw.color(self.color)
		Draw.alpha(f32(scl / 2))
		Draw.blend(Blending.additive)
		local x = f32(unit.x + Mathf.range(f32(scl / 2)))
		local y = f32(unit.y + Mathf.range(f32(scl / 2)))
		Draw.rect(region, x, y, f32(unit.rotation - 90))
		Draw.blend()
	end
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
