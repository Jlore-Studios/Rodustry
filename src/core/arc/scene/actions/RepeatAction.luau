--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RepeatAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Repeats an action a number of times or forever.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local DelegateAction = require("./DelegateAction")

local RepeatAction: any = setmetatable({}, DelegateAction)
RepeatAction.__index = RepeatAction

export type RepeatAction = any

function RepeatAction.construct(self: any)
	DelegateAction.construct(self)
	self.repeatCount = 0
	self.executedCount = 0
	self.finished = false
end

function RepeatAction.new(): RepeatAction
	local self = setmetatable({}, RepeatAction)
	RepeatAction.construct(self)
	return self
end

RepeatAction.FOREVER = -1

function RepeatAction.delegate(self: RepeatAction, delta: number): boolean
	if self.executedCount == self.repeatCount then
		return true
	end
	if self.action:act(delta) then
		if self.finished then
			return true
		end
		if self.repeatCount > 0 then
			self.executedCount += 1
		end
		if self.executedCount == self.repeatCount then
			return true
		end
		if self.action ~= nil then
			self.action:restart()
		end
	end
	return false
end

-- Causes the action to not repeat again.
function RepeatAction.finish(self: RepeatAction)
	self.finished = true
end

function RepeatAction.restart(self: RepeatAction)
	DelegateAction.restart(self)
	self.executedCount = 0
	self.finished = false
end

function RepeatAction.getCount(self: RepeatAction): number
	return self.repeatCount
end

-- Sets the number of times to repeat. Can be set to FOREVER.
function RepeatAction.setCount(self: RepeatAction, count: number)
	self.repeatCount = count
end

Class.define(RepeatAction, {
	name = "arc.scene.actions.RepeatAction",
	kind = "class",
	super = "arc.scene.actions.DelegateAction",
	make = "0",
	opaque = true,
})

return table.freeze(RepeatAction) :: any
