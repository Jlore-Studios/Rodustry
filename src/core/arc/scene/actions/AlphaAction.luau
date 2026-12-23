--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/AlphaAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field end is endField.

-- Sets the alpha for an actor's color (or a specified color), from the current alpha to the new alpha. Note this action
-- transitions from the alpha at the time the action starts to the specified alpha.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local AlphaAction: any = setmetatable({}, TemporalAction)
AlphaAction.__index = AlphaAction

export type AlphaAction = any

function AlphaAction.construct(self: any)
	TemporalAction.construct(self)
	self.start = 0
	self.endField = 0
	self.color = nil
end

function AlphaAction.new(): AlphaAction
	local self = setmetatable({}, AlphaAction)
	AlphaAction.construct(self)
	return self
end

function AlphaAction.begin(self: AlphaAction)
	if self.color == nil then
		self.color = self.target.color
	end
	self.start = self.color.a
end

function AlphaAction.update(self: AlphaAction, percent: number)
	self.color.a = f32(self.start + f32(f32(self.endField - self.start) * percent))
end

function AlphaAction.reset(self: AlphaAction)
	TemporalAction.reset(self)
	self.color = nil
end

function AlphaAction.getColor(self: AlphaAction): any
	return self.color
end

-- Sets the color to modify. If nil (the default), the actor's color will be used.
function AlphaAction.setColor(self: AlphaAction, color: any)
	self.color = color
end

function AlphaAction.getAlpha(self: AlphaAction): number
	return self.endField
end

function AlphaAction.setAlpha(self: AlphaAction, alpha: number)
	self.endField = f32(alpha)
end

Class.define(AlphaAction, {
	name = "arc.scene.actions.AlphaAction",
	kind = "class",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(AlphaAction) :: any
