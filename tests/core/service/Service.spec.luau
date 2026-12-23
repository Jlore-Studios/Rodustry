--!strict
-- Rodustry: original file (GPL-3.0).
-- mindustry.service (src/core/service/) against Java's: which achievements a service is told of as it is made and as
-- things happen in worlds, and what the stats count, from data/upstream/vectors/liquids-services.json
-- (tools/extract/VectorsLiquidsServices.java says what each step is).
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local players = require("../../players")
local Achievement = require("../../../src/core/service/Achievement") :: any
local Blocks: any = require("../../../src/core/content/Blocks")
local Bullets: any = require("../../../src/core/content/Bullets")
local Core = require("../../../src/core/arc/Core")
local EventType = require("../../../src/core/game/EventType") :: any
local GameService = require("../../../src/core/service/GameService") :: any
local GameState = require("../../../src/core/core/GameState") :: any
local GameStats = require("../../../src/core/game/GameStats") :: any
local Groups = require("../../../src/core/gen/Groups")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle") :: any
local ItemStack = require("../../../src/core/type/ItemStack") :: any
local MassDriverBolt = require("../../../src/core/entities/bullet/MassDriverBolt") :: any
local MockApplication = require("../../../src/core/arc/mock/MockApplication") :: any
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics") :: any
local Num = require("../../../src/core/java/Num")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local OS = require("../../../src/core/arc/util/OS")
local PowerNode: any = require("../../../src/core/world/blocks/power/PowerNode")
local Rules = require("../../../src/core/game/Rules") :: any
local SStat = require("../../../src/core/service/SStat") :: any
local Schematic = require("../../../src/core/game/Schematic") :: any
local Schematics = require("../../../src/core/game/Schematics") :: any
local SectorInfo = require("../../../src/core/game/SectorInfo") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings") :: any
local Sounds: any = require("../../../src/core/gen/Sounds")
local StatusEffects: any = require("../../../src/core/content/StatusEffects")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams") :: any
local TechTree: any = require("../../../src/core/content/TechTree")
local Tile = require("../../../src/core/world/Tile") :: any
local Timer = require("../../../src/core/arc/util/Timer")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local Vars: any = require("../../../src/core/Vars")

local NULL = "null"
local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-services.json"), { null = NULL })
local float = Num.intBitsToFloat

-- The world's size in the vectors.
local SIZE = 40

-- A service that keeps what it is told, and writes down each call.
local Recorder: any = setmetatable({}, GameService)
Recorder.__index = Recorder

function Recorder.new(): any
	local self: any = setmetatable({ calls = {}, achieved = {}, stats = {} }, Recorder)
	GameService.construct(self)
	return self
end

function Recorder.completeAchievement(self: any, name: string)
	table.insert(self.calls, "complete " .. name)
	self.achieved[name] = true
end

function Recorder.clearAchievement(self: any, name: string)
	table.insert(self.calls, "clear " .. name)
	self.achieved[name] = nil
end

function Recorder.isAchieved(self: any, name: string): boolean
	return self.achieved[name] == true
end

function Recorder.getStat(self: any, name: string, def: number): number
	return self.stats[name] or def
end

function Recorder.setStat(self: any, name: string, amount: number)
	table.insert(self.calls, `set {name} {amount}`)
	self.stats[name] = amount
end

function Recorder.storeStats(self: any)
	table.insert(self.calls, "store")
end

function Recorder.said(self: any): { string }
	local calls = self.calls
	self.calls = {}
	return calls
end

-- As if nothing had been achieved or counted: the enums keep that too.
local function forget(service: any)
	table.clear(service.achieved)
	for _, achievement in Achievement.all do
		achievement.completed = false
	end
end

local function forgetStats(service: any)
	table.clear(service.stats)
	for _, stat in SStat.all do
		stat.pending = 0
	end
end

local function pending(): { any }
	local out = {}
	for _, stat in SStat.all do
		if stat.pending ~= 0 then
			table.insert(out, { stat.name, stat.pending } :: { any })
		end
	end
	return out
end

