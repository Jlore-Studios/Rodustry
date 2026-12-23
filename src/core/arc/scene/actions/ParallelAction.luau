--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/ParallelAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Executes a number of actions at the same time.
--
-- new(...) takes the actions, as many as there are.
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")
local Seq = require("../../struct/Seq")

local ParallelAction: any = setmetatable({}, Action)
ParallelAction.__index = ParallelAction

export type ParallelAction = any

function ParallelAction.construct(self: any, ...: any)
	Action.construct(self)
	self.actions = Seq.new(true, 4)
	self.complete = false
	for i = 1, select("#", ...) do
		self:addAction((select(i, ...)))
	end
end

function ParallelAction.new(...: any): ParallelAction
	local self = setmetatable({}, ParallelAction)
	ParallelAction.construct(self, ...)
	return self
end

local function run(self: ParallelAction, delta: number): boolean
	local actions = self.actions
	local i, n = 0, actions.size
	while i < n and self.actor ~= nil do
		local currentAction = actions:get(i)
		if currentAction:getActor() ~= nil and not currentAction:act(delta) then
			self.complete = false
		end
		if self.actor == nil then
			return true -- This action was removed.
		end
		i += 1
	end
	return self.complete
end

function ParallelAction.act(self: ParallelAction, delta: number): boolean
	if self.complete then
		return true
	end
	self.complete = true
	-- Ensure this action can't be returned to the pool while executing.
	return self:unpooled(run, delta)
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

Class.define(
	ParallelAction,
	{ name = "arc.scene.actions.ParallelAction", kind = "class", super = "arc.scene.Action", make = "0", opaque = true }
)

return table.freeze(ParallelAction) :: any
