--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RemoveActorAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Removes an actor from the stage.
-- @author Nathan Sweet
local Action = require("../Action")

local RemoveActorAction = setmetatable({}, Action)
RemoveActorAction.__index = RemoveActorAction

export type RemoveActorAction = any

RemoveActorAction.className = "RemoveActorAction"

function RemoveActorAction.construct(self: RemoveActorAction)
	Action.construct(self)
	self.removed = false
end

function RemoveActorAction.new(): RemoveActorAction
	local self: any = setmetatable({}, RemoveActorAction)
	RemoveActorAction.construct(self)
	return self
end

function RemoveActorAction.act(self: RemoveActorAction, _delta: number): boolean
	if not self.removed then
		self.removed = true
		self.target:remove()
	end
	return true
end

function RemoveActorAction.restart(self: RemoveActorAction)
	self.removed = false
end

return RemoveActorAction
