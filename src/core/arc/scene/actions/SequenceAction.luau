--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/SequenceAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an error in an action leaves it without its pool.

-- Executes a number of actions one at a time. SequenceAction.new(...) takes any number.
-- @author Nathan Sweet
local ParallelAction = require("./ParallelAction")

local SequenceAction = setmetatable({}, ParallelAction)
SequenceAction.__index = SequenceAction

export type SequenceAction = any

SequenceAction.className = "SequenceAction"

function SequenceAction.construct(self: SequenceAction)
	ParallelAction.construct(self)
	self.index = 0
end

function SequenceAction.new(...: any): SequenceAction
	local self: any = setmetatable({}, SequenceAction)
	SequenceAction.construct(self)
	for _, action in { ... } do
		self:addAction(action)
	end
	return self
end

function SequenceAction.act(self: SequenceAction, delta: number): boolean
	local actions = self.actions
	if self.index >= actions.size then
		return true
	end
	local pool = self:getPool()
	self:setPool(nil) -- Ensure this action can't be returned to the pool while executings.
	local done = false
	if actions:get(self.index):act(delta) then
		if self.actor == nil then
			done = true -- This action was removed.
		else
			self.index += 1
			done = self.index >= actions.size
		end
	end
	self:setPool(pool)
	return done
end

function SequenceAction.restart(self: SequenceAction)
	ParallelAction.restart(self)
	self.index = 0
end

return SequenceAction
