--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/VisibleAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Sets the actor's visibility.
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")

local VisibleAction: any = setmetatable({}, Action)
VisibleAction.__index = VisibleAction

export type VisibleAction = any

function VisibleAction.construct(self: any)
	Action.construct(self)
	self.visible = false
end

function VisibleAction.new(): VisibleAction
	local self = setmetatable({}, VisibleAction)
	VisibleAction.construct(self)
	return self
end

function VisibleAction.act(self: VisibleAction, _delta: number): boolean
	self.target.visibleField = self.visible
	return true
end

function VisibleAction.isVisible(self: VisibleAction): boolean
	return self.visible
end

function VisibleAction.setVisible(self: VisibleAction, visible: boolean)
	self.visible = visible
end

Class.define(
	VisibleAction,
	{ name = "arc.scene.actions.VisibleAction", kind = "class", super = "arc.scene.Action", make = "0", opaque = true }
)

return table.freeze(VisibleAction) :: any
