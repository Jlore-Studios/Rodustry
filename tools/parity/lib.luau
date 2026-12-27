--!strict
-- Rodustry: original file (GPL-3.0).
-- The Luau side of the parity harness (docs/PLAN.md, M2; parity/README.md): runs a scenario in the port and compares
-- its digest with the one real Mindustry wrote (tools/parity/ParityRun.java, whose steps this follows one for one).
-- It reads no file, so a spec can run it.
--
-- A scenario that needs something the port doesn't have yet errors, and never passes silently. One another lane is
-- still porting says so ("pending" in its file), and judge() holds it to that: it must still fail, so a pending mark
-- can't outlive its reason.
local ContentType = require("../../src/core/ctype/ContentType")
local Events = require("../../src/core/arc/Events")
local EventType = require("../../src/core/game/EventType")
local FileSystem: any = require("../../src/core/java/FileSystem")
local Files = require("../../src/api/Files")
local GameState: any = require("../../src/core/core/GameState")
local Gamemode: any = require("../../src/core/game/Gamemode")
local Host = require("../../src/api/Host")
local PathClock = require("../../src/core/ai/PathClock")
local Idle = require("../../src/core/entities/Idle")
local InputHandler: any = require("../../src/core/input/InputHandler")
local LAccess: any = require("../../src/core/logic/LAccess")
local Num = require("../../src/core/java/Num")
local Player: any = require("../../src/core/entities/Player")
local Point2 = require("../../src/core/arc/math/geom/Point2")
local Rules = require("../../src/core/game/Rules")
local Team = require("../../src/core/game/Team")
local Time = require("../../src/core/arc/util/Time")
local Vars = require("../../src/core/Vars")
local Vec2 = require("../../src/core/arc/math/geom/Vec2")
local digest = require("./digest")

local lib = {}

local NULL = digest.NULL

-- The bytes of one of Mindustry's own maps, by its place in core/assets/maps ("default/fork"): whoever runs the scenarios
-- gives this, where one names a map.
lib.mapFile = nil :: ((name: string) -> buffer)?

-- One of the game's other files, by its path in core/assets, or nil where there is none: a launch reads the parts that
-- enemy bases are built from. Without this it has none, and a map whose enemy builds errors.
lib.asset = nil :: ((path: string) -> buffer?)?

-- The save that Java wrote at a scenario's nth "reload", for the game to go on from here in place of its own. Nil where there is none.
lib.javaSave = nil :: ((name: string, nth: number) -> buffer?)?
local playing, reloads = "", 0

export type Object = { [string]: any }

export type Scenario = {
	about: string?,
	pending: string?,
	-- nil where a campaign begins on a sector's own
	map: ({ width: number, height: number, floor: string, tiles: { Object }? } | { file: string, mode: string? })?,
	rules: Object?,
	sector: Object?,
	seed: number?,
	blocks: { Object }?,
	cores: { Object }?,
	units: { Object }?,
	actions: { Object }?,
	ticks: number,
	sample: number,
	-- how many ticks each update is, 1 if nil
	step: (number | { number })?,
	clock: number?,
	metrics: { string },
	probe: digest.Probes?,
	tolerances: { [string]: Tolerance }?,
}

export type Tolerance = { abs: number?, rel: number? }

export type Sample = { [string]: any }

export type Digest = { scenario: string, samples: { Sample } }

local KEYS = {
	about = true,
	pending = true,
	map = true,
	rules = true,
	sector = true,
	seed = true,
	blocks = true,
	cores = true,
	units = true,
	actions = true,
	ticks = true,
	step = true,
	clock = true,
	sample = true,
	metrics = true,
	probe = true,
	tolerances = true,
}
local MAP_KEYS = { width = true, height = true, floor = true, tiles = true }
local FILE_KEYS = { file = true, mode = true }

local function allow(text: string): { [string]: boolean }
	local out = {}
	for word in string.gmatch(text, "%w+") do
		out[word] = true
	end
	return out
end

local CONTENTS = "items liquids ammo power health set"
local ORDERS = "health shield items status payload plans mine ai command stance moveTo attack set"
-- What each kind of record may hold: a key nothing reads is a mistake in the scenario.
local RECORD_KEYS = {
	tiles = allow("x y x2 y2 floor overlay block"),
	blocks = allow("block x y x2 y2 rotation team config " .. CONTENTS),
	cores = allow("team items"),
	units = allow("type team x y rotation " .. ORDERS),
}
local ACTION_KEYS: { [string]: { [string]: boolean } } = {
	place = allow("block x y x2 y2 rotation team config " .. CONTENTS),
	remove = allow("x y x2 y2"),
	tile = allow("x y x2 y2 floor overlay block"),
	config = allow("x y config"),
	build = allow("x y " .. CONTENTS),
	damage = allow("x y amount"),
	kill = allow("x y"),
	rotate = allow("x y rotation"),
	control = allow("x y what p1 p2 p3 p4"),
	prop = allow("x y what value"),
	tap = allow("x y on"),
	aim = allow("player x y shoot"),
	call = allow("name args x y"),
	spawn = allow("type team x y rotation " .. ORDERS),
	unit = allow("unit snap " .. ORDERS),
	player = allow("player team unit boosting plans leave hold"),
	order = allow("units team command stance off moveTo attack queue"),
	damageUnit = allow("unit amount"),
	killUnit = allow("unit"),
	rules = allow("rules"),
	runWave = {},
	wave = allow("wave"),
	countdown = allow("ticks"),
	sectorDamage = allow("amount"),
	killUnits = allow("team"),
	bullet = allow("bullet team x y rotation"),
	areaDamage = allow("team x y radius amount complete"),
	lightning = allow("team x y amount rotation length"),
	explosion = allow("x y flammability explosiveness power radius"),
	fire = allow("x y"),
	puddle = allow("x y liquid amount"),
	weather = allow("weather intensity duration"),
	travel = allow("preset planet id"),
	launch = allow("preset planet id resources"),
	destination = allow("preset planet id"),
	save = {},
	unlock = allow("content"),
	turn = {},
	reload = {},
}

-- The game the scenarios run in. It is in the port's globals only while one runs (Host.enter): other users of the port in
-- this process, the specs, have their own, or none.
local host: Host.Host? = nil

