--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/SizeByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Moves an actor from its current size to a relative size.
-- @author Nathan Sweet
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local SizeByAction = setmetatable({}, RelativeTemporalAction)
SizeByAction.__index = SizeByAction

export type SizeByAction = any

SizeByAction.className = "SizeByAction"

function SizeByAction.construct(self: SizeByAction)
	RelativeTemporalAction.construct(self)
	self.amountWidth = 0
	self.amountHeight = 0
end

function SizeByAction.new(): SizeByAction
	local self: any = setmetatable({}, SizeByAction)
	SizeByAction.construct(self)
	return self
end

function SizeByAction.updateRelative(self: SizeByAction, percentDelta: number)
	self.target:sizeBy(f32(self.amountWidth * percentDelta), f32(self.amountHeight * percentDelta))
end

function SizeByAction.setAmount(self: SizeByAction, width: number, height: number)
	self.amountWidth = f32(width)
	self.amountHeight = f32(height)
end

function SizeByAction.getAmountWidth(self: SizeByAction): number
	return self.amountWidth
end

function SizeByAction.setAmountWidth(self: SizeByAction, value: number)
	self.amountWidth = f32(value)
end

function SizeByAction.getAmountHeight(self: SizeByAction): number
	return self.amountHeight
end

function SizeByAction.setAmountHeight(self: SizeByAction, value: number)
	self.amountHeight = f32(value)
end

return SizeByAction
