--!strict
-- Rodustry: original file (GPL-3.0).
-- Every screen of the map editor on a tablet and at a computer (everyscreen.luau).
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["the map editor's screens on a tablet"] = every.test(function(it)
	every.edit(it)
	return every.EDITOR
end, true, "tablet")

tests["the map editor's screens at a computer"] = every.test(function(it)
	every.edit(it)
	return every.EDITOR
end, false, "window")

return keep({ Core, Vars, FileSystem }, tests)
