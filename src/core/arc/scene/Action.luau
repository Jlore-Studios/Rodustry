--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/Action.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Actions attach to an Element and perform some task, often over time.
-- @author Nathan Sweet
--
-- An abstract class: a subclass's metatable is this one, its new() calls Action.construct(self), and it has the method
--   act(delta): boolean   updates the action based on time, delta being seconds since the last frame. Typically this is
--                         called each frame by Element:act(). Returns true if the action is done. It may continue to be
--                         called after the action is done.
local Class = require("../../java/Class")
local Pool = require("../util/pooling/Pool")

local Action: any = {}
Action.__index = Action
Action[Pool.Poolable] = true

export type Action = any

function Action.construct(self: any)
	-- The actor this action is attached to, or nil if it is not attached.
	self.actor = nil
	-- The actor this action targets, or nil if a target has not been set.
	self.target = nil
	self.pool = nil
end

-- Sets the state of the action so it can be run again.
function Action.restart(_self: Action) end

-- Returns nil if the action is not attached to an actor.
function Action.getActor(self: Action): any
	return self.actor
end

-- Sets the actor this action is attached to. This also sets the target actor if it is nil. This method is called
-- automatically when an action is added to an actor. This method is also called with nil when an action is removed from an
-- actor.
--
-- When set to nil, if the action has a pool then the action is returned to the pool (which calls reset()) and the pool is
-- set to nil. If the action does not have a pool, reset() is not called.
--
-- This method is not typically a good place for an action subclass to query the actor's state because the action may not be
-- executed for some time, eg it may be delayed. The actor's state is best queried in the first call to act(). For a
-- TemporalAction, use TemporalAction:begin().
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

-- Returns nil if the action has no target.
function Action.getTarget(self: Action): any
	return self.target
end

-- Sets the actor this action will manipulate. If no target actor is set, setActor() will set the target actor when the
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

-- Sets the pool that the action will be returned to when removed from the actor. It may be nil.
function Action.setPool(self: Action, pool: any)
	self.pool = pool
end

-- Not upstream's: runs run(self, ...) with no pool set, so that the action can't be returned to one inside, then sets the
-- pool again. It's the try and finally in upstream's TemporalAction, ParallelAction and the others.
function Action.unpooled(self: Action, run: (...any) -> any, ...: any): any
	local pool = self:getPool()
	self:setPool(nil)
	local ok, result = pcall(run, self, ...)
	self:setPool(pool)
	if not ok then
		error(result, 0)
	end
	return result
end

-- The class's name, without "Action" at its end. Of a class upstream doesn't have, it's the one it extends.
function Action.toString(self: Action): string
	local class = Class.of(self)
	local name = if class ~= nil then string.match(class:getName(), "[^.]*$") :: string else "Action"
	return (string.gsub(name, "Action$", ""))
end

Class.define(Action, {
	name = "arc.scene.Action",
	kind = "abstract",
	interfaces = { "arc.util.pooling.Pool$Poolable" },
	make = "0",
	opaque = true,
})

return table.freeze(Action) :: any
