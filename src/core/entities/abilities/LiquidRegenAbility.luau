--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/LiquidRegenAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Heals the unit by slurping its liquid from the puddles under it.
local Ability = require("./Ability")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Strings = require("../../arc/util/Strings")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32 = Num.f32

local LiquidRegenAbility = setmetatable({}, Ability)
LiquidRegenAbility.__index = LiquidRegenAbility

export type LiquidRegenAbility = any

function LiquidRegenAbility.construct(self: LiquidRegenAbility)
	Ability.construct(self)
	self.liquid = nil
	self.slurpSpeed = 5
	self.regenPerSlurp = 6
	self.slurpEffectChance = f32(0.4)
	self.slurpEffect = Fx.heal
end

function LiquidRegenAbility.new(): LiquidRegenAbility
	local self = setmetatable({}, LiquidRegenAbility)
	LiquidRegenAbility.construct(self)
	return self
end

function LiquidRegenAbility.addStats(self: LiquidRegenAbility, t: any)
	Ability.addStats(self, t)
	t:add((if self.liquid:hasEmoji() then self.liquid:emoji() else "") .. "[stat]" .. self.liquid.localizedName)
	t:row()
	t:add(self:abilityStat("slurpheal", { Strings.autoFixed(self.regenPerSlurp, 2) }))
end

function LiquidRegenAbility.update(self: LiquidRegenAbility, unit: any)
	if unit:damaged() and not unit:isFlying() then
		local healed = false
		local tx, ty = unit:tileX(), unit:tileY()
		local rad = math.max(Num.toInt(f32(f32(unit.hitSize / Vars.tilesize) * f32(0.6))), 1)
		for x = -rad, rad do
			for y = -rad, rad do
				if x * x + y * y <= rad * rad then
					local tile = Vars.world:tile(tx + x, ty + y)
					if tile ~= nil then
						local puddle = Needs.Puddles.get(tile)
						if puddle ~= nil and puddle.liquid == self.liquid then
							local fractionTaken = Num.min(puddle.amount, f32(self.slurpSpeed * Time.delta))
							puddle.amount = f32(puddle.amount - fractionTaken)
							unit:heal(f32(fractionTaken * self.regenPerSlurp))
							healed = true
						end
					end
				end
			end
		end

		if healed and Mathf.chanceDelta(self.slurpEffectChance) then
			Tmp.v1:rnd(Mathf.random(f32(unit.hitSize / 2)))
			self.slurpEffect:at(f32(unit.x + Tmp.v1.x), f32(unit.y + Tmp.v1.y), unit.rotation, unit)
		end
	end
end

function LiquidRegenAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidRegenAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidRegenAbility
