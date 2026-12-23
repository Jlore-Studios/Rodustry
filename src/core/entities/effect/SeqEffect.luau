--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/SeqEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructor takes the effects as one array.

-- Renders several effects one after another.
local Effect = require("../Effect")
local Num = require("../../java/Num")

local f32 = Num.f32

local SeqEffect = setmetatable({}, Effect)
SeqEffect.__index = SeqEffect

export type SeqEffect = any

function SeqEffect.new(effects: { any }?): SeqEffect
	local self: any = setmetatable(Effect.new() :: any, SeqEffect)
	self.clip = 100
	self.effects = effects or {}
	return self
end

function SeqEffect.init(self: SeqEffect)
	self.lifetime = 0
	for _, f in self.effects do
		f:init()
		self.clip = Num.max(self.clip, f.clip)
		self.lifetime = f32(self.lifetime + f.lifetime)
	end
end

function SeqEffect.renderContainer(self: SeqEffect, e: any)
	local cont = e:inner()
	local life = e.time
	local sum = 0
	for i, fx in self.effects do
		if life <= f32(fx.lifetime + sum) then
			cont:set(e.id + i - 1, e.color, f32(life - sum), fx.lifetime, e.rotation, e.x, e.y, e.data)
			fx:renderContainer(cont)
			self.clip = Num.max(self.clip, fx.clip)
			break
		end
		sum = f32(sum + fx.lifetime)
	end
end

return SeqEffect
