--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/OriginAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Sets the actor's origin to its center.
local Action = require("../Action")
local Align = require("../../util/Align")

local OriginAction = setmetatable({}, Action)
OriginAction.__index = OriginAction

export type OriginAction = any

OriginAction.className = "OriginAction"

function OriginAction.new(): OriginAction
	local self: any = setmetatable({}, OriginAction)
	Action.construct(self)
	return self
end

function OriginAction.act(self: OriginAction, _delta: number): boolean
	self.actor:setOrigin(Align.center)
	return true
end

return OriginAction