-- ParityRun.launch(): Mindustry's own start, once per process, unless a spec has loaded other content since.
local function enter(): Host.Host
	if host ~= nil and not host:isStale() then
		host:enter()
		return host
	end
	local files = FileSystem.current
	local before = files.resource
	files.resource = lib.asset or before
	local ok, launched: any = pcall(Host.launch)
	files.resource = before
	if not ok then
		error(launched, 0)
	end
	host = launched
	return launched
end

-- Checks a scenario's shape; errors naming the first thing wrong.
function lib.validate(name: string, scenario: Scenario)
	local map: Object = scenario.map or {}
	if
		type(scenario.map or scenario.sector) ~= "table"
		or type(scenario.ticks) ~= "number"
		or type(scenario.sample) ~= "number"
	then
		error(`{name}: needs map or sector, ticks and sample`, 0)
	end
	if scenario.ticks <= 0 or scenario.sample <= 0 then
		error(`{name}: ticks and sample must be positive`, 0)
	end
	local steps: any = scenario.step or 1
	for _, step in if type(steps) == "table" then steps else { steps } do
		if type(step) ~= "number" or step % 1 ~= 0 or step < 1 or step > Vars.maxDeltaServer then
			error(`{name}: a step is 1 to {Vars.maxDeltaServer} ticks`, 0)
		end
	end
	for key in scenario :: any do
		if not KEYS[key] then
			error(`{name}: unknown key "{key}"`, 0)
		end
	end
	for key in map do
		if not (if map.file then FILE_KEYS else MAP_KEYS)[key] then
			error(`{name}: unknown map key "{key}"`, 0)
		end
	end
	local function check(what: string, record: Object, allowed: { [string]: boolean })
		for key in record do
			if not allowed[key] then
				error(`{name}: unknown key "{key}" in {what}`, 0)
			end
		end
	end
	if scenario.sector then
		check("sector", scenario.sector, allow("preset planet id difficulty rules info"))
	end
	if map.file and (scenario.blocks or scenario.sector) then
		error(`{name}: a map's file brings its own blocks, and no sector`, 0)
	end
	for _, tile in map.tiles or {} do
		check("a tile", tile, RECORD_KEYS.tiles)
	end
	for _, list in { "blocks", "cores", "units" } do
		for _, record in (scenario :: any)[list] or {} do
			check(list, record, RECORD_KEYS[list])
		end
	end
	for _, action in scenario.actions or {} do
		local allowed = ACTION_KEYS[action["do"]]
		if allowed == nil then
			error(`{name}: no action "{action["do"]}"`, 0)
		end
		local rest = table.clone(action)
		rest.tick, rest["do"], rest.ifThere = nil, nil, nil
		check(`a "{action["do"]}" action`, rest, allowed)
	end
	for _, metric in scenario.metrics do
		if not digest.METRICS[metric] then
			error(`{name}: unknown metric "{metric}"`, 0)
		end
	end
end

--#region values

local function named(kind: any, what: string, name: string): any
	local found = Vars.content:getByName(kind, name)
	if found == nil then
		error(`no {what} {name}`, 0)
	end
	return found
end

local function blockOf(name: string): any
	return named(ContentType.block, "block", name)
end

local function item(name: string): any
	return named(ContentType.item, "item", name)
end

local function teamOf(name: string?): any
	for _, team in Team.all do
		if team.name == (name or "sharded") then
			return team
		end
	end
	return error(`no team {name}`, 0)
end

local function tileAt(x: number, y: number): any
	local tile = Vars.world:tile(x, y)
	if tile == nil then
		error(`no tile at {x},{y}`, 0)
	end
	return tile
end

local function buildAt(a: Object): any
	local build = tileAt(a.x or 0, a.y or 0).build
	if build == nil then
		error(`no building at {a.x},{a.y}`, 0)
	end
	return build
end

-- Java's asFloat() or asInt(), as the number asks: a float field takes the nearest 32-bit float, and an int past 2^24
-- (SpawnGroup.never) stays whole.
local function number(v: number): number
	return if v % 1 == 0 then v else Num.f32(v)
end

-- The scenario's units, in the order it made them, which "unit" in an action counts from 0.
local placed: { any } = {}
-- The players of the scenario's actions, in the order they joined.
local players: { any } = {}
-- What each of them holds down and points at, which their game would send. By place in `players`.
local held: { [number]: Object } = {}

