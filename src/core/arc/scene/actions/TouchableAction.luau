--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/TouchableAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field touchable is touchableField.

-- Sets the actor's touchability.
-- @author Nathan Sweet
local Action = require("../Action")

local TouchableAction: any = setmetatable({}, Action)
TouchableAction.__index = TouchableAction

export type TouchableAction = any

function TouchableAction.construct(self: any)
	Action.construct(self)
	self.touchableField = nil
end

function TouchableAction.new(): TouchableAction
	local self = setmetatable({}, TouchableAction)
	TouchableAction.construct(self)
	return self
end

function TouchableAction.act(self: TouchableAction, _delta: number): boolean
	self.target.touchableField = self.touchableField
	return true
end

function TouchableAction.getTouchable(self: TouchableAction): any
	return self.touchableField
end

function TouchableAction.touchable(self: TouchableAction, touchable: any)
	self.touchableField = touchable
end

return table.freeze(TouchableAction) :: any
