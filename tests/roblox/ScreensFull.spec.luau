--!strict
-- Rodustry: original file (GPL-3.0).
-- The screens of a player who has schematics, saves and rules of their own, on every device (everyscreen.luau).
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["with much in them, on phones and a tablet"] = every.test(function(it)
	every.fill(it)
	return every.FULL
end, true, "small", "phone", "large", "tablet")

tests["with much in them, at a computer"] = every.test(function(it)
	every.fill(it)
	return every.FULL
end, false, "window", "wide")

return keep({ Core, Vars, FileSystem }, tests)
