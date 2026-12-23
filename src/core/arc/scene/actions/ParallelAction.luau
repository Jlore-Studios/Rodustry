--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/ParallelAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an error in an action leaves it without its pool.

-- Executes a number of actions at the same time. ParallelAction.new(...) takes any number.
-- @author Nathan Sweet
local Action = require("../Action")
local Seq = require("../../struct/Seq")

local ParallelAction = setmetatable({}, Action)
ParallelAction.__index = ParallelAction

export type ParallelAction = any

ParallelAction.className = "ParallelAction"

function ParallelAction.construct(self: ParallelAction)
	Action.construct(self)
	self.actions = Seq.new(4)
	self.complete = false
end

function ParallelAction.new(...: any): ParallelAction
	local self: any = setmetatable({}, ParallelAction)
	ParallelAction.construct(self)
	for _, action in { ... } do
		self:addAction(action)
	end
	return self
end

function ParallelAction.act(self: ParallelAction, delta: number): boolean
	if self.complete then
		return true
	end
	self.complete = true
	local pool = self:getPool()
	self:setPool(nil) -- Ensure this action can't be returned to the pool while executing.
	local actions = self.actions
	local i, n = 0, actions.size
	while i < n and self.actor ~= nil do
		local currentAction = actions:get(i)
		if currentAction:getActor() ~= nil and not currentAction:act(delta) then
			self.complete = false
		end
		if self.actor == nil then
			self:setPool(pool)
			return true -- This action was removed.
		end
		i += 1
	end
	self:setPool(pool)
	return self.complete
end

function ParallelAction.restart(self: ParallelAction)
	self.complete = false
	local actions = self.actions
	for i = 0, actions.size - 1 do
		actions:get(i):restart()
	end
end

function ParallelAction.reset(self: ParallelAction)
	Action.reset(self)
	self.actions:clear()
end

function ParallelAction.addAction(self: ParallelAction, action: any)
	self.actions:add(action)
	if self.actor ~= nil then
		action:setActor(self.actor)
	end
end

function ParallelAction.setActor(self: ParallelAction, actor: any)
	local actions = self.actions
	for i = 0, actions.size - 1 do
		actions:get(i):setActor(actor)
	end
	Action.setActor(self, actor)
end

function ParallelAction.getActions(self: ParallelAction): any
	return self.actions
end

function ParallelAction.toString(self: ParallelAction): string
	local names = {}
	for _, action in self.actions do
		table.insert(names, action:toString())
	end
	return `{Action.toString(self)}({table.concat(names, ", ")})`
end

return ParallelAction
