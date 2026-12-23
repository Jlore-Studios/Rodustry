--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/MultiEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructor takes the effects as one array.

-- Renders multiple particle effects at once.
local Effect = require("../Effect")

local MultiEffect = setmetatable({}, Effect)
MultiEffect.__index = MultiEffect

export type MultiEffect = any

function MultiEffect.new(effects: { any }?): MultiEffect
	local self: any = setmetatable(Effect.new() :: any, MultiEffect)
	self.effects = effects or {}
	return self
end

function MultiEffect.create(self: MultiEffect, x: number, y: number, rotation: number, color: any, data: any)
	if not self:shouldCreate() then
		return
	end

	for _, effect in self.effects do
		effect:create(x, y, rotation, color, data)
	end
end

return MultiEffect
