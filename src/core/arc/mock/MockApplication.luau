--!strict
-- Rodustry: derived from Arc arc-core/src/arc/mock/MockApplication.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a class whose metatable is Application.

-- An application that does nothing, for tests: what's posted to it runs at once, and a listener added to it is lost, since
-- getListeners() is a new list every time.
local Application = require("../Application")
local Seq = require("../struct/Seq")

local MockApplication: any = setmetatable({}, Application :: any)
MockApplication.__index = MockApplication

function MockApplication.new(): any
	return setmetatable({}, MockApplication)
end

function MockApplication.getListeners(_self: any): Seq.Seq
	return Seq.new()
end

function MockApplication.getType(_self: any): any
	return Application.ApplicationType.headless
end

function MockApplication.getClipboardText(_self: any): string?
	return nil
end

function MockApplication.setClipboardText(_self: any, _text: string) end

function MockApplication.post(_self: any, runnable: () -> ())
	runnable()
end

function MockApplication.exit(_self: any) end

return MockApplication
