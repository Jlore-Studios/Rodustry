--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/MoveToAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Moves an actor from its current position to a specific position.
-- @author Nathan Sweet
local Align = require("../../util/Align")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

-- start + (end - start) * percent, in floats.
local function mix(start: number, finish: number, percent: number): number
	return f32(start + f32(f32(finish - start) * percent))
end

local MoveToAction = setmetatable({}, TemporalAction)
MoveToAction.__index = MoveToAction

export type MoveToAction = any

MoveToAction.className = "MoveToAction"

function MoveToAction.construct(self: MoveToAction)
	TemporalAction.construct(self)
	self.startX = 0
	self.startY = 0
	self.endX = 0
	self.endY = 0
	self.alignment = Align.bottomLeft
end

function MoveToAction.new(): MoveToAction
	local self: any = setmetatable({}, MoveToAction)
	MoveToAction.construct(self)
	return self
end

function MoveToAction.begin(self: MoveToAction)
	self.startX = self.target:getX(self.alignment)
	self.startY = self.target:getY(self.alignment)
end

function MoveToAction.update(self: MoveToAction, percent: number)
	self.target:setPosition(mix(self.startX, self.endX, percent), mix(self.startY, self.endY, percent), self.alignment)
end

function MoveToAction.reset(self: MoveToAction)
	TemporalAction.reset(self)
	self.alignment = Align.bottomLeft
end

function MoveToAction.setPosition(self: MoveToAction, x: number, y: number, alignment: number?)
	self.endX = f32(x)
	self.endY = f32(y)
	if alignment ~= nil then
		self.alignment = alignment
	end
end

function MoveToAction.getX(self: MoveToAction): number
	return self.endX
end

function MoveToAction.setX(self: MoveToAction, value: number)
	self.endX = f32(value)
end

function MoveToAction.getY(self: MoveToAction): number
	return self.endY
end

function MoveToAction.setY(self: MoveToAction, value: number)
	self.endY = f32(value)
end

function MoveToAction.getAlignment(self: MoveToAction): number
	return self.alignment
end

function MoveToAction.setAlignment(self: MoveToAction, alignment: number)
	self.alignment = alignment
end

return MoveToAction
