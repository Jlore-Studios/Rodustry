--!strict
-- Rodustry: derived from Arc arc-core/src/arc/mock/MockSettings.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a class whose metatable is Settings.

-- Settings that are never read or written.
local Settings = require("../Settings")

local MockSettings: any = setmetatable({}, Settings :: any)
MockSettings.__index = MockSettings

function MockSettings.new(): any
	return setmetatable(Settings.new() :: any, MockSettings)
end

function MockSettings.load(_self: any) end

function MockSettings.forceSave(_self: any) end

return MockSettings
