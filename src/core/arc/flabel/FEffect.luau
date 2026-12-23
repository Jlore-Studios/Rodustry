--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/FEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Abstract text effect. An effect is a class whose metatable is this one, with applyParams and onApply of its own.
local Interp = require("../math/Interp")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local fadeoutSplit = 0.25

local FEffect: any = {}
FEffect.__index = FEffect

export type FEffect = any

function FEffect.construct(self: any)
	self.indexStart = -1
	self.indexEnd = -1
	self.duration = math.huge
	self.endToken = nil
	self.totalTime = 0
end

-- Applies token parameters from the parsed FLabel. Uses semicolons as separators.
function FEffect.applyParams(_self: FEffect, _params: { string }) end

function FEffect.update(self: FEffect, delta: number)
	self.totalTime = f32(self.totalTime + delta)
end

-- Applies the effect to the given glyph: onApply(label, glyph, localIndex, delta), which every effect has.
function FEffect.apply(self: FEffect, label: any, glyph: any, glyphIndex: number, delta: number)
	local localIndex = glyphIndex - self.indexStart
	self:onApply(label, glyph, localIndex, delta)
end

-- Returns whether or not this effect is finished and should be removed. Note that effects are infinite by default.
function FEffect.isFinished(self: FEffect): boolean
	return self.totalTime > self.duration
end

-- Calculates the fadeout of this effect, if any. Only considers the second half of the duration.
function FEffect.calculateFadeout(self: FEffect): number
	if math.abs(self.duration) == math.huge then
		return 1
	end

	-- Calculate raw progress
	local progress = Mathf.clamp(f32(self.totalTime / self.duration), 0, 1)

	-- If progress is before the split point, return a full factor
	if progress < fadeoutSplit then
		return 1
	end

	-- Otherwise calculate from the split point
	return Interp.apply(Interp.smooth, 1, 0, f32(f32(progress - fadeoutSplit) / f32(1 - fadeoutSplit)))
end

-- Calculates a linear progress dividing the total time by the given modifier. Returns a value between 0 and 1. It loops in a
-- ping-pong mode, unless pingpong is false.
function FEffect.calculateProgress(self: FEffect, modifier: number, offset: number?, pingpong: boolean?): number
	local progress = f32(f32(self.totalTime / modifier) + (offset or 0))
	while progress < 0 do
		progress = f32(progress + 2)
	end
	if pingpong ~= false then
		progress = math.fmod(progress, 2)
		if progress > 1 then
			progress = f32(1 - f32(progress - 1))
		end
	else
		progress = math.fmod(progress, 1)
	end
	return Mathf.clamp(progress, 0, 1)
end

-- Returns the line height of the label controlling this effect.
function FEffect.getLineHeight(_self: FEffect, label: any): number
	return f32(label:getFontCache():getFont():getLineHeight() * label:getFontScaleY())
end

return table.freeze(FEffect) :: any
