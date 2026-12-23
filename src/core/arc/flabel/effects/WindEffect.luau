--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/WindEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Moves the text in a wind pattern.
local FEffect = require("../FEffect")
local Num = require("../../../java/Num")
local Simplex = require("../../util/noise/Simplex")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultSpacing, defaultDistance, defaultIntensity = 10, f32(0.33), 0.375
local distanceXRatio, distanceYRatio = 1.5, 1

local WindEffect: any = setmetatable({}, FEffect)
WindEffect.__index = WindEffect

export type WindEffect = any

function WindEffect.new(): WindEffect
	local self: any = setmetatable({}, WindEffect)
	FEffect.construct(self)
	self.noiseCursorX = 0
	self.noiseCursorY = 0

	self.distanceX = 1 -- How much of their line height glyphs should move in the X axis
	self.distanceY = 1 -- How much of their line height glyphs should move in the Y axis
	self.spacing = 1 -- How much space there should be between waves
	self.intensity = 1 -- How strong the wind should be
	return self
end

function WindEffect.applyParams(self: WindEffect, params: { string })
	if #params > 0 then
		self.distanceX = Strings.parseFloat(params[1], 1)
	end
	if #params > 1 then
		self.distanceY = Strings.parseFloat(params[2], 1)
	end
	if #params > 2 then
		self.spacing = Strings.parseFloat(params[3], 1)
	end
	if #params > 3 then
		self.intensity = Strings.parseFloat(params[4], 1)
	end
end

function WindEffect.update(self: WindEffect, delta: number)
	FEffect.update(self, delta)

	-- Update noise cursor
	local step = f32(f32(f32(0.1) * self.intensity) * defaultIntensity)
	self.noiseCursorX = f32(self.noiseCursorX + step)
	self.noiseCursorY = f32(self.noiseCursorY + step)
end

function WindEffect.onApply(self: WindEffect, label: any, glyph: any, localIndex: number, _delta: number)
	-- Calculate progress
	local progressModifier = f32(f32(1 / self.intensity) * defaultIntensity)
	local normalSpacing = f32(f32(1 / self.spacing) * defaultSpacing)
	local progressOffset = f32(localIndex / normalSpacing)
	local progress = self:calculateProgress(progressModifier, progressOffset)

	-- Calculate noise
	local indexOffset = f32(f32(localIndex * f32(0.05)) * self.spacing)
	local noiseX = Simplex.noise2d(1, 6, 0, 1, f32(self.noiseCursorX + indexOffset), 0)
	local noiseY = Simplex.noise2d(1, 6, 0, 1, f32(self.noiseCursorY + indexOffset), 0)

	-- Calculate offset
	local lineHeight = self:getLineHeight(label)
	local x =
		f32(f32(f32(f32(f32(lineHeight * noiseX) * progress) * self.distanceX) * distanceXRatio) * defaultDistance)
	local y =
		f32(f32(f32(f32(f32(lineHeight * noiseY) * progress) * self.distanceY) * distanceYRatio) * defaultDistance)

	-- Calculate fadeout
	local fadeout = self:calculateFadeout()
	x = f32(x * fadeout)
	y = f32(y * fadeout)

	-- Add flag effect to X offset
	x = math.abs(x) * -math.sign(self.distanceX)

	-- Apply changes
	glyph.xoffset = Num.toInt(f32(glyph.xoffset + x))
	glyph.yoffset = Num.toInt(f32(glyph.yoffset + y))
end

return WindEffect
