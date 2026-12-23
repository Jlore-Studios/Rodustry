--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/JumpEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Makes the text jumps and falls as if there was gravity.
local FEffect = require("../FEffect")
local Interp = require("../../math/Interp")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultFrequency, defaultDistance, defaultIntensity = 50, f32(1.33), 1

local JumpEffect: any = setmetatable({}, FEffect)
JumpEffect.__index = JumpEffect

export type JumpEffect = any

function JumpEffect.new(): JumpEffect
	local self: any = setmetatable({}, JumpEffect)
	FEffect.construct(self)
	self.distance = 1 -- How much of their height they should move
	self.frequency = 1 -- How frequently the wave pattern repeats
	self.intensity = 1 -- How fast the glyphs should move
	return self
end

function JumpEffect.applyParams(self: JumpEffect, params: { string })
	if #params > 0 then
		self.distance = Strings.parseFloat(params[1], 1)
	end
	if #params > 1 then
		self.frequency = Strings.parseFloat(params[2], 1)
	end
	if #params > 2 then
		self.intensity = Strings.parseFloat(params[3], 1)
	end
end

function JumpEffect.onApply(self: JumpEffect, label: any, glyph: any, localIndex: number, _delta: number)
	-- Calculate progress
	local progressModifier = f32(f32(1 / self.intensity) * defaultIntensity)
	local normalFrequency = f32(f32(1 / self.frequency) * defaultFrequency)
	local progressOffset = f32(localIndex / normalFrequency)
	local progress = self:calculateProgress(progressModifier, -progressOffset, false)

	-- Calculate offset
	local interpolation
	local split = f32(0.2)
	if progress < split then
		interpolation = Interp.apply(Interp.pow2Out, 0, 1, f32(progress / split))
	else
		interpolation = Interp.apply(Interp.bounceOut, 1, 0, f32(f32(progress - split) / f32(1 - split)))
	end
	local y = f32(f32(f32(self:getLineHeight(label) * self.distance) * interpolation) * defaultDistance)

	-- Calculate fadeout
	local fadeout = self:calculateFadeout()
	y = f32(y * fadeout)

	-- Apply changes
	glyph.yoffset = Num.toInt(f32(glyph.yoffset + y))
end

return JumpEffect
