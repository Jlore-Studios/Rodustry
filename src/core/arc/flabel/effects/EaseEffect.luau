--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/EaseEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Moves the text vertically easing it into the final position. Doesn't repeat itself.
local FEffect = require("../FEffect")
local IntFloatMap = require("../../struct/IntFloatMap")
local Interp = require("../../math/Interp")
local JavaString = require("../../../java/JavaString")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultDistance = f32(0.15)
local defaultIntensity = f32(0.075)

local EaseEffect: any = setmetatable({}, FEffect)
EaseEffect.__index = EaseEffect

export type EaseEffect = any

function EaseEffect.new(): EaseEffect
	local self: any = setmetatable({}, EaseEffect)
	FEffect.construct(self)
	self.distance = 1 -- How much of their height they should move
	self.intensity = 1 -- How fast the glyphs should move
	self.elastic = false -- Whether or not the glyphs have an elastic movement

	self.timePassedByGlyphIndex = IntFloatMap.new()
	return self
end

function EaseEffect.applyParams(self: EaseEffect, params: { string })
	if #params > 0 then
		self.distance = Strings.parseFloat(params[1], 1)
	end
	if #params > 1 then
		self.intensity = Strings.parseFloat(params[2], 1)
	end
	if #params > 2 then
		self.elastic = JavaString.equalsIgnoreCase(params[3], "true")
	end
end

function EaseEffect.onApply(self: EaseEffect, label: any, glyph: any, localIndex: number, delta: number)
	-- Calculate real intensity
	local realIntensity = f32(f32(self.intensity * (if self.elastic then 3 else 1)) * defaultIntensity)

	-- Calculate progress
	local timePassed = self.timePassedByGlyphIndex:increment(localIndex, 0, delta)
	local progress = f32(timePassed / realIntensity)
	if progress < 0 or progress > 1 then
		return
	end

	-- Calculate offset
	local interpolation = if self.elastic then Interp.swingOut else Interp.sine
	local interpolatedValue = Interp.apply(interpolation, 1, 0, progress)
	local y = f32(f32(f32(self:getLineHeight(label) * self.distance) * interpolatedValue) * defaultDistance)

	-- Apply changes
	glyph.yoffset = Num.toInt(f32(glyph.yoffset + y))
end

return EaseEffect
