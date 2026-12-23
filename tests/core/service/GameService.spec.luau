--!strict
-- Rodustry: original file (GPL-3.0).
-- GameService (src/core/service/GameService.luau), Achievement and SStat against Java: random games on Java's own
-- service (tools/extract/VectorsService.java says what the vectors hold) run again here, and after each step the service
-- must have been told the same. Then what the vectors leave out: a server without a player, mods and the console.
local fs = require("@lune/fs")
local assert = require("../../assert")
local keep = require("../../keep")
local json = require("../../../tools/json")
local Achievement = require("../../../src/core/service/Achievement") :: any
local Blocks = require("../../../src/core/content/Blocks") :: any
local Bullets = require("../../../src/core/content/Bullets") :: any
local ContentType = require("../../../src/core/ctype/ContentType") :: any
local Core = require("../../../src/core/arc/Core") :: any
local EntityGroup = require("../../../src/core/entities/EntityGroup") :: any
local EventType = require("../../../src/core/game/EventType") :: any
local Events = require("../../../src/core/arc/Events")
local GameService = require("../../../src/core/service/GameService")
local GameState = require("../../../src/core/core/GameState") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local I18NBundle = require("../../../src/core/arc/util/I18NBundle") :: any
local ItemStack = require("../../../src/core/type/ItemStack") :: any
local Items = require("../../../src/core/content/Items") :: any
local MockApplication = require("../../../src/core/arc/mock/MockApplication") :: any
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics") :: any
local MockSettings = require("../../../src/core/arc/mock/MockSettings") :: any
local Num = require("../../../src/core/java/Num")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet") :: any
local Planets = require("../../../src/core/content/Planets") :: any
local PowerGraph = require("../../../src/core/world/blocks/power/PowerGraph") :: any
local PowerGraphUpdater = require("../../../src/core/entities/PowerGraphUpdater") :: any
local SStat = require("../../../src/core/service/SStat") :: any
local SectorInfo = require("../../../src/core/game/SectorInfo") :: any
local Seq = require("../../../src/core/arc/struct/Seq") :: any
local Team = require("../../../src/core/game/Team") :: any
local TechTree = require("../../../src/core/content/TechTree") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local Timer = require("../../../src/core/arc/util/Timer") :: any
local Turret = require("../../../src/core/world/blocks/defense/turrets/Turret") :: any
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any
local World = require("../../../src/core/core/World") :: any

local null = {}
local java: any = nil

local function vectors(): any
	java = java or json.decode(fs.readFile("data/upstream/vectors/service.json"), { null = null })
	return java
end

local SIZE = 50

local happened: { string } = {}
local posted: { () -> () } = {}
local pool: { any } = {}
local service: any = nil
local standard = false
local drop: (() -> ())? = nil

-- A service that keeps what it is told, and writes it down.
local Recorder: any = setmetatable({}, GameService)
Recorder.__index = Recorder

function Recorder.new(): any
	local self = setmetatable({ achieved = {}, stats = {} }, Recorder)
	GameService.construct(self)
	return self
end

function Recorder.completeAchievement(self: any, name: string)
	self.achieved[name] = true
	table.insert(happened, `+{name}`)
end

function Recorder.clearAchievement(self: any, name: string)
	self.achieved[name] = nil
	table.insert(happened, `-{name}`)
end

function Recorder.isAchieved(self: any, name: string): boolean
	return self.achieved[name] == true
end

function Recorder.getStat(self: any, name: string, def: number): number
	return self.stats[name] or def
end

function Recorder.setStat(self: any, name: string, amount: number)
	self.stats[name] = amount
	table.insert(happened, `{name}={amount}`)
end

local function team(id: number): any
	return Team.get(id)
end

local function find(name: string): any
	return Vars.content:getByName(ContentType.item, name) or Vars.content:getByName(ContentType.block, name)
end

local function sector(arg: any): any
	if arg == null then
		return nil
	end
	return Vars.content:getByName(ContentType.planet, arg[1]).sectors:get(arg[2])
end

local function base(at: any, save: boolean, core: boolean, waves: boolean, attack: boolean)
	at.save = if save then {} else nil
	at.info.hasCore, at.info.waves, at.info.attack = core, waves, attack
end

local UNIT = table.freeze({ EntityComp = true, PosComp = true, TeamComp = true, UnitComp = true })
local BLOCK_UNIT =
	table.freeze({ EntityComp = true, PosComp = true, TeamComp = true, UnitComp = true, BlockUnitComp = true })

