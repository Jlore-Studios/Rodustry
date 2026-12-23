--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/TouchableAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Sets the actor's touchability. The field is touchableField, and touchable(touchable) sets it.
-- @author Nathan Sweet
local Action = require("../Action")

local TouchableAction = setmetatable({}, Action)
TouchableAction.__index = TouchableAction

export type TouchableAction = any

TouchableAction.className = "TouchableAction"

function TouchableAction.construct(self: TouchableAction)
	Action.construct(self)
	self.touchableField = nil
end

function TouchableAction.new(): TouchableAction
	local self: any = setmetatable({}, TouchableAction)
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

return TouchableAction
