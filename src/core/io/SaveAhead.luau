--!strict
-- Rodustry: original file (GPL-3.0).

-- A save that is written beside a game which goes on. A large base takes a third of a second to write (SaveIO.capture), and nobody's game may stand
-- still for that. So what can be is written ahead, a bit at a time, resting where a host may go on with the game (Threads.rest), and then the save
-- itself is written in one go. It is of that one moment, all of it: to the byte what it is without anything written ahead. Nothing is taken over
-- because nobody said that it changed: each thing that was written ahead is held to what it is now, and is written again if it is another.
--
-- That is the map and what only stands on it, as MapBytes says, and of the rules those of each team and the waves' groups, which are nearly all
-- of their text.
local JsonIO = require("./JsonIO")
local MapBytes = require("./MapBytes")
local SaveOptions = require("./SaveOptions")
local Threads = require("../arc/util/Threads")
local Vars = require("../Vars")

local SaveAhead = {}

-- A part of the rules, as its fields were when it was written.
type Part = { fields: { [any]: any }, text: string }

export type SaveAhead = {
	parts: { [any]: Part },
	map: MapBytes.Ahead,
}

-- After so many parts of the rules a host may rest.
local PARTS = 8

-- What long steps there are, for a host that has each in a tick of its own (Threads.rest).
local LONG = true

-- The rules of each team, and the waves' groups that hold nothing but values and content, whose names stay what they are. Rests on the way.
local function partsOf(rules: any): { [any]: Part }
	local parts: { [any]: Part } = {}
	local many = 0
	local function add(object: any)
		parts[object] = { fields = table.clone(object), text = JsonIO.write(object) }
		many += 1
		if many % PARTS == 0 then
			Threads.rest()
		end
	end
	-- What is there now: more may come while this rests.
	for _, rule in table.clone(rules.teams.values) do
		add(rule)
	end
	for _, group in table.move(rules.spawns.items, 1, rules.spawns.size, 1, {}) do
		if group.items == nil and group.payloads == nil then
			add(group)
		end
	end
	return parts
end

-- The options for a save with all of it that takes long. Rests on the way, and returns where the save can be written at once. Options without it if the
-- map isn't one to keep, as in the editor, or if it is another world by then.
function SaveAhead.write(): SaveOptions.SaveOptions
	local options = SaveOptions.new()
	MapBytes.keep()
	local tiles = Vars.world.tiles
	local kept: MapBytes.MapBytes? = tiles.kept
	if kept == nil then
		return options
	end
	local map = kept:ahead()
	Threads.rest(LONG)
	if map == nil or Vars.world.tiles ~= tiles then
		return options
	end
	options.ahead = { parts = partsOf(Vars.state.rules), map = map }
	Threads.rest(LONG)
	return options
end

-- Whether a part's fields are what they were.
local function isSame(object: any, part: Part): boolean
	local fields = part.fields
	for key, value in object do
		if fields[key] ~= value then
			return false
		end
	end
	for key in fields do
		if object[key] == nil then
			return false
		end
	end
	return true
end

-- The rules for a save's meta, as they are now. ahead: what was written ahead, or nil.
function SaveAhead.rulesOf(ahead: SaveAhead?): string
	local before: { [any]: string }? = nil
	if ahead ~= nil then
		local texts = {}
		for object, part in ahead.parts do
			if isSame(object, part) then
				texts[object] = part.text
			end
		end
		before = texts
	end
	return JsonIO.write(Vars.state.rules, nil, before)
end

return table.freeze(SaveAhead)
