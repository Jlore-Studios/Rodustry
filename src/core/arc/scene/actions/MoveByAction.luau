--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/MoveByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Moves an actor to a relative position.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local MoveByAction: any = setmetatable({}, RelativeTemporalAction)
MoveByAction.__index = MoveByAction

export type MoveByAction = any

function MoveByAction.construct(self: any)
	RelativeTemporalAction.construct(self)
	self.amountX = 0
	self.amountY = 0
end

function MoveByAction.new(): MoveByAction
	local self = setmetatable({}, MoveByAction)
	MoveByAction.construct(self)
	return self
end

function MoveByAction.updateRelative(self: MoveByAction, percentDelta: number)
	self.target:moveBy(f32(self.amountX * percentDelta), f32(self.amountY * percentDelta))
end

function MoveByAction.setAmount(self: MoveByAction, x: number, y: number)
	self.amountX = x
	self.amountY = y
end

function MoveByAction.getAmountX(self: MoveByAction): number
	return self.amountX
end

function MoveByAction.setAmountX(self: MoveByAction, x: number)
	self.amountX = x
end

function MoveByAction.getAmountY(self: MoveByAction): number
	return self.amountY
end

function MoveByAction.setAmountY(self: MoveByAction, y: number)
	self.amountY = y
end

Class.define(MoveByAction, {
	name = "arc.scene.actions.MoveByAction",
	kind = "class",
	super = "arc.scene.actions.RelativeTemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(MoveByAction) :: any
