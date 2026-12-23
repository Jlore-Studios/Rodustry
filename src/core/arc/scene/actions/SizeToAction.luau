--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/SizeToAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Moves an actor from its current size to a specific size.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local SizeToAction: any = setmetatable({}, TemporalAction)
SizeToAction.__index = SizeToAction

export type SizeToAction = any

function SizeToAction.construct(self: any)
	TemporalAction.construct(self)
	self.startWidth = 0
	self.startHeight = 0
	self.endWidth = 0
	self.endHeight = 0
end

function SizeToAction.new(): SizeToAction
	local self = setmetatable({}, SizeToAction)
	SizeToAction.construct(self)
	return self
end

function SizeToAction.begin(self: SizeToAction)
	self.startWidth = self.target:getWidth()
	self.startHeight = self.target:getHeight()
end

function SizeToAction.update(self: SizeToAction, percent: number)
	self.target:setSize(
		f32(self.startWidth + f32(f32(self.endWidth - self.startWidth) * percent)),
		f32(self.startHeight + f32(f32(self.endHeight - self.startHeight) * percent))
	)
end

function SizeToAction.setSize(self: SizeToAction, width: number, height: number)
	self.endWidth = width
	self.endHeight = height
end

function SizeToAction.getWidth(self: SizeToAction): number
	return self.endWidth
end

function SizeToAction.setWidth(self: SizeToAction, width: number)
	self.endWidth = width
end

function SizeToAction.getHeight(self: SizeToAction): number
	return self.endHeight
end

function SizeToAction.setHeight(self: SizeToAction, height: number)
	self.endHeight = height
end

Class.define(SizeToAction, {
	name = "arc.scene.actions.SizeToAction",
	kind = "class",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(SizeToAction) :: any
