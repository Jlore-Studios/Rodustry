--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/SizeToAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Moves an actor from its current size to a specific size. startX and its kin are upstream's startWidth and its.
-- @author Nathan Sweet
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

-- start + (end - start) * percent, in floats.
local function mix(start: number, finish: number, percent: number): number
	return f32(start + f32(f32(finish - start) * percent))
end

local SizeToAction = setmetatable({}, TemporalAction)
SizeToAction.__index = SizeToAction

export type SizeToAction = any

SizeToAction.className = "SizeToAction"

function SizeToAction.construct(self: SizeToAction)
	TemporalAction.construct(self)
	self.startX = 0
	self.startY = 0
	self.endX = 0
	self.endY = 0
end

function SizeToAction.new(): SizeToAction
	local self: any = setmetatable({}, SizeToAction)
	SizeToAction.construct(self)
	return self
end

function SizeToAction.begin(self: SizeToAction)
	self.startX = self.target:getWidth()
	self.startY = self.target:getHeight()
end

function SizeToAction.update(self: SizeToAction, percent: number)
	self.target:setSize(mix(self.startX, self.endX, percent), mix(self.startY, self.endY, percent))
end

function SizeToAction.setSize(self: SizeToAction, width: number, height: number)
	self.endX = f32(width)
	self.endY = f32(height)
end

function SizeToAction.getWidth(self: SizeToAction): number
	return self.endX
end

function SizeToAction.setWidth(self: SizeToAction, value: number)
	self.endX = f32(value)
end

function SizeToAction.getHeight(self: SizeToAction): number
	return self.endY
end

function SizeToAction.setHeight(self: SizeToAction, value: number)
	self.endY = f32(value)
end

return SizeToAction
