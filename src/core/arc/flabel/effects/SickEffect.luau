--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/SickEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Math.random() is Mathf.random().

-- Drips the text in a random pattern.
local FEffect = require("../FEffect")
local IntSeq = require("../../struct/IntSeq")
local Interp = require("../../math/Interp")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultFrequency, defaultDistance, defaultIntensity = 50, 0.125, 1
local rare, often = f32(0.01), 0.25

local SickEffect: any = setmetatable({}, FEffect)
SickEffect.__index = SickEffect

export type SickEffect = any

function SickEffect.new(): SickEffect
	local self: any = setmetatable({}, SickEffect)
	FEffect.construct(self)
	self.distance = 1 -- How far the glyphs should move
	self.intensity = 1 -- How fast the glyphs should move

	self.indices = IntSeq.new()
	return self
end

function SickEffect.applyParams(self: SickEffect, params: { string })
	if #params > 0 then
		self.distance = Strings.parseFloat(params[1], 1)
	end
	if #params > 1 then
		self.intensity = Strings.parseFloat(params[2], 1)
	end
end

-- Java's Math.random(), which nothing seeds. Here it's Mathf's.
function SickEffect.random(): number
	return Mathf.random()
end

function SickEffect.onApply(self: SickEffect, label: any, glyph: any, localIndex: number, _delta: number)
	-- Calculate progress
	local progressModifier = f32(f32(1 / self.intensity) * defaultIntensity)
	local progressOffset = f32(localIndex / defaultFrequency)
	local progress = self:calculateProgress(progressModifier, -progressOffset, false)

	local indices = self.indices
	if progress < rare and SickEffect.random() > often and not indices:contains(localIndex) then
		indices:add(localIndex)
	end
	if progress > f32(0.95) then
		indices:removeValue(localIndex)
	end

	if
		not indices:contains(localIndex)
		and not indices:contains(localIndex - 1)
		and not indices:contains(localIndex - 2)
		and not indices:contains(localIndex + 2)
		and not indices:contains(localIndex + 1)
	then
		return
	end

	-- Calculate offset
	local interpolation
	local split = 0.5
	if progress < split then
		interpolation = Interp.apply(Interp.pow2Out, 0, 1, f32(progress / split))
	else
		interpolation = Interp.apply(Interp.pow2In, 1, 0, f32(f32(progress - split) / f32(1 - split)))
	end
	local y = f32(f32(f32(self:getLineHeight(label) * self.distance) * interpolation) * defaultDistance)

	if indices:contains(localIndex) then
		y = f32(y * f32(2.15))
	end
	if indices:contains(localIndex - 1) or indices:contains(localIndex + 1) then
		y = f32(y * f32(1.35))
	end

	-- Calculate fadeout
	local fadeout = self:calculateFadeout()
	y = f32(y * fadeout)

	-- Apply changes
	glyph.yoffset = Num.toInt(f32(glyph.yoffset - y))
end

return SickEffect
