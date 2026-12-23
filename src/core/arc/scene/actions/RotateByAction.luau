--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RotateByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Sets the actor's rotation from its current value to a relative value.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local RotateByAction: any = setmetatable({}, RelativeTemporalAction)
RotateByAction.__index = RotateByAction

export type RotateByAction = any

function RotateByAction.construct(self: any)
	RelativeTemporalAction.construct(self)
	self.amount = 0
end

function RotateByAction.new(): RotateByAction
	local self = setmetatable({}, RotateByAction)
	RotateByAction.construct(self)
	return self
end

function RotateByAction.updateRelative(self: RotateByAction, percentDelta: number)
	self.target:rotateBy(f32(self.amount * percentDelta))
end

function RotateByAction.getAmount(self: RotateByAction): number
	return self.amount
end

function RotateByAction.setAmount(self: RotateByAction, rotationAmount: number)
	self.amount = rotationAmount
end

Class.define(RotateByAction, {
	name = "arc.scene.actions.RotateByAction",
	kind = "class",
	super = "arc.scene.actions.RelativeTemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(RotateByAction) :: any
