--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/WrapEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- Wraps an effect with some parameters.
local Color = require("../../arc/graphics/Color")
local Effect = require("../Effect")

local WrapEffect = setmetatable({}, Effect)
WrapEffect.__index = WrapEffect

export type WrapEffect = any

-- WrapEffect(), WrapEffect(effect, color) and WrapEffect(effect, color, rotation).
function WrapEffect.new(effect: any?, color: any?, rotation: number?): WrapEffect
	local self: any = setmetatable(Effect.new() :: any, WrapEffect)
	self.effect = if effect ~= nil then effect else Effect.none()
	self.color = if color ~= nil then color else Color.new(Color.white)
	self.rotation = rotation or 0
	return self
end

function WrapEffect.init(self: WrapEffect)
	self.effect:init()
	self.clip = self.effect.clip
	self.lifetime = self.effect.lifetime
end

function WrapEffect.renderContainer(_self: WrapEffect, _e: any) end

function WrapEffect.create(self: WrapEffect, x: number, y: number, _rotation: number, _color: any, data: any)
	self.effect:create(x, y, self.rotation, self.color, data)
end

return WrapEffect
