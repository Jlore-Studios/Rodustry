--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/ScaleByAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Scales an actor's scale to a relative size.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local RelativeTemporalAction = require("./RelativeTemporalAction")

local f32 = Num.f32

local ScaleByAction: any = setmetatable({}, RelativeTemporalAction)
ScaleByAction.__index = ScaleByAction

export type ScaleByAction = any

function ScaleByAction.construct(self: any, amount: number?)
	RelativeTemporalAction.construct(self)
	self.amountX = 0
	self.amountY = 0
	if amount ~= nil then
		self:setAmount(amount)
	end
end

function ScaleByAction.new(amount: number?): ScaleByAction
	local self = setmetatable({}, ScaleByAction)
	ScaleByAction.construct(self, amount)
	return self
end

function ScaleByAction.updateRelative(self: ScaleByAction, percentDelta: number)
	self.target:scaleBy(f32(self.amountX * percentDelta), f32(self.amountY * percentDelta))
end

-- setAmount(x, y), and setAmount(scale), which is both.
function ScaleByAction.setAmount(self: ScaleByAction, x: number, y: number?)
	self.amountX = f32(x)
	self.amountY = f32(y or x)
end

function ScaleByAction.getAmountX(self: ScaleByAction): number
	return self.amountX
end

function ScaleByAction.setAmountX(self: ScaleByAction, x: number)
	self.amountX = x
end

function ScaleByAction.getAmountY(self: ScaleByAction): number
	return self.amountY
end

function ScaleByAction.setAmountY(self: ScaleByAction, y: number)
	self.amountY = y
end

Class.define(ScaleByAction, {
	name = "arc.scene.actions.ScaleByAction",
	kind = "class",
	super = "arc.scene.actions.RelativeTemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(ScaleByAction) :: any
