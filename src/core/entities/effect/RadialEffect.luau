--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/RadialEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- Renders one particle effect repeatedly at specified angle intervals.
local Angles = require("../../arc/math/Angles")
local Effect = require("../Effect")
local Num = require("../../java/Num")

local f32 = Num.f32

local RadialEffect = setmetatable({}, Effect)
RadialEffect.__index = RadialEffect

export type RadialEffect = any

-- RadialEffect() and RadialEffect(effect, amount, spacing, lengthOffset, effectRotationOffset?).
function RadialEffect.new(
	effect: any?,
	amount: number?,
	spacing: number?,
	lengthOffset: number?,
	effectRotationOffset: number?
): RadialEffect
	local self: any = setmetatable(Effect.new() :: any, RadialEffect)
	self.clip = 100
	self.effect = if effect ~= nil then effect else Effect.none()
	self.rotationSpacing = spacing or 90
	self.rotationOffset = 0
	self.effectRotationOffset = effectRotationOffset or 0
	self.lengthOffset = lengthOffset or 0
	self.amount = amount or 4
	return self
end

function RadialEffect.create(self: RadialEffect, x: number, y: number, rotationArg: number, color: any, data: any)
	if not self:shouldCreate() then
		return
	end

	local rotation = f32(rotationArg + self.rotationOffset)

	for _ = 1, self.amount do
		self.effect:create(
			f32(x + Angles.trnsx(rotation, self.lengthOffset)),
			f32(y + Angles.trnsy(rotation, self.lengthOffset)),
			f32(rotation + self.effectRotationOffset),
			color,
			data
		)
		rotation = f32(rotation + self.rotationSpacing)
	end
end

return RadialEffect