-- A unit's parts that the service asks for, until units are ported (the entities lane's UnitComp).
local function unit(arg: any): any
	if arg == null then
		return nil
	end
	local self: any = {
		id = EntityGroup.nextId(),
		components = if arg[1] == "block" then BLOCK_UNIT else UNIT,
		type = Vars.content:unit(arg[1]),
		team = team(arg[2]),
		x = arg[5],
		y = arg[6],
		elevation = Num.f32(arg[7]),
		tile = pool[arg[8] + 1],
	}
	function self.isPlayer(): boolean
		return arg[3] ~= 0
	end
	function self.isLocal(): boolean
		return arg[3] == 1
	end
	function self.isBoss(): boolean
		return arg[4]
	end
	function self.getX(): number
		return self.x
	end
	function self.getY(): number
		return self.y
	end
	function self.remove() end
	function self.floorOn(): any
		local tile = Vars.world:tileWorld(self.x, self.y)
		return if tile == nil or tile:block() ~= Blocks.air then Blocks.air else tile:floor()
	end
	return self
end

local function bullet(arg: any): any
	return {
		type = if arg[1] then Blocks.massDriver.bullet else Bullets.damageLightning,
		team = team(arg[2]),
		owner = if type(arg[3]) == "number" then pool[arg[3] + 1] else unit(arg[3]),
	}
end

local function posts()
	local now = posted
	posted = {}
	for _, run in now do
		run()
	end
end

local ops: { [string]: (any) -> () } = {}

function ops.state(a)
	local state = Vars.state
	state.rules.sector = sector(a[1])
	state:set(if a[2] then GameState.State.playing else GameState.State.menu)
	state.gameOver, state.wave = a[3], a[4]
	state.rules.waves, state.rules.attackMode, state.rules.pvp = a[5], a[6], a[7]
	state.stats.buildingsBuilt, state.stats.buildingsDestroyed = a[8], a[9]
	state.rules.defaultTeam, state.rules.waveTeam = team(a[10]), team(a[11])
end

function ops.player(a)
	local mine = unit(a[2])
	Vars.player = {
		team = team(a[1]),
		dead = function(): boolean
			return mine == nil
		end,
		unit = function(): any
			return mine
		end,
		core = function(self: any): any
			return self.team:core()
		end,
	}
end

function ops.units(a)
	Groups.unit:clear()
	local units = {}
	for _, one in a[1] do
		table.insert(units, unit(one))
	end
	for _ = 1, a[4] do
		table.insert(units, unit({ a[2], a[3], 0, false, 24, 200, 0, -1 }))
	end
	for _, id in { 1, 2, 5 } do
		team(id):data().unitsByType = nil
	end
	for _, one in units do
		Groups.unit:add(one)
		local data = one.team:data()
		if data.unitsByType == nil then
			data.unitsByType = {}
			for i = 1, Vars.content:units().size do
				data.unitsByType[i] = Seq.new()
			end
		end
		data.unitsByType[one.type.id + 1]:add(one)
	end
end

function ops.trigger(a)
	Core.graphics.frameId = a[2]
	Events.fire(EventType.Trigger[a[1]])
end

local function built(tile: any, by: any, breaking: boolean)
	Events.fire(EventType.BlockBuildEndEvent.new(tile, by, Team.sharded, breaking, nil))
end

function ops.place(a)
	local tile = Vars.world:tile(a[2], a[3])
	tile:setBlock(find(a[1]), team(a[5]), a[4])
	built(tile, unit(a[6]), a[7])
	tile:setBlock(Blocks.air)
end

function ops.circle(a)
	local at = { { 30, 30 }, { 31, 30 }, { 31, 31 }, { 30, 31 } }
	for i, one in at do
		if i ~= 3 or not a[3] then
			Vars.world:tile(one[1], one[2]):setBlock(find(a[1]), Team.sharded, a[2][i])
		end
	end
	local last = at[a[4] + 1]
	built(Vars.world:tile(last[1], last[2]), unit(a[5]), false)
	for _, one in at do
		Vars.world:tile(one[1], one[2]):setBlock(Blocks.air)
	end
end

