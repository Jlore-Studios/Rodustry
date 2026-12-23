--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/Logic.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the wave countdown and the entities' updates so far.

-- Logic module. Handles all logic for entities and waves. Handles game state events. Does not store any game state
-- itself.
--
-- This class should not call any outside methods to change state of modules, but instead fire events.
--
-- Partial (port/status.json): play(), reset(), runWave(), isWaitingWave(), updateEntities(), and in update() the wave
-- countdown, the weather's attributes and the entities. The other steps are marked "not yet ported" where they go.
local Events = require("../arc/Events")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")
local EventType = require("../game/EventType")
local GameState = require("./GameState")
local Groups = require("../gen/Groups")

local f32 = Num.f32
local Trigger = EventType.Trigger

local Logic = {}
Logic.__index = Logic

export type Logic = typeof(setmetatable({}, Logic))

local function notPorted(what: string): never
	error(`Logic: {what} is not ported yet`, 2)
end

function Logic.new(): Logic
	-- Not yet ported: the constructor's listeners (blocks destroyed and built, sector capture and loss, the campaign's
	-- launch and research events). Each needs the world or the campaign.
	return setmetatable({}, Logic)
end

-- The campaign's wave time multiplier, or 1 outside the campaign.
local function waveTimeMultiplier(state: GameState.GameState): number
	if state:isCampaign() then
		return notPorted("the campaign's wave time multiplier")
	end
	return 1
end

-- Starts the game: the state goes to playing, and the first wave waits twice the wave spacing (or the initial spacing).
function Logic.play(_self: Logic)
	local state = Vars.state
	state:set(GameState.State.playing)
	-- grace period of 2x wave time before game starts
	state.wavetime = f32(
		(if state.rules.initialWaveSpacing <= 0 then state.rules.waveSpacing * 2 else state.rules.initialWaveSpacing)
			* waveTimeMultiplier(state)
	)
	-- Not yet ported: state.stats = new GameStats().
	Events.fire(EventType.PlayEvent.new())

	-- Not yet ported: adding the starting items to each team's core. There are no cores yet.
end

function Logic.reset(_self: Logic)
	Groups.clear()
	Time.clear()
	Events.fire(EventType.ResetEvent.new())
	-- Not yet ported: world.tiles = new Tiles(0, 0).

	Vars.state.data:unload()
	local prev = Vars.state:getState()
	-- recreate gamestate - sets state to menu
	Vars.state = GameState.new()
	-- fire change event, since it was technically changed
	Events.fire(EventType.StateChangeEvent.new(prev, GameState.State.menu))

	-- Core.settings.manualSave(): the core keeps no settings.
end

function Logic.skipWave(self: Logic)
	self:runWave()
end

function Logic.runWave(_self: Logic)
	local state = Vars.state
	-- A game without a world (Vars.initWorld) has nowhere to spawn them.
	if Vars.spawner ~= nil then
		Vars.spawner:spawnEnemies()
	end
	state.wave += 1
	state.wavetime = f32(state.rules.waveSpacing * waveTimeMultiplier(state))

	Events.fire(EventType.WaveEvent.new())
end

-- Whether the wave timer is paused due to enemies.
function Logic.isWaitingWave(_self: Logic): boolean
	local state = Vars.state
	return (state.rules.waitEnemies or (state.wave >= state.rules.winWave and state.rules.winWave > 0))
		and state.enemies > 0
end

-- Not yet ported: PerfCounter's timings, which only a display reads.
function Logic.updateEntities(_self: Logic)
	local editor = Vars.state:isEditor()

	Groups.updatePooling()
	Groups.bullet:updatePhysics()
	Groups.unit:updatePhysics()
	Groups.player:update()
	Groups.effect:update()
	if not editor then
		Groups.all:update()
	end

	if editor then
		Groups.unit:update(function(u: any): boolean
			return u:isPlayer() or u.spawnedByCore
		end)
	else
		Groups.unit:update()
	end

	if not editor then
		Groups.powerGraph:update()
	end

	if not editor then
		Groups.build:update()
	end

	if not editor then
		Groups.bullet:update()
	end
	if not editor then
		Groups.bullet:collide()
	end
end

function Logic.update(self: Logic)
	local state = Vars.state
	Events.fire(Trigger.update)
	-- Not yet ported: universe.updateGlobal() (the campaign) and saving settings (the core keeps none).

	-- Upstream also needs !net.client() and !world.isInvalidMap(): the core only runs on the server, and has no world
	-- yet.
	local runStateCheck = not state:isEditor() and state.rules.canGameOver

	if state:isGame() then
		-- Not yet ported: state.enemies, the count of the wave team's enemy units. There are no units yet.

		if not state:isPaused() then
			Events.fire(Trigger.beforeGameUpdate)

			-- Not yet ported: state.tick, which counts the frame's real time from Core.graphics.
			state.updateId += 1
			-- Not yet ported: team stats, fog, the sector's info and the universe.
			Time.update()

			-- Not yet ported: logic variables, weather, and the team rules (fillItems, buildAi, rtsAi, prebuildAi).

			if state.rules.fog then
				notPorted("fog")
			end
			if state:isCampaign() then
				notPorted("the campaign")
			end

			if not state:isEditor() then
				state.rules.objectives:update()
			end

			if state.rules.waves and state.rules.waveTimer and not state.gameOver then
				if not self:isWaitingWave() then
					state.wavetime = f32(math.max(state.wavetime - Time.delta, 0))
				end
			end

			if state.wavetime <= 0 and state.rules.waves then
				self:runWave()
			end

			-- apply weather attributes
			state.envAttrs:clear()
			state.envAttrs:add(state.rules.attributes)
			Groups.weather:each(function(w: any)
				state.envAttrs:add(w.weather.attrs, w.opacity)
			end)

			self:updateEntities()

			Events.fire(Trigger.afterGameUpdate)
		end

		if runStateCheck then
			notPorted("checkGameState() (set the rules' canGameOver to false)")
		end
	end
	-- Not yet ported: netServer.isWaitingForPlayers(), for PvP.
end

return Logic
