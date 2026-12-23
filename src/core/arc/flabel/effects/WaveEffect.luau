--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/WaveEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Moves the text vertically in a sine wave pattern.
local FEffect = require("../FEffect")
local Interp = require("../../math/Interp")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultFrequency, defaultDistance, defaultIntensity = 15, f32(0.33), 0.5

local WaveEffect: any = setmetatable({}, FEffect)
WaveEffect.__index = WaveEffect

export type WaveEffect = any

function WaveEffect.new(): WaveEffect
	local self: any = setmetatable({}, WaveEffect)
	FEffect.construct(self)
	self.distance = 1 -- How much of their height they should move
	self.frequency = 1 -- How frequently the wave pattern repeats
	self.intensity = 1 -- How fast the glyphs should move
	return self
end

function WaveEffect.applyParams(self: WaveEffect, params: { string })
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

function WaveEffect.onApply(self: WaveEffect, label: any, glyph: any, localIndex: number, _delta: number)
	-- Calculate progress
	local progressModifier = f32(f32(1 / self.intensity) * defaultIntensity)
	local normalFrequency = f32(f32(1 / self.frequency) * defaultFrequency)
	local progressOffset = f32(localIndex / normalFrequency)
	local progress = self:calculateProgress(progressModifier, progressOffset)

	-- Calculate offset
	local sine = Interp.apply(Interp.sine, -1, 1, progress)
	local y = f32(f32(f32(self:getLineHeight(label) * self.distance) * sine) * defaultDistance)

	-- Calculate fadeout
	local fadeout = self:calculateFadeout()
	y = f32(y * fadeout)

	-- Apply changes
	glyph.yoffset = Num.toInt(f32(glyph.yoffset + y))
end

return WaveEffect
