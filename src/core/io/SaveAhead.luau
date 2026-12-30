--!strict
-- Rodustry: original file (GPL-3.0).

-- A save that is written beside a game which goes on. A large base takes a third of a second to write (SaveIO.capture), and nobody's game may stand
-- still for that. So what takes long is written ahead, a bit at a time, resting where a host may go on with the game (Threads.rest), and
-- then the save itself is written in one go, as the world is then, with that in it.
--
-- What is written ahead is as old as that, a second or so: what conveyors, turrets, factories and other buildings hold, and how damaged they are. The
-- rules' objectives and weather are a tick old. All else is as it is in the end: the map and what stands on it, cores and storages, units
-- and the buildings that make or hold them, a map's own processors, what buildings are configured to, whose they are and what they are linked
-- with, waves, research and the sector's statistics. MapBytes says how.
local JsonIO = require("./JsonIO")
local MapBytes = require("./MapBytes")
local SaveOptions = require("./SaveOptions")
local Threads = require("../arc/util/Threads")
local Vars = require("../Vars")

local SaveAhead = {}

export type SaveAhead = {
	-- The rules as they are saved, and the value of each of their fields then.
	rules: string,
	of: any,
	fields: { [any]: any },
	map: MapBytes.Ahead,
}

-- What long steps there are, for a host that has each in a tick of its own (Threads.rest).
local LONG = true

-- The options for a save with all of it that takes long. Rests on the way, and returns where the save can be written at once. Options without it if the
-- map isn't one to keep, as in the editor, or if it is another world by then.
function SaveAhead.write(): SaveOptions.SaveOptions
	local options = SaveOptions.new()
	MapBytes.keep()
	local state, tiles = Vars.state, Vars.world.tiles
	local kept: MapBytes.MapBytes? = tiles.kept
	if kept == nil then
		return options
	end
	local map = kept:ahead()
	Threads.rest(LONG)
	if map == nil or Vars.world.tiles ~= tiles then
		return options
	end
	local rules: any = state.rules
	options.ahead = { rules = JsonIO.write(rules), of = rules, fields = table.clone(rules), map = map }
	Threads.rest(LONG)
	return options
end

-- The rules for a save's meta: as they were written ahead, unless one of them has changed since.
function SaveAhead.rulesOf(ahead: SaveAhead?): string
	local rules: any = Vars.state.rules
	if ahead ~= nil then
		local same = ahead.of == rules
		for key, value in ahead.fields do
			same = same and rules[key] == value
		end
		for key in rules do
			same = same and ahead.fields[key] ~= nil
		end
		if same then
			return ahead.rules
		end
	end
	return JsonIO.write(rules)
end

return table.freeze(SaveAhead)
