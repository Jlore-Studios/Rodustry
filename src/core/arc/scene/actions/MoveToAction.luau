--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/MoveToAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Moves an actor from its current position to a specific position.
-- @author Nathan Sweet
local Align = require("../../util/Align")
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local MoveToAction: any = setmetatable({}, TemporalAction)
MoveToAction.__index = MoveToAction

export type MoveToAction = any

function MoveToAction.construct(self: any)
	TemporalAction.construct(self)
	self.startX = 0
	self.startY = 0
	self.endX = 0
	self.endY = 0
	self.alignment = Align.bottomLeft
end

function MoveToAction.new(): MoveToAction
	local self = setmetatable({}, MoveToAction)
	MoveToAction.construct(self)
	return self
end

function MoveToAction.begin(self: MoveToAction)
	self.startX = self.target:getX(self.alignment)
	self.startY = self.target:getY(self.alignment)
end

function MoveToAction.update(self: MoveToAction, percent: number)
	self.target:setPosition(
		f32(self.startX + f32(f32(self.endX - self.startX) * percent)),
		f32(self.startY + f32(f32(self.endY - self.startY) * percent)),
		self.alignment
	)
end

function MoveToAction.reset(self: MoveToAction)
	TemporalAction.reset(self)
	self.alignment = Align.bottomLeft
end

-- alignment: kept as it is if left out.
function MoveToAction.setPosition(self: MoveToAction, x: number, y: number, alignment: number?)
	self.endX = x
	self.endY = y
	if alignment ~= nil then
		self.alignment = alignment
	end
end

function MoveToAction.getX(self: MoveToAction): number
	return self.endX
end

function MoveToAction.setX(self: MoveToAction, x: number)
	self.endX = x
end

function MoveToAction.getY(self: MoveToAction): number
	return self.endY
end

function MoveToAction.setY(self: MoveToAction, y: number)
	self.endY = y
end

function MoveToAction.getAlignment(self: MoveToAction): number
	return self.alignment
end

function MoveToAction.setAlignment(self: MoveToAction, alignment: number)
	self.alignment = alignment
end

Class.define(MoveToAction, {
	name = "arc.scene.actions.MoveToAction",
	kind = "class",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(MoveToAction) :: any
