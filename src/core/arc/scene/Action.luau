--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/Action.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a subclass sets className.

-- Actions attach to an Element and perform some task, often over time.
-- @author Nathan Sweet
--
-- act(delta) is abstract. It updates the action based on time. Typically this is called each frame by Element:act(delta).
-- delta is the time in seconds since the last frame, and it returns true if the action is done. This method may continue to
-- be called after the action is done.
--
-- A subclass runs Action.construct in its new, and its className is its Java class's simple name, which toString gives
-- without the "Action".
local Pool = require("../util/pooling/Pool")

local Action = {}
Action.__index = Action
Action[Pool.Poolable] = true

export type Action = any

Action.className = "Action"

function Action.construct(self: Action)
	-- The actor this action is attached to, or null if it is not attached.
	self.actor = nil
	-- The actor this action targets, or null if a target has not been set.
	self.target = nil
	self.pool = nil
end

function Action.new(): Action
	local self = setmetatable({}, Action)
	Action.construct(self)
	return self
end

-- Sets the state of the action so it can be run again.
function Action.restart(_self: Action) end

-- @return null if the action is not attached to an actor.
function Action.getActor(self: Action): any
	return self.actor
end

-- Sets the actor this action is attached to. This also sets the target actor if it is null. This method is called
-- automatically when an action is added to an actor. This method is also called with null when an action is removed from
-- an actor.
--
-- When set to null, if the action has a pool then the action is returned to the pool (which calls reset()) and the pool
-- is set to null. If the action does not have a pool, reset() is not called.
--
-- This method is not typically a good place for an action subclass to query the actor's state because the action may not
-- be executed for some time, eg it may be delayed. The actor's state is best queried in the first call to act(delta). For
-- a TemporalAction, use TemporalAction:begin().
function Action.setActor(self: Action, actor: any)
	self.actor = actor
	if self.target == nil then
		self:setTarget(actor)
	end
	if actor == nil then
		if self.pool ~= nil then
			self.pool:free(self)
			self.pool = nil
		end
	end
end

-- @return null if the action has no target.
function Action.getTarget(self: Action): any
	return self.target
end

-- Sets the actor this action will manipulate. If no target actor is set, setActor will set the target actor when the
-- action is added to an actor.
function Action.setTarget(self: Action, target: any)
	self.target = target
end

-- Resets the optional state of this action to as if it were newly created, allowing the action to be pooled and reused.
-- State required to be set for every usage of this action or computed during the action does not need to be reset.
--
-- The default implementation calls restart().
--
-- If a subclass has optional state, it must override this method, call super, and reset the optional state.
function Action.reset(self: Action)
	self.actor = nil
	self.target = nil
	self.pool = nil
	self:restart()
end

function Action.getPool(self: Action): any
	return self.pool
end

-- Sets the pool that the action will be returned to when removed from the actor.
-- @param pool May be null.
-- @see #setActor(Element)
function Action.setPool(self: Action, pool: any)
	self.pool = pool
end

function Action.toString(self: Action): string
	local name: string = self.className
	if string.sub(name, -6) == "Action" then
		name = string.sub(name, 1, -7)
	end
	return name
end

return Action
