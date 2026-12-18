--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/UnitSpawnAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the constructors; no units, drawing or stats.

-- Periodically spawns a unit of another type beside this one.
--
-- The translation: UnitSpawnAbility(unit, spawnTime, spawnX, spawnY) and UnitSpawnAbility() are
-- new(unit?, spawnTime?, spawnX?, spawnY?). localized() reads the bundle, as Ability's does, so it errors
-- with it and isn't restated.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (Units.canCreate, UnitType.create, the events).
--   - Rendering: draw (Drawf.construct).
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")

local f32 = Num.f32

local UnitSpawnAbility = setmetatable({}, Ability)
UnitSpawnAbility.__index = UnitSpawnAbility

export type UnitSpawnAbility = any

local function notPorted(what: string): never
	error(`UnitSpawnAbility: not yet ported ({what})`, 3)
end

function UnitSpawnAbility.construct(
	self: UnitSpawnAbility,
	unit: any?,
	spawnTime: number?,
	spawnX: number?,
	spawnY: number?
)
	Ability.construct(self)
	self.unit = nil
	self.spawnTime = 60
	self.spawnX = 0
	self.spawnY = 0
	self.spawnEffect = Fx.spawn
	self.parentizeEffects = false

	self.timer = 0

	-- The constructor's body.
	if unit ~= nil then
		self.unit = unit
		self.spawnTime = f32(spawnTime :: number)
		self.spawnX = f32(spawnX :: number)
		self.spawnY = f32(spawnY :: number)
	end
end

function UnitSpawnAbility.new(unit: any?, spawnTime: number?, spawnX: number?, spawnY: number?): UnitSpawnAbility
	local self = setmetatable({}, UnitSpawnAbility)
	UnitSpawnAbility.construct(self, unit, spawnTime, spawnX, spawnY)
	return self
end

function UnitSpawnAbility.update(_self: UnitSpawnAbility, _unit: any)
	notPorted("units (M9)")
end

function UnitSpawnAbility.draw(_self: UnitSpawnAbility, _unit: any)
	notPorted("rendering")
end

function UnitSpawnAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitSpawnAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitSpawnAbility
