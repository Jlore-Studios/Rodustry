--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/FadeEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Fades the text's color from between colors or alphas. Doesn't repeat itself.
local Color = require("../../graphics/Color")
local FEffect = require("../FEffect")
local IntFloatMap = require("../../struct/IntFloatMap")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

-- What parseColor gives for a text which is no color, where Java's gives the field's own null: without a default, the port's
-- gives a blank color.
local NONE = Color.new()

local function parseColor(s: string, default: any): any
	local color = Strings.parseColor(s, default or NONE)
	return if rawequal(color, NONE) then nil else color
end

local FadeEffect: any = setmetatable({}, FEffect)
FadeEffect.__index = FadeEffect

export type FadeEffect = any

function FadeEffect.new(): FadeEffect
	local self: any = setmetatable({}, FadeEffect)
	FEffect.construct(self)
	self.color1 = nil -- First color of the effect.
	self.color2 = nil -- Second color of the effect.
	self.alpha1 = 0 -- First alpha of the effect, in case a color isn't provided.
	self.alpha2 = 1 -- Second alpha of the effect, in case a color isn't provided.
	self.fadeDuration = 1 -- Duration of the fade effect

	self.timePassedByGlyphIndex = IntFloatMap.new()
	return self
end

function FadeEffect.applyParams(self: FadeEffect, params: { string })
	if #params > 0 then
		self.color1 = parseColor(params[1], self.color1)
	end
	if #params > 1 then
		self.color2 = parseColor(params[2], self.color2)
	end
	if #params > 2 then
		self.alpha1 = Strings.parseFloat(params[3], 0)
	end
	if #params > 3 then
		self.alpha2 = Strings.parseFloat(params[4], 1)
	end
	if #params > 4 then
		self.fadeDuration = Strings.parseFloat(params[5], 1)
	end
end

function FadeEffect.onApply(self: FadeEffect, _label: any, glyph: any, localIndex: number, delta: number)
	-- Calculate progress
	local timePassed = self.timePassedByGlyphIndex:increment(localIndex, 0, delta)
	local progress = f32(timePassed / self.fadeDuration)
	if progress < 0 or progress > 1 then
		return
	end

	-- Create glyph color if necessary
	if glyph.color == nil then
		glyph.color = Color.new(glyph.run.color)
	end

	-- Calculate initial color
	if self.color1 == nil then
		glyph.color.a = Mathf.lerp(glyph.color.a, self.alpha1, f32(1 - progress))
	else
		glyph.color:lerp(self.color1, f32(1 - progress))
	end

	-- Calculate final color
	if self.color2 == nil then
		glyph.color.a = Mathf.lerp(glyph.color.a, self.alpha2, progress)
	else
		glyph.color:lerp(self.color2, progress)
	end
end

return FadeEffect
