--!strict
-- Rodustry: original file (GPL-3.0).
-- Writes long games on upstream's own maps, and ones where the enemy builds by itself (parity/README.md, "Upstream's maps, and the enemy's bases").
--
--   lune run tools/parity/maps waves [part of a map's path]     a wave every five seconds, from the 25th on soon
--   lune run tools/parity/maps armies [part of a map's path]    both sides raise armies, and rules change on the way
--   lune run tools/parity/maps bases <first seed> <how many>    open ground with ores, where one to three teams build bases for a minute
--   lune run tools/parity/maps mirrored <first seed> <how many> everything mirrored, of two teams or five, so that much is as near as something else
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

-- What a turret in a mirrored world shoots with.
local AMMO: { [string]: { string } } = {
	duo = words("copper graphite silicon"),
	hail = words("graphite silicon"),
	scatter = words("scrap lead metaglass"),
	salvo = words("copper graphite thorium"),
	swarmer = words("blast-compound pyratite"),
	ripple = words("graphite silicon"),
	cyclone = words("metaglass plastanium"),
	fuse = words("copper titanium"),
	breach = words("beryllium tungsten"),
	diffuse = words("graphite"),
	scorch = words("coal"),
}
local TURRETS = words("breach cyclone diffuse duo fuse hail ripple salvo scatter scorch swarmer")
local MIDDLES = words("breach cyclone diffuse duo fuse hail ripple scorch force-projector mender repair-point arc")
local STANDS = words(
	"copper-wall titanium-wall thorium-wall copper-wall-large titanium-wall-large duo hail mender battery router conveyor container silicon-smelter"
)
local WALKERS = words(
	"dagger mace fortress nova pulsar quasar crawler atrax spiroct stell locus merui cleroi flare horizon zenith mono poly mega elude avert"
)
local SIZES: { [string]: number } = {
	["copper-wall-large"] = 2,
	["titanium-wall-large"] = 2,
	container = 2,
	salvo = 2,
	scatter = 2,
	swarmer = 2,
	breach = 3,
	["core-shard"] = 3,
	cyclone = 3,
	diffuse = 3,
	["force-projector"] = 3,
	fuse = 3,
	ripple = 3,
	["silicon-smelter"] = 3,
}

local function mirrored(seed: number): Object
	math.randomseed(seed * 7919 + 9)
	local size, middle = 61, 30
	-- each quarter another team's, around one in the middle: where there are five, targets are looked for another way (Teams.MANY)
	local many = chance(0.5)
	-- more of a team than a list is gone through of (Teams.LISTED)
	local crowded = many and chance(0.25)
	local quarters = words("crux malis green blue")
	for i = #quarters, 2, -1 do
		local j = math.random(i)
		quarters[i], quarters[j] = quarters[j], quarters[i]
	end
	local used: { [number]: boolean } = {}
	local blocks: { Object }, units: { Object }, actions: { Object } = {}, {}, {}
	local probe: Object = {}

	local function mirrors(x: number, y: number, even: number): { { number } }
		local out, seen = {}, {}
		for _, at in
			{
				{ x, y },
				{ 2 * middle - x - even, y },
				{ x, 2 * middle - y - even },
				{ 2 * middle - x - even, 2 * middle - y - even },
			}
		do
			local key = at[2] * size + at[1]
			if not seen[key] then
				seen[key] = true
				table.insert(out, at)
			end
		end
		return out
	end
	-- Takes the tiles of all of them, or none.
	local function take(places: { { number } }, wide: number): boolean
		local taken: { [number]: boolean } = {}
		for _, at in places do
			local x, y = at[1] - (wide - 1) // 2, at[2] - (wide - 1) // 2
			if x < 1 or y < 1 or x + wide > size - 1 or y + wide > size - 1 then
				return false
			end
			for i = 0, wide * wide - 1 do
				local key = (y + i // wide) * size + x + i % wide
				if used[key] or taken[key] then
					return false
				end
				taken[key] = true
			end
		end
		for key in taken do
			used[key] = true
		end
		return true
	end
	local function put(name: string, x: number, y: number, team: string?, places: { { number } }?)
		local wide = SIZES[name] or 1
		local all = places or mirrors(x, y, 1 - wide % 2)
		local ammo = AMMO[name] and { [pick(AMMO[name])] = 20 } or nil
		local health = if AMMO[name] == nil and chance(0.2) then 30 else nil
		if not take(all, wide) then
			return
		end
		if ammo then
			probe[name] = words("target rotation totalAmmo reloadCounter")
		end
		for i, at in all do
			table.insert(blocks, {
				block = name,
				x = at[1],
				y = at[2],
				team = team or quarters[i],
				rotation = 0,
				ammo = ammo,
				health = health,
			})
		end
	end

	put(pick(MIDDLES), middle, middle, "sharded", { { middle, middle } })
	local function side(): string?
		return if many then nil else pick(words("sharded crux"))
	end
	put("core-shard", 4, 4, side())
	for _ = 1, math.random(2, 8) do
		put(pick(TURRETS), math.random(6, 30), math.random(6, 30), side())
	end
	for _ = 1, math.random(2, 10) do
		put(pick(STANDS), math.random(5, 30), math.random(5, 30), side())
	end
	for _ = 1, if crowded then math.random(70, 80) else math.random(2, 9) do
		local x, y = math.random(5, 30), math.random(5, 30)
		local kind = pick(if crowded then words("dagger flare nova") else WALKERS)
		local team = if many then nil else pick(words("crux crux sharded"))
		local health = if chance(0.3) then math.random(20, 90) else nil
		if not used[y * size + x] then
			for i, at in mirrors(x, y, 0) do
				table.insert(units, {
					type = kind,
					x = at[1],
					y = at[2],
					team = team or quarters[i],
					rotation = 90,
					health = health,
				})
			end
		end
	end
	for _, team in quarters do
		local all = {}
		for i, unit in units do
			if unit.team == team then
				table.insert(all, i - 1)
			end
		end
		if #all > 0 and chance(0.6) then
			table.insert(actions, { tick = 5, ["do"] = "order", team = team, units = all, moveTo = { middle, middle } })
		end
	end
	if chance(0.25) then
		table.insert(actions, { tick = 100, ["do"] = "reload" })
	end
	return {
		about = "All of it mirrored, so that much is as near as something else.",
		seed = seed,
		map = { width = size, height = size, floor = "stone" },
		rules = {
			canGameOver = false,
			waves = false,
			attackMode = chance(0.3),
			unitCap = 200,
			unitCapVariable = false,
		},
		blocks = blocks,
		units = units,
		actions = actions,
		step = if chance(0.2) then { 1, 2, 1, 3 } else nil,
		ticks = 300,
		sample = 15,
		metrics = METRICS,
		probe = probe,
	}
end

fs.writeDir(OUT)
local kind, count = process.args[1], 0
if (kind == "bases" or kind == "mirrored") and tonumber(process.args[2]) and tonumber(process.args[3]) then
	local first = tonumber(process.args[2]) :: number
	count = tonumber(process.args[3]) :: number
	for seed = first, first + count - 1 do
		writing.write(`{OUT}/{kind}-{seed}.json`, if kind == "bases" then bases(seed) else mirrored(seed))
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
	print(
		"usage: lune run tools/parity/maps waves|armies [part of a map's path], or bases|mirrored <first seed> <how many>"
	)
	process.exit(2)
end
print(`{count} worlds in {OUT}`)
