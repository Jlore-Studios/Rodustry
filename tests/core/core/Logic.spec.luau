--!strict
-- Rodustry: original file (GPL-3.0).
-- The game loop (src/core/core/Logic.luau), on what parity/scenarios doesn't cover: the wave timer's pauses, what a
-- second Logic does to the first, and the partial port refusing what it can't do yet.

local assert = require("../../assert")
local Core = require("../../../src/core/arc/Core")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local GameState = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local Logic = require("../../../src/core/core/Logic")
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

	["what isn't ported yet errors instead of diverging"] = function(logic)
		start(logic, { waves = true, canGameOver = false })
		assert.errors(function()
			Logic.gameOver(Vars.state.rules.waveTeam)
		end, "not yet ported")
	end,
})
