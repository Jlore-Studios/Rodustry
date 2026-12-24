--!strict
-- Rodustry: original file (GPL-3.0).
-- What every block has to choose or to take on a phone (everyscreen.luau).
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["every block's choice and items on a phone"] = every.test(function(it)
	every.play(it)
	return every.blocks(it)
end, true, "small")

return keep({ Core, Vars, FileSystem }, tests)
