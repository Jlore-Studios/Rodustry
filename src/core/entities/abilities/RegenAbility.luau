--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/RegenAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Heals the unit by a percent and a flat amount each tick.
local Ability = require("./Ability")
local Num = require("../../java/Num")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local RegenAbility = setmetatable({}, Ability)
RegenAbility.__index = RegenAbility

export type RegenAbility = any

function RegenAbility.construct(self: RegenAbility)
	Ability.construct(self)
	-- Amount healed as percent per tick.
	self.percentAmount = 0
	-- Amount healed as a flat amount per tick.
	self.amount = 0
end

function RegenAbility.new(): RegenAbility
	local self = setmetatable({}, RegenAbility)
	RegenAbility.construct(self)
	return self
end

function RegenAbility.addStats(self: RegenAbility, t: any)
	Ability.addStats(self, t)

	local flat = self.amount >= f32(0.001)
	local percent = self.percentAmount >= f32(0.001)

	if flat or percent then
		t:add(self:abilityStat("regen", {
			(if flat
				then Strings.autoFixed(f32(self.amount * 60), 2) .. (if percent then " [lightgray]+[stat] " else "")
				else "") .. (if percent then Strings.autoFixed(f32(self.percentAmount * 60), 2) .. "%" else ""),
		}))
	end
end

function RegenAbility.update(self: RegenAbility, unit: any)
	unit:heal(f32(f32(f32(f32(unit.maxHealth * self.percentAmount) / 100) + self.amount) * Time.delta))
end

function RegenAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RegenAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RegenAbility
