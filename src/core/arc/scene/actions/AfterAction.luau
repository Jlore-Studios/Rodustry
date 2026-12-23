--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/AfterAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Executes an action only after all other actions on the actor at the time this action's target was set have finished.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local DelegateAction = require("./DelegateAction")
local Seq = require("../../struct/Seq")

local AfterAction: any = setmetatable({}, DelegateAction)
AfterAction.__index = AfterAction

export type AfterAction = any

function AfterAction.construct(self: any)
	DelegateAction.construct(self)
	self.waitForActions = Seq.new(false, 4)
end

function AfterAction.new(): AfterAction
	local self = setmetatable({}, AfterAction)
	AfterAction.construct(self)
	return self
end

function AfterAction.setTarget(self: AfterAction, target: any)
	if target ~= nil then
		self.waitForActions:addAll(target:getActions())
	end
	DelegateAction.setTarget(self, target)
end

function AfterAction.restart(self: AfterAction)
	DelegateAction.restart(self)
	self.waitForActions:clear()
end

function AfterAction.delegate(self: AfterAction, delta: number): boolean
	local waitForActions = self.waitForActions
	local currentActions = self.target:getActions()
	if currentActions.size == 1 then
		waitForActions:clear()
	end
	for i = waitForActions.size - 1, 0, -1 do
		local action = waitForActions:get(i)
		local index = currentActions:indexOf(action, true)
		if index == -1 then
			waitForActions:removeInt(i)
		end
	end
	return waitForActions.size <= 0 and self.action:act(delta)
end

Class.define(AfterAction, {
	name = "arc.scene.actions.AfterAction",
	kind = "class",
	super = "arc.scene.actions.DelegateAction",
	make = "0",
	opaque = true,
})

return table.freeze(AfterAction) :: any