-- ParityRun.value(): a config or a field's value.
local VALUES: { [string]: (any) -> any } = {
	item = item,
	block = blockOf,
	team = teamOf,
	float = Num.f32,
	liquid = function(v)
		return named(ContentType.liquid, "liquid", v)
	end,
	unit = function(v)
		return named(ContentType.unit, "unit type", v)
	end,
	command = function(v)
		return named(ContentType.unitCommand, "unit command", v)
	end,
	status = function(v)
		return named(ContentType.status, "status effect", v)
	end,
	planet = function(v)
		return named(ContentType.planet, "planet", v)
	end,
	sector = function(v)
		return named(ContentType.sector, "sector preset", v)
	end,
	code = function(v)
		local Seq = require("../../src/core/arc/struct/Seq")
		return (require :: any)("../../src/core/world/blocks/logic/LogicBlock").compress(v, Seq.new())
	end,
	build = function(v)
		return tileAt(v[1], v[2]).build
	end,
	tile = function(v)
		return tileAt(v[1], v[2])
	end,
	vec = function(v)
		return Vec2.new(v[1] * Vars.tilesize, v[2] * Vars.tilesize)
	end,
	placed = function(v)
		return placed[v + 1]
	end,
	player = function(v)
		return players[v + 1]
	end,
	-- Whom a player who takes a turret over controls.
	unitOf = function(v)
		local build = tileAt(v[1], v[2]).build
		return if build ~= nil
				and type(build.canControl) == "function"
				and build:canControl()
			then build:unit()
			else nil
	end,
	playerUnit = function(v)
		return players[v + 1].unit
	end,
	stance = function(v)
		return named(ContentType.unitStance, "unit stance", v)
	end,
	ids = function(v)
		local ids = {}
		for i, index in v do
			ids[i] = placed[index + 1].id
		end
		return ids
	end,
	positions = function(v)
		local packed = {}
		for i, p in v do
			packed[i] = Point2.pack(p[1], p[2])
		end
		return packed
	end,
	point = function(v)
		return Point2.new(v[1], v[2])
	end,
	pos = function(v)
		return Point2.pack(v[1], v[2])
	end,
	ints = function(v)
		return table.clone(v)
	end,
	-- The port's byte[] is a buffer (Block.BYTE_ARRAY).
	bytes = function(v)
		local bytes = buffer.create(#v)
		for i, byte in v do
			buffer.writei8(bytes, i - 1, byte)
		end
		return bytes
	end,
	-- A number for each item: SectorInfo's importRateCache.
	rates = function(v)
		local rates = table.create(Vars.content:items().size, 0)
		for name, rate in v do
			rates[Vars.content:item(name).id + 1] = Num.f32(number(rate))
		end
		return rates
	end,
	points = function(v)
		local points = {}
		for _, p in v do
			table.insert(points, Point2.new(p[1], p[2]))
		end
		return points
	end,
}

local function value(v: any): any
	if v == NULL then
		return nil
	elseif type(v) == "number" then
		return number(v)
	elseif type(v) ~= "table" then
		return v
	end
	local kind, inner = next(v)
	local read = VALUES[kind]
	if read == nil then
		error(`unknown kind of value "{kind}"`, 0)
	end
	return read(inner)
end

--#endregion
--#region rules and fields

local function setFields(target: any, what: string, values: Object?, skip: string?)
	for key, v in values or {} do
		if key == skip then
			continue
		end
		-- The port's name for a field that shares its own with a method, or that hides its parent's.
		if target[key .. "Field"] ~= nil or type(target[key]) == "function" then
			key ..= "Field"
		end
		-- An object's field may be null, which Luau can't tell from one the port lacks. A plain one never is.
		if type(v) ~= "table" and target[key] == nil then
			error(`{what} "{key}" is not ported yet`, 0)
		elseif type(v) ~= "table" and type(target[key]) ~= type(v) then
			error(`{what} "{key}" is a {type(target[key])}, not a {type(v)}`, 0)
		end
		target[key] = value(v)
	end
end

local function setRules(rules: any, values: Object?)
	for key, v in values or {} do
		if key == "teams" then
			for team, fields in v do
				setFields(rules.teams:get(teamOf(team)), "team rule", fields)
			end
		elseif key == "spawns" then
			local Seq = require("../../src/core/arc/struct/Seq")
			local SpawnGroup = (require :: any)("../../src/core/game/SpawnGroup")
			if v == "default" then
				rules.spawns = Vars.waves:get()
				continue
			elseif type(v) ~= "table" then
				error(`spawns: {v}`, 0)
			elseif v[1] == nil and next(v) ~= nil then
				local Rand = require("../../src/core/arc/math/Rand")
				local Waves = (require :: any)("../../src/core/game/Waves")
				local rand = Rand.new(v.seed or 1)
				rules.spawns = Waves.generate(
					number(v.difficulty or 0),
					rand,
					v.attack == true,
					v.airOnly == true,
					v.naval == true
				)
				continue
			end
			rules.spawns = Seq.new()
			for _, s in v do
				local group = SpawnGroup.new(named(ContentType.unit, "unit type", s.type))
				setFields(group, "SpawnGroup field", s, "type")
				rules.spawns:add(group)
			end
		elseif key == "weather" then
			local Seq = require("../../src/core/arc/struct/Seq")
			local WeatherEntry = require("../../src/core/type/Weather").WeatherEntry
			rules.weather = Seq.new()
			for _, w in v do
				local entry = WeatherEntry.new()
				entry.weather = named(ContentType.weather, "weather", w.weather)
				setFields(entry, "WeatherEntry field", w, "weather")
				rules.weather:add(entry)
			end
		elseif key == "loadout" then
			local ItemStack = require("../../src/core/type/ItemStack")
			local Seq = require("../../src/core/arc/struct/Seq")
			rules.loadout = Seq.new()
			for name, amount in v do
				rules.loadout:add(ItemStack.new(item(name), amount))
			end
		elseif key == "bannedBlocks" then
			for _, name in v do
				rules.bannedBlocks:add(blockOf(name))
			end
		elseif key == "bannedUnits" then
			for _, name in v do
				rules.bannedUnits:add(named(ContentType.unit, "unit type", name))
			end
		elseif key == "blockLimits" then
			for name, limit in v do
				rules.blockLimits:put(blockOf(name), limit)
			end
		else
			setFields(rules, "rule", { [key] = v })
		end
	end
end

--#endregion
--#region the world

-- Calls `place` for each origin of a placement: "x" and "y", or every step from there to "x2" and "y2".
local function eachPlace(p: Object, place: (number, number) -> ())
	local x, y = p.x or 0, p.y or 0
	local step = if p.block ~= nil and p.block ~= "air" then blockOf(p.block).size else 1
	for ty = y, p.y2 or y, step do
		for tx = x, p.x2 or x, step do
			place(tx, ty)
		end
	end
end

local function put(b: Object, x: number, y: number)
	tileAt(x, y):setBlock(blockOf(b.block), teamOf(b.team), b.rotation or 0)
end

local function addItems(build: any, items: Object?)
	-- By item id: JSON's order is lost, and Java's is the file's, so a scenario that depends on it isn't one.
	for _, it in Vars.content:items() do
		local amount = items and items[it.name]
		if amount then
			build.items:add(it, amount)
		end
	end
end

local function contents(build: any, b: Object)
	-- it writes to its fields below
	if build ~= nil then
		Idle.changed(build)
	end
	addItems(build, b.items)
	for _, liquid in Vars.content:liquids() do
		local amount = b.liquids and b.liquids[liquid.name]
		if amount then
			build.liquids:add(liquid, number(amount))
		end
	end
	-- By item id too, unless it's a list of { item, amount }: a turret shoots what it was given last.
	if b.ammo and b.ammo[1] then
		for _, one in b.ammo do
			for _ = 1, one[2] do
				build:handleItem(build, named(ContentType.item, "item", one[1]))
			end
		end
	else
		for _, it in Vars.content:items() do
			for _ = 1, b.ammo and b.ammo[it.name] or 0 do
				build:handleItem(build, it)
			end
		end
	end
	if b.power then
		build.power.status = number(b.power)
	end
	if b.health then
		build.health = number(b.health)
		Vars.indexer:notifyHurt(build)
	end
	setFields(build, "building field", b.set)
end

-- The rest of a placement: its config, then what it holds, then fields set outright.
local function fill(b: Object, x: number, y: number)
	local build = tileAt(x, y).build
	if b.config ~= nil then
		build:configured(nil, value(b.config))
	end
	contents(build, b)
end

-- A tile's floor, overlay and block, of no team.
local function setTile(t: Object)
	eachPlace(t, function(x, y)
		local tile = tileAt(x, y)
		if t.floor then
			tile:setFloor(blockOf(t.floor))
		end
		if t.overlay then
			tile:setOverlay(blockOf(t.overlay))
		end
		if t.block then
			tile:setBlock(blockOf(t.block))
		end
	end)
end

local function loadMap(scenario: Scenario)
	local map, world = scenario.map :: any, Vars.world
	local tiles = world:resize(map.width, map.height)
	world:beginMapLoad()
	tiles:fill()
	local floor = blockOf(map.floor)
	for _, tile in tiles :: any do
		tile:setFloor(floor)
	end
	for _, t in map.tiles or {} do
		setTile(t)
	end
	for _, b in scenario.blocks or {} do
		eachPlace(b, function(x, y)
			put(b, x, y)
		end)
	end
	world:endMapLoad()
end

-- ParityRun.loadFile(), by the API's own loader.
local function loadFile(scenario: Scenario)
	local map: any = scenario.map
	if lib.mapFile == nil then
		error("no map files here: set lib.mapFile", 0)
	end
	local mode = Gamemode[map.mode or "survival"]
	local rules = Files.loadMap(lib.mapFile(map.file), mode)
	Vars.state.rules = rules
	setRules(rules, scenario.rules)
	Files.checkBases(rules)
	Events.fire(EventType.RulesLoadEvent.new(rules))
end

--#endregion
--#region units and actions

local function world(tiles: number?): number
	return Num.f32((tiles or 0) * Vars.tilesize)
end

local function addPlans(unit: any, plans: { Object })
	local BuildPlan = require("../../src/core/entities/units/BuildPlan") :: any
	for _, p in plans do
		local plan = if p.breaking
			then BuildPlan.new(p.x, p.y)
			else BuildPlan.new(p.x, p.y, p.rotation or 0, blockOf(p.block))
		if p.config ~= nil then
			plan.config = value(p.config)
		end
		unit:addBuild(plan)
	end
end

-- What a unit is given or told: at its spawn, or later by the "unit" action.
local function order(unit: any, u: Object)
	if u.health then
		unit.health = number(u.health)
	end
	if u.shield then
		unit.shield = number(u.shield)
	end
	for name, amount in u.items or {} do
		unit:addItem(item(name), amount)
	end
	for _, effect in Vars.content:statusEffects() do
		local duration = u.status and u.status[effect.name]
		if duration then
			unit:apply(effect, number(duration))
		end
	end
	for _, p in u.payload or {} do
		local v = value(p)
		if v:getContentType() == ContentType.unit then
			unit:pickup(v:create(unit.team))
		else
			local BuildPayload = require("../../src/core/world/blocks/payloads/BuildPayload") :: any
			unit:addPayload(BuildPayload.new(v, unit.team))
		end
	end
	addPlans(unit, u.plans or {})
	if u.mine then
		unit.mineTile = tileAt(u.mine[1], u.mine[2])
	end
	if u.ai then
		unit:setController((require :: any)(`../../src/core/ai/types/{u.ai}`).new())
	end
	if u.command or u.stance or u.moveTo or u.attack then
		local ai = unit.controller
		if u.command then
			ai:command(named(ContentType.unitCommand, "unit command", u.command))
		end
		for _, name in u.stance or {} do
			ai:setStance(named(ContentType.unitStance, "unit stance", name))
		end
		if u.moveTo then
			ai:commandPosition(Vec2.new(world(u.moveTo[1]), world(u.moveTo[2])))
		end
		if u.attack then
			local target = value(u.attack)
			ai:commandTarget(if type(target) == "number" then placed[target + 1] else target)
		end
	end
	setFields(unit, "unit field", u.set)
	-- Where a player's unit is told to be, it goes back from, unless that is the last its client said.
	if u.snap then
		unit:snapInterpolation()
	end
end

local function spawnUnit(u: Object)
	local type = named(ContentType.unit, "unit type", u.type)
	local unit = type:spawn(teamOf(u.team), world(u.x), world(u.y), number(u.rotation or 0))
	table.insert(placed, unit)
	order(unit, u)
end

local function placedUnit(a: Object): any
	local unit = placed[(a.unit or 0) + 1]
	if unit == nil then
		error(`no unit {a.unit}`, 0)
	end
	return unit
end

-- ParityRun.orderUnits(): what a player tells several units at once, by InputHandler's remote methods.
local function orderUnits(a: Object)
	local player = Player.create()
	player:setTeam(teamOf(a.team))
	local ids = {}
	for i, index in a.units do
		ids[i] = placed[index + 1].id
	end
	if a.command then
		InputHandler.setUnitCommand(player, ids, named(ContentType.unitCommand, "unit command", a.command))
	end
	for _, name in a.stance or {} do
		InputHandler.setUnitStance(player, ids, named(ContentType.unitStance, "unit stance", name), a.off ~= true)
	end
	if a.moveTo then
		local to = Vec2.new(world(a.moveTo[1]), world(a.moveTo[2]))
		InputHandler.commandUnits(player, ids, nil, nil, to, a.queue == true, true)
	end
	if a.attack then
		local target = value(a.attack)
		local isUnit = type(target) == "number"
		local unit = if isUnit then placed[target + 1] else nil
		InputHandler.commandUnits(player, ids, if isUnit then nil else target, unit, nil, a.queue == true, true)
	end
end

-- ParityRun.player(): who joins, or one that has.
local function playerAction(a: Object)
	local player = players[(a.player or 0) + 1]
	if a.player == nil then
		player = Player.create()
		player.name = `player{#players}`
		player:setTeam(teamOf(a.team))
		player:add()
		table.insert(players, player)
	end
	if a.unit then
		player:setUnit(placed[a.unit + 1])
	end
	if a.boosting ~= nil then
		player.boosting = a.boosting
	end
	addPlans(player.unit, a.plans or {})
	if a.hold then
		held[table.find(players, player) :: number] = a.hold
	end
	if a.leave then
		held[table.find(players, player) :: number] = nil
		player:remove()
	end
end

-- ParityRun.snapshot(): what the player's game sends every four frames, by NetServer's own method for it.
local function snapshot(player: any, h: Object)
	local NetServer = (require :: any)("../../src/core/core/NetServer")
	local EntityProcess = require("../../src/core/entities/EntityProcess")
	local Queue = require("../../src/core/arc/struct/Queue")
	if player.con == nil then
		local NetConnection = (require :: any)("../../src/core/net/NetConnection")
		player.con = setmetatable({}, NetConnection)
		NetConnection.construct(player.con, "nobody")
		player.con.send = function() end
		player.con.close = function() end
	end
	local dead = player:dead()
	local unit = if dead then nil else player.unit
	local x, y = if dead then player.x else unit.x, if dead then player.y else unit.y
	local way, vel = Vec2.new(), Vec2.new()
	if not dead and h.to then
		way:set(world(h.to[1]), world(h.to[2])):sub(x, y)
		vel:set(way):limit(unit:speed())
		way:limit(Num.f32(unit:speed() * 4))
	end
	local aim = if h.aim then Vec2.new(world(h.aim[1]), world(h.aim[2])) else Vec2.new(x, y)
	local rotation = if dead
		then 0
		elseif h.aim then unit:angleTo(aim)
		elseif vel:isZero() then unit.rotation
		else vel:angle()
	local isMech = unit ~= nil and EntityProcess.is(unit, "MechComp")
	local baseRotation = if not isMech then 0 elseif vel:isZero() then unit.baseRotation else vel:angle()
	local plans = nil
	if unit ~= nil and player:isBuilder() then
		plans = Queue.new()
		for _, plan in unit.plans do
			plans:addLast(plan)
		end
	end
	NetServer.clientSnapshot(
		player,
		player.con.lastReceivedClientSnapshot + 1,
		if dead then -1 else unit.id,
		dead,
		Num.f32(x + way.x),
		Num.f32(y + way.y),
		aim.x,
		aim.y,
		rotation,
		baseRotation,
		vel.x,
		vel.y,
		if h.mine then tileAt(h.mine[1], h.mine[2]) else nil,
		h.boost == true,
		h.shoot == true,
		false,
		h.build ~= false,
		nil,
		0,
		plans,
		0,
		0,
		0,
		0
	)
end

-- One of a scenario's "actions", by its "do", before its tick's update. ParityRun.act().
local ACTIONS: { [string]: (a: Object) -> () } = {
	place = function(a)
		eachPlace(a, function(x, y)
			put(a, x, y)
		end)
		eachPlace(a, function(x, y)
			fill(a, x, y)
		end)
	end,
	remove = function(a)
		eachPlace(a, function(x, y)
			tileAt(x, y):remove()
		end)
	end,
	tile = setTile,
	config = function(a)
		buildAt(a):configured(nil, value(a.config))
	end,
	build = function(a)
		contents(buildAt(a), a)
	end,
	damage = function(a)
		buildAt(a):damage(number(a.amount or 0))
	end,
	kill = function(a)
		buildAt(a):kill()
	end,
	rotate = function(a)
		local build = buildAt(a)
		build.rotation = a.rotation or 0
		build:updateProximity()
	end,
	-- As a processor does.
	control = function(a)
		local build, access = buildAt(a), LAccess[a.what]
		local p2, p3, p4 = number(a.p2 or 0), number(a.p3 or 0), number(a.p4 or 0)
		if type(a.p1) == "number" then
			build:control(access, number(a.p1), p2, p3, p4)
		else
			build:controlObject(access, value(a.p1), p2, p3, p4)
		end
	end,
	prop = function(a)
		if type(a.what) == "table" then
			buildAt(a):setPropContent(value(a.what), number(a.value))
		elseif type(a.value) == "number" then
			buildAt(a):setProp(LAccess[a.what], number(a.value))
		else
			buildAt(a):setPropObject(LAccess[a.what], value(a.value))
		end
	end,
	-- One who has joined, without a connection: the core gives them their unit.
	-- With what stands there chosen, a player taps another building, or the one itself.
	tap = function(a)
		if a.on == nil then
			buildAt(a):tapped()
			return
		end
		local on = value(a.on)
		if on ~= nil then
			buildAt(a):onConfigureBuildTapped(on)
		end
	end,
	aim = function(a)
		local player = players[a.player + 1]
		player.shooting = a.shoot == true
		if not player:dead() then
			player.unit:aim(number(a.x * Vars.tilesize), number(a.y * Vars.tilesize))
			player.unit.isShooting = player.shooting
		end
	end,
	-- One of InputHandler's static methods, by its name: what a player asks for, or what the server does with it.
	call = function(a)
		local args = {}
		for i, v in a.args do
			args[i] = value(v)
		end
		local method = InputHandler[a.name]
			or (require("../../src/core/logic/LExecutor") :: any)[a.name]
			or error(`InputHandler has no {a.name}`, 0)
		-- A server logs what a player's packet does wrong, and goes on.
		if not pcall(method, table.unpack(args, 1, #a.args)) then
			table.insert(digest.refused, a.name)
		end
	end,
	spawn = spawnUnit,
	unit = function(a)
		order(placedUnit(a), a)
	end,
	player = playerAction,
	order = function(a)
		orderUnits(a)
	end,
	damageUnit = function(a)
		placedUnit(a):damage(number(a.amount or 0))
	end,
	killUnit = function(a)
		placedUnit(a):kill()
	end,
	rules = function(a)
		setRules(Vars.state.rules, a.rules)
	end,
	runWave = function(_)
		(Host.current() :: Host.Host).logic:runWave()
	end,
	wave = function(a)
		Vars.state.wave = a.wave or 1
	end,
	killUnits = function(a)
		local team = teamOf(a.team)
		local units = {}
		for _, unit in (require :: any)("../../src/core/gen/Groups").unit do
			table.insert(units, unit)
		end
		for _, unit in units do
			if unit.team == team then
				unit:kill()
			end
		end
	end,
	bullet = function(a)
		Vars.content
			:getByID(ContentType.bullet, a.bullet or 0)
			:create(nil, teamOf(a.team), world(a.x), world(a.y), number(a.rotation or 0))
	end,
	areaDamage = function(a)
		local Damage = (require :: any)("../../src/core/entities/Damage")
		local team = if a.team then teamOf(a.team) else nil
		Damage.damage(team, world(a.x), world(a.y), world(a.radius), number(a.amount or 0), a.complete == true)
	end,
	lightning = function(a)
		local Color = require("../../src/core/arc/graphics/Color")
		local Lightning = (require :: any)("../../src/core/entities/Lightning")
		Lightning.create(
			teamOf(a.team),
			Color.white,
			number(a.amount or 0),
			world(a.x),
			world(a.y),
			number(a.rotation or 0),
			a.length or 10
		)
	end,
	explosion = function(a)
		local Damage = (require :: any)("../../src/core/entities/Damage")
		Damage.dynamicExplosion(
			world(a.x),
			world(a.y),
			number(a.flammability or 0),
			number(a.explosiveness or 0),
			number(a.power or 0),
			world(a.radius),
			true
		)
	end,
	countdown = function(a)
		Vars.state.wavetime = number(a.ticks or 0)
	end,
	sectorDamage = function(a)
		(require :: any)("../../src/core/maps/SectorDamage").apply(number(a.amount or 0))
	end,
	fire = function(a)
		(require :: any)("../../src/core/entities/Fires").create(tileAt(a.x, a.y))
	end,
	puddle = function(a)
		local Puddles = (require :: any)("../../src/core/entities/Puddles")
		Puddles.deposit(tileAt(a.x, a.y), VALUES.liquid(a.liquid), number(a.amount or 0))
	end,
	weather = function(a)
		named(ContentType.weather, "weather", a.weather):create(number(a.intensity or 1), number(a.duration or 600))
	end,
	reload = function()
		reloads += 1
		local own = Files.save()
		Files.load(if lib.javaSave ~= nil then lib.javaSave(playing, reloads) or own else own)
		Vars.state:set(GameState.State.playing)
	end,
}

--#endregion

--#region a campaign from sector to sector

-- ParityRun.sector(): by its preset, or by its planet and its id.
local function sectorOf(values: Object): any
	if values.preset then
		return (named(ContentType.sector, "sector preset", values.preset)).sector
	end
	return named(ContentType.planet, "planet", values.planet).sectors:get(values.id or 0)
end

-- The saves of the campaign, which a server has none of.
local saves: any = nil

-- ParityRun.lockAll(): what an earlier scenario unlocked is locked again.
local function lockAll()
	for _, kind in ContentType.all do
		for _, content in Vars.content:getBy(kind) do
			if content.clearUnlock ~= nil then
				content:clearUnlock()
			end
		end
	end
end

-- ParityRun.beginJourney(). What it puts in Core goes with the host.
local function beginJourney()
	local AssetManager = (require :: any)("../../src/core/arc/assets/AssetManager")
	local Core: any = require("../../src/core/arc/Core")
	if Core.assets == nil then
		Core.assets = AssetManager.new()
	end
	saves = (require :: any)("../../src/core/game/Saves").new()
	for _, planet in Vars.content:planets() do
		for _, sector in planet.sectors do
			sector.save = nil
		end
	end
	lockAll()
	Vars.universe:clearLoadoutInfo()
end

-- A preset's map is a file, which has to be there when it loads.
local function writeMap(sector: any)
	local file = if sector.preset == nil then nil else sector.preset.generator.map.file
	if file ~= nil and not file:exists() then
		if lib.mapFile == nil then
			error("no map files here: set lib.mapFile", 0)
		end
		local Fi = require("../../src/core/arc/files/Fi")
		local name = string.match(file:path(), "^maps/(.+)%.msav$") :: string
		Fi.new(file:path()):writeBytes(lib.mapFile(name), false)
	end
end

-- ParityRun.travel().
local function travel(from: any?, to: any)
	local logic = (Host.current() :: Host.Host).logic
	writeMap(to)
	if saves:getCurrent() ~= nil and Vars.state:isGame() then
		saves:getCurrent():save()
		saves:resetSave()
	end
	if to.preset ~= nil then
		to.preset:quietUnlock()
	end
	to.planet:setLastSector(to)
	if
		to.save == nil
		or (not to.info.hasCore and (to.planet.clearSectorOnLose or to.planet.campaignRules.clearSectorOnLose))
	then
		logic:reset()
		Vars.world:loadSector(to)
		Vars.state.rules.sector = to
		to.info.origin = from
		to.info.destination = from
		to.info.attempts += 1
		Events.fire(EventType.RulesLoadEvent.new(Vars.state.rules))
		logic:play()
		saves:saveSector(to)
		Events.fire(EventType.SectorLaunchEvent.new(to))
		Events.fire(EventType.Trigger.newGame)
	else
		if not to.info.hasCore then
			error(`sector {to.id} was lost`, 0)
		end
		logic:reset()
		to.save:load(Vars.world:makeSectorContext(to))
		Vars.state.rules.sector = to
		Vars.state.rules.cloudColor = to.planet.landCloudColor
		Events.fire(EventType.RulesLoadEvent.new(Vars.state.rules, true))
	end
	Vars.state:set(GameState.State.playing)
end

ACTIONS.travel = function(a)
	travel(nil, sectorOf(a))
end

ACTIONS.launch = function(a)
	local ItemSeq = (require :: any)("../../src/core/type/ItemSeq")
	local from, to, universe = Vars.state.rules.sector, sectorOf(a), Vars.universe
	local along = ItemSeq.new()
	for name, amount in a.resources or {} do
		along:add(item(name), amount)
	end
	universe:updateLaunchResources(along)
	local loadout = universe:getLastLoadout()
	from:removeItems(loadout:requirements())
	from:removeItems(universe:getLaunchResources())
	Events.fire(EventType.SectorLaunchLoadoutEvent.new(to, from, loadout))
	travel(from, to)
end

-- ParityRun.destination(): what a launch pad's configuration does with the sector that is picked.
ACTIONS.destination = function(a)
	local info = Vars.state.rules.sector.info
	local previous = info.destination
	info.destination = sectorOf(a)
	if previous ~= nil then
		previous.info:refreshImportRates(Vars.state:getPlanet())
	end
end

ACTIONS.save = function(_)
	saves:saveSector(Vars.state.rules.sector)
end

ACTIONS.unlock = function(a)
	for _, content in a.content do
		value(content):unlock()
	end
end

ACTIONS.turn = function(_)
	Vars.universe:runTurn()
end

--#endregion

-- For tools/agree, whose world is another: forgets the units and the players of the scenario before, gives a block of one what it is set to and holds,
-- puts one of its units there, and does one of its actions.
function lib.begin()
	table.clear(placed)
	table.clear(players)
	table.clear(held)
	digest.players = players
	table.clear(digest.refused)
end
lib.fill = fill
lib.spawnUnit = spawnUnit
function lib.act(a: Object)
	if not a.ifThere or tileAt(a.x, a.y).build ~= nil then
		(ACTIONS[a["do"]] or error(`unknown action "{a["do"]}"`, 0))(a)
	end
end
-- What the games of its players send, which is every fourth tick.
function lib.hold()
	for i, player in players do
		if held[i] then
			snapshot(player, held[i])
		end
	end
end

-- A line of `text` that says where it is in the port, without the path to this checkout.
local function short(text: string): string
	return (string.gsub(string.split(text, "\n")[1], "^.-/?(src/[%w_/]+%.?%w*:%d+)", "%1"))
end

-- Makes the game a sector's, in a campaign that begins with it.
local function setSector(rules: any, values: Object)
	local SectorInfo = require("../../src/core/game/SectorInfo")
	local sector = sectorOf(values)
	local planet = sector.planet
	lockAll()
	for _, other in planet.sectors do
		other.info = SectorInfo.new()
	end
	planet.campaignStats = require("../../src/core/game/CampaignStats").new()
	planet.campaignRules = require("../../src/core/game/CampaignRules").new()
	planet:applyDefaultRules(planet.campaignRules)
	if values.difficulty then
		planet.campaignRules.difficulty = (require("../../src/core/game/Difficulty") :: any)[values.difficulty]
	end
	setFields(planet.campaignRules, "CampaignRules field", values.rules)
	setFields(sector.info, "SectorInfo field", values.info)
	rules.sector = sector
	planet:applyRules(rules)
end

-- ParityRun.runScenario(), step for step, in Vars.world.
local function play(game: Host.Host, name: string, scenario: Scenario): Digest
	local current = game.logic
	game:reset(scenario.seed or 1)
	-- Java's provider says so from here on.
	local given: any = scenario.step or 1
	local steps: { number } = if type(given) == "table" then given else { given }
	Time.delta = steps[1]
	Time.setInternalTime(scenario.clock or 0)
	-- Java's clock stands still while a pathfinder works, so its time limit never ends a pass, and a pass's searches are
	-- all done before the game goes on.
	PathClock.maxSteps, PathClock.maxSearch = -1, -1
	table.clear(placed)
	table.clear(players)
	table.clear(held)
	digest.players = players
	table.clear(digest.overs)
	table.clear(digest.refused)
	saves = nil

	local rules = Rules.new()
	setRules(rules, scenario.rules)
	Vars.state.rules = rules
	if scenario.sector then
		setSector(rules, scenario.sector)
	end

	local travels = scenario.map == nil
	if travels then
		beginJourney()
		travel(nil, sectorOf(scenario.sector :: Object))
	elseif (scenario.map :: any).file then
		loadFile(scenario)
	else
		loadMap(scenario)
	end

	for _, b in scenario.blocks or {} do
		eachPlace(b, function(x, y)
			fill(b, x, y)
		end)
	end

	if not travels then
		current:play()
	end

	for _, c in scenario.cores or {} do
		local core: any = teamOf(c.team):core()
		core.items:clear()
		addItems(core, c.items)
	end
	for _, u in scenario.units or {} do
		spawnUnit(u)
	end

	local actions: { [number]: { Object } } = {}
	for _, a in scenario.actions or {} do
		if not (a.tick and a.tick >= 1 and a.tick <= scenario.ticks) then
			error(`an action at tick {a.tick}`, 0)
		end
		actions[a.tick] = actions[a.tick] or {}
		table.insert(actions[a.tick], a)
	end

	local probes = scenario.probe or {}
	local function sample(tick: number): Sample
		local out: Sample = { tick = tick }
		for _, metric in scenario.metrics do
			out[metric] = digest.plain(nil)
			out[metric] = digest.METRICS[metric](probes)
		end
		return out
	end

	local samples = { sample(0) }
	for tick = 1, scenario.ticks do
		for _, a in actions[tick] or {} do
			local act = ACTIONS[a["do"]]
			if act == nil then
				error(`unknown action "{a["do"]}"`, 0)
			end
			-- A made-up world's: what it was for may be gone by now.
			if not a.ifThere or tileAt(a.x, a.y).build ~= nil then
				act(a)
			end
		end
		for i, player in players do
			if tick % 4 == 0 and held[i] then
				snapshot(player, held[i])
			end
		end
		game:frame(steps[(tick - 1) % #steps + 1])
		if tick % scenario.sample == 0 then
			table.insert(samples, sample(tick))
		end
	end
	return { scenario = name, samples = samples }
end

-- Runs `scenario` in the port and returns its digest.
function lib.run(name: string, scenario: Scenario): Digest
	lib.validate(name, scenario)
	playing, reloads = name, 0
	local game = enter()
	local ok, result
	local stop = Events.collect(function()
		Events.on(EventType.GameOverEvent, function(e: any)
			table.insert(digest.overs, `{e.winner.name} at {Vars.state.updateId}`)
		end)
		ok, result = pcall(play, game, name, scenario)
	end)
	stop()
	game:leave()
	if not ok then
		error(result, 0)
	end
	return result :: any
end

--#region comparing

local function within(java: number, luau: number, tolerance: Tolerance?): boolean
	local abs = if tolerance and tolerance.abs then tolerance.abs else 0
	local rel = if tolerance and tolerance.rel then tolerance.rel else 0
	return math.abs(luau - java) <= abs + rel * math.abs(java)
end

local function show(v: any): string
	if v == nil or v == NULL then
		return "null"
	elseif type(v) == "string" then
		return `"{v}"`
	elseif type(v) ~= "table" then
		return tostring(v)
	elseif #v > 0 then
		local parts = {}
		for i, x in v do
			parts[i] = show(x)
		end
		return "[" .. table.concat(parts, ", ") .. "]"
	end
	local keys = {}
	for key in v do
		table.insert(keys, key)
	end
	table.sort(keys)
	local parts = {}
	for i, key in keys do
		parts[i] = `{key}: {show(v[key])}`
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end
lib.show = show

local function isList(v: any): boolean
	return type(v) == "table" and v ~= NULL and (#v > 0 or next(v) == nil)
end

-- Reports each difference between `java` and `luau`, two values of one form, to `problem`. `path` names the tolerance:
-- "builds.health", without the places in lists; `where` is the path a person reads.
local function differ(
	java: any,
	luau: any,
	path: string,
	where: string,
	tolerance: (path: string) -> Tolerance?,
	problem: (text: string) -> ()
)
	if java == nil then
		java = NULL
	end
	if luau == nil then
		luau = NULL
	end
	if type(java) == "number" and type(luau) == "number" then
		if within(java, luau, tolerance(path)) then
			return
		end
	elseif type(java) == "table" and type(luau) == "table" and java ~= NULL and luau ~= NULL then
		if java.class ~= nil and luau.class ~= nil then
			-- Two objects a digest has no form for: only that both are there.
			return
		end
		if isList(java) and isList(luau) then
			-- Records with a place ("at") are matched by it, so one missing building doesn't shift the rest.
			if
				(java[1] and type(java[1]) == "table" and java[1].at)
				or (luau[1] and type(luau[1]) == "table" and luau[1].at)
			then
				local there = {}
				for _, record in luau do
					there[record.at] = record
				end
				for _, record in java do
					if there[record.at] == nil then
						problem(`{where} at {record.at}: {show(record)} in Java, not in Luau`)
					else
						differ(record, there[record.at], path, `{where} at {record.at}`, tolerance, problem)
						there[record.at] = nil
					end
				end
				for _, record in luau do
					if there[record.at] ~= nil then
						problem(`{where} at {record.at}: {show(record)} in Luau, not in Java`)
					end
				end
				return
			end
			for i = 1, math.max(#java, #luau) do
				differ(java[i], luau[i], path, `{where}[{i - 1}]`, tolerance, problem)
			end
			return
		end
		local keys = {}
		for key in java do
			keys[key] = true
		end
		for key in luau do
			keys[key] = true
		end
		local sorted = {}
		for key in keys do
			table.insert(sorted, key)
		end
		table.sort(sorted, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for _, key in sorted do
			differ(java[key], luau[key], `{path}.{key}`, `{where}.{key}`, tolerance, problem)
		end
		return
	elseif java == luau then
		return
	end
	problem(`{where} is {show(java)} in Java, {show(luau)} in Luau`)
end

-- The differences between Java's digest and the port's for `scenario`, at most `limit` (default 20). Empty when they
-- agree within the tolerances: `tolerances` from parity/tolerances.json, overridden by the scenario's own. A metric's
-- tolerance covers what is under it, unless that has its own: "builds" covers "builds.health".
function lib.compare(
	scenario: Scenario,
	java: Digest,
	luau: Digest,
	tolerances: { [string]: Tolerance },
	limit: number?
): { string }
	local problems: { string } = {}
	local max = limit or 20
	local function problem(text: string)
		if #problems < max then
			table.insert(problems, text)
		end
	end
	local ofScenario = scenario.tolerances or {}
	local function tolerance(path: string): Tolerance?
		local at: string? = path
		while at do
			local found = ofScenario[at] or tolerances[at]
			if found then
				return found
			end
			at = string.match(at, "^(.+)%.[^.]+$")
		end
		return nil
	end

	if #java.samples ~= #luau.samples then
		problem(`Java has {#java.samples} samples, Luau {#luau.samples}`)
	end
	for i = 1, math.min(#java.samples, #luau.samples) do
		local j, l = java.samples[i], luau.samples[i]
		if j.tick ~= l.tick then
			problem(`sample {i}: Java is at tick {j.tick}, Luau at tick {l.tick}`)
			continue
		end
		for _, metric in scenario.metrics do
			differ(j[metric], l[metric], metric, `tick {j.tick}: {metric}`, tolerance, problem)
		end
		if #problems >= max then
			break
		end
	end
	return problems
end

export type Verdict = {
	-- "ok", "pending" (it still fails, as its file says it will), "stale" (its file says it fails, and it doesn't) or
	-- "fail".
	status: string,
	problems: { string },
}

-- Runs `scenario` in the port and holds it to `java`, or to its own "pending".
function lib.judge(name: string, scenario: Scenario, java: Digest?, tolerances: { [string]: Tolerance }): Verdict
	if java == nil then
		return { status = "fail", problems = { `no parity/expected/{name}.json: run sh tools/parity/run.sh {name}` } }
	end
	-- A misspelled scenario isn't one the port will ever run, so "pending" doesn't cover it.
	local valid, why = pcall(lib.validate, name, scenario)
	if not valid then
		return { status = "fail", problems = { tostring(why) } }
	end
	local ok, result = pcall(lib.run, name, scenario)
	local problems = if ok then lib.compare(scenario, java, result :: any, tolerances) else { short(tostring(result)) }
	if scenario.pending ~= nil then
		if #problems == 0 then
			return {
				status = "stale",
				problems = { `it agrees with Java now: delete its "pending" (lune run tools/parity settle)` },
			}
		end
		return { status = "pending", problems = problems }
	end
	return { status = if #problems == 0 then "ok" else "fail", problems = problems }
end

--#endregion

return lib
