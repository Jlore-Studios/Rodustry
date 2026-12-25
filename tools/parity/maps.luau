--!strict
-- Rodustry: original file (GPL-3.0).
-- Writes long games on upstream's own maps, and ones where the enemy builds by itself (parity/README.md, "Upstream's maps, and the enemy's bases").
--
--   lune run tools/parity/maps waves [part of a map's path]     a wave every five seconds, from the 25th on soon
--   lune run tools/parity/maps armies [part of a map's path]    both sides raise armies, and rules change on the way
--   lune run tools/parity/maps bases <first seed> <how many>    open ground with ores, where one to three teams build bases for a minute
--
-- It writes build/fuzz/scenarios/, or into the folder that RODUSTRY_PARITY names, the same ones each time. What to do with them is what fuzz.luau says.
local fs = require("@lune/fs")
local process = require("@lune/process")
local writing = require("./writing")

type Object = { [string]: any }

local OUT = `{process.env.RODUSTRY_PARITY or "build/fuzz"}/scenarios`
local MAPS = "upstream/mindustry/core/assets/maps"

local function words(text: string): { string }
	return string.split(text, " ")
end
local function chance(p: number): boolean
	return math.random() < p
end
local function pick(list: { any }): any
	return list[math.random(#list)]
end

-- Every map by its path without the ending, in order.
local function maps(folder: string, out: { string })
	local entries = fs.readDir(`{MAPS}{folder}`)
	table.sort(entries)
	for _, entry in entries do
		local name = string.match(entry, "^(.+)%.msav$")
		if name then
			table.insert(out, string.sub(`{folder}/{name}`, 2))
		elseif fs.isDir(`{MAPS}{folder}/{entry}`) then
			maps(`{folder}/{entry}`, out)
		end
	end
end

local METRICS = words("game wave enemies builds cores rand lastId unitList bulletList statuses fires puddles")

local function waves(map: string): Object
	return {
		about = "A map with waves that come quickly.",
		map = { file = map },
		rules = {
			waves = true,
			waveTimer = true,
			initialWaveSpacing = 60,
			waveSpacing = 300,
			canGameOver = false,
		},
		actions = { { tick = 400, ["do"] = "wave", wave = 25 } },
		ticks = 1200,
		sample = 100,
		metrics = METRICS,
	}
end

local function armies(map: string, i: number): Object
	math.randomseed(i * 7919)
	local function own(): Object
		return {
			buildAi = true,
			rtsAi = true,
			infiniteResources = true,
			buildSpeedMultiplier = 3,
			rtsMinSquad = 2,
			rtsMinWeight = 0.5,
			unitBuildSpeedMultiplier = 4,
		}
	end
	local actions = {}
	for _, change in
		{
			{ 600, { unitCap = 8, unitDamageMultiplier = 2 } },
			{ 900, { blockHealthMultiplier = 0.3 } },
			{ 1300, { unitCap = 40, unitBuildSpeedMultiplier = 0.5 } },
			{ 1700, { infiniteResources = true } },
		} :: { any }
	do
		if chance(0.6) then
			table.insert(actions, { tick = change[1], ["do"] = "rules", rules = change[2] })
		end
	end
	return {
		about = "A map on which both sides raise armies.",
		map = { file = map, mode = if string.find(map, "^default") and chance(0.5) then "pvp" else "attack" },
		rules = {
			waves = chance(0.5),
			waveTimer = true,
			initialWaveSpacing = 120,
			waveSpacing = 400,
			canGameOver = false,
			teams = { sharded = own(), crux = own() },
		},
		actions = actions,
		step = if chance(0.3) then { 1, 1, 2, 1, 3 } else nil,
		ticks = 2400,
		sample = 200,
		metrics = METRICS,
	}
end

local function bases(seed: number): Object
	math.randomseed(seed * 7919 + 5)
	local size = 110
	local tiles: { Object }, blocks: { Object }, units: { Object } = {}, {}, {}
	local function area(least: number, most: number): Object
		local x, y = math.random(0, size - most - 2), math.random(0, size - most - 2)
		return { x = x, y = y, x2 = x + math.random(least, most), y2 = y + math.random(least, most) }
	end
	for _ = 1, math.random(2, 7) do
		local tile = area(2, 12)
		if chance(0.5) then
			tile.floor = pick(words("deep-water sand-water tar"))
		else
			tile.block = "stone-wall"
		end
		table.insert(tiles, tile)
	end
	for _ = 1, 45 do
		local tile = area(2, 6)
		tile.floor = pick(words("stone sand-floor"))
		tile.overlay = `ore-{pick(words("copper lead scrap coal titanium thorium"))}`
		table.insert(tiles, tile)
	end
	local teams = words("sharded crux malis green")
	local places = { { 15, 15 }, { 94, 94 }, { 15, 94 }, { 94, 15 } }
	local own: Object = {}
	for i = 1, math.random(2, 4) do
		local team, x, y = teams[i], places[i][1], places[i][2]
		table.insert(
			tiles,
			{ x = x - 6, y = y - 6, x2 = x + 6, y2 = y + 6, floor = "stone", overlay = "air", block = "air" }
		)
		local items: Object = {}
		for _, item in words("copper lead graphite silicon titanium metaglass thorium") do
			items[item] = 2000
		end
		table.insert(
			blocks,
			{ block = pick(words("core-shard core-foundation core-nucleus")), x = x, y = y, team = team, items = items }
		)
		for _ = 1, math.random(0, 6) do
			table.insert(units, {
				type = pick(words("poly mega dagger mace flare horizon nova zenith fortress mono")),
				x = x + math.random(-6, 6),
				y = y + math.random(-6, 6),
				team = team,
			})
		end
		if i > 1 then
			own[team] = {
				buildAi = true,
				rtsAi = chance(0.7),
				infiniteResources = chance(0.7),
				buildAiTier = pick({ 0.3, 0.6, 1 }),
				buildSpeedMultiplier = pick({ 1, 3 }),
				rtsMinSquad = 2,
				rtsMinWeight = 0.4,
				unitBuildSpeedMultiplier = 5,
			}
		end
	end
	return {
		about = "Teams that build by themselves.",
		seed = seed,
		map = { width = size, height = size, floor = "stone", tiles = tiles },
		rules = { waves = chance(0.3), attackMode = true, canGameOver = false, teams = own },
		blocks = blocks,
		units = units,
		actions = if chance(0.4) then { { tick = 2000, ["do"] = "reload" } } else {},
		step = if chance(0.3) then { 1, 2, 1, 1, 3 } else nil,
		ticks = 3600,
		sample = 300,
		metrics = METRICS,
	}
end

fs.writeDir(OUT)
local kind, count = process.args[1], 0
if kind == "bases" and tonumber(process.args[2]) and tonumber(process.args[3]) then
	local first = tonumber(process.args[2]) :: number
	count = tonumber(process.args[3]) :: number
	for seed = first, first + count - 1 do
		writing.write(`{OUT}/bases-{seed}.json`, bases(seed))
	end
elseif kind == "waves" or kind == "armies" then
	local all = {}
	maps("", all)
	for i, map in all do
		if string.find(map, process.args[2] or "", 1, true) then
			count += 1
			writing.write(
				`{OUT}/{kind}-{string.gsub(map, "/", "-")}.json`,
				if kind == "waves" then waves(map) else armies(map, i)
			)
		end
	end
else
	print("usage: lune run tools/parity/maps waves|armies [part of a map's path], or bases <first seed> <how many>")
	process.exit(2)
end
print(`{count} worlds in {OUT}`)
