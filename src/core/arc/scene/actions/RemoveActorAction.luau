--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RemoveActorAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Removes an actor from the stage.
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")

local RemoveActorAction: any = setmetatable({}, Action)
RemoveActorAction.__index = RemoveActorAction

export type RemoveActorAction = any

function RemoveActorAction.construct(self: any)
	Action.construct(self)
	self.removed = false
end

function RemoveActorAction.new(): RemoveActorAction
	local self = setmetatable({}, RemoveActorAction)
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

Class.define(RemoveActorAction, {
	name = "arc.scene.actions.RemoveActorAction",
	kind = "class",
	super = "arc.scene.Action",
	make = "0",
	opaque = true,
})

return table.freeze(RemoveActorAction) :: any