function ops.beside(a)
	local first, second = Vars.world:tile(35, 30), Vars.world:tile(36, 30)
	first:setBlock(find(a[1]), Team.sharded, 0)
	second:setBlock(Blocks.router, Team.sharded, 0)
	built(second, unit(a[2]), false)
	first:setBlock(Blocks.air)
	second:setBlock(Blocks.air)
end

function ops.own(a)
	local data = team(a[3]):data()
	local blocks = if a[1] == "erekir" then service.allTransportErekir else service.allTransportSerpulo
	for i, block in blocks do
		data:getBuildings(block):clear()
		if i <= #blocks - a[2] then
			data:getBuildings(block):add(pool[5])
		end
	end
end

function ops.base(a)
	local at = sector(a[1])
	base(at, a[2], a[3], a[4], a[5])
	at.info.production:clear()
	for i = 0, 1 do
		local stat = SectorInfo.ExportStat.new()
		stat.mean = Num.f32(Num.f32(a[6]) / (i * 3 + 1))
		at.info.production:put(Vars.content:item(i), stat)
	end
	at.info.items:clear()
	at.info.items:add(Items.copper, a[7])
	at.info.items:add(Items.lead, 7)
end

function ops.bases(a)
	local sectors = Vars.content:getByName(ContentType.planet, a[1]).sectors
	for i = 0, sectors.size - 1 do
		base(sectors:get(i), i >= a[4] and a[2], true, a[3], false)
	end
end

function ops.unlock(a)
	local what = a[1]
	if what == "all" or what == "all but one" then
		for _, node in TechTree.all do
			node.content.unlocked = true
		end
		if what ~= "all" then
			Items.plastanium.unlocked = false
		end
	else
		find(if what == "microProcessor" then "micro-processor" else what):unlock()
	end
end

function ops.core(a)
	local core, full = pool[a[1] + 1], a[2]
	core.items:clear()
	for _, item in Vars.content:items() do
		if full > 1 or (full == 1 and item == Items.copper) then
			core.items:set(item, core.block.itemCapacity)
		end
	end
	if full == 2 then
		core.items:set(Items.beryllium, core.block.itemCapacity - 1)
		core.items:set(Items.copper, core.block.itemCapacity - 1)
	end
end

function ops.graph(a)
	local graph = PowerGraph.new(true)
	for i = 1, a[2] do
		graph.all:add(pool[if i == 1 then a[1] + 1 else 11])
	end
	for _ = 1, a[3] do
		graph.powerBalance:add(a[4])
	end
	local battery = pool[9]
	battery.power.status, battery.enabled = a[6], not a[7]
	for _ = 1, a[5] do
		graph.batteries:add(battery)
	end
	local updater = PowerGraphUpdater.create()
	updater.graph = graph
	Groups.powerGraph:clear()
	Groups.powerGraph:add(updater)
end

function ops.check()
	service:checkUpdate()
end

function ops.posts()
	posts()
end

function ops.uncomplete(a)
	Achievement[a[1]]:uncomplete()
end

function ops.Unit(a)
	local one = unit(a[2])
	local class = EventType[a[1]]
	Events.fire(if a[1] == "UnitControlEvent" then class.new(Vars.player, one) else class.new(one, nil))
end

function ops.BuildingBullet(a)
	Events.fire(EventType.BuildingBulletDestroyEvent.new(pool[a[1] + 1], bullet(a[2])))
end

function ops.UnitBullet(a)
	Events.fire(EventType.UnitBulletDestroyEvent.new(unit(a[1]), bullet(a[2])))
end

function ops.Build(a)
	local build = pool[a[2] + 1]
	Events.fire(EventType[a[1]].new(if a[1] == "BlockDestroyEvent" then build.tile else build))
end

local PLAIN = { SaveLoadEvent = false, ResearchEvent = "copper" } :: { [string]: any }

function ops.Plain(a)
	for _ = 1, a[2] do
		local arg = PLAIN[a[1]]
		Events.fire(EventType[a[1]].new(if type(arg) == "string" then find(arg) else arg))
	end
end

function ops.Sector(a)
	local at = sector(a[2])
	Events.fire(EventType[a[1]].new(at, if a[1] == "SectorCaptureEvent" then true else nil))
end

function ops.Loadout(a)
	standard = a[2]
	Events.fire(EventType.SectorLaunchLoadoutEvent.new(sector(a[1]), nil, nil))
end

function ops.Launch(a)
	Events.fire(EventType.LaunchItemEvent.new(ItemStack.new(Items.copper, a[1])))
end

