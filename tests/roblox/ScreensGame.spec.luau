--!strict
-- Rodustry: original file (GPL-3.0).
-- Every screen of a game, on every device: opened, looked at and left (everyscreen.luau).
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local tests = {}

tests["a game's screens on phones and a tablet"] = every.test(function(it)
	every.play(it)
	return every.GAME
end, true, "small", "phone", "large", "tablet")

tests["a game's screens at a computer"] = every.test(function(it)
	every.play(it)
	return every.GAME
end, false, "window", "wide")

return keep({ Core, Vars, FileSystem }, tests)
