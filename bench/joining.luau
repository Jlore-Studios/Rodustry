--!strict
-- Rodustry: original file (GPL-3.0).
-- A client that joins a round of Hex PvP late in each tick, and leaves again: what a server stands still for. By its path, for
-- bench/pair and bench/native-choose.
local clients = require("./clients")
local hex: any = require("./scenarios/hex")

return table.freeze({
	about = "A late join in each tick",
	seed = hex.seed,
	warm = 6,
	ticks = 24,
	start = hex.start,
	stop = hex.stop,
	standing = hex.standing,

	act = function(world: any, tick: number)
		hex.act(world, tick)
		local id = `late {tick}`
		clients.join(world, id)
		world:packets(id)
		world:leave(id)
	end,
})
