--!strict
-- Rodustry: original file (GPL-3.0).
-- All that are made: each name with its family, its length and its samples.
--
-- A sound is as long as upstream's of its name (lengths.luau: nothing else of upstream's files is used), but for two kinds:
--   - A loop is whole times as long, until it is LEAST seconds or more. One that comes round every second is heard to.
--   - An entry with `seconds` has its own. A click whose file goes on in silence would hold one of the engine's voices.
local Family = require("./Family")
local Kit = require("./Kit")
local Master = require("./Master")
local lengths = require("./lengths")

local Sounds = {}

-- A loop is no shorter, in seconds.
Sounds.LEAST = 4

-- The families, in the order in which one listens to them.
local FAMILIES: { { file: string, family: Family.Family } } = {
	{ file = "smallGuns", family = require("./families/smallGuns") },
	{ file = "mediumGuns", family = require("./families/mediumGuns") },
	{ file = "heavyGuns", family = require("./families/heavyGuns") },
	{ file = "lasers", family = require("./families/lasers") },
	{ file = "beams", family = require("./families/beams") },
	{ file = "missiles", family = require("./families/missiles") },
	{ file = "flames", family = require("./families/flames") },
	{ file = "electricity", family = require("./families/electricity") },
	{ file = "explosions", family = require("./families/explosions") },
	{ file = "blocks", family = require("./families/blocks") },
	{ file = "movers", family = require("./families/movers") },
	{ file = "journeys", family = require("./families/journeys") },
	{ file = "machines", family = require("./families/machines") },
	{ file = "engines", family = require("./families/engines") },
	{ file = "steps", family = require("./families/steps") },
	{ file = "ongoing", family = require("./families/ongoing") },
	{ file = "weather", family = require("./families/weather") },
	{ file = "shields", family = require("./families/shields") },
	{ file = "interface", family = require("./families/interface") },
}
Sounds.FAMILIES = FAMILIES

export type Made = {
	name: string,
	-- The family's file, and the family.
	file: string,
	family: Family.Family,
	entry: Family.Entry,
	loop: boolean,
	seconds: number,
	-- As loud as its file is to be, in LUFS.
	target: number,
}

local byName: { [string]: Made } = {}
local names: { string } = {}
for _, part in FAMILIES do
	local own = {}
	for name in part.family.sounds do
		table.insert(own, name)
	end
	table.sort(own)
	for _, name in own do
		local family = part.family
		local entry = family.sounds[name]
		assert(byName[name] == nil, `{name} is in two families`)
		local loop = if entry.loop ~= nil then entry.loop else family.loop == true
		local seconds = entry.seconds or (lengths :: { [string]: number })[name]
		assert(seconds ~= nil, `{name} has no length: lune run tools/sounds/made/measure`)
		if loop and entry.seconds == nil then
			seconds *= math.ceil(Sounds.LEAST / seconds)
		end
		byName[name] = {
			name = name,
			file = part.file,
			family = family,
			entry = entry,
			loop = loop,
			seconds = seconds,
			target = family.loudness + (entry.over or 0) - Kit.decibels(entry.volume),
		}
		table.insert(names, name)
	end
end

-- Every name that is made, by family and then by the alphabet.
Sounds.names = names
Sounds.byName = byName

-- The samples, done.
function Sounds.make(name: string): Master.Result
	local made = byName[name]
	local kit = Kit.new(name, made.seconds, made.loop)
	return Master.finish(kit, made.entry.make(kit), made.target)
end

return Sounds
