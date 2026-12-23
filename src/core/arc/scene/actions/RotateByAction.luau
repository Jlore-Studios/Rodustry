--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RotateByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Sets the actor's rotation from its current value to a relative value.
-- @author Nathan Sweet
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local RotateByAction = setmetatable({}, RelativeTemporalAction)
RotateByAction.__index = RotateByAction

export type RotateByAction = any

RotateByAction.className = "RotateByAction"

function RotateByAction.construct(self: RotateByAction)
	RelativeTemporalAction.construct(self)
	self.amount = 0
end

function RotateByAction.new(): RotateByAction
	local self: any = setmetatable({}, RotateByAction)
	RotateByAction.construct(self)
	return self
end

function RotateByAction.updateRelative(self: RotateByAction, percentDelta: number)
	self.target:rotateBy(f32(self.amount * percentDelta))
end

function RotateByAction.getAmount(self: RotateByAction): number
	return self.amount
end

function RotateByAction.setAmount(self: RotateByAction, value: number)
	self.amount = f32(value)
end

return RotateByAction
