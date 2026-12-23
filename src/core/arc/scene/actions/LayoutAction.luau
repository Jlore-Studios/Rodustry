--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/LayoutAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Sets an actor's layout to enabled or disabled.
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")

local LayoutAction: any = setmetatable({}, Action)
LayoutAction.__index = LayoutAction

export type LayoutAction = any

function LayoutAction.construct(self: any)
	Action.construct(self)
	self.enabled = false
end

function LayoutAction.new(): LayoutAction
	local self = setmetatable({}, LayoutAction)
	LayoutAction.construct(self)
	return self
end

function LayoutAction.act(self: LayoutAction, _delta: number): boolean
	self.target:setLayoutEnabled(self.enabled)
	return true
end

function LayoutAction.isEnabled(self: LayoutAction): boolean
	return self.enabled
end

function LayoutAction.setLayoutEnabled(self: LayoutAction, enabled: boolean)
	self.enabled = enabled
end

Class.define(
	LayoutAction,
	{ name = "arc.scene.actions.LayoutAction", kind = "class", super = "arc.scene.Action", make = "0", opaque = true }
)

return table.freeze(LayoutAction) :: any
