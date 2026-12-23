--!strict
-- Rodustry: original file (GPL-3.0).
-- The game loop (src/core/core/Logic.luau), on what parity/scenarios doesn't cover: the wave timer's pauses, what a
-- loaded sector and a captured one set off, what a second Logic does to the first, and the partial port refusing what it
-- can't do yet.

local assert = require("../../assert")
local BaseRegistry: any = require("../../../src/core/ai/BaseRegistry")
local baseparts: any = require("../../baseparts")
local Blocks: any = require("../../../src/core/content/Blocks")
local Call: any = require("../../../src/core/gen/Call")
local Core = require("../../../src/core/arc/Core")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local GameState = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local ItemStack: any = require("../../../src/core/type/ItemStack")
local Items: any = require("../../../src/core/content/Items")
local Logic = require("../../../src/core/core/Logic")
local MapObjectives: any = require("../../../src/core/game/MapObjectives")
local MockSettings: any = require("../../../src/core/arc/mock/MockSettings")
local SectorInfo = require("../../../src/core/game/SectorInfo")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Teams: any = require("../../../src/core/game/Teams")
local Time = require("../../../src/core/arc/util/Time")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local Vars = require("../../../src/core/Vars")

local keep = require("../../keep")
local latest = require("../../latest")

local content: any = nil

-- Each test in a world of its own, with a Logic of its own, whose listeners go with it.
local function games(tests: { [string]: (logic: Logic.Logic) -> () }): { [string]: () -> () }
	local out: { [string]: () -> () } = {}
	for name, test in tests do
		out[name] = function()
			if not latest(content) then
				Vars.init()
				Vars.content:createBaseContent()
				Vars.content:init()
				content = Vars.content
			end
			Vars.content = content
			Vars.headless = true
			Core.app = nil :: any
			Time.setDeltaProvider(function()
				return 1
			end)
			local ok, err = true, nil :: any
			local drop = Events.collect(function()
				ok, err = pcall(function()
					Vars.initWorld()
					test(Logic.new())
				end)
			end)
			Groups.clear()
			Time.clear()
			drop()
			if not ok then
				error(err, 0)
			end
		end
	end
	return keep({ Vars, Core }, out)
end

local function start(logic: Logic.Logic, rules: { [string]: any })
	logic:reset()
	Vars.world:resize(20, 20):fill()
	for key, value in rules do
		(Vars.state.rules :: any)[key] = value
	end
	logic:play()
end

local function enemy(): any
	local unit = UnitTypes.dagger:create(Vars.state.rules.waveTeam)
	unit:set(80, 80)
	unit:add()
	return unit
end

