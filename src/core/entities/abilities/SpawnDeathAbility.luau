--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/SpawnDeathAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the constructors; no units or stats.

-- Spawns a certain amount of units upon death.
--
-- The translation: SpawnDeathAbility(unit, amount, spread) and SpawnDeathAbility() are
-- new(unit?, amount?, spread?).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): death (UnitType.spawn, the net).
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Num = require("../../java/Num")

local f32 = Num.f32

local SpawnDeathAbility = setmetatable({}, Ability)
SpawnDeathAbility.__index = SpawnDeathAbility

export type SpawnDeathAbility = any

local function notPorted(what: string): never
	error(`SpawnDeathAbility: not yet ported ({what})`, 3)
end

function SpawnDeathAbility.construct(self: SpawnDeathAbility, unit: any?, amount: number?, spread: number?)
	Ability.construct(self)
	self.unit = nil
	self.amount = 1
	self.randAmount = 0
	-- Random spread of units away from the spawned.
	self.spread = 8
	-- If true, units spawned face outwards from the middle.
	self.faceOutwards = true

	-- The constructor's body.
	if unit ~= nil then
		self.unit = unit
		self.amount = amount :: number
		self.spread = f32(spread :: number)
	end
end

function SpawnDeathAbility.new(unit: any?, amount: number?, spread: number?): SpawnDeathAbility
	local self = setmetatable({}, SpawnDeathAbility)
	SpawnDeathAbility.construct(self, unit, amount, spread)
	return self
end

function SpawnDeathAbility.death(_self: SpawnDeathAbility, _unit: any)
	notPorted("units (M9)")
end

function SpawnDeathAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SpawnDeathAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SpawnDeathAbility
