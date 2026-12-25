--!strict
-- Rodustry: original file (GPL-3.0).
-- A landing in sector 27 in each tick, its map made anew: what a player waits for. By its path, for bench/native-choose.
local scenario = require("./scenario")

local world: any

return table.freeze({
	about = "Landings in sector 27",
	seed = scenario.seed,
	warm = 0,
	ticks = 2,

	start = function(seed: number): any
		world = scenario.start(seed)
		return {
			step = function() end,
			hash = function(): string
				return world:hash()
			end,
		}
	end,

	stop = function(_world: any)
		world:close()
	end,

	standing = scenario.standing,

	act = function(_world: any, _tick: number)
		world:close()
		world = scenario.start(scenario.seed)
	end,
})
