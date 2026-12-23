--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/SequenceAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Executes a number of actions one at a time.
--
-- new(...) takes the actions, as many as there are.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local ParallelAction = require("./ParallelAction")

local SequenceAction: any = setmetatable({}, ParallelAction)
SequenceAction.__index = SequenceAction

export type SequenceAction = any

function SequenceAction.construct(self: any, ...: any)
	ParallelAction.construct(self, ...)
	self.index = 0
end

function SequenceAction.new(...: any): SequenceAction
	local self = setmetatable({}, SequenceAction)
	SequenceAction.construct(self, ...)
	return self
end

local function run(self: SequenceAction, delta: number): boolean
	if self.actions:get(self.index):act(delta) then
		if self.actor == nil then
			return true -- This action was removed.
		end
		self.index += 1
		return self.index >= self.actions.size
	end
	return false
end

function SequenceAction.act(self: SequenceAction, delta: number): boolean
	if self.index >= self.actions.size then
		return true
	end
	-- Ensure this action can't be returned to the pool while executing.
	return self:unpooled(run, delta)
end

function SequenceAction.restart(self: SequenceAction)
	ParallelAction.restart(self)
	self.index = 0
end

Class.define(SequenceAction, {
	name = "arc.scene.actions.SequenceAction",
	kind = "class",
	super = "arc.scene.actions.ParallelAction",
	make = "0",
	opaque = true,
})

return table.freeze(SequenceAction) :: any
