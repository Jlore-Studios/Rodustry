--!strict
-- Rodustry: original file (GPL-3.0).
-- What lies over the world, on every device: the blocks to build and the other players (everyscreen.luau).
local Core = require("../../src/core/arc/Core") :: any
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

-- The blocks, then the players.
local function overTheWorld(it: any): { every.Screen }
	every.play(it)
	local out = table.clone(every.CATEGORIES)
	for _, screen in every.PLAYERS do
		table.insert(out, screen)
	end
	return out
end

local tests = {}

tests["over the world on phones and a tablet"] = every.test(overTheWorld, true, "small", "phone", "large", "tablet")

tests["over the world at a computer"] = every.test(overTheWorld, false, "window", "wide")

return keep({ Core, Vars, FileSystem }, tests)
