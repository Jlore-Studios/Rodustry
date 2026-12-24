--!strict
-- Rodustry: original file (GPL-3.0).
-- Plays a round of Hex PvP and keeps it as it is after some of its minutes, for the scene of tools/hexserver:
--
--   lune run tools/hexserver/play build/hexserver mix|full [seed] [minutes]
--
-- Of each minute there is NAME-MINUTE.msav, the world as World.save has it, and NAME-MINUTE.json, what the mode knows beside it: how
-- long the round has been on, who has each hex, and who has played, with their teams. It takes some 20 minutes.
-- `mix` has every style of tools/rounds, some of whom are out by the 15th minute. In `full` everyone builds and few fall.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Round = require("../rounds/Round")

local MIXES: { [string]: { string } } = {
	-- stylua: ignore
	mix = { "good", "sniper", "dagger", "new", "horizon", "mace", "turtle", "fair", "ripple", "idle", "crawler", "nova", "atrax", "flare", "fair", "good" },
	-- stylua: ignore
	full = { "good", "mace", "good", "horizon", "good", "atrax", "good", "nova", "good", "mace", "good", "flare", "good", "dagger", "good", "good" },
}

local folder, name = process.args[1], process.args[2]
local styles = MIXES[name or ""]
if folder == nil or styles == nil then
	print("play takes a folder, and mix or full")
	process.exit(2)
end
local minutes = { 5, 15, 30 }

Round.play({
	mode = "hexPvp",
	styles = styles,
	seed = tonumber(process.args[3]) or 1601,
	length = 4,
	rounds = 1,
	minutes = tonumber(process.args[4]) or 30,
	config = nil,
	map = nil,
	stir = false,
	draw = 0,
	fault = function(what: string, tick: number)
		print(`FAULT at {tick}: {what}`)
	end,
	minute = function(minute: any, world: any, mode: any)
		local status = world:status()
		local at = math.round(minute.minute)
		print(`{at}' {#minute.players} players in, {status.units} units, {status.buildings} buildings`)
		if table.find(minutes, at) == nil then
			return
		end
		local entries, owners = {}, {}
		for i, entry in mode.entries do
			entries[i] = { id = entry.uuid, team = entry.team.id, fell = entry.fell or -1 }
		end
		for hex, team in mode.owners do
			owners[hex] = team.id
		end
		fs.writeFile(`{folder}/{name}-{at}.msav`, world:save())
		fs.writeFile(
			`{folder}/{name}-{at}.json`,
			serde.encode("json", { elapsed = mode.elapsed, owners = owners, entries = entries })
		)
	end,
}, function(result: any)
	print(`{result.reason} after {result.elapsed} ticks, {math.round(result.seconds)} s`)
end)
