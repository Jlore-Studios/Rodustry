--!strict
-- Rodustry: original file (GPL-3.0).
-- Every hint, on phones and at a computer (everyscreen.luau).
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["every hint on phones"] = every.test(function(it)
	every.play(it)
	return every.hints()
end, true, "small", "phone")

tests["every hint at a computer"] = every.test(function(it)
	every.play(it)
	return every.hints()
end, false, "window")

return keep({ Core, Vars, FileSystem }, tests)