local function names(list: any): { string }
	local out = {}
	for _, x in list do
		table.insert(out, x.name)
	end
	return out
end

local function blockNamed(name: string): any
	return Vars.content:block(name) or error(`no block {name}`)
end

local function unitType(name: string): any
	return Vars.content:unit(name) or error(`no unit {name}`)
end

local function contentNamed(kind: string, name: string): any
	return if kind == "item" then Vars.content:item(name) else blockNamed(name)
end

local function planet(name: string): any
	for _, p in Vars.content:planets() do
		if p.name == name then
			return p
		end
	end
	return error(`no planet {name}`)
end

local function sectorAt(at: any): any
	return if at == NULL then nil else planet(at[1]).sectors:get(at[2])
end

-- A building that is in no world.
local function building(name: string, team: any): any
	return blockNamed(name):newBuilding():create(blockNamed(name), team)
end

-- What shot a bullet, as VectorsLiquidsServices.java's owner writes it.
local function owner(as: any): any
	if as == NULL then
		return nil
	elseif as[1] == "unit" then
		return unitType(as[2]):create(Team.get(as[3]))
	end
	return building(as[2], Team.get(as[3]))
end

local function bullet(bolt: boolean, team: number, by: any): any
	return {
		type = if bolt then MassDriverBolt.new() else Bullets.placeholder,
		team = Team.get(team),
		owner = owner(by),
	}
end

-- The local player, as PlayerComp has it.
local function newPlayer(): any
	local player: any = players.player(1, "me")
	player.components = { PlayerComp = true }
	player.team = Team.derelict
	player.at = nil
	function player.unit(self: any): any
		return self.at
	end
	function player.setUnit(self: any, unit: any?)
		if self.at ~= nil and self.at.controller == self then
			self.at:resetController()
		end
		self.at = unit
		if unit ~= nil then
			unit.team = self.team
			unit.controller = self
		end
	end
	function player.removed() end
	function player.isValidController(): boolean
		return true
	end
	function player.dead(self: any): boolean
		return self.at == nil or not self.at:isValid()
	end
	function player.core(self: any): any
		return self.team:core()
	end
	return player
end

