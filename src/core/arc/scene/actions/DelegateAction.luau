--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/DelegateAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Base class for an action that wraps another action. A subclass has the method delegate(delta): boolean, and leaves act
-- alone.
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")

local DelegateAction: any = setmetatable({}, Action)
DelegateAction.__index = DelegateAction

export type DelegateAction = any

function DelegateAction.construct(self: any)
	Action.construct(self)
	self.action = nil
end

function DelegateAction.getAction(self: DelegateAction): any
	return self.action
end

-- Sets the wrapped action.
function DelegateAction.setAction(self: DelegateAction, action: any)
	self.action = action
end

function DelegateAction.act(self: DelegateAction, delta: number): boolean
	-- Ensure this action can't be returned to the pool inside the delegate action.
	return self:unpooled(self.delegate, delta)
end

function DelegateAction.restart(self: DelegateAction)
	if self.action ~= nil then
		self.action:restart()
	end
end

function DelegateAction.reset(self: DelegateAction)
	Action.reset(self)
	self.action = nil
end

function DelegateAction.setActor(self: DelegateAction, actor: any)
	if self.action ~= nil then
		self.action:setActor(actor)
	end
	Action.setActor(self, actor)
end

function DelegateAction.setTarget(self: DelegateAction, target: any)
	if self.action ~= nil then
		self.action:setTarget(target)
	end
	Action.setTarget(self, target)
end

function DelegateAction.toString(self: DelegateAction): string
	return Action.toString(self) .. if self.action == nil then "" else `({self.action:toString()})`
end

Class.define(
	DelegateAction,
	{
		name = "arc.scene.actions.DelegateAction",
		kind = "abstract",
		super = "arc.scene.Action",
		make = "0",
		opaque = true,
	}
)

return table.freeze(DelegateAction) :: any
