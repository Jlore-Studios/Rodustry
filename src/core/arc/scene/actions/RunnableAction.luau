--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RunnableAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- An action that runs a function. Alternatively, the run() method can be overridden instead of setting a runnable.
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")

local RunnableAction: any = setmetatable({}, Action)
RunnableAction.__index = RunnableAction

export type RunnableAction = any

function RunnableAction.construct(self: any)
	Action.construct(self)
	self.runnable = nil
	self.ran = false
end

function RunnableAction.new(): RunnableAction
	local self = setmetatable({}, RunnableAction)
	RunnableAction.construct(self)
	return self
end

function RunnableAction.act(self: RunnableAction, _delta: number): boolean
	if not self.ran then
		self.ran = true
		self:run()
	end
	return true
end

local function call(self: RunnableAction)
	self.runnable()
end

-- Called to run the runnable.
function RunnableAction.run(self: RunnableAction)
	-- Ensure this action can't be returned to the pool inside the runnable.
	self:unpooled(call)
end

function RunnableAction.restart(self: RunnableAction)
	self.ran = false
end

function RunnableAction.reset(self: RunnableAction)
	Action.reset(self)
	self.runnable = nil
end

function RunnableAction.getRunnable(self: RunnableAction): () -> ()
	return self.runnable
end

function RunnableAction.setRunnable(self: RunnableAction, runnable: () -> ())
	self.runnable = runnable
end

Class.define(
	RunnableAction,
	{ name = "arc.scene.actions.RunnableAction", kind = "class", super = "arc.scene.Action", make = "0", opaque = true }
)

return table.freeze(RunnableAction) :: any
