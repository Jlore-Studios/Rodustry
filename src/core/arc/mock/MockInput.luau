--!strict
-- Rodustry: derived from Arc arc-core/src/arc/mock/MockInput.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a class whose metatable is Input.

-- The headless input: no pointer, and no keys but those a test sends to its processors.
-- @author mzechner
local Input = require("../Input")

local MockInput: any = setmetatable({}, Input :: any)
MockInput.__index = MockInput

function MockInput.new(): any
	local self = setmetatable({}, MockInput)
	Input.construct(self)
	return self
end

function MockInput.mouseX(_self: any, _pointer: number?): number
	return 0
end

function MockInput.deltaX(_self: any, _pointer: number?): number
	return 0
end

function MockInput.mouseY(_self: any, _pointer: number?): number
	return 0
end

function MockInput.deltaY(_self: any, _pointer: number?): number
	return 0
end

function MockInput.isTouched(_self: any, _pointer: number?): boolean
	return false
end

function MockInput.justTouched(_self: any): boolean
	return false
end

function MockInput.getCurrentEventTime(_self: any): number
	return 0
end

return MockInput
