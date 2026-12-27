--!strict
-- Rodustry: original file (GPL-3.0).
-- Makes fights up, as fuzz.luau makes bases up (parity/README.md, "Made-up fights"): units of every kind on two to nine teams over water,
-- cliffs and slag, given orders one by one and in groups, against turrets with every ammunition, under waves, with processors that steer all of
-- it, and with rules that change on the way. Java says what is right.
--
--   lune run tools/parity/fights <theme|all> <first seed> <how many> [times as long]
--
-- It writes build/fuzz/scenarios/<theme>-<seed>.json, or into the folder that RODUSTRY_PARITY names, the same ones for the same seeds. What to do
-- with them is what fuzz.luau says.
local fs = require("@lune/fs")
local process = require("@lune/process")
local json = require("../json")
local writing = require("./writing")

type Object = { [string]: any }

local OUT = `{process.env.RODUSTRY_PARITY or "build/fuzz"}/scenarios`
local content = "data/upstream/content/initialized"

local function entries(kind: string): { any }
	return json.decode(fs.readFile(`{content}/{kind}.json`)).entries
end
local blocks: { [string]: any } = {}
for _, block in entries("block") do
	blocks[block.name] = block
end
local ITEMS, LIQUIDS = {}, {}
for _, one in entries("item") do
	table.insert(ITEMS, one.name)
end
for _, one in entries("liquid") do
	table.insert(LIQUIDS, one.name)
end
local fields = json.decode(fs.readFile("parity/fields.json"))

local function chance(p: number): boolean
	return math.random() < p
