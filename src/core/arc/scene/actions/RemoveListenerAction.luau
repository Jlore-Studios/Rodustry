--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RemoveListenerAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Removes a listener from an actor.
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")

local RemoveListenerAction: any = setmetatable({}, Action)
RemoveListenerAction.__index = RemoveListenerAction

export type RemoveListenerAction = any

function RemoveListenerAction.construct(self: any)
	Action.construct(self)
	self.listener = nil
	self.capture = false
end

function RemoveListenerAction.new(): RemoveListenerAction
	local self = setmetatable({}, RemoveListenerAction)
	RemoveListenerAction.construct(self)
	return self
end

function RemoveListenerAction.act(self: RemoveListenerAction, _delta: number): boolean
	if self.capture then
		self.target:removeCaptureListener(self.listener)
	else
		self.target:removeListener(self.listener)
	end
	return true
end

function RemoveListenerAction.getListener(self: RemoveListenerAction): any
	return self.listener
end

function RemoveListenerAction.setListener(self: RemoveListenerAction, listener: any)
	self.listener = listener
end

function RemoveListenerAction.getCapture(self: RemoveListenerAction): boolean
	return self.capture
end

function RemoveListenerAction.setCapture(self: RemoveListenerAction, capture: boolean)
	self.capture = capture
end

function RemoveListenerAction.reset(self: RemoveListenerAction)
	Action.reset(self)
	self.listener = nil
end

Class.define(RemoveListenerAction, {
	name = "arc.scene.actions.RemoveListenerAction",
	kind = "class",
	super = "arc.scene.Action",
	make = "0",
	opaque = true,
})

return table.freeze(RemoveListenerAction) :: any
