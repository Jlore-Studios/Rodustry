--!strict
-- Rodustry: original file (GPL-3.0).
-- A round of Hex PvP after 30 minutes, as it was really played, with its 16 players and their clients (bench/round). Only by name:
-- it isn't among the scenarios that the bench runs without one.
local round = require("../round")

local now: round.Round

return table.freeze({
	about = "Hex PvP after 30 minutes of a round of 16, each with a client",
	seed = 1601,
	warm = 60,
	ticks = 240,

	start = function(seed: number): any
		now = round.start("full-30", { seed = seed })
		return now.world
	end,

	stop = function(_world: any)
		now.stop()
	end,

	standing = function(): number
		return now.world:status().buildings
	end,

	act = function(_world: any, tick: number)
		now.act(tick)
	end,
})
