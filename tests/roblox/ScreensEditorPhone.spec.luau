--!strict
-- Rodustry: original file (GPL-3.0).
-- Every screen of the map editor on phones (everyscreen.luau).
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["the map editor's screens on phones"] = every.test(function(it)
	every.edit(it)
	return every.EDITOR
end, true, "small", "large")

return keep({ Core, Vars, FileSystem }, tests)
