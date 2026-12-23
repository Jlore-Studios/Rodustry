--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RemoveAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Removes an action from an actor.
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")

local RemoveAction: any = setmetatable({}, Action)
RemoveAction.__index = RemoveAction

export type RemoveAction = any

function RemoveAction.construct(self: any)
	Action.construct(self)
	self.action = nil
end

function RemoveAction.new(): RemoveAction
	local self = setmetatable({}, RemoveAction)
	RemoveAction.construct(self)
	return self
end

function RemoveAction.act(self: RemoveAction, _delta: number): boolean
	self.target:removeAction(self.action)
	return true
end

function RemoveAction.getAction(self: RemoveAction): any
	return self.action
end

function RemoveAction.setAction(self: RemoveAction, action: any)
	self.action = action
end

function RemoveAction.reset(self: RemoveAction)
	Action.reset(self)
	self.action = nil
end

Class.define(
	RemoveAction,
	{ name = "arc.scene.actions.RemoveAction", kind = "class", super = "arc.scene.Action", make = "0", opaque = true }
)

return table.freeze(RemoveAction) :: any
