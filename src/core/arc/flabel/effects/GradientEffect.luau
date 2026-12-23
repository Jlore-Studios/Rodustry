--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/GradientEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Tints the text in a gradient pattern.
local Color = require("../../graphics/Color")
local FEffect = require("../FEffect")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultDistance = f32(0.975)
local defaultFrequency = 2

local GradientEffect: any = setmetatable({}, FEffect)
GradientEffect.__index = GradientEffect

export type GradientEffect = any

function GradientEffect.new(): GradientEffect
	local self: any = setmetatable({}, GradientEffect)
	FEffect.construct(self)
	self.color1 = Color.new(Color.white) -- First color of the gradient.
	self.color2 = Color.new(Color.white) -- Second color of the gradient.
	self.distance = 1 -- How extensive the rainbow effect should be.
	self.frequency = 1 -- How frequently the color pattern should move through the text.
	return self
end

function GradientEffect.applyParams(self: GradientEffect, params: { string })
	if #params > 0 then
		self.color1 = Strings.parseColor(params[1], self.color1)
	end
	if #params > 1 then
		self.color2 = Strings.parseColor(params[2], self.color2)
	end
	if #params > 2 then
		self.distance = Strings.parseFloat(params[3], 1)
	end
	if #params > 3 then
		self.frequency = Strings.parseFloat(params[4], 1)
	end
end

function GradientEffect.onApply(self: GradientEffect, _label: any, glyph: any, localIndex: number, _delta: number)
	-- Calculate progress
	local distanceMod = f32(f32(1 / self.distance) * f32(1 - defaultDistance))
	local frequencyMod = f32(f32(1 / self.frequency) * defaultFrequency)
	local progress = self:calculateProgress(frequencyMod, f32(distanceMod * localIndex), true)

	-- Calculate color
	if glyph.color == nil then
		glyph.color = Color.new(Color.white)
	end
	glyph.color:set(self.color1):lerp(self.color2, progress)
end

return GradientEffect
