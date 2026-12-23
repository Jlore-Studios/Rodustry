--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/ScaleByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Scales an actor's scale to a relative size. setAmount(scale) is both.
-- @author Nathan Sweet
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local ScaleByAction = setmetatable({}, RelativeTemporalAction)
ScaleByAction.__index = ScaleByAction

export type ScaleByAction = any

ScaleByAction.className = "ScaleByAction"

function ScaleByAction.construct(self: ScaleByAction)
	RelativeTemporalAction.construct(self)
	self.amountX = 0
	self.amountY = 0
end

function ScaleByAction.new(amount: number?): ScaleByAction
	local self: any = setmetatable({}, ScaleByAction)
	ScaleByAction.construct(self)
	if amount ~= nil then
		self:setAmount(amount)
	end
	return self
end

function ScaleByAction.updateRelative(self: ScaleByAction, percentDelta: number)
	self.target:scaleBy(f32(self.amountX * percentDelta), f32(self.amountY * percentDelta))
end

function ScaleByAction.setAmount(self: ScaleByAction, x: number, y: number?)
	self.amountX = f32(x)
	self.amountY = if y == nil then self.amountX else f32(y)
end

function ScaleByAction.getAmountX(self: ScaleByAction): number
	return self.amountX
end

function ScaleByAction.setAmountX(self: ScaleByAction, value: number)
	self.amountX = f32(value)
end

function ScaleByAction.getAmountY(self: ScaleByAction): number
	return self.amountY
end

function ScaleByAction.setAmountY(self: ScaleByAction, value: number)
	self.amountY = f32(value)
end

return ScaleByAction
