--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/ScaleToAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Sets the actor's scale from its current value to a specific value. setScale(scale) is both.
-- @author Nathan Sweet
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

-- start + (end - start) * percent, in floats.
local function mix(start: number, finish: number, percent: number): number
	return f32(start + f32(f32(finish - start) * percent))
end

local ScaleToAction = setmetatable({}, TemporalAction)
ScaleToAction.__index = ScaleToAction

export type ScaleToAction = any

ScaleToAction.className = "ScaleToAction"

function ScaleToAction.construct(self: ScaleToAction)
	TemporalAction.construct(self)
	self.startX = 0
	self.startY = 0
	self.endX = 0
	self.endY = 0
end

function ScaleToAction.new(): ScaleToAction
	local self: any = setmetatable({}, ScaleToAction)
	ScaleToAction.construct(self)
	return self
end

function ScaleToAction.begin(self: ScaleToAction)
	self.startX = self.target.scaleX
	self.startY = self.target.scaleY
end

function ScaleToAction.update(self: ScaleToAction, percent: number)
	self.target:setScale(mix(self.startX, self.endX, percent), mix(self.startY, self.endY, percent))
end

function ScaleToAction.setScale(self: ScaleToAction, x: number, y: number?)
	self.endX = f32(x)
	self.endY = if y == nil then self.endX else f32(y)
end

function ScaleToAction.getX(self: ScaleToAction): number
	return self.endX
end

function ScaleToAction.setX(self: ScaleToAction, value: number)
	self.endX = f32(value)
end

function ScaleToAction.getY(self: ScaleToAction): number
	return self.endY
end

function ScaleToAction.setY(self: ScaleToAction, value: number)
	self.endY = f32(value)
end

return ScaleToAction
