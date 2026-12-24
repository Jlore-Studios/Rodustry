--!strict
-- Rodustry: original file (GPL-3.0).
-- Every screen of the main menu at a computer: opened, looked at and left (everyscreen.luau).
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["the main menu's screens at a computer"] = every.test(function()
	return every.MENU
end, false, "window", "wide")

return keep({ Core, Vars, FileSystem }, tests)
