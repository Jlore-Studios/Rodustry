--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/AddAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Adds an action to an actor.
-- @author Nathan Sweet
local Action = require("../Action")

local AddAction = setmetatable({}, Action)
AddAction.__index = AddAction

export type AddAction = any

AddAction.className = "AddAction"

function AddAction.construct(self: AddAction)
	Action.construct(self)
	self.action = nil
end

function AddAction.new(): AddAction
	local self: any = setmetatable({}, AddAction)
	AddAction.construct(self)
	return self
end

function AddAction.act(self: AddAction, _delta: number): boolean
	self.target:addAction(self.action)
	return true
end

function AddAction.getAction(self: AddAction): any
	return self.action
end

function AddAction.setAction(self: AddAction, action: any)
	self.action = action
end

function AddAction.restart(self: AddAction)
	if self.action ~= nil then
		self.action:restart()
	end
end

function AddAction.reset(self: AddAction)
	Action.reset(self)
	self.action = nil
end

return AddAction