function ops.DropBuilding(a)
	Events.fire(EventType.PayloadDropEvent.newBuilding(unit(a[1]), pool[5]))
end

function ops.Drop(a)
	Events.fire(EventType.PayloadDropEvent.new(unit(a[1]), unit(a[2])))
end

function ops.Pickup(a)
	Events.fire(EventType.PickupEvent.new(unit(a[1]), unit(a[2])))
end

function ops.Host(a)
	Events.fire(EventType.ClientPreConnectEvent.new(if a[1] == null then nil else { address = a[1] }))
end

function ops.Chat(a)
	Events.fire(EventType.ClientChatEvent.new(a[1]))
end

-- The content, a world of stone, water and moss with the pool's buildings, and nothing that listens but the service.
local function world()
	Core.settings = MockSettings.new()
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.graphics = MockGraphics.new()
	Core.app = MockApplication.new()
	Core.app.post = function(_: any, run: () -> ())
		table.insert(posted, run)
	end
	Vars.headless = true
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	Groups.init()
	Events.collect(function()
		Vars.world = World.new()
	end)()
	Vars.schematics = {
		isDefaultLoadout = function(): boolean
			return standard
		end,
	}
	Vars.world:resize(SIZE, SIZE):fill()
	for _, tile in Vars.world.tiles do
		local wet = tile.y >= 24 and tile.y <= 32 and tile.x < 14
		tile:setFloor(
			if wet then Blocks.deepwater elseif tile.y >= 24 and tile.x < 22 then Blocks.moss else Blocks.stone
		)
	end
	-- a turret asks for its unit as it is made, and making units isn't ported yet (the units lane)
	UnitTypes.block.create = function(): any
		return { components = BLOCK_UNIT, updateBuilding = false }
	end
	-- a laser turret's own building isn't on main yet (the bullets lane), and here any turret's does
	Blocks.meltdown.buildClass = Turret.TurretBuild
	table.clear(pool)
	for i, p in vectors().pool do
		local tile = Vars.world:tile(p[3], p[4])
		tile:setBlock(find(p[1]), team(p[2]), 0)
		pool[i] = tile.build
	end
end

-- Forgets the last game, but for the content and the world.
local function reset()
	if drop ~= nil then
		drop()
		drop = nil
	end
	Core.settings = MockSettings.new()
	table.clear(posted)
	Groups.clear()
	table.clear(happened)
	Vars.state = GameState.new()
	for _, a in Achievement.all do
		a.completed = false
	end
	for _, s in SStat.all do
		s.pending = 0
	end
	for _, node in TechTree.all do
		node.content.unlocked = false
	end
	for _, planet in Vars.content:planets() do
		for _, at in planet.sectors do
			-- a preset's is still the content dump's table, not a whole SectorInfo
			at.info = SectorInfo.new()
			base(at, false, true, false, false)
		end
	end
	for _, build in pool do
		if build.block.name:match("^core") then
			build.items:clear()
			Vars.state.teams:registerCore(build)
		end
	end
	ops.player({ 1, null })
end

-- Starts a service with what an earlier game left: a run's config.
local function start(config: any)
	reset()
	service = Recorder.new()
	for _, name in config[2] do
		service.achieved[name] = true
	end
	for _, stat in config[3] do
		service.stats[stat[1]] = stat[2]
	end
	for i, key in { [4] = "blocks-built", [5] = "units-built" } do
		if #config[i] > 0 then
			Core.settings:putJson(key, "java.lang.String", ObjectSet.with(table.unpack(config[i])))
		end
	end
	for _, name in config[6] do
		find(name).unlocked = true
	end
	for _, at in config[7] do
		base(sector(at), true, true, false, false)
	end
	Vars.clientLoaded = config[1]
	Vars.service = service
	drop = Events.collect(function()
		service:init()
		if not Vars.clientLoaded then
			Events.fire(EventType.ClientLoadEvent.new())
		end
	end)
	Timer.instance():clear()
end

local function test(run: () -> ()): () -> ()
	return function()
		local ok, err = pcall(function()
			world()
			run()
		end)
		reset()
		if not ok then
			error(err, 0)
		end
	end
end

local EMPTY = { true, {}, {}, {}, {}, {}, {} } :: { any }

local function names(blocks: { any }): { string }
	local out = {}
	for _, block in blocks do
		table.insert(out, block.name)
	end
	return out
end

