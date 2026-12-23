--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/RainbowEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Tints the text in a rainbow pattern.
local Color = require("../../graphics/Color")
local FEffect = require("../FEffect")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultDistance, defaultFrequency = f32(0.975), 2

local RainbowEffect: any = setmetatable({}, FEffect)
RainbowEffect.__index = RainbowEffect

export type RainbowEffect = any

function RainbowEffect.new(): RainbowEffect
	local self: any = setmetatable({}, RainbowEffect)
	FEffect.construct(self)
	self.distance = 1 -- How extensive the rainbow effect should be.
	self.frequency = 1 -- How frequently the color pattern should move through the text.
	self.saturation = 1 -- Color saturation
	self.brightness = 1 -- Color brightness
	return self
end

function RainbowEffect.applyParams(self: RainbowEffect, params: { string })
	if #params > 0 then
		self.distance = Strings.parseFloat(params[1], 1)
	end
	if #params > 1 then
		self.frequency = Strings.parseFloat(params[2], 1)
	end
	if #params > 2 then
		self.saturation = Strings.parseFloat(params[3], 1)
	end
	if #params > 3 then
		self.brightness = Strings.parseFloat(params[4], 1)
	end
end

function RainbowEffect.onApply(self: RainbowEffect, _label: any, glyph: any, localIndex: number, _delta: number)
	-- Calculate progress
	local distanceMod = f32(f32(1 / self.distance) * f32(1 - defaultDistance))
	local frequencyMod = f32(f32(1 / self.frequency) * defaultFrequency)
	local progress = self:calculateProgress(frequencyMod, f32(distanceMod * localIndex), false)

	-- Calculate color
	if glyph.color == nil then
		glyph.color = Color.new(Color.white)
	end
	Color.HSVtoRGB(f32(360 * progress), f32(self.saturation * 100), f32(self.brightness * 100), glyph.color)
end

return RainbowEffect
