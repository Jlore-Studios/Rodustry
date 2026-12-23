--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/TranslateByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Moves an actor to a relative position.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local TranslateByAction: any = setmetatable({}, RelativeTemporalAction)
TranslateByAction.__index = TranslateByAction

export type TranslateByAction = any

function TranslateByAction.construct(self: any)
	RelativeTemporalAction.construct(self)
	self.amountX = 0
	self.amountY = 0
end

function TranslateByAction.new(): TranslateByAction
	local self = setmetatable({}, TranslateByAction)
	TranslateByAction.construct(self)
	return self
end

function TranslateByAction.updateRelative(self: TranslateByAction, percentDelta: number)
	self.target.translation:add(f32(self.amountX * percentDelta), f32(self.amountY * percentDelta))
end

function TranslateByAction.setAmount(self: TranslateByAction, x: number, y: number)
	self.amountX = x
	self.amountY = y
end

function TranslateByAction.getAmountX(self: TranslateByAction): number
	return self.amountX
end

function TranslateByAction.setAmountX(self: TranslateByAction, x: number)
	self.amountX = x
end

function TranslateByAction.getAmountY(self: TranslateByAction): number
	return self.amountY
end

function TranslateByAction.setAmountY(self: TranslateByAction, y: number)
	self.amountY = y
end

Class.define(TranslateByAction, {
	name = "arc.scene.actions.TranslateByAction",
	kind = "class",
	super = "arc.scene.actions.RelativeTemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(TranslateByAction) :: any
