--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/OriginAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Sets the actor's origin to its center.
local Action = require("../Action")
local Align = require("../../util/Align")
local Class = require("../../../java/Class")

local OriginAction: any = setmetatable({}, Action)
OriginAction.__index = OriginAction

export type OriginAction = any

function OriginAction.construct(self: any)
	Action.construct(self)
end

function OriginAction.new(): OriginAction
	local self = setmetatable({}, OriginAction)
	OriginAction.construct(self)
	return self
end

function OriginAction.act(self: OriginAction, _delta: number): boolean
	self.actor:setOrigin(Align.center)
	return true
end

Class.define(
	OriginAction,
	{ name = "arc.scene.actions.OriginAction", kind = "class", super = "arc.scene.Action", make = "0", opaque = true }
)

return table.freeze(OriginAction) :: any
