--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/ScaleToAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Sets the actor's scale from its current value to a specific value.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local ScaleToAction: any = setmetatable({}, TemporalAction)
ScaleToAction.__index = ScaleToAction

export type ScaleToAction = any

function ScaleToAction.construct(self: any)
	TemporalAction.construct(self)
	self.startX = 0
	self.startY = 0
	self.endX = 0
	self.endY = 0
end

function ScaleToAction.new(): ScaleToAction
	local self = setmetatable({}, ScaleToAction)
	ScaleToAction.construct(self)
	return self
end

function ScaleToAction.begin(self: ScaleToAction)
	self.startX = self.target.scaleX
	self.startY = self.target.scaleY
end

function ScaleToAction.update(self: ScaleToAction, percent: number)
	self.target:setScale(
		f32(self.startX + f32(f32(self.endX - self.startX) * percent)),
		f32(self.startY + f32(f32(self.endY - self.startY) * percent))
	)
end

-- setScale(x, y), and setScale(scale), which is both.
function ScaleToAction.setScale(self: ScaleToAction, x: number, y: number?)
	self.endX = f32(x)
	self.endY = f32(y or x)
end

function ScaleToAction.getX(self: ScaleToAction): number
	return self.endX
end

function ScaleToAction.setX(self: ScaleToAction, x: number)
	self.endX = x
end

function ScaleToAction.getY(self: ScaleToAction): number
	return self.endY
end

function ScaleToAction.setY(self: ScaleToAction, y: number)
	self.endY = y
end

Class.define(ScaleToAction, {
	name = "arc.scene.actions.ScaleToAction",
	kind = "class",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(ScaleToAction) :: any
