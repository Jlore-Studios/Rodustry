--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/effects/ShakeEffect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Shakes the text in a random pattern.
local FEffect = require("../FEffect")
local FloatSeq = require("../../struct/FloatSeq")
local Interp = require("../../math/Interp")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Strings = require("../../util/Strings")

local f32 = Num.f32

local defaultDistance, defaultIntensity = f32(0.12), 0.5

-- Math.round(float).
local function round(x: number): number
	return Num.toInt(math.floor(x + 0.5))
end

local ShakeEffect: any = setmetatable({}, FEffect)
ShakeEffect.__index = ShakeEffect

export type ShakeEffect = any

function ShakeEffect.new(): ShakeEffect
	local self: any = setmetatable({}, ShakeEffect)
	FEffect.construct(self)
	self.lastOffsets = FloatSeq.new()

	self.distance = 1 -- How far the glyphs should move
	self.intensity = 1 -- How fast the glyphs should move
	return self
end

function ShakeEffect.applyParams(self: ShakeEffect, params: { string })
	if #params > 0 then
		self.distance = Strings.parseFloat(params[1], 1)
	end
	if #params > 1 then
		self.intensity = Strings.parseFloat(params[2], 1)
	end
end

function ShakeEffect.onApply(self: ShakeEffect, label: any, glyph: any, localIndex: number, _delta: number)
	-- Make sure we can hold enough entries for the current index
	local lastOffsets = self.lastOffsets
	if localIndex >= lastOffsets.size // 2 then
		lastOffsets:setSize(lastOffsets.size + 16)
	end

	-- Get last offsets
	local lastX = lastOffsets:get(localIndex * 2)
	local lastY = lastOffsets:get(localIndex * 2 + 1)

	-- Calculate new offsets
	local reach = f32(self:getLineHeight(label) * self.distance)
	local x = f32(f32(reach * Mathf.randomInt(-1, 1)) * defaultDistance)
	local y = f32(f32(reach * Mathf.randomInt(-1, 1)) * defaultDistance)

	-- Apply intensity
	local normalIntensity = Mathf.clamp(f32(self.intensity * defaultIntensity), 0, 1)
	x = Interp.apply(Interp.linear, lastX, x, normalIntensity)
	y = Interp.apply(Interp.linear, lastY, y, normalIntensity)

	-- Apply fadeout
	local fadeout = self:calculateFadeout()
	x = f32(x * fadeout)
	y = f32(y * fadeout)
	x = round(x)
	y = round(y)

	-- Store offsets for the next tick
	lastOffsets:set(localIndex * 2, x)
	lastOffsets:set(localIndex * 2 + 1, y)

	-- Apply changes
	glyph.xoffset = Num.toInt(f32(glyph.xoffset + x))
	glyph.yoffset = Num.toInt(f32(glyph.yoffset + y))
end

return ShakeEffect