end
local function pick(list: { any }): any
	return list[math.random(#list)]
end
local function words(text: string): { string }
	return string.split((string.gsub(text, "%s+", " ")), " ")
end
local function sorted(of: { [string]: any }): { string }
	local keys = {}
	for key in of do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end
-- A place in tiles, to a tenth.
local function near(at: number, by: number, size: number): number
	return math.clamp(math.floor((at + (math.random() * 2 - 1) * by) * 10) / 10, 1, size - 2)
end

--#region what there is

-- By how they get about, so that some of a world's are of one kind and go one way together.
local KINDS: { [string]: { string } } = {
	ground = words("dagger dagger mace fortress nova pulsar quasar crawler crawler stell locus elude dagger nova"),
	large = words("scepter reign vela precept vanquish conquer"),
	legs = words("atrax spiroct arkyid merui cleroi anthicus tecta renale"),
	huge = words("corvus toxopid collaris latum"),
	air = words("flare flare horizon zenith avert obviate horizon"),
	great = words("antumbra eclipse quell disrupt"),
	help = words("mono poly mega evoke incite emanate alpha beta gamma"),
	carry = words("mega quad oct mega quad"),
	ships = words("risso minke bryde retusa oxynoe cyerce"),
	fleet = words("sei omura aegires navanax"),
}
local TEAMS = words("sharded crux malis green blue neoplastic derelict")
local STATUSES = words(
	"burning freezing unmoving slow fast wet muddy melting sapped electrified spore-slowed tarred overdrive overclock shielded boss shocked blasted corroded disarmed invincible"
)
local COMMANDS = words("move repair rebuild assist mine enterPayload loadUnits loadBlocks unloadPayload loopPayload")
local STANCES = words(
	"holdfire pursuetarget patrol ram boost holdposition mineauto item-copper item-lead item-titanium item-sand item-beryllium"
)
local GROUND = words("stone sand-floor basalt grass ice snow mud shale darksand moss salt metal-floor")
local WET = words(
	"deep-water deep-water shallow-water sand-water tar molten-slag deep-tainted-water pooled-cryofluid arkycite-floor space"
)
local CLIFFS = words("stone-wall ice-wall dune-wall beryllic-stone-wall spore-wall dark-metal")
local ORES = words("ore-copper ore-lead ore-coal ore-titanium ore-scrap ore-beryllium")
local PROPS = words("boulder snow-boulder shale-boulder")

-- What each turret shoots.
local AMMO: { [string]: { string } } = {}
local TURRETS: { string } = {}
for name, block in blocks do
	if string.find(block.buildVisibility["$static"], "hidden") then
		continue
	end
	local class = string.match(block["$extends"] or block["$class"], "([%w_]+)$") :: string
	if string.find(class, "Turret") and class ~= "RepairTurret" and class ~= "BuildTurret" then
		table.insert(TURRETS, name)
		if block.ammoTypes and block.ammoTypes["$map"] then
			AMMO[name] = {}
			for _, entry in block.ammoTypes["$map"] do
				table.insert(AMMO[name], (string.gsub(entry[1]["$ref"], "^%w+/", "")))
			end
		end
	end
end
table.sort(TURRETS)
local WALLS = words(
	"copper-wall-large titanium-wall plastanium-wall-large phase-wall surge-wall thorium-wall-large door scrap-wall beryllium-wall-large reinforced-surge-wall shielded-wall blast-door carbide-wall"
)
local HELPERS = words(
	"mender mend-projector overdrive-projector force-projector repair-point repair-turret shock-mine regen-projector unit-repair-tower shockwave-tower radar shield-projector build-tower parallax segment"
)
local THINGS = words(
	"container conveyor battery combustion-generator graphite-press solar-panel ground-factory liquid-tank thorium-reactor unloader silicon-smelter switch memory-cell power-node beam-node payload-conveyor"
)

-- Rules that a fight goes by, and what they may be.
local RULES: { [string]: { any } } = {
	unitCap = { 0, 5, 30 },
	unitCapVariable = { false },
	disableUnitCap = { true },
	unitDamageMultiplier = { 0.3, 2 },
	unitHealthMultiplier = { 0.4, 3 },
	unitCrashDamageMultiplier = { 0, 4 },
	blockHealthMultiplier = { 0.4, 2 },
	blockDamageMultiplier = { 0.5, 2 },
	unitMineSpeedMultiplier = { 4 },
	unitBuildSpeedMultiplier = { 10 },
	buildSpeedMultiplier = { 8 },
	buildCostMultiplier = { 0.4 },
	unitPayloadsExplode = { true },
	unitPayloadUpdate = { true },
	infiniteResources = { true },
	damageExplosions = { false },
	fire = { false },
	fog = { true },
	coreCapture = { true },
	polygonCoreProtection = { true },
	enemyCoreBuildRadius = { 0, 200 },
	dragMultiplier = { 0.3, 2 },
	possessionAllowed = { false },
	logicUnitControl = { false },
	logicUnitBuild = { false },
	pvp = { true },
	ghostBlocks = { false },
	derelictRepair = { false },
	reactorExplosions = { false },
	lighting = { true },
	solarMultiplier = { 3 },
	unitCostMultiplier = { 0.5 },
	coreIncinerates = { true },
	cleanupDeadTeams = { false },
	allowEnvironmentDeconstruct = { true },
	placeRangeCheck = { true },
}
-- What a team may have of its own.
local OWN: { [string]: { any } } = {
	cheat = { true, false },
	infiniteResources = { true, false },
	unitDamageMultiplier = { 0.4, 3 },
	unitHealthMultiplier = { 0.5, 2 },
	unitCrashDamageMultiplier = { 3 },
	unitBuildSpeedMultiplier = { 4 },
	unitMineSpeedMultiplier = { 3 },
	blockHealthMultiplier = { 0.5, 2 },
	blockDamageMultiplier = { 0.4, 3 },
	buildSpeedMultiplier = { 5 },
	extraCoreBuildRadius = { 80 },
	rtsAi = { true },
	fillItems = { true },
}

--#endregion
--#region processors

-- `l` is what a processor is linked to, one after another, and `@unit` whom it has bound, in turn.
local EACH = "getlink l i\nop add i i 1\nop mod i i @links\n"
local KINDS_BOUND =
	words("dagger nova mace atrax flare horizon mono poly mega risso retusa stell merui elude zenith quad")
local function drives(): string
	local out = { `ubind @{pick(KINDS_BOUND)}`, "op add a a 7", "op cos x a 0", "op sin y a 0" }
	table.insert(out, `op mul x x {math.random(3, 14)}`)
	table.insert(out, `op mul y y {math.random(3, 14)}`)
	table.insert(out, "op add x x @thisx")
	table.insert(out, "op add y y @thisy")
	local does = {
		"ucontrol move x y 0 0 0",
		"ucontrol approach x y 4 0 0",
		"ucontrol pathfind x y 0 0 0",
		"ucontrol autoPathfind 0 0 0 0 0",
		"ucontrol idle 0 0 0 0 0",
		"ucontrol stop 0 0 0 0 0",
		"ucontrol boost r 0 0 0 0\nop mod r @second 2",
		"ucontrol target x y 1 0 0",
		"uradar enemy any any distance 0 1 e\nucontrol targetp e 1 0 0 0",
		"uradar enemy ground any health 0 0 e\nsensor ex e @x\nsensor ey e @y\nucontrol approach ex ey 6 0 0\nucontrol targetp e 1 0 0 0",
		"uradar ally any any maxHealth 0 1 e\nsensor ex e @x\nsensor ey e @y\nucontrol move ex ey 0 0 0",
		"ulocate building core false @copper cx cy found b\nucontrol itemDrop b 10 0 0 0",
		"ulocate building core false @copper cx cy found b\nucontrol approach cx cy 3 0 0\nucontrol itemTake b @lead 8 0 0",
		"ulocate ore core true @copper ox oy found b\nucontrol mine ox oy 0 0 0",
		"ulocate building turret true @copper tx ty found b\nucontrol approach tx ty 9 0 0\nucontrol target tx ty found 0 0",
		"ulocate spawn core true @copper tx ty found b\nucontrol within tx ty 20 w 0",
		"ulocate damaged core true @copper tx ty found b\nucontrol move tx ty 0 0 0",
		"ucontrol payTake 1 0 0 0 0",
		"ucontrol payTake 0 0 0 0 0",
		"ucontrol payDrop 0 0 0 0 0",
		"ucontrol payEnter 0 0 0 0 0",
		"ucontrol flag a 0 0 0 0\nsensor f @unit @flag",
		`ucontrol build x y @{pick(words("copper-wall conveyor duo mender beryllium-wall"))} 1 0`,
		"ucontrol deconstruct x y 0 0 0",
		"ucontrol getBlock x y t b f",
		"ucontrol unbind 0 0 0 0 0",
	}
	for _ = 1, math.random(4) do
		table.insert(out, pick(does))
	end
	return table.concat(out, "\n")
end
local AIMS = {
	EACH
		.. "op rand r 40 0\nop sub x @thisx 20\nop add x x r\nop rand r 40 0\nop sub y @thisy 20\nop add y y r\ncontrol shoot l x y 1 0",
	EACH .. "radar enemy any any distance l 1 u\ncontrol shootp l u 1 0 0",
	EACH .. "radar enemy ground any armor l 0 u\nsensor h u @health\nop greaterThan s h 100\ncontrol shootp l u s 0 0",
	EACH .. "radar enemy flying any shield l 1 u\ncontrol shootp l u 1 0 0\nwait 0.2",
	EACH .. "op mod r @second 2\ncontrol enabled l r 0 0 0",
	EACH .. "sensor a l @ammo\nsensor b l @shootX\nsensor c l @rotation\ncontrol shoot l b c 0 0",
}
-- What only a world processor may do. `S` is the map's size.
local WORLDS = {
	"op rand x S 0\nop rand y S 0\nspawn @{unit} x y 90 @{team} u\nstatus false {status} u 4\nwait 0.6",
	"fetch unit u @{team} i 0\nfetch unitCount n @{team} 0 0\nop add i i 1\nop mod i i n\nstatus false {status} u 2\nsetprop @health u 200\nwait 0.1",
	"fetch unit u @{team} i 0\nfetch unitCount n @{team} 0 0\nop add i i 1\nop mod i i n\nsetprop @shield u 90\nsetprop @rotation u i\nsetprop @flag u i\nwait 0.1",
	"fetch unit u @{team} i 0\nfetch unitCount n @{team} 0 0\nop add i i 1\nop mod i i n\nop rand x S 0\nsetprop @x u x\nsetprop @velocityY u 3\nwait 0.3",
	"fetch unit u @{team} i 0\nfetch unitCount n @{team} 0 0\nop add i i 1\nop mod i i n\nsetprop @team u @{team2}\nwait 0.4",
	"fetch unit u @{team} i 0\nfetch unitCount n @{team} 0 0\nop add i i 1\nop mod i i n\nsetprop @speed u 2\nsetprop @armor u 9\nsetprop @payloadType u @router\nwait 0.4",
	"op rand x S 0\nop rand y S 0\nexplosion @{team} x y 5 120 true true false false\nwait 0.4",
	"op rand x S 0\nop rand y S 0\nop rand k 9 0\nbullet b @{shoots} 0 x y k @{team} null -1 1 1 -1 -1\nwait 0.1",
	"op rand x S 0\nop rand y S 0\nsetblock block @stone-wall x y @derelict 0\nwait 0.1\nsetblock block @air x y @derelict 0\nwait 0.1",
	"op rand x S 0\nop rand y S 0\nsetblock floor @deep-water x y @derelict 0\nwait 0.05",
	"op rand x S 0\nop rand y S 0\nsetblock block @{block} x y @{team} 1\nwait 0.2",
	"setrule unitDamage 3 @{team} 0 0 0\nwait 0.7\nsetrule unitDamage 0.5 @{team} 0 0 0\nwait 0.7",
	"setrule unitHealth 3 @{team} 0 0 0\nwait 0.7\nsetrule unitHealth 0.5 @{team} 0 0 0\nwait 0.7",
	"setrule blockHealth 3 @{team} 0 0 0\nsetrule dragMultiplier 3 0 0 0 0\nwait 1\nsetrule blockHealth 0.5 @{team} 0 0 0\nsetrule dragMultiplier 0.5 0 0 0 0\nwait 1",
	"setrule attackMode 1 0 0 0 0\nwait 1\nsetrule attackMode 0 0 0 0 0\nwait 1",
	"setrule mapArea 0 4 4 30 30\nwait 1.2\nsetrule mapArea 0 0 0 S S\nwait 1",
	"setrule unitCap 3 0 0 0 0\nsetrule ban @dagger 0 0 0 0\nwait 1\nsetrule unitCap 40 0 0 0 0\nsetrule unban @dagger 0 0 0 0\nwait 1",
	"op rand x S 0\nop rand y S 0\nquery circle unit @{team} x y 9 9\nsensor n result @health\nwait 0.1",
	"op rand x S 0\nop rand y S 0\nspawnwave x y false\nwait 2",
	"setrule currentWaveTime 0.5 0 0 0 0\nsetrule waveTimer 1 0 0 0 0\nwait 1.5",
	"weatherset @{weather} true\nwait 2\nweatherset @{weather} false\nwait 1",
}

local function world(size: number, teams: { string }): string
	local code = string.gsub(pick(WORLDS), "S", tostring(size))
	code = string.gsub(code, "{(%w+)}", function(what: string): string
		if what == "unit" then
			return pick(KINDS[pick(words("ground air legs large help"))])
		elseif what == "team" or what == "team2" then
			return pick(teams)
		elseif what == "status" then
			return "@status-" .. pick(STATUSES)
		elseif what == "shoots" then
			return pick(words("dagger zenith fortress toxopid stell horizon quasar"))
		elseif what == "weather" then
			return pick(words("rain snowing sandstorm sporestorm"))
		end
		return pick(words("copper-wall duo router thorium-wall scrap-wall"))
	end)
	return code
end

--#endregion
--#region one fight

type Theme = {
	size: { number },
	teams: { number },
	units: { number },
	-- which KINDS
	kinds: { string },
	-- of 1, how much of the map is wet, and cliffs
	wet: number,
	cliffs: number,
	turrets: { number },
	orders: number,
	ticks: number,
	waves: boolean?,
	-- whose units an AI has
	attack: number?,
	processors: number?,
	worlds: number?,
	changes: number?,
	players: boolean?,
	-- all the units near one another
	crowded: boolean?,
}
local ALL = words("ground ground large legs legs huge air air great help carry ships fleet")
local THEMES: { [string]: Theme } = {
	-- a few of everything, close to one another
	brawl = {
		size = { 40, 60 },
		teams = { 2, 4 },
		units = { 12, 30 },
		kinds = ALL,
		wet = 0.15,
		cliffs = 0.05,
		turrets = { 0, 6 },
		orders = 10,
		ticks = 300,
	},
	-- so many teams that whom to look for is asked of the squares (Squares.luau)
	teams = {
		size = { 60, 90 },
		teams = { 5, 9 },
		units = { 40, 80 },
		kinds = ALL,
		wet = 0.12,
		cliffs = 0.05,
		turrets = { 6, 16 },
		orders = 12,
		ticks = 300,
	},
	-- who push each other all the time
	crowd = {
		size = { 50, 60 },
		teams = { 2, 6 },
		units = { 90, 180 },
		kinds = words("ground ground ground legs air help large"),
		wet = 0.08,
		cliffs = 0.04,
		turrets = { 0, 8 },
		orders = 14,
		ticks = 240,
		crowded = true,
	},
	-- ways: around cliffs, over water, with legs, ships and hover
	ways = {
		size = { 70, 120 },
		teams = { 2, 3 },
		units = { 16, 40 },
		kinds = words("ground legs ships ground large legs fleet carry huge"),
		wet = 0.35,
		cliffs = 0.16,
		turrets = { 0, 5 },
		orders = 26,
		ticks = 600,
	},
	-- an AI's units after a core
	sieges = {
		size = { 60, 90 },
		teams = { 2, 3 },
		units = { 16, 40 },
		kinds = words("ground ground legs air large ships help great"),
		wet = 0.2,
		cliffs = 0.12,
		turrets = { 5, 14 },
		orders = 6,
		ticks = 500,
		attack = 1,
	},
	turrets = {
		size = { 44, 60 },
		teams = { 2, 3 },
		units = { 14, 36 },
		kinds = words("ground air legs ground air large great ships"),
		wet = 0.08,
		cliffs = 0.04,
		turrets = { 14, 30 },
		orders = 8,
		ticks = 400,
		attack = 0.5,
	},
	waves = {
		size = { 60, 90 },
		teams = { 2, 2 },
		units = { 4, 12 },
		kinds = words("ground help air legs"),
		wet = 0.15,
		cliffs = 0.1,
		turrets = { 8, 18 },
		orders = 4,
		ticks = 700,
		waves = true,
	},
	helpers = {
		size = { 44, 60 },
		teams = { 2, 2 },
		units = { 10, 24 },
		kinds = words("help help carry help ground ships"),
		wet = 0.1,
		cliffs = 0.05,
		turrets = { 1, 5 },
		orders = 24,
		ticks = 500,
	},
	logic = {
		size = { 44, 60 },
		teams = { 2, 3 },
		units = { 14, 30 },
		kinds = words("ground air help legs ships carry"),
		wet = 0.12,
		cliffs = 0.05,
		turrets = { 4, 10 },
		orders = 6,
		ticks = 400,
		processors = 7,
	},
	worlds = {
		size = { 44, 60 },
		teams = { 2, 6 },
		units = { 10, 30 },
		kinds = ALL,
		wet = 0.12,
		cliffs = 0.05,
		turrets = { 3, 10 },
		orders = 6,
		ticks = 400,
		worlds = 6,
		processors = 2,
	},
	changes = {
		size = { 44, 70 },
		teams = { 2, 6 },
		units = { 16, 40 },
		kinds = ALL,
		wet = 0.12,
		cliffs = 0.06,
		turrets = { 4, 14 },
		orders = 10,
		ticks = 500,
		changes = 12,
		attack = 0.3,
	},
	plays = {
		size = { 44, 60 },
		teams = { 2, 3 },
		units = { 10, 26 },
		kinds = words("ground air help legs carry ships large"),
		wet = 0.1,
		cliffs = 0.05,
		turrets = { 3, 9 },
		orders = 8,
		ticks = 400,
		players = true,
	},
}

local function range(of: { number }): number
	return math.random(of[1], of[2])
end

local function make(themeName: string, seed: number, times: number): Object
	math.randomseed(seed * 7919 + #themeName * 131 + string.byte(themeName, 1))
	for _ = 1, 10 do
		local _ = math.random()
	end
	local theme = THEMES[themeName]
	local size = range(theme.size)
	local ticks = theme.ticks * times
	local tiles: { Object }, list: { Object }, units: { Object }, actions: { Object } = {}, {}, {}, {}
	local used: { [number]: boolean } = {}
	local waters: { { number } } = {}

	-- the teams, each with a place of its own, and a core for most
	local teams: { string } = {}
	for i = 1, range(theme.teams) do
		-- beyond those with names, by number
		teams[i] = if TEAMS[i] and TEAMS[i] ~= "derelict" then TEAMS[i] else `team#{i * 9}`
	end
	local home: { [string]: { number } } = {}
	local turn = math.random() * 2 * math.pi
	for i, team in teams do
		local angle = turn + i / #teams * 2 * math.pi
		local far = size * (if theme.crowded then 0.22 else 0.34)
		home[team] = {
			math.floor(size / 2 + math.cos(angle) * far),
			math.floor(size / 2 + math.sin(angle) * far),
		}
	end

	-- the ground
	local function patch(floor: string?, block: string?, overlay: string?): (number, number)
		local w, h = math.random(2, math.max(3, size // 7)), math.random(2, math.max(3, size // 7))
		if block then
			-- rather a cliff than a block of rock
			if chance(0.5) then
				w = math.random(1, 2)
			else
				h = math.random(1, 2)
			end
		end
		local x, y = math.random(0, size - w - 1), math.random(0, size - h - 1)
		table.insert(tiles, {
			x = x,
			y = y,
			x2 = x + w - 1,
			y2 = y + h - 1,
			floor = floor,
			block = block,
			overlay = overlay,
		})
		if block then
			for dy = 0, h - 1 do
				for dx = 0, w - 1 do
					used[(y + dy) * size + x + dx] = true
				end
			end
		end
		return x + w // 2, y + h // 2
	end
	local covered = 0
	local whole = math.max(2, size // 7) / 2 + 1
	while covered < theme.wet * size * size do
		local x, y = patch(pick(WET))
		table.insert(waters, { x, y })
		covered += whole * whole
	end
	for _ = 1, math.random(2, 6) do
		patch(pick(GROUND))
	end
	for _ = 1, math.random(2, 6) do
		patch(nil, nil, pick(ORES))
	end
	covered = 0
	local function clear(x: number, y: number, s: number): boolean
		if x < 1 or y < 1 or x + s >= size or y + s >= size then
			return false
		end
		for dy = 0, s - 1 do
			for dx = 0, s - 1 do
				if used[(y + dy) * size + x + dx] then
					return false
				end
			end
		end
		return true
	end
	local function put(name: string, x: number, y: number, team: string?): Object?
		local s = blocks[name].size
		if not clear(x, y, s) then
			return nil
		end
		for dy = 0, s - 1 do
			for dx = 0, s - 1 do
				used[(y + dy) * size + x + dx] = true
			end
		end
		local offset = (s - 1) // 2
		local record: Object = { block = name, x = x + offset, y = y + offset, team = team }
		if blocks[name].rotate then
			record.rotation = math.random(0, 3)
		end
		-- on ground that bears it
		table.insert(tiles, { x = x, y = y, x2 = x + s - 1, y2 = y + s - 1, floor = "stone" })
		table.insert(list, record)
		return record
	end
	local cores: { Object } = {}
	for i, team in teams do
		if i <= 2 or chance(0.75) then
			local at = home[team]
			local core =
				put(pick(words("core-shard core-foundation core-shard core-bastion core-nucleus")), at[1], at[2], team)
			if core then
				local items: Object = {}
				for _, item in ITEMS do
					if chance(0.8) then
						items[item] = math.random(0, 3000)
					end
				end
				table.insert(cores, { team = team, items = items })
			end
		end
	end
	while covered < theme.cliffs * size * size do
		patch(nil, pick(CLIFFS))
		covered += whole * 1.5
	end
	if chance(0.3) then
		for _ = 1, 12 do
			local x, y = math.random(1, size - 2), math.random(1, size - 2)
			if clear(x, y, 1) then
				used[y * size + x] = true
				table.insert(tiles, { x = x, y = y, block = pick(PROPS) })
			end
		end
	end

	-- what stands
	local function place(name: string, team: string): Object?
		local at = home[team] or home[pick(teams)]
		local reach = size // 4
		for _ = 1, 12 do
			local record = put(name, at[1] + math.random(-reach, reach), at[2] + math.random(-reach, reach), team)
			if record then
				if chance(0.1) then
					record.health = math.max(1, math.floor(blocks[name].health * math.random()))
				end
				return record
			end
		end
		return nil
	end
	local turrets: { Object } = {}
	local function arm(record: Object)
		local name = record.block
		local block = blocks[name]
		local shots = AMMO[name]
		if shots and blocks[name].hasItems and not string.find(name, "sublimate") then
			-- in turn, as it shoots what it was given last
			record.ammo = {}
			for _ = 1, math.random(3) do
				table.insert(record.ammo, { pick(shots), math.random(1, 9) })
			end
		end
		local fits = {}
		for i, takes in block.liquidFilter or {} do
			if takes then
				table.insert(fits, LIQUIDS[i])
			end
		end
		if #fits > 0 and chance(0.8) then
			record.liquids = { [pick(fits)] = math.random(1, 10) / 10 * math.min(100, block.liquidCapacity or 10) }
		end
		if block.consPower and chance(0.85) then
			for _ = 1, 12 do
				local s = block.size
				local offset = (s - 1) // 2
				local x, y = record.x - offset + math.random(-1, s), record.y - offset + math.random(-1, s)
				if put("power-source", x, y, record.team) then
					break
				end
			end
		end
		table.insert(turrets, record)
	end
	for _ = 1, range(theme.turrets) do
		local record = place(pick(TURRETS), pick(teams))
		if record then
			arm(record)
			-- and more of it as it goes on
			if chance(0.5) and AMMO[record.block] and record.ammo then
				local s = blocks[record.block].size
				local offset = (s - 1) // 2
				local source = put("item-source", record.x - offset + s, record.y - offset, record.team)
				if source then
					source.config = { item = pick(AMMO[record.block]) }
				end
			elseif chance(0.6) then
				local s = blocks[record.block].size
				local offset = (s - 1) // 2
				local source = put("liquid-source", record.x - offset - 1, record.y - offset, record.team)
				if source then
					source.config = { liquid = pick(words("water cryofluid water hydrogen slag oil ozone cyanogen")) }
				end
			end
			if
				string.find(record.block, "lustre")
				or string.find(record.block, "malign")
				or string.find(record.block, "smite")
			then
				local s = blocks[record.block].size
				local offset = (s - 1) // 2
				for i = 0, s - 1 do
					put("heat-source", record.x - offset + i, record.y - offset - 1, record.team)
				end
			end
		end
	end
	for _ = 1, math.random(6, 24) do
		place(pick(WALLS), pick(teams))
	end
	for _ = 1, math.random(1, 7) do
		local record = place(pick(HELPERS), pick(teams))
		if record and blocks[record.block].consPower then
			put("power-source", record.x + blocks[record.block].size, record.y, record.team)
		end
	end
	for _ = 1, math.random(1, 7) do
		place(pick(THINGS), if chance(0.1) then "derelict" else pick(teams))
	end
	local processors: { Object } = {}
	for _ = 1, theme.processors or 0 do
		local record = place(pick(words("micro-processor logic-processor hyper-processor")), pick(teams))
		if record then
			record.config = { code = if chance(0.6) then drives() else pick(AIMS) }
			if record.block == "hyper-processor" then
				record.liquids = { cryofluid = 60 }
			end
			table.insert(processors, record)
		end
	end
	for _ = 1, theme.worlds or 0 do
		local record = place("world-processor", teams[1])
		if record then
			record.config = { code = if chance(0.75) then world(size, teams) else drives() }
			table.insert(processors, record)
		end
	end
	for _, record in processors do
		for _ = 1, 14 do
			local other = if #turrets > 0 and chance(0.8) then pick(turrets) else pick(list)
			if other ~= record and other.team == record.team then
				table.insert(actions, {
					tick = math.random(1, 3),
					["do"] = "config",
					x = record.x,
					y = record.y,
					config = { pos = { other.x, other.y } },
					ifThere = true,
				})
			end
		end
	end

	-- who fights
	local groups: { [string]: { number } } = {}
	local count = range(theme.units)
	local function add(kind: string, team: string, x: number, y: number)
		local unit: Object = {
			type = pick(KINDS[kind]),
			team = team,
			x = x,
			y = y,
			rotation = math.random(0, 359),
		}
		if chance(0.2) then
			unit.health = math.random(5, 200)
		end
		if chance(0.12) then
			unit.shield = math.random(5, 400)
		end
		if chance(0.2) then
			unit.status = {}
			for _ = 1, math.random(2) do
				unit.status[pick(STATUSES)] = math.random(20, 400)
			end
		end
		if kind == "carry" and chance(0.6) then
			unit.payload = {}
			for _ = 1, math.random(2) do
				table.insert(
					unit.payload,
					if chance(0.5)
						then { unit = pick(words("dagger nova flare crawler")) }
						else { block = pick(words("copper-wall duo router battery container")) }
				)
			end
		end
		if chance(0.1) then
			unit.items = { [pick(ITEMS)] = math.random(1, 10) }
		end
		if kind == "help" and chance(0.4) then
			unit.plans = {}
			for _ = 1, math.random(4) do
				table.insert(
					unit.plans,
					if chance(0.25) and #list > 0
						then (function(): Object
							local old = pick(list)
							return { x = old.x, y = old.y, breaking = true }
						end)()
						else {
							block = pick(
								words("copper-wall duo mender conveyor beryllium-wall titanium-wall-large router")
							),
							x = math.floor(near(x, 9, size)),
							y = math.floor(near(y, 9, size)),
							rotation = math.random(0, 3),
						}
				)
			end
		end
		table.insert(units, unit)
		groups[team] = groups[team] or {}
		table.insert(groups[team], #units - 1)
	end
	while #units < count do
		local kind, team = pick(theme.kinds), pick(teams)
		local at: { number } = home[team]
		if (kind == "ships" or kind == "fleet") and #waters > 0 then
			at = pick(waters)
		elseif chance(0.25) then
			at = { math.random(2, size - 3), math.random(2, size - 3) }
		end
		-- some come in groups of one kind
		local many = if kind == "huge"
				or kind == "fleet"
				or kind == "great"
				or kind == "large"
			then 1
			else math.random(1, 6)
		local reach = if theme.crowded then 5 else 8
		for _ = 1, many do
			add(kind, team, near(at[1], reach, size), near(at[2], reach, size))
		end
	end

	local scenario: Object = {
		about = `Made up: {themeName}, seed {seed}.`,
		map = { width = size, height = size, floor = pick(words("stone sand-floor basalt grass")), tiles = tiles },
		rules = { waves = false, canGameOver = false, allowEditWorldProcessors = true },
		seed = seed,
		blocks = list,
		cores = cores,
		units = units,
		actions = actions,
		ticks = ticks,
		sample = ticks // 20,
		metrics = {
			"unitList",
			"bulletList",
			"statuses",
			"builds",
			"cores",
			"fires",
			"puddles",
			"plans",
			"players",
			"refused",
			"enemies",
			"wave",
			"lastId",
			"rand",
		},
	}
	local rules = scenario.rules
	for _, rule in sorted(RULES) do
		if chance(0.07) then
			rules[rule] = pick(RULES[rule])
		end
	end
	if chance(0.35) then
		rules.teams = {}
		for _ = 1, math.random(2) do
			local rule = pick({
				"cheat",
				"unitDamageMultiplier",
				"unitHealthMultiplier",
				"blockHealthMultiplier",
				"blockDamageMultiplier",
				"rtsAi",
				"infiniteResources",
				"fillItems",
			})
			rules.teams[pick(teams)] = { [rule] = OWN[rule][1] }
		end
	end
	if theme.attack and chance(theme.attack) then
		-- crux' units go by themselves, and all teams' but the player's
		rules.attackMode = true
	end
	if theme.waves then
		rules.waves, rules.waveTimer = true, chance(0.8)
		rules.waveSpacing, rules.initialWaveSpacing = math.random(90, 300), math.random(10, 120)
		rules.waitEnemies = chance(0.15)
		rules.wavesSpawnAtCores = chance(0.3)
		rules.attackMode = chance(0.4) or nil
		rules.dropZoneRadius = pick({ 0, 60, 300 })
		rules.airUseSpawns = chance(0.3)
		if chance(0.35) then
			rules.spawns =
				{ difficulty = math.random(1, 10) / 10, seed = seed, attack = chance(0.3), naval = chance(0.2) }
		elseif chance(0.25) then
			rules.spawns = "default"
		else
			rules.spawns = {}
			for _ = 1, math.random(3, 8) do
				table.insert(rules.spawns, {
					type = pick(KINDS[pick(words("ground ground air legs large great ships"))]),
					["end"] = if chance(0.3) then math.random(3, 60) else nil,
					begin = math.random(0, 6),
					spacing = math.random(1, 3),
					unitScaling = pick({ 0.5, 1, 3 }),
					max = math.random(2, 9),
					unitAmount = math.random(1, 4),
					shields = if chance(0.4) then math.random(10, 200) else nil,
					shieldScaling = if chance(0.4) then math.random(5, 30) else nil,
					effect = if chance(0.45)
						then { status = pick(words("boss boss overdrive shielded wet burning")) }
						else nil,
				})
			end
		end
		for _ = 1, math.random(1, 3) do
			table.insert(tiles, { x = math.random(3, size - 4), y = math.random(3, size - 4), overlay = "spawn" })
		end
		if chance(0.6) then
			table.insert(actions, { tick = 1, ["do"] = "wave", wave = math.random(2, 45) })
		end
		for _ = 1, math.random(0, 3) do
			table.insert(actions, { tick = math.random(5, ticks - 5), ["do"] = "runWave" })
		end
		if chance(0.5) then
			table.insert(
				actions,
				{ tick = math.random(5, ticks - 5), ["do"] = "countdown", ticks = math.random(0, 200) }
			)
		end
		if chance(0.5) then
			-- what a sector that was left alone in a war comes to
			local amount = math.random(1, 10) / 10
			table.insert(actions, { tick = math.random(5, ticks - 5), ["do"] = "sectorDamage", amount = amount })
		end
	end
	if chance(0.2) then
		scenario.step = math.random(2, 4)
	elseif chance(0.25) then
		scenario.step = {}
		for i = 1, math.random(3, 9) do
			scenario.step[i] = if chance(0.6) then 1 else math.random(2, 4)
		end
	end
	if chance(0.15) then
		scenario.clock = pick({ 1048576, 5000001, 16777066, 20000001, 33554300 })
	end
	if chance(0.12) then
		-- what the air of a planet does to them
		rules.weather = { { weather = pick(words("rain snowing sandstorm sporestorm fog")), always = true } }
	end

	-- what they are told, by the ones who play
	local function group(team: string): { number }
		local all, out = groups[team] or {}, {}
		if #all == 0 then
			return out
		end
		local many = if chance(0.4) then #all else math.random(1, math.min(#all, 12))
		local from = math.random(#all)
		for i = 0, many - 1 do
			table.insert(out, all[(from + i - 1) % #all + 1])
		end
		return out
	end
	for _ = 1, math.random(theme.orders // 2, theme.orders) * times do
		local team = pick(teams)
		local who = group(team)
		if #who == 0 then
			continue
		end
		local order: Object = { tick = math.random(1, ticks - 10), ["do"] = "order", team = team, units = who }
		local what = math.random(10)
		if what <= 5 then
			order.moveTo = { near(size / 2, size / 2, size), near(size / 2, size / 2, size) }
			order.queue = chance(0.3) or nil
			if chance(0.3) then
				order.stance = { pick(words("patrol pursuetarget holdfire")) }
			end
		elseif what <= 7 then
			order.attack = math.random(0, #units - 1)
			order.queue = chance(0.2) or nil
		elseif what == 8 then
			order.stance = { pick(STANCES), chance(0.3) and pick(STANCES) or nil }
			order.off = chance(0.25) or nil
		else
			order.command = pick(COMMANDS)
			if chance(0.5) then
				order.moveTo = { near(size / 2, size / 2, size), near(size / 2, size / 2, size) }
			end
			if order.command == "mine" and chance(0.7) then
				order.stance = { pick(words("mineauto item-copper item-lead item-sand item-titanium item-beryllium")) }
			end
		end
		table.insert(actions, order)
		if chance(0.4) and order.moveTo then
			-- and then there, and there
			for _ = 1, math.random(3) do
				table.insert(actions, {
					tick = order.tick,
					["do"] = "order",
					team = team,
					units = who,
					moveTo = { near(size / 2, size / 2, size), near(size / 2, size / 2, size) },
					queue = true,
				})
			end
		end
	end

	-- what befalls them
	for _ = 1, math.random(2, 12) * times do
		local tick, what = math.random(5, ticks - 5), math.random(13)
		local x, y = near(size / 2, size / 2, size), near(size / 2, size / 2, size)
		local record = pick(list)
		if what == 1 then
			table.insert(actions, {
				tick = tick,
				["do"] = "areaDamage",
				x = x,
				y = y,
				radius = math.random(2, 9),
				amount = math.random(20, 900),
				team = if chance(0.7) then pick(teams) else nil,
			})
		elseif what == 2 then
			table.insert(actions, {
				tick = tick,
				["do"] = "spawn",
				type = pick(KINDS[pick(theme.kinds)]),
				team = pick(teams),
				x = x,
				y = y,
				rotation = math.random(0, 359),
			})
		elseif what == 3 then
			table.insert(actions, { tick = tick, ["do"] = "killUnit", unit = math.random(0, #units - 1) })
		elseif what == 4 then
			table.insert(actions, {
				tick = tick,
				["do"] = "unit",
				unit = math.random(0, #units - 1),
				status = { [pick(STATUSES)] = math.random(10, 300) },
			})
		elseif what == 5 then
			table.insert(actions, { tick = tick, ["do"] = "kill", x = record.x, y = record.y, ifThere = true })
		elseif what == 6 then
			table.insert(actions, { tick = tick, ["do"] = "remove", x = record.x, y = record.y, ifThere = true })
		elseif what == 7 then
			local cx, cy = math.random(2, size - 4), math.random(2, size - 4)
			if clear(cx, cy, 1) then
				-- a way is shut, and it may be open again
				table.insert(actions, {
					tick = tick,
					["do"] = "place",
					block = pick(words("thorium-wall copper-wall scrap-wall")),
					team = pick(teams),
					x = cx,
					y = cy,
				})
				used[cy * size + cx] = true
				table.insert(list, { block = "copper-wall", x = cx, y = cy, late = true })
			end
		elseif what == 8 then
			table.insert(actions, {
				tick = tick,
				["do"] = "lightning",
				team = pick(teams),
				x = x,
				y = y,
				amount = math.random(5, 40),
				rotation = math.random(0, 359),
				length = math.random(5, 25),
			})
		elseif what == 9 then
			table.insert(
				actions,
				{ tick = tick, ["do"] = "damageUnit", unit = math.random(0, #units - 1), amount = math.random(5, 900) }
			)
		elseif what == 10 then
			table.insert(actions, {
				tick = tick,
				["do"] = "puddle",
				x = math.floor(x),
				y = math.floor(y),
				liquid = pick(LIQUIDS),
				amount = math.random(20, 70),
			})
		elseif what == 11 then
			table.insert(actions, {
				tick = tick,
				["do"] = "bullet",
				bullet = math.random(0, 201),
				team = pick(teams),
				x = x,
				y = y,
				rotation = math.random(0, 359),
			})
		elseif what == 12 then
			table.insert(actions, {
				tick = tick,
				["do"] = "prop",
				x = record.x,
				y = record.y,
				ifThere = true,
				what = "team",
				value = { team = pick(teams) },
			})
		elseif #turrets > 0 then
			local turret = pick(turrets)
			if AMMO[turret.block] and turret.ammo then
				table.insert(actions, {
					tick = tick,
					["do"] = "build",
					x = turret.x,
					y = turret.y,
					ifThere = true,
					ammo = { [pick(AMMO[turret.block])] = 1 },
				})
			end
		end
	end
	if chance(0.06) then
		table.insert(actions, { tick = math.random(30, ticks - 10), ["do"] = "killUnits", team = pick(teams) })
	end

	-- rules that change
	local function changed(): Object
		local rulesThen: Object = {}
		if theme.waves or chance(0.2) then
			local what = math.random(6)
			if what == 1 then
				rulesThen.waveTimer = chance(0.6)
			elseif what == 2 then
				rulesThen.waveSpacing = math.random(20, 400)
			elseif what == 3 then
				rulesThen.waitEnemies = chance(0.5)
			elseif what == 4 then
				rulesThen.waves = chance(0.7)
			elseif what == 5 then
				rulesThen.attackMode = chance(0.5)
			else
				rulesThen.dropZoneRadius = math.random(0, 300)
			end
		elseif chance(0.45) then
			local rule = pick(sorted(OWN))
			rulesThen.teams = { [pick(teams)] = { [rule] = pick(OWN[rule]) } }
		else
			local rule = pick(sorted(RULES))
			if rule == "fog" or rule == "cleanupDeadTeams" then
				-- a unit's death throws in Java where fog begins in a game that began without
				rule = "unitCap"
			end
			local value = pick(RULES[rule])
			rulesThen[rule] = if type(value) == "boolean" then chance(0.6) else value
		end
		return rulesThen
	end
	for _ = 1, if theme.changes then math.random(4, theme.changes) elseif chance(0.3) then math.random(4) else 0 do
		table.insert(actions, { tick = math.random(5, ticks - 5), ["do"] = "rules", rules = changed() })
	end

	-- those who play in it
	local reload = if chance(0.25) then math.random(40, ticks - 30) else nil
	if theme.players or chance(0.2) then
		local last = if reload then reload - 1 else ticks - 5
		for p = 0, math.random(0, 2) do
			local team = pick(teams)
			local own = groups[team] or {}
			table.insert(actions, {
				tick = math.random(1, 20),
				["do"] = "player",
				team = team,
				unit = if #own > 0 and chance(0.6) then pick(own) else nil,
				p = p,
			})
		end
		local joins = {}
		for _, action in actions do
			if action["do"] == "player" then
				table.insert(joins, action)
			end
		end
		table.sort(joins, function(a, b)
			return if a.tick == b.tick then a.p < b.p else a.tick < b.tick
		end)
		for index, join in joins do
			join.p = nil
			local tick = join.tick
			while true do
				tick += math.random(10, 60)
				if tick > last then
					break
				end
				table.insert(actions, {
					tick = tick,
					["do"] = "player",
					player = index - 1,
					hold = {
						to = if chance(0.8)
							then { near(size / 2, size / 2, size), near(size / 2, size / 2, size) }
							else nil,
						aim = { near(size / 2, size / 2, size), near(size / 2, size / 2, size) },
						shoot = chance(0.6),
						boost = chance(0.2),
					},
				})
				if chance(0.15) then
					local mine = groups[join.team] or {}
					if #mine > 0 then
						table.insert(actions, {
							tick = tick,
							["do"] = "call",
							name = "unitControl",
							args = { { player = index - 1 }, { placed = pick(mine) } },
						})
					end
				elseif chance(0.1) then
					table.insert(
						actions,
						{ tick = tick, ["do"] = "call", name = "unitClear", args = { { player = index - 1 } } }
					)
				elseif chance(0.15) and #turrets > 0 then
					local turret = pick(turrets)
					table.insert(actions, {
						tick = tick,
						["do"] = "call",
						name = "unitControl",
						args = { { player = index - 1 }, { unitOf = { turret.x, turret.y } } },
						x = turret.x,
						y = turret.y,
						ifThere = true,
					})
				end
			end
		end
	end
	if reload then
		-- the units are others from then on
		local kept = {}
		for _, action in actions do
			local kind = action["do"]
			local names = kind == "order"
				or kind == "unit"
				or kind == "killUnit"
				or kind == "damageUnit"
				or kind == "player"
			if action.tick < reload or not (names or kind == "call") then
				table.insert(kept, action)
			end
		end
		actions = kept
		scenario.actions = actions
		table.insert(actions, { tick = reload, ["do"] = "reload" })
	end
	local placeOf: { [Object]: number } = {}
	for i, action in actions do
		placeOf[action] = i
	end
	table.sort(actions, function(a, b)
		return if a.tick == b.tick then placeOf[a] < placeOf[b] else a.tick < b.tick
	end)
	for i = #list, 1, -1 do
		if list[i].late then
			table.remove(list, i)
		end
	end

	-- what is held to Java
	local probe: Object = {}
	for _, record in list do
		local paths = table.clone(fields[record.block] or {})
		if string.find(record.block, "processor") == nil then
			table.insert(paths, "saved")
		end
		if #paths > 0 then
			probe[record.block] = paths
		end
	end
	for _, unit in entries("unit") do
		probe[unit.name] = words("saved vel.x vel.y isShooting speedMultiplier drownTime")
	end
	scenario.probe = probe
	return scenario
end

--#endregion

local themeName, first, count = process.args[1], tonumber(process.args[2]), tonumber(process.args[3])
if first == nil or count == nil or (themeName ~= "all" and THEMES[themeName] == nil) then
	print("usage: lune run tools/parity/fights <theme|all> <first seed> <how many> [times]")
	process.exit(2)
	error("unreachable")
end
fs.writeDir(OUT)
for _, name in sorted(THEMES) do
	if themeName == "all" or name == themeName then
		for seed = first, first + count - 1 do
			writing.write(
				`{OUT}/{if name == "turrets" or name == "logic" or name == "units" then `fight-{name}` else name}-{seed}.json`,
				make(name, seed, tonumber(process.args[4]) or 1)
			)
		end
	end
end