-- The steps that set things up.
local touched: { any } = {}
local before: { [string]: (step: any) -> () } = {
	world = function(step)
		Vars.state.rules.sector = nil
		Vars.state.teams = Teams.new()
		Groups.clear()
		Vars.world:beginMapLoad()
		local tiles = Vars.world:resize(SIZE, SIZE)
		local floors = { Blocks.deepwater, Blocks.mud, Blocks.moss }
		for i = 0, SIZE * SIZE - 1 do
			local past = i % SIZE - step[2]
			local floor = if past < 0 then Blocks.stone else floors[past // 4 + 1] or Blocks.stone
			tiles:seti(i, Tile.new(i % SIZE, i // SIZE, floor, Blocks.air, Blocks.air))
		end
		Vars.world:endMapLoad()
	end,
	forget = function()
		forget(Vars.service)
	end,
	state = function(step)
		local state = Vars.state
		local rules = state.rules
		rules.sector = sectorAt(step[2])
		rules.attackMode, rules.waves, rules.pvp = step[3], step[4], step[5]
		rules.enemyCoreBuildRadius = float(step[6])
		state.wave = step[7]
		state.stats = GameStats.new()
		state.stats.buildingsBuilt, state.stats.buildingsDestroyed = step[8], step[9]
		state.gameOver = step[10]
		state.state = if step[11] then GameState.State.playing else GameState.State.menu
		Vars.player:setUnit(nil)
		Vars.player.team = Team.get(step[12])
	end,
	sector = function(step)
		local s = sectorAt(step[2])
		table.insert(touched, s)
		s.save = if step[3] then {} else nil
		s.info = SectorInfo.new()
		s.info.waves, s.info.attack, s.info.hasCore = step[4], step[5], step[6]
		for _, stat in step[7] do
			local mean = SectorInfo.ExportStat.new()
			mean.mean = float(stat[2])
			s.info.production:put(Vars.content:item(stat[1]), mean)
		end
		for _, item in step[8] do
			s.info.items:set(Vars.content:item(item[1]), item[2])
		end
	end,
	place = function(step)
		Vars.world:tile(step[3], step[4]):setBlock(blockNamed(step[2]), Team.get(step[6]), step[5])
	end,
	items = function(step)
		local items = Vars.world:build(step[2], step[3]).items
		for _, item in step[4] do
			items:set(Vars.content:item(item[1]), item[2])
		end
	end,
	unit = function(step)
		local unit = unitType(step[2]):create(Team.get(step[3]))
		unit:set(float(step[4]), float(step[5]))
		unit:add()
		if step[7] then
			Vars.player:setUnit(unit)
			unit.team = Team.get(step[3])
		end
		unit.elevation = float(step[6])
	end,
	units = function(step)
		Groups.unit:clear()
		for i = 1, step[2] + step[3] do
			local unit = (if i <= step[2] then UnitTypes.poly else UnitTypes.dagger):create(Team.get(step[4]))
			unit:set(8, 8)
			unit:add()
		end
	end,
	["team stats"] = function()
		Vars.state.teams:updateTeamStats()
	end,
}

-- What a step's event is, by its name: from its arguments, the event, or the trigger.
local happens: { [string]: (step: any) -> any } = {
	trigger = function(step)
		return EventType.Trigger[step[2]]
	end,
	UnitDestroy = function(step)
		local unit = unitType(step[2]):create(Team.get(step[3]))
		if step[4] then
			unit:apply(StatusEffects.boss)
		end
		return EventType.UnitDestroyEvent.new(unit)
	end,
	Turn = function()
		return EventType.TurnEvent.new()
	end,
	update = function(step)
		Core.graphics.frameId = step[2]
		return EventType.Trigger.update
	end,
	SaveLoad = function(step)
		Core.graphics.frameId = step[2]
		return EventType.SaveLoadEvent.new(false)
	end,
	newGame = function()
		return EventType.Trigger.newGame
	end,
	BuildingBulletDestroy = function(step)
		return EventType.BuildingBulletDestroyEvent.new(
			building(step[2], Team.get(step[3])),
			bullet(step[4], step[5], step[6])
		)
	end,
	BlockBuildEnd = function(step)
		local by = Team.get(step[5])
		return EventType.BlockBuildEndEvent.new(
			Vars.world:tile(step[2], step[3]),
			if step[4] then UnitTypes.alpha:create(by) else nil,
			by,
			step[6],
			nil
		)
	end,
	boulder = function(step)
		local unit = if step[4] then UnitTypes.alpha:create(Team.crux) else nil
		if unit ~= nil and step[5] then
			Vars.player:setUnit(unit)
		end
		return EventType.BlockBuildEndEvent.new(Vars.world:tile(step[2], step[3]), unit, Team.crux, step[6], nil)
	end,
	SectorLaunchLoadout = function(step)
		local s = sectorAt(step[2])
		local loadout = if step[3]
			then Schematic.new(Seq.with(Schematic.Stile.new(Blocks.coreShard, 0, 0, nil, 0)), StringMap.new(), 3, 3)
			else Vars.schematics:getDefaultLoadout(Blocks.coreShard)
		return EventType.SectorLaunchLoadoutEvent.new(s, s, loadout)
	end,
	UnitCreate = function(step)
		return EventType.UnitCreateEvent.new(unitType(step[2]):create(Team.get(step[3])), nil)
	end,
	UnitControl = function(step)
		local unit = if step[2] == "none"
			then UnitTypes.dagger:create(Team.sharded)
			else building(step[2], Team.sharded):unit()
		return EventType.UnitControlEvent.new(Vars.player, unit)
	end,
	SchematicCreate = function()
		return EventType.SchematicCreateEvent.new(nil)
	end,
	MapMake = function()
		return EventType.MapMakeEvent.new()
	end,
	MapPublish = function()
		return EventType.MapPublishEvent.new()
	end,
	BlockDestroy = function(step)
		return EventType.BlockDestroyEvent.new(Vars.world:tile(step[2], step[3]))
	end,
	Unlock = function(step)
		return EventType.UnlockEvent.new(contentNamed(step[2], step[3]))
	end,
	Research = function(step)
		return EventType.ResearchEvent.new(contentNamed(step[2], step[3]))
	end,
	UnitDrown = function(step)
		local unit = UnitTypes.dagger:create(Team.sharded)
		if step[2] then
			Vars.player:setUnit(unit)
		end
		return EventType.UnitDrownEvent.new(unit)
	end,
	GeneratorPressureExplode = function(step)
		return EventType.GeneratorPressureExplodeEvent.new(building(step[2], Team.sharded))
	end,
	UnitBulletDestroy = function(step)
		return EventType.UnitBulletDestroyEvent.new(
			unitType(step[2]):create(Team.crux),
			bullet(step[3], step[4], step[5])
		)
	end,
	LaunchItem = function(step)
		return EventType.LaunchItemEvent.new(ItemStack.new(Vars.content:item("copper"), step[2]))
	end,
	SectorLaunch = function()
		return EventType.SectorLaunchEvent.new(nil)
	end,
	Wave = function()
		return EventType.WaveEvent.new()
	end,
	Win = function()
		return EventType.WinEvent.new()
	end,
	PlayerJoin = function(step)
		Vars.net.role = if step[2] then "server" else ""
		Groups.player = {
			size = function()
				return step[3]
			end,
		} :: any
		return EventType.PlayerJoin.new(Vars.player)
	end,
	ClientPreConnect = function(step)
		return EventType.ClientPreConnectEvent.new(if step[2] == NULL then nil else { address = step[2] })
	end,
	SectorCapture = function(step)
		Vars.net.role = if step[3] then "client" else ""
		return EventType.SectorCaptureEvent.new(sectorAt(step[2]), true)
	end,
	ClientChat = function(step)
		return EventType.ClientChatEvent.new(step[2])
	end,
}
happens.circle, happens.transports = happens.BlockBuildEnd, happens.BlockBuildEnd

local function carried(event: any): (step: any) -> any
	return function(step)
		local team = Team.get(step[4])
		local carrier, unit = UnitTypes.oct:create(team), nil :: any
		if step[3] then
			unit = unitType(step[5]):create(team)
			unit:set(float(step[6]), float(step[7]))
		end
		if step[2] then
			Vars.player:setUnit(carrier)
		end
		return event.new(carrier, unit)
	end
end
happens.Pickup, happens.PayloadDrop = carried(EventType.PickupEvent), carried(EventType.PayloadDropEvent)

local function fire(list: listeners.Listeners, event: any)
	local key = getmetatable(event) or event
	for _, entry in list do
		if entry.class == key then
			entry.listener(event)
		end
	end
end

local function scheduled(): any
	return (Timer.instance() :: any).tasks
end

-- The check every two seconds, after the step that says what power graph it is for.
local function check(graph: any)
	if graph == nil then
		return scheduled():first().run()
	end
	local count, samples, each, charge, capacity = graph[2], graph[3], float(graph[4]), float(graph[5]), float(graph[6])
	local first = Vars.world:build(20, 20)
	for i = 1, count - 1 do
		local other = Vars.world:build(20 + i * 3, 20).power.graph
		if other ~= first.power.graph then
			first.power.graph:addGraph(other)
		end
	end
	for i = 0, count - 1 do
		Vars.world:build(20 + i * 3, 20).power.status = charge
	end
	for _ = 1, samples do
		first.power.graph.powerBalance:add(each)
	end
	local consumer = first.block.consPower
	local old = consumer.capacity
	consumer.capacity = capacity
	scheduled():first().run()
	consumer.capacity = old
end

local function unlock(content: any)
	content.unlocked = true
end

-- A headless game with a world and the vectors' player, and everything put back after.
local function game(run: () -> ())
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	-- What Prop's constructor gives them once blocks have their sounds.
	for _, name in { "boulder", "snow-boulder", "stone-wall" } do
		blockNamed(name).breakSound = Sounds.rockBreak
	end
	Core.settings = Settings.new()
	Vars.initWorld()
	Vars.headless = true
	Vars.schematics = Schematics.new()
	Vars.player = newPlayer()
	Core.app = MockApplication.new()
	Core.graphics = MockGraphics.new()
	Vars.net = {
		role = "",
		client = function(self: any)
			return self.role == "client"
		end,
		server = function(self: any)
			return self.role == "server"
		end,
		active = function(self: any)
			return self.role ~= ""
		end,
	}
	local maxRange, playerGroup = PowerNode.maxRange, Groups.player
	local username = OS.username
	local ok, err = pcall(run)
	OS.username = username
	Groups.player, PowerNode.maxRange = playerGroup, maxRange
	Timer.instance():clear()
	forget(Vars.service)
	forgetStats({ stats = {} })
	Groups.clear()
	-- The game goes, and its world with it.
	Vars.init()
	if not ok then
		error(err, 0)
	end
end

local function live(number: number, life: any)
	local service = Recorder.new()
	Vars.service = service
	forget(service)
	forgetStats(service)
	Vars.state.rules = Rules.new()
	Vars.state.rules.disableUnitCap = true
	Vars.state.gameOver = false
	Vars.state.state = GameState.State.menu
	Core.settings:clear()
	for _, content in { Vars.content:items(), Vars.content:blocks(), Vars.content:units(), Vars.content:liquids() } do
		for _, c in content do
			c.unlocked = false
		end
	end
	for _, node in TechTree.all do
		node.content.unlocked = false
	end

	for _, step in life.made do
		if step[1] == "unlock" then
			unlock(contentNamed(step[2], step[3]))
		elseif step[1] == "unlock all" then
			for _, node in TechTree.all do
				unlock(node.content)
			end
		elseif step[1] == "stat" then
			service.stats[step[2]] = step[3]
		elseif step[1] == "hold all" then
			for _, s in planet("serpulo").sectors do
				s.save, s.info = {}, SectorInfo.new()
				s.info.waves, s.info.hasCore = false, true
				table.insert(touched, s)
			end
		elseif step[1] == "built" then
			for i, key in { "blocks-built", "units-built" } do
				local set = ObjectSet.new()
				set:addAll(step[i + 1])
				Core.settings:putJson(key, "java.lang.String", set)
			end
		else
			before[step[1]](step)
		end
	end
	local bundle = Core.bundle
	if life.ok then
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:setProperties(ObjectMap.of("ok", ""))
	end
	Vars.clientLoaded = life.loaded
	Timer.instance():clear()

	local _, list = listeners.capture(function()
		service:init()
	end)
	assert.equal(service:said(), life.first, `life {number}, made`)
	if not life.loaded then
		assert.equal(#list, 1)
		assert.equal(list[1].class, EventType.ClientLoadEvent)
		local _, more = listeners.capture(function()
			list[1].listener(nil)
		end)
		list = more
	end
	Core.bundle = bundle
	assert.equal(service:said(), life["then"], `life {number}, loaded`)
	assert.equal(scheduled().size, 1)
	assert.equal({ scheduled():first().intervalMillis, scheduled():first().repeatCount }, { 2000, -1 })
	if life.sets[1] ~= NULL then
		for i, field in { "allTransportSerpulo", "allTransportErekir", "allSerpuloBlocks", "allErekirBlocks" } do
			assert.equal(names(service[field]), life.sets[i], field)
		end
	end

	local graph: any = nil
	for i, step in life.steps do
		if step[1] == "graph" then
			graph = step
		elseif step[1] ~= "do" then
			before[step[1]](step)
		else
			local does = step[2]
			Vars.net.role = ""
			local group = Groups.player
			local ok, err = pcall(function()
				if does[1] == "check" then
					check(graph)
					Groups.unit:clear()
				else
					fire(list, happens[does[1]](does))
				end
			end)
			Groups.player = group
			local label = `life {number}, step {i}, {serde.encode("json", does)}`
			assert.truthy(ok, `{label}: {err}`)
			if does[1] == "update" or does[1] == "SaveLoad" then
				Vars.player:setUnit(nil)
				Groups.unit:clear()
			end
			graph = nil
			assert.equal(
				{ service:said(), pending(), service.blocksBuilt.size, service.unitsBuilt.size } :: { any },
				{ step[3], step[4], step[5], step[6] } :: { any },
				label
			)
		end
	end

	for i, key in { "units-built", "blocks-built" } do
		local built = {}
		for _, name in Core.settings:getJson(key, ObjectSet, "java.lang.String", ObjectSet.new) do
			table.insert(built, name)
		end
		table.sort(built)
		assert.equal(built, life.built[i], `life {number}, {key}`)
	end
	for _, s in touched do
		s.save, s.info = nil, SectorInfo.new()
	end
	table.clear(touched)
end

return keep({ Core, Vars }, {
	["the stats and the achievements are upstream's, in its order"] = function()
		assert.equal(names(SStat.all), java.enums[1])
		local achievements = {}
		for i, a in Achievement.all do
			assert.equal(a.ordinal, i - 1)
			assert.equal(Achievement[a.name], a)
			table.insert(
				achievements,
				{ a.name, if a:stat() == nil then NULL else a:stat().name, a.statGoal } :: { any }
			)
		end
		assert.equal(achievements, java.enums[2])
	end,

	["stats count, and complete what depends on them"] = function()
		local service = Recorder.new()
		Vars.service = service
		for i, step in java.stats do
			if step[1] then
				forget(service)
				forgetStats(service)
			end
			local op, name, amount = step[2], step[3], step[4]
			local on = SStat[name] or Achievement[name]
			local result: any = nil
			if op == "one" then
				on:add()
			elseif op == "flushAll" then
				SStat.flushAll()
			elseif op == "outside" then
				service.achieved[name] = true
			elseif op == "add" or op == "max" or op == "set" then
				on[op](on, amount)
			else
				result = on[op](on)
			end
			assert.equal(if result == nil then NULL else result, step[5], `step {i}, {op} {name}`)
			assert.equal(service:said(), step[6], `step {i}, {op} {name} {amount}`)
		end
		forget(service)
		forgetStats(service)
	end,

	["the service completes what Java's does, over whole lives"] = function()
		game(function()
			for number, life in java.lives do
				live(number, life)
			end
		end)
	end,

	["nothing is achieved while the console is open, but opening it"] = function()
		local service = Recorder.new()
		Vars.service = service
		local shown = true
		Vars.ui = {
			consolefrag = {
				shown = function()
					return shown
				end,
			},
		}
		local username = OS.username
		OS.username = "someone"
		Achievement.openWiki:complete()
		assert.equal(service:said(), {})
		Achievement.openConsole:complete()
		assert.equal(service:said(), { "complete openConsole", "store" })
		OS.username = "anuke"
		Achievement.openWiki:complete()
		assert.equal(service:said(), { "complete openWiki", "store" })
		OS.username = username
		shown = false
		Achievement.drown:complete()
		assert.equal(service:said(), { "complete drown", "store" })
		Vars.ui.consolefrag = nil
		Achievement.researchAll:complete()
		assert.equal(service:said(), { "complete researchAll", "store" })
		forget(service)
	end,

	["the game's own service keeps nothing"] = function()
		local service = GameService.new()
		assert.equal(getmetatable(Vars.service), GameService)
		assert.equal(service:enabled(), false)
		service:completeAchievement("drown")
		assert.equal(service:isAchieved("drown"), false)
		service:clearAchievement("drown")
		service:setStat("mapsMade", 5)
		service:storeStats()
		assert.equal(service:getStat("mapsMade", 3), 3)
	end,

	["a mod is an achievement"] = function()
		game(function()
			Vars.service = Recorder.new()
			for size = 0, 1 do
				forget(Vars.service)
				Vars.clientLoaded = true
				Vars.mods = {
					list = function()
						return { size = size }
					end,
				}
				listeners.capture(function()
					Vars.service:init()
				end)
				assert.equal(table.find(Vars.service:said(), "complete installMod") ~= nil, size > 0)
			end
		end)
	end,
})
