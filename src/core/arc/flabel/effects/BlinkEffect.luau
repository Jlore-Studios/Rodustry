--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/BlinkEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Blinks the entire text in two different colors at once, without interpolation.
local Color = require("../../graphics/Color")
local FEffect = require("../FEffect")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultFrequency = 1

local BlinkEffect: any = setmetatable({}, FEffect)
BlinkEffect.__index = BlinkEffect

export type BlinkEffect = any

function BlinkEffect.new(): BlinkEffect
	local self: any = setmetatable({}, BlinkEffect)
	FEffect.construct(self)
	self.color1 = Color.new(Color.white) -- First color of the effect.
	self.color2 = Color.new(Color.white) -- Second color of the effect.
	self.frequency = 1 -- How frequently the color pattern should move through the text.
	self.threshold = 0.5 -- Point to switch colors.
	return self
end

function BlinkEffect.applyParams(self: BlinkEffect, params: { string })
	if #params > 0 then
		self.color1 = Strings.parseColor(params[1], self.color1)
	end
	if #params > 1 then
		self.color2 = Strings.parseColor(params[2], self.color2)
	end
	if #params > 2 then
		self.frequency = Strings.parseFloat(params[3], 1)
	end
	if #params > 3 then
		self.threshold = Strings.parseFloat(params[4], 0.5)
	end
end

function BlinkEffect.onApply(self: BlinkEffect, _label: any, glyph: any, _localIndex: number, _delta: number)
	-- Calculate progress
	local frequencyMod = f32(f32(1 / self.frequency) * defaultFrequency)
	local progress = self:calculateProgress(frequencyMod)

	-- Calculate color
	if glyph.color == nil then
		glyph.color = Color.new(Color.white)
	end
	glyph.color:set(if progress <= self.threshold then self.color1 else self.color2)
end

return BlinkEffect
