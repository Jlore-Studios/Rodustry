--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/SizeByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Moves an actor from its current size to a relative size.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local SizeByAction: any = setmetatable({}, RelativeTemporalAction)
SizeByAction.__index = SizeByAction

export type SizeByAction = any

function SizeByAction.construct(self: any)
	RelativeTemporalAction.construct(self)
	self.amountWidth = 0
	self.amountHeight = 0
end

function SizeByAction.new(): SizeByAction
	local self = setmetatable({}, SizeByAction)
	SizeByAction.construct(self)
	return self
end

function SizeByAction.updateRelative(self: SizeByAction, percentDelta: number)
	self.target:sizeBy(f32(self.amountWidth * percentDelta), f32(self.amountHeight * percentDelta))
end

function SizeByAction.setAmount(self: SizeByAction, width: number, height: number)
	self.amountWidth = width
	self.amountHeight = height
end

function SizeByAction.getAmountWidth(self: SizeByAction): number
	return self.amountWidth
end

function SizeByAction.setAmountWidth(self: SizeByAction, width: number)
	self.amountWidth = width
end

function SizeByAction.getAmountHeight(self: SizeByAction): number
	return self.amountHeight
end

function SizeByAction.setAmountHeight(self: SizeByAction, height: number)
	self.amountHeight = height
end

Class.define(SizeByAction, {
	name = "arc.scene.actions.SizeByAction",
	kind = "class",
	super = "arc.scene.actions.RelativeTemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(SizeByAction) :: any
