--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/MoveByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Moves an actor to a relative position.
-- @author Nathan Sweet
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local MoveByAction = setmetatable({}, RelativeTemporalAction)
MoveByAction.__index = MoveByAction

export type MoveByAction = any

MoveByAction.className = "MoveByAction"

function MoveByAction.construct(self: MoveByAction)
	RelativeTemporalAction.construct(self)
	self.amountX = 0
	self.amountY = 0
end

function MoveByAction.new(): MoveByAction
	local self: any = setmetatable({}, MoveByAction)
	MoveByAction.construct(self)
	return self
end

function MoveByAction.updateRelative(self: MoveByAction, percentDelta: number)
	self.target:moveBy(f32(self.amountX * percentDelta), f32(self.amountY * percentDelta))
end

function MoveByAction.setAmount(self: MoveByAction, x: number, y: number)
	self.amountX = f32(x)
	self.amountY = f32(y)
end

function MoveByAction.getAmountX(self: MoveByAction): number
	return self.amountX
end

function MoveByAction.setAmountX(self: MoveByAction, value: number)
	self.amountX = f32(value)
end

function MoveByAction.getAmountY(self: MoveByAction): number
	return self.amountY
end

function MoveByAction.setAmountY(self: MoveByAction, value: number)
	self.amountY = f32(value)
end

return MoveByAction
