--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/DelegateAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an error in the action leaves it without its pool.

-- Base class for an action that wraps another action. delegate(delta) is abstract: a subclass acts there.
-- @author Nathan Sweet
local Action = require("../Action")

local DelegateAction = setmetatable({}, Action)
DelegateAction.__index = DelegateAction

export type DelegateAction = any

DelegateAction.className = "DelegateAction"

function DelegateAction.construct(self: DelegateAction)
	Action.construct(self)
	self.action = nil
end

function DelegateAction.new(): DelegateAction
	local self: any = setmetatable({}, DelegateAction)
	DelegateAction.construct(self)
	return self
end

function DelegateAction.getAction(self: DelegateAction): any
	return self.action
end

-- Sets the wrapped action.
function DelegateAction.setAction(self: DelegateAction, action: any)
	self.action = action
end

function DelegateAction.act(self: DelegateAction, delta: number): boolean
	local pool = self:getPool()
	self:setPool(nil) -- Ensure this action can't be returned to the pool inside the delegate action.
	local done = self:delegate(delta)
	self:setPool(pool)
	return done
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
	return Action.toString(self) .. (if self.action == nil then "" else `({self.action:toString()})`)
end

return DelegateAction
