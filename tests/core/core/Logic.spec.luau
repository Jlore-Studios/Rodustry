--!strict
-- Rodustry: original file (GPL-3.0).
-- The game loop (src/core/core/Logic.luau), on what parity/scenarios doesn't cover: the wave timer's pauses, and the
-- partial port refusing what it can't do yet.

local assert = require("../../assert")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local GameState = require("../../../src/core/core/GameState")
local Logic = require("../../../src/core/core/Logic")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local logic = Logic.new()

local function start(rules: { [string]: any })
	Time.setDeltaProvider(function()
		return 1
	end)
	logic:reset()
	for key, value in rules do
		(Vars.state.rules :: any)[key] = value
	end
	logic:play()
end

return {
	["play waits twice the spacing, or the initial spacing when one is set"] = function()
		start({ waves = true, canGameOver = false, waveSpacing = 100 })
		assert.equal(Vars.state.wavetime, 200)
		assert.truthy(Vars.state:isPlaying())
		start({ waves = true, canGameOver = false, waveSpacing = 100, initialWaveSpacing = 30 })
		assert.equal(Vars.state.wavetime, 30)
	end,

	["the timer waits for enemies when waitEnemies is on"] = function()
		start({ waves = true, canGameOver = false, waitEnemies = true, waveSpacing = 100 })
		Vars.state.enemies = 3
		assert.truthy(logic:isWaitingWave())
		logic:update()
		assert.equal(Vars.state.wavetime, 200, "paused")
		Vars.state.enemies = 0
		logic:update()
		assert.equal(Vars.state.wavetime, 199)
	end,

	["the timer waits past the win wave while enemies live"] = function()
		start({ waves = true, canGameOver = false, winWave = 2 })
		Vars.state.wave = 2
		Vars.state.enemies = 1
		assert.truthy(logic:isWaitingWave())
		Vars.state.wave = 1
		assert.equal(logic:isWaitingWave(), false)
	end,

	["runWave advances the wave, resets the timer and fires WaveEvent"] = function()
		start({ waves = true, canGameOver = false, waveSpacing = 50 })
		local fired = 0
		local listener = function(_)
			fired += 1
		end
		Events.on(EventType.WaveEvent, listener)
		logic:runWave()
		Events.remove(EventType.WaveEvent, listener)
		assert.equal(Vars.state.wave, 2)
		assert.equal(Vars.state.wavetime, 50)
		assert.equal(fired, 1)
	end,

	["reset fires a state change back to the menu"] = function()
		start({ waves = true, canGameOver = false })
		local seen = {}
		local listener = function(e)
			table.insert(seen, `{e.from.name}->{e.to.name}`)
		end
		Events.on(EventType.StateChangeEvent, listener)
		logic:reset()
		Events.remove(EventType.StateChangeEvent, listener)
		assert.equal(seen, { "playing->menu" })
		assert.equal(Vars.state:getState(), GameState.State.menu)
	end,

	["what isn't ported yet errors instead of diverging"] = function()
		start({ waves = true })
		assert.errors(function()
			logic:update()
		end, "checkGameState")
		start({ waves = true, canGameOver = false, fog = true })
		assert.errors(function()
			logic:update()
		end, "fog")
	end,
}