local function saved(key: string): number
	return Core.settings:getJson(key, ObjectSet, "java.lang.String", ObjectSet.new).size
end

return keep({ Core, Vars }, {
	["the achievements, stats and goals are Java's"] = function()
		local achievements, stats = {}, {}
		for i, a in Achievement.all do
			assert.equal(a.ordinal, i - 1)
			assert.truthy(Achievement[a.name] == a)
			table.insert(achievements, { a.name, if a:stat() == nil then null else a:stat().name, a.statGoal } :: any)
		end
		for i, s in SStat.all do
			assert.equal(s.ordinal, i - 1)
			assert.truthy(SStat[s.name] == s)
			table.insert(stats, s.name)
		end
		assert.equal(achievements, vectors().achievements)
		assert.equal(stats, vectors().stats)
	end,

	["the blocks an achievement wants are Java's"] = test(function()
		start(EMPTY)
		assert.equal(names(service.allTransportSerpulo), vectors().transports[1])
		assert.equal(names(service.allTransportErekir), vectors().transports[2])
		assert.equal(names(service.allSerpuloBlocks), vectors().blocks[1])
		assert.equal(names(service.allErekirBlocks), vectors().blocks[2])
	end),

	["breaking a block counts as a boulder where its sound is one in Java"] = test(function()
		start(EMPTY)
		Vars.state.rules.sector = Planets.serpulo.sectors:get(20)
		local by = unit({ "dagger", 1, 1, false, 0, 0, 0, -1 })
		local found = {}
		for _, block in Vars.content:blocks() do
			local count = SStat.bouldersDeconstructed.pending
			built({
				block = function(): any
					return block
				end,
			}, by, true)
			if SStat.bouldersDeconstructed.pending > count then
				table.insert(found, block.name)
			end
		end
		assert.equal(found, vectors().boulders)
	end),

	["random games earn what they do in Java"] = test(function()
		for r, run in vectors().runs do
			local config, steps = run[1], run[2]
			start(config)
			assert.equal(happened, config[8], `run {r}'s start`)
			for i, step in steps do
				table.clear(happened)
				local blocks, units = service.blocksBuilt.size, service.unitsBuilt.size
				ops[step[1]](step[2])
				if service.blocksBuilt.size ~= blocks or service.unitsBuilt.size ~= units then
					table.insert(happened, `saved {saved("units-built")} {saved("blocks-built")}`)
				end
				assert.equal(happened, step[3], `run {r}, step {i}: {step[1]}`)
			end
		end
	end),

	["a service that keeps nothing earns nothing, and starts once the client has loaded"] = test(function()
		start(EMPTY)
		reset()
		service = GameService.new()
		Vars.service, Vars.clientLoaded = service, false
		drop = Events.collect(function()
			service:init()
			assert.equal(service.allSerpuloBlocks, nil)
			Events.fire(EventType.ClientLoadEvent.new())
		end)
		assert.equal(service:enabled(), false)
		assert.truthy(#service.allSerpuloBlocks > 0)
		SStat.mapsMade:add()
		SStat.mapsMade:add(12)
		assert.equal(SStat.mapsMade:get(), 13)
		SStat.flushAll()
		assert.equal(SStat.mapsMade:get(), 0)
		assert.equal(Achievement.make10maps:isAchieved(), false)
		Achievement.openWiki:complete()
		assert.equal(Achievement.openWiki:isAchieved(), true)
		Achievement.openWiki:uncomplete()
		assert.equal(Achievement.openWiki:isAchieved(), false)
	end),

	["a game whose host has no service has one that keeps nothing"] = function()
		assert.equal(Vars.service, nil)
		local mine = GameService.current()
		assert.truthy(getmetatable(mine) == GameService)
		assert.truthy(GameService.current() == mine)
		assert.equal(mine:getStat("mapsMade", 7), 7)
		assert.equal(mine:isAchieved("drown"), false)
		Vars.service = {}
		assert.truthy(GameService.current() == Vars.service)
	end,

	["the checks run every two seconds"] = test(function()
		start(EMPTY)
		drop = Events.collect(function()
			service:init()
		end)
		SStat.mapsMade:add()
		-- The timer's clock, which a spec before this one may have moved the date away from.
		local now = Time.nanosToMillis(Time.nanos())
		Timer.instance():update(now + 1900, 0)
		posts()
		assert.equal(happened, {})
		Timer.instance():update(now + 2100, 0)
		posts()
		assert.equal(happened, { "mapsMade=1" })
		SStat.mapsMade:add()
		Timer.instance():update(now + 4300, 0)
		posts()
		assert.equal(happened, { "mapsMade=1", "mapsMade=2" })
		Timer.instance():clear()
	end),

	["a mod, and a language whose ok is two routers, are seen as the service starts"] = test(function()
		Vars.mods = {
			list = function(): any
				return Seq.with("a mod")
			end,
		}
		Core.bundle.get = function(_: any, key: string): string
			return if key == "ok" then Blocks.router:emoji() .. Blocks.router:emoji() else ""
		end
		start(EMPTY)
		assert.equal(happened, { "+installMod", "+routerLanguage" })
		Vars.mods.list = function(): any
			return Seq.new()
		end
		Core.bundle.get = nil
		start(EMPTY)
		assert.equal(happened, {})
	end),

	["a conveyor that points off the map, or at no conveyor, goes in no circle"] = test(function()
		start(EMPTY)
		ops.state({ { "serpulo", 20 }, true, false, 12, true, false, false, 0, 0, 1, 2 })
		for _, at in { { 0, 5, 2 }, { 5, 0, 3 }, { 5, 5, 0 } } do
			local tile = Vars.world:tile(at[1], at[2])
			tile:setBlock(Blocks.conveyor, Team.sharded, at[3])
			built(tile, unit({ "alpha", 1, 1, false, 0, 0, 0, -1 }), false)
			tile:setBlock(Blocks.air)
		end
		assert.equal(happened, {})
	end),

	["a new game with 10,000 items in the core is earned, and with one less isn't"] = test(function()
		for _, amount in { 9999, 10000 } do
			start(EMPTY)
			ops.state({ { "serpulo", 20 }, true, false, 12, true, false, false, 0, 0, 1, 2 })
			Team.sharded:core().items:set(Items.copper, amount)
			ops.trigger({ "newGame", 0 })
			assert.equal(happened, {})
			posts()
			assert.equal(happened, if amount == 10000 then { "+drop10kitems" } else {})
		end
	end),

	["nothing but the console's own is earned with the console shown"] = test(function()
		start(EMPTY)
		local shown = true
		Vars.ui = {
			consolefrag = {
				shown = function(): boolean
					return shown
				end,
			},
		}
		Achievement.openWiki:complete()
		assert.equal(happened, {})
		Achievement.openConsole:complete()
		assert.equal(happened, { "+openConsole" })
		shown = false
		Achievement.openWiki:complete()
		assert.equal(happened, { "+openConsole", "+openWiki" })
		Vars.ui = {}
		Achievement.drown:complete()
		assert.equal(happened, { "+openConsole", "+openWiki", "+drown" })
	end),

	["a server counts its most players"] = test(function()
		start(EMPTY)
		local serves = false
		Vars.net = {
			server = function(): boolean
				return serves
			end,
		}
		for i = 1, 11 do
			Groups.player:add({ id = EntityGroup.nextId(), remove = function() end })
			serves = i > 9
			Events.fire(EventType.PlayerJoin.new(nil))
		end
		assert.equal(happened, { "maxPlayersServer=10", "+hostServer10", "maxPlayersServer=11" })
	end),

	["without a player, what asks for one earns nothing and the rest works"] = test(function()
		start(EMPTY)
		ops.state({ { "serpulo", 20 }, true, false, 12, true, false, false, 0, 0, 1, 2 })
		Vars.player = nil
		local mine = { "flare", 1, 0, false, 0, 0, 0, -1 }
		ops.Unit({ "UnitDestroyEvent", mine })
		ops.Unit({ "UnitCreateEvent", mine })
		ops.Build({ "BlockDestroyEvent", 1 })
		ops.BuildingBullet({ 0, { false, 1, mine } })
		ops.UnitBullet({ mine, { true, 1, 7 } })
		ops.trigger({ "update", 0 })
		ops.trigger({ "newGame", 0 })
		posts()
		service:checkUpdate()
		assert.equal(happened, { "unitTypesBuilt=1" })
		ops.trigger({ "shock", 0 })
		ops.Plain({ "WaveEvent", 1 })
		assert.equal(
			happened,
			{ "unitTypesBuilt=1", "+shockWetEnemy", "maxWavesSurvived=12", "+survive10WavesNoBlocks" }
		)
	end),
})