return games({
	["play waits twice the spacing, or the initial spacing when one is set"] = function(logic)
		start(logic, { waves = true, canGameOver = false, waveSpacing = 100 })
		assert.equal(Vars.state.wavetime, 200)
		assert.truthy(Vars.state:isPlaying())
		start(logic, { waves = true, canGameOver = false, waveSpacing = 100, initialWaveSpacing = 30 })
		assert.equal(Vars.state.wavetime, 30)
		start(logic, { waves = true, canGameOver = false, waveSpacing = 100, initialWaveSpacing = 1 })
		assert.equal(Vars.state.wavetime, 1)
	end,

	["state.tick counts the frame's length, and nothing for one that has none"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		local seconds = 0.5
		Core.graphics = {
			getDeltaTime = function()
				return seconds
			end,
			-- As every Graphics of Java's has: what times a frame asks for its number.
			getFrameId = function(): number
				return 1
			end,
		} :: any
		logic:update()
		assert.equal(Vars.state.tick, 30)
		seconds = 0 / 0
		logic:update()
		seconds = math.huge
		logic:update()
		assert.equal(Vars.state.tick, 30)
		assert.equal(Vars.state.updateId, 3)
	end,

	["the timer waits for enemies when waitEnemies is on"] = function(logic)
		start(logic, { waves = true, canGameOver = false, waitEnemies = true, waveSpacing = 100 })
		local units = { enemy(), enemy(), enemy() }
		logic:update()
		assert.equal(Vars.state.enemies, 3)
		assert.truthy(logic:isWaitingWave())
		assert.equal(Vars.state.wavetime, 200, "paused")
		for _, unit in units do
			unit:remove()
		end
		logic:update()
		assert.equal(Vars.state.enemies, 0)
		assert.equal(Vars.state.wavetime, 199)
	end,

	["the timer waits past the win wave while enemies live"] = function(logic)
		start(logic, { waves = true, canGameOver = false, winWave = 2, waveSpacing = 100 })
		local unit = enemy()
		Vars.state.wave = 2
		logic:update()
		assert.truthy(logic:isWaitingWave())
		assert.equal(Vars.state.wavetime, 200, "paused")
		Vars.state.wave = 1
		assert.equal(logic:isWaitingWave(), false)
		logic:update()
		assert.equal(Vars.state.wavetime, 199)
		Vars.state.wave = 2
		unit:remove()
		logic:update()
		assert.equal(logic:isWaitingWave(), false)
		Vars.state.rules.winWave = 1
		Vars.state.wave = 1
		Vars.state.enemies = 1
		assert.truthy(logic:isWaitingWave(), "the first wave can be the last")
	end,

	["a unit that isn't of the wave team is no enemy to wait for"] = function(logic)
		start(logic, { waves = true, canGameOver = false, waitEnemies = true, unitCap = 5 })
		local unit = UnitTypes.dagger:create(Vars.state.rules.defaultTeam)
		unit:set(80, 80)
		unit:add()
		logic:update()
		assert.equal(Vars.state.enemies, 0)
		assert.equal(logic:isWaitingWave(), false)
	end,

	["runWave advances the wave, resets the timer and fires WaveEvent"] = function(logic)
		start(logic, { waves = true, canGameOver = false, waveSpacing = 50 })
		local fired = 0
		Events.on(EventType.WaveEvent, function(_)
			fired += 1
		end)
		logic:runWave()
		assert.equal(Vars.state.wave, 2)
		assert.equal(Vars.state.wavetime, 50)
		assert.equal(fired, 1)
	end,

	["reset fires a state change back to the menu"] = function(logic)
		start(logic, { waves = true, canGameOver = false })
		local seen = {}
		Events.on(EventType.StateChangeEvent, function(e)
			table.insert(seen, `{e.from.name}->{e.to.name}`)
		end)
		logic:reset()
		assert.equal(seen, { "playing->menu" })
		assert.equal(Vars.state:getState(), GameState.State.menu)
	end,

	["reset drops the world's tiles, its units and what was timed"] = function(logic)
		start(logic, { waves = true, canGameOver = false })
		enemy()
		local ran = false
		Time.run(1, function()
			ran = true
		end)
		logic:update()
		assert.equal(Groups.unit:size(), 1)
		ran = false
		Time.run(1, function()
			ran = true
		end)
		logic:reset()
		assert.equal(Groups.unit:size(), 0)
		assert.equal(Vars.world:width(), 0)
		Time.update()
		Time.update()
		assert.equal(ran, false)
	end,

	["a new Logic takes the last one's place: an event counts once"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		local second = Logic.new()
		start(second, { waves = false, canGameOver = false })
		Events.fire(EventType.UnitDestroyEvent.new(enemy()))
		assert.equal(Vars.state.stats.enemyUnitsDestroyed, 1)
	end,

	["a game with a loss in it ends, and one that can't end goes on"] = function(logic)
		local over = {}
		Events.on(EventType.GameOverEvent, function(e)
			table.insert(over, e.winner.name)
		end)
		start(logic, { waves = true, canGameOver = false })
		logic:update()
		assert.equal(over, {})
		assert.equal(Vars.state.gameOver, false)
		start(logic, { waves = true })
		logic:update()
		logic:update()
		assert.equal(over, { "crux" }, "once")
		assert.truthy(Vars.state.gameOver)
	end,

	["a payload set down takes the plans under it off its own team's queue"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		local team = Vars.state.rules.defaultTeam
		local plans = team:data().plans
		local function plan(x: number, y: number)
			plans:addLast(Teams.BlockPlan.new(x, y, 0, Blocks.copperWall, nil))
		end
		plan(5, 5)
		plan(9, 9)
		plan(6, 6)
		local under = plans:last()
		Vars.world:tile(5, 5):setBlock(Blocks.container, team)
		Events.fire(EventType.PayloadDropEvent.newBuilding(nil, Vars.world:tile(5, 5).build))
		assert.equal(plans.size, 1)
		assert.equal(plans:first().x, 9)
		assert.equal({ under.removed, plans:first().removed }, { true, false }, "whoever holds the plan sees it went")
		-- a unit set down has no build
		Events.fire(EventType.PayloadDropEvent.new(nil, enemy()))
		assert.equal(plans.size, 1)
	end,

	["only what can be rebuilt is queued, and only when it falls with ghostBlocks on"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		local team = Vars.state.rules.defaultTeam
		local function fall(block: any): number
			local tile = Vars.world:tile(5, 5)
			tile:setBlock(block, team)
			Events.fire(EventType.BlockDestroyEvent.new(tile))
			tile:remove()
			return team:data().plans.size
		end
		assert.equal(fall(Blocks.shockMine), 1)
		Blocks.copperWall.rebuildable = false
		local ok, queued = pcall(fall, Blocks.copperWall)
		Blocks.copperWall.rebuildable = true
		assert.truthy(ok)
		assert.equal(queued, 1)
		Vars.state.rules.ghostBlocks = false
		assert.equal(fall(Blocks.copperWall), 1)
		Vars.state.rules.ghostBlocks = true
		assert.equal(fall(Blocks.copperWall), 1, "in the place of the plan that was there")
		assert.equal(team:data().plans:first().block, Blocks.copperWall)
	end,

	["the stats count what the player's team builds and takes down, and no other's"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		local rules, stats = Vars.state.rules, Vars.state.stats
		local tile = Vars.world:tile(5, 5)
		tile:setBlock(Blocks.copperWall, rules.defaultTeam)
		local function finished(unit: any, team: any, breaking: boolean)
			Events.fire(EventType.BlockBuildEndEvent.new(tile, unit, team, breaking, nil))
		end
		finished(nil, rules.waveTeam, false)
		finished(enemy(), rules.waveTeam, true)
		assert.equal({ stats.buildingsBuilt, stats.buildingsDeconstructed }, { 0, 0 })
		assert.equal(stats.placedBlockCount:get(Blocks.copperWall), 0)
		finished(nil, rules.defaultTeam, false)
		finished(enemy(), rules.defaultTeam, true)
		assert.equal({ stats.buildingsBuilt, stats.buildingsDeconstructed }, { 1, 1 })
		assert.equal(stats.placedBlockCount:get(Blocks.copperWall), 1)
		-- a unit of the player's that takes a derelict block down
		finished({ team = rules.defaultTeam }, Team.derelict, true)
		assert.equal(stats.buildingsDeconstructed, 2)
	end,

	["the stats count the units the player's team makes"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		local rules, stats = Vars.state.rules, Vars.state.stats
		Events.fire(EventType.UnitCreateEvent.new({ team = rules.waveTeam }))
		assert.equal(stats.unitsCreated, 0)
		Events.fire(EventType.UnitCreateEvent.new({ team = rules.defaultTeam }))
		assert.equal(stats.unitsCreated, 1)
	end,

	["the server's administration is saved with the settings, in the menu and as the game closes"] = function(logic)
		local saved = 0
		Vars.netServer = {
			admins = {
				forceSave = function(_self: any)
					saved += 1
				end,
			},
		} :: any
		local settings = MockSettings.new()
		local modified = true
		settings.modified = function()
			return modified
		end
		Core.settings = settings
		logic:reset()
		saved = 0
		logic:update()
		assert.equal(saved, 1)
		modified = false
		logic:update()
		assert.equal(saved, 1, "nothing to save")
		modified = true
		start(logic, { waves = false, canGameOver = false })
		saved = 0
		logic:update()
		assert.equal(saved, 0, "not while the game plays")
		logic:dispose()
		assert.equal(saved, 1)
	end,

	["a call to clear the objectives does"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		local objectives = Vars.state.rules.objectives
		objectives.all:add(MapObjectives.TimerObjective.new("wait", 60))
		Call.clearObjectives()
		assert.equal(objectives.all.size, 0)
	end,

	["a sector's world load gives the wave team its planet's factory delay, unless it has one"] = function(logic)
		local serpulo = Vars.content:planet("serpulo")
		local usual = serpulo.enemyFactoryActivationDelay
		assert.equal(usual, 7200)
		local function delayOf(planetDelay: number, own: number): number
			logic:reset()
			local rules: any = Vars.state.rules
			rules.sector = serpulo.sectors:get(15)
			serpulo.enemyFactoryActivationDelay = planetDelay
			rules.waveTeam:rules().unitFactoryActivationDelay = own
			Events.fire(EventType.WorldLoadEvent.new())
			serpulo.enemyFactoryActivationDelay = usual
			return rules.waveTeam:rules().unitFactoryActivationDelay
		end
		assert.equal(delayOf(usual, 0), 7200)
		assert.equal(delayOf(usual, 60), 60)
		assert.equal(delayOf(1, 0), 1)
		assert.equal(delayOf(-5, 0), 0)
	end,

	["a loaded sector takes its info and its planet's rules; a fresh map only the campaign's"] = function(logic)
		local serpulo = Vars.content:planet("serpulo")
		local sector = serpulo.sectors:get(15)
		local info, saved = sector.info, 0
		sector.info = SectorInfo.new()
		sector.saveInfo = function()
			saved += 1
		end
		local ok, err = pcall(function()
			local function load(isMap: boolean): any
				logic:reset()
				local rules: any = Vars.state.rules
				rules.sector = sector
				rules.waveTeam = Team.malis
				rules.coreIncinerates, rules.canGameOver, rules.allowEditRules = false, false, true
				sector.info.hasCore = false
				sector.info.winWave = 12
				Events.fire(EventType.SaveLoadEvent.new(isMap))
				return rules
			end
			local rules = load(true)
			assert.equal({ rules.coreIncinerates, rules.canGameOver, rules.allowEditRules }, { true, true, false })
			assert.equal(rules.waveTeam, Team.malis)
			assert.equal({ sector.info.hasCore, saved }, { false, 0 } :: { any })
			rules = load(false)
			assert.equal({ rules.coreIncinerates, rules.canGameOver, rules.allowEditRules }, { true, true, false })
			assert.equal(rules.waveTeam, Team.crux, "the planet's")
			assert.equal(rules.winWave, 12, "the info's")
			assert.equal({ sector.info.hasCore, saved }, { true, 1 } :: { any })
		end)
		sector.info, sector.saveInfo = info, nil
		if not ok then
			error(err, 0)
		end
	end,

	["a planet's generator hears of its sectors, but not on a client"] = function(logic)
		local serpulo = Vars.content:planet("serpulo")
		local sector = serpulo.sectors:get(15)
		local generator = serpulo.generator
		local heard: { any } = {}
		serpulo.generator = {
			onSectorCaptured = function(_self: any, it: any)
				table.insert(heard, { "captured", it.id })
			end,
			onSectorLost = function(_self: any, it: any)
				table.insert(heard, { "lost", it.id })
			end,
		}
		local ok, err = pcall(function()
			start(logic, { waves = false, canGameOver = false })
			Vars.world:tile(3, 3):setBlock(Blocks.router, Vars.state.rules.waveTeam)
			Events.fire(EventType.SectorCaptureEvent.new(sector, false))
			assert.equal(Vars.world:build(3, 3).team, Vars.state.rules.waveTeam, "another sector's capture")
			Events.fire(EventType.SectorLoseEvent.new(sector))
			assert.equal(heard, { { "captured", 15 }, { "lost", 15 } })
			serpulo.generator = nil
			Events.fire(EventType.SectorCaptureEvent.new(sector, false))
			Events.fire(EventType.SectorLoseEvent.new(sector))
		end)
		serpulo.generator = generator
		if not ok then
			error(err, 0)
		end
	end,

	["the first wave can win the game, and a win wave of 0 never does"] = function(logic)
		start(logic, { waves = true, canGameOver = false, winWave = 1, waveSpacing = 100 })
		assert.equal(Vars.state.wave, 1)
		assert.truthy(logic:isWaitingWave() == false)
		local over = 0
		Events.on(EventType.GameOverEvent, function(_)
			over += 1
		end)
		Vars.state.rules.canGameOver = true
		Vars.world:tile(10, 10):setBlock(Blocks.coreShard, Vars.state.rules.defaultTeam)
		logic:checkGameState()
		assert.equal(over, 1)
		Vars.state.gameOver = false
		Vars.state.rules.winWave = 0
		logic:checkGameState()
		assert.equal(over, 1)
	end,

	["a loadout stops at what the core can store"] = function(logic)
		logic:reset()
		Vars.world:resize(20, 20):fill()
		local rules = Vars.state.rules
		rules.waves = false
		rules.canGameOver = false
		Vars.world:tile(10, 10):setBlock(Blocks.coreShard, rules.defaultTeam)
		local core = rules.defaultTeam:data():core()
		local most = core.storageCapacity
		rules.loadout = Seq.with(
			ItemStack.new(Items.copper, most - 10),
			ItemStack.new(Items.copper, 500),
			ItemStack.new(Items.lead, most + 1)
		)
		core.items:set(Items.silicon, 7)
		core.health = 1
		logic:play()
		assert.equal(core.items:get(Items.copper), most)
		assert.equal(core.items:get(Items.lead), most)
		assert.equal(core.items:get(Items.silicon), 0, "what was there goes")
		assert.equal(core.health, core.maxHealth, "and it is healed")
	end,

	["a capture outside the campaign ends the waves and the attack"] = function(logic)
		start(logic, { waves = true, canGameOver = false, attackMode = true })
		local captured = 0
		Events.on(EventType.SectorCaptureEvent, function(_)
			captured += 1
		end)
		Logic.sectorCapture()
		assert.equal({ Vars.state.rules.waves, Vars.state.rules.attackMode }, { false, false })
		assert.equal(captured, 0)
	end,

	["a game over told to a client says whether its player won"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		local rules = Vars.state.rules
		Vars.player = { team = rules.defaultTeam } :: any
		Logic.updateGameOver(rules.defaultTeam)
		assert.equal({ Vars.state.gameOver, Vars.state.won }, { true, false }, "headless, no one has")
		Vars.headless = false
		Logic.updateGameOver(rules.defaultTeam)
		assert.equal(Vars.state.won, true)
		Logic.updateGameOver(rules.waveTeam)
		assert.equal(Vars.state.won, false)
	end,

	["buildAi gives a team one builder, but not in PvP"] = function(logic)
		start(logic, { waves = false, canGameOver = false })
		-- Whether the builder tries a part is chance, so it has the game's.
		Vars.bases = BaseRegistry.new()
		baseparts.use(function()
			Vars.bases:load()
		end)
		local rules = Vars.state.rules
		local data = rules.waveTeam:data()
		Vars.world:tile(10, 10):setBlock(Blocks.coreShard, rules.waveTeam)
		rules.waveTeam:rules().buildAi = true
		rules.pvp = true
		logic:update()
		assert.equal(data.buildAi, nil)
		rules.pvp = false
		logic:update()
		local builder = data.buildAi
		assert.truthy(builder ~= nil)
		assert.equal(
			data:core().items:get(Items.copper),
			data:core():getMaximumAccepted(Items.copper),
			"it fills the core"
		)
		logic:update()
		assert.truthy(rawequal(data.buildAi, builder))
	end,

	["a client's game over is shown three seconds later, and its server's silence isn't an error"] = function(logic)
		start(logic, { waves = true, canGameOver = false })
		local shown: { any } = {}
		local quiet = 0
		Vars.player = { team = Vars.state.rules.waveTeam } :: any
		Vars.ui = {
			restart = {
				show = function(_: any, winner: any)
					table.insert(shown, winner)
				end,
			},
		}
		Vars.netClient = {
			setQuiet = function()
				quiet += 1
			end,
		} :: any
		Vars.state.wave = 7
		Logic.gameOver(Vars.state.rules.waveTeam)
		assert.equal({ Vars.state.stats.wavesLasted, Vars.state.won, quiet, #shown } :: { any }, { 7, true, 1, 0 })
		Time.delta = 1
		for _ = 1, 179 do
			Time.update()
		end
		assert.equal(#shown, 0)
		for _ = 1, 2 do
			Time.update()
		end
		assert.equal(#shown, 1)
		assert.truthy(rawequal(shown[1], Vars.state.rules.waveTeam))
		Logic.gameOver(Vars.state.rules.defaultTeam)
		assert.equal(Vars.state.won, false)
		Time.clear()
	end,
})
