--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/SpawnDeathAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the constructors are one new.

-- Spawns a certain amount of units upon death.
--
-- The translation: SpawnDeathAbility(unit, amount, spread) and SpawnDeathAbility() are
-- new(unit?, amount?, spread?).
local Ability = require("./Ability")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32 = Num.f32

local SpawnDeathAbility = setmetatable({}, Ability)
SpawnDeathAbility.__index = SpawnDeathAbility

export type SpawnDeathAbility = any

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

function SpawnDeathAbility.addStats(self: SpawnDeathAbility, t: any)
	Ability.addStats(self, t)
	local amount = if self.randAmount > 0 then `{self.amount}x-{self.amount + self.randAmount}` else `{self.amount}`
	local unit = self.unit
	t:add(`[stat]{amount}x[] {if unit:hasEmoji() then unit:emoji() else ""}[stat]{unit.localizedName}`)
end

function SpawnDeathAbility.death(self: SpawnDeathAbility, unit: any)
	if not Vars.net:client() then
		local spawned = self.amount + Mathf.randomInt(self.randAmount)
		for _ = 1, spawned do
			Tmp.v1:rnd(Mathf.random(self.spread))
			local u = self.unit:spawn(unit.team, f32(unit.x + Tmp.v1.x), f32(unit.y + Tmp.v1.y))

			u.rotation = if self.faceOutwards then Tmp.v1:angle() else f32(unit.rotation + Mathf.range(5))
		end
	end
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
