--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/LiquidExplodeAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Deposits its liquid in puddles around the unit when it dies.
--
-- The translation: liquid (Liquids.water) is the holder's field, nil until the content build sets it, as
-- BulletType's status is.
local Ability = require("./Ability")
local Liquids = require("../../content/Liquids")
local Mathf = require("../../arc/math/Mathf")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Simplex = require("../../arc/util/noise/Simplex")
local Vars = require("../../Vars")

local f32 = Num.f32

local LiquidExplodeAbility = setmetatable({}, Ability)
LiquidExplodeAbility.__index = LiquidExplodeAbility

export type LiquidExplodeAbility = any

function LiquidExplodeAbility.construct(self: LiquidExplodeAbility)
	Ability.construct(self)
	self.liquid = Liquids.water
	self.amount = 120
	self.radAmountScale = 5
	self.radScale = 1
	self.noiseMag = f32(6.5)
	self.noiseScl = 5
end

function LiquidExplodeAbility.new(): LiquidExplodeAbility
	local self = setmetatable({}, LiquidExplodeAbility)
	LiquidExplodeAbility.construct(self)
	return self
end

function LiquidExplodeAbility.addStats(self: LiquidExplodeAbility, t: any)
	Ability.addStats(self, t)
	t:add((if self.liquid:hasEmoji() then self.liquid:emoji() else "") .. "[stat]" .. self.liquid.localizedName)
end

function LiquidExplodeAbility.death(self: LiquidExplodeAbility, unit: any)
	local tx, ty = unit:tileX(), unit:tileY()
	local rad = math.max(Num.toInt(f32(f32(unit.hitSize / Vars.tilesize) * self.radScale)), 1)
	local realNoise = f32(unit.hitSize / self.noiseMag)
	for x = -rad, rad do
		for y = -rad, rad do
			local noise = Simplex.noise2d(0, 2, 0.5, f32(1 / self.noiseScl), x + tx, y + ty)
			if x * x + y * y <= f32(rad * rad - f32(f32(noise * realNoise) * realNoise)) then
				local scaling = f32(f32(1 - f32(Mathf.dst(x, y) / rad)) * self.radAmountScale)

				local tile = Vars.world:tile(tx + x, ty + y)
				if tile ~= nil then
					Needs.Puddles.deposit(tile, self.liquid, f32(self.amount * scaling))
				end
			end
		end
	end
end

function LiquidExplodeAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidExplodeAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidExplodeAbility
