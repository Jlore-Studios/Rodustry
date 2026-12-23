--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/TranslateByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Moves an actor's translation by an amount.
-- @author Nathan Sweet
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local TranslateByAction = setmetatable({}, RelativeTemporalAction)
TranslateByAction.__index = TranslateByAction

export type TranslateByAction = any

TranslateByAction.className = "TranslateByAction"

function TranslateByAction.construct(self: TranslateByAction)
	RelativeTemporalAction.construct(self)
	self.amountX = 0
	self.amountY = 0
end

function TranslateByAction.new(): TranslateByAction
	local self: any = setmetatable({}, TranslateByAction)
	TranslateByAction.construct(self)
	return self
end

function TranslateByAction.updateRelative(self: TranslateByAction, percentDelta: number)
	self.target.translation:add(f32(self.amountX * percentDelta), f32(self.amountY * percentDelta))
end

function TranslateByAction.setAmount(self: TranslateByAction, x: number, y: number)
	self.amountX = f32(x)
	self.amountY = f32(y)
end

function TranslateByAction.getAmountX(self: TranslateByAction): number
	return self.amountX
end

function TranslateByAction.setAmountX(self: TranslateByAction, value: number)
	self.amountX = f32(value)
end

function TranslateByAction.getAmountY(self: TranslateByAction): number
	return self.amountY
end

function TranslateByAction.setAmountY(self: TranslateByAction, value: number)
	self.amountY = f32(value)
end

return TranslateByAction
