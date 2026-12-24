--!strict
-- Rodustry: original file (GPL-3.0).
-- A player with fingers and the whole client (docs/lanes/touch.md): what happens to the game when Roblox does to a phone
-- what Android doesn't.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local Timer = require("../../src/core/arc/util/Timer") :: any
local Vars = require("../../src/core/Vars") :: any

local tests: { [string]: () -> () } = {}

-- A long press is a timer: without them nobody shoots, or draws a line of blocks, by touch.
for name, phone in { ["on a phone"] = true, ["at a computer"] = false } do
	tests[`who comes back from another app finds the game's timers running, {name}`] = clients.playing(
		phone,
		function(shown: clients.Shown)
			shown.load()
			shown.frame(10)
			Core.settings:put("bloom", true)
			Vars.renderer:toggleBloom(true)
			local ran = 0
			local function wait()
				Timer.schedule(function()
					ran += 1
				end, 0.3)
				shown.frame(30)
			end
			wait()
			assert.equal(ran, 1)
			shown.player.uis.WindowFocusReleased:fire()
			shown.frame(3)
			shown.player.uis.WindowFocused:fire()
			shown.frame(3)
			wait()
			assert.equal(ran, 2)
		end
	)
end

return keep({ Core, Vars, FileSystem }, tests)
