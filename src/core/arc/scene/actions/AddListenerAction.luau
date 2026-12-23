--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/AddListenerAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Adds a listener to an actor.
-- @author Nathan Sweet
local Action = require("../Action")

local AddListenerAction = setmetatable({}, Action)
AddListenerAction.__index = AddListenerAction

export type AddListenerAction = any

AddListenerAction.className = "AddListenerAction"

function AddListenerAction.construct(self: AddListenerAction)
	Action.construct(self)
	self.listener = nil
	self.capture = false
end

function AddListenerAction.new(): AddListenerAction
	local self: any = setmetatable({}, AddListenerAction)
	AddListenerAction.construct(self)
	return self
end

function AddListenerAction.act(self: AddListenerAction, _delta: number): boolean
	if self.capture then
		self.target:addCaptureListener(self.listener)
	else
		self.target:addListener(self.listener)
	end
	return true
end

function AddListenerAction.getListener(self: AddListenerAction): any
	return self.listener
end

function AddListenerAction.setListener(self: AddListenerAction, listener: any)
	self.listener = listener
end

function AddListenerAction.getCapture(self: AddListenerAction): boolean
	return self.capture
end

function AddListenerAction.setCapture(self: AddListenerAction, capture: boolean)
	self.capture = capture
end

function AddListenerAction.reset(self: AddListenerAction)
	Action.reset(self)
	self.listener = nil
end

return AddListenerAction
