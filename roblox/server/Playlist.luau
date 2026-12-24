--!strict
-- Rodustry: original file (GPL-3.0).
-- What a place plays, round after round: a mode, and its maps in turn. In the demo place two attributes of ServerStorage say
-- it, which demo.project.json sets and anyone can change in Studio:
--
--   RodustryMode   "survival", "attack", "sandbox" or "pvp", upstream's modes, or "hexPvp" or "towerDefense", Rodustry's own
--   RodustryMaps   the maps, by name, with commas between them; all that the mode has if there are none
--
-- The maps of upstream's modes are its own, "fork" for maps/default/fork.msav (tools/files puts them in the place), and
-- "ridges", the demo's (Rounds), which is also what they play if no map is named. Hex PvP makes its maps itself.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local Rodustry = require(rodustry:WaitForChild("api")) :: any
local modes = rodustry:WaitForChild("core"):WaitForChild("modes")
local TowerMaps = require(modes:WaitForChild("TowerMaps")) :: any
local ridges = require("./Rounds")

local Playlist = {}

Playlist.MODE, Playlist.MAPS = "RodustryMode", "RodustryMaps"

export type Options = {
	-- "survival" and none, if nil.
	mode: string?,
	maps: string?,
	-- Reads one of upstream's files, or returns nil (Files.read).
	read: (path: string) -> buffer?,
	-- A whole number that is another one for each server, so that no two play the same rounds. 0 if nil.
	seed: number?,
}

-- Upstream's maps with a second team's core, for the text of an error. A round of attack or pvp on one without is over as
-- it begins.
local SIDES = "veins, glacier and passage"
local UPSTREAM = { survival = true, attack = true, sandbox = true, pvp = true }
local OWN = "ridges"
-- World's largest seed.
local SEEDS = 4294967296

local function fail(message: string): never
	error(`Rodustry: {message}`, 0)
end

-- The names in a list with commas.
local function split(text: string): { string }
	local out = {}
	for _, part in string.split(text, ",") do
		local name = string.match(part, "^%s*(.-)%s*$") :: string
		if name ~= "" then
			table.insert(out, name)
		end
	end
	return out
end

-- A round in one of upstream's modes on one of its maps.
local function fromFile(options: Options, mode: string, name: string): any
	local data = if string.match(name, "^[%w_%-]+$") ~= nil then options.read(`maps/default/{name}.msav`) else nil
	if data == nil then
		fail(
			`no map "{name}" ({Playlist.MAPS}): it is "{OWN}", or a file of maps/default that tools/files put in the place`
		)
	end
	-- Which its file names itself.
	return { map = data, mode = mode, planets = { "serpulo" } }
end

-- A field that is wrong or misspelled would be another game than the place says, and nobody would tell it.
function Playlist.check(options: any)
	if type(options) ~= "table" then
		fail(`a playlist is a table with mode, maps and seed, not a {type(options)}`)
	end
	for name, value in options do
		if name == "mode" and type(value) ~= "string" then
			fail(`a playlist's mode is a text, not a {type(value)}`)
		elseif name == "maps" and type(value) ~= "string" then
			fail(`a playlist's maps are a text, with commas between them, not a {type(value)}`)
		elseif name == "seed" and (type(value) ~= "number" or value % 1 ~= 0) then
			fail(`a playlist's seed is a whole number, not {tostring(value)}`)
		elseif name ~= "mode" and name ~= "maps" and name ~= "seed" and name ~= "read" then
			fail(`a playlist has no "{tostring(name)}": it has mode, maps and seed`)
		end
	end
end

-- Game's `rounds`: from a round's number, its world and its map's name.
function Playlist.new(options: Options): (round: number) -> (any, string?)
	local mode = options.mode or "survival"
	local maps = split(options.maps or "")
	local seed = options.seed or 0
	local make: (round: number) -> (any, string?)
	if mode == "hexPvp" then
		if #maps > 0 then
			fail(`"hexPvp" makes its own maps, so {Playlist.MAPS} is empty`)
		end
		make = function(_round: number): (any, string?)
			return { mode = mode }, "Hexes"
		end
	elseif mode == "towerDefense" then
		local known: { [string]: boolean } = {}
		local all: { string } = {}
		for i, map in TowerMaps do
			known[map.name] = true
			all[i] = map.name
		end
		for _, name in maps do
			if not known[name] then
				fail(`no map "{name}" ({Playlist.MAPS}): "towerDefense" has {table.concat(all, ", ")}`)
			end
		end
		local turn: { string } = if #maps > 0 then maps else all
		make = function(round: number): (any, string?)
			local name = turn[(round - 1) % #turn + 1]
			return { mode = mode, round = name }, name
		end
	elseif UPSTREAM[mode] then
		local turn: { string } = if #maps > 0 then maps else { OWN }
		for _, name in turn do
			-- Now, and not in an hour, when it is that map's turn.
			local data = if name ~= OWN then fromFile(options, mode, name).map else nil
			if (mode == "attack" or mode == "pvp") and (data == nil or not Rodustry.mapSuits(data, mode)) then
				fail(
					`"{mode}" needs maps with an enemy's core ({Playlist.MAPS}), and "{name}" has none. `
						.. `Of upstream's, {SIDES} have one`
				)
			end
		end
		make = function(round: number): (any, string?)
			local name = turn[(round - 1) % #turn + 1]
			if name ~= OWN then
				return fromFile(options, mode, name)
			end
			local made, called = ridges(round)
			made.mode = mode
			return made, called
		end
	else
		fail(`no mode "{mode}" ({Playlist.MODE})`)
	end
	return function(round: number): (any, string?)
		local made, name = make(round)
		made.seed = (seed + round) % SEEDS
		return made, name
	end
end

return table.freeze(Playlist)
