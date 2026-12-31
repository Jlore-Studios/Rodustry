--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/Logic.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: timings are left out; a new Logic stops the last one's listeners; a base may fall over some updates (Teams.fall).

-- Logic module. Handles all logic for entities and waves. Handles game state events. Does not store any game state
-- itself.
--
-- This class should not call any outside methods to change state of modules, but instead fire events.
--
-- The translation:
--   - Java makes one Logic a process, which listens for good. Here a process can hold one game after another, so a new
--     Logic stops the last one's listeners.
--   - Core.settings and the universe are nil where the host has made none: nothing is saved then, and only a campaign
--     needs the universe. Without Core.graphics a frame is Time.delta long.
--   - Core.app runs what is posted to it at the start of the next frame. Only a team or a core that dies under
--     coreDestroyClear, or under cleanupDeadTeams in PvP, needs one.
local Core = require("../arc/Core")
local Events = require("../arc/Events")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local PerfCounter = require("./PerfCounter")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")
local EventType = require("../game/EventType")
local GameState = require("./GameState")
local GameStats = require("../game/GameStats")
local Groups = require("../gen/Groups")
local Team = require("../game/Team")
local Tiles = require("../world/Tiles")

local f32 = Num.f32
local Trigger = EventType.Trigger

local Logic = {}
Logic.__index = Logic

-- The port's: what updates the units in place of Groups.unit:update(). A client sets it (src/view/FarUnits).
Logic.updateUnits = nil :: (() -> ())?
-- And the power graphs, in place of Groups.powerGraph:update() (src/view/PowerGraphs).
Logic.updateGraphs = nil :: (() -> ())?
-- And the buildings, in place of Groups.build:update() (src/view/Turrets).
Logic.updateBuildings = nil :: (() -> ())?
-- And the effects, what is in no group of its own, and the bullets with what they hit (src/view/Shots).
Logic.updateEffects = nil :: (() -> ())?
Logic.updateAll = nil :: (() -> ())?
Logic.updateBullets = nil :: (() -> ())?
-- And what runs in place of the teams' own updateTeamStats (roblox/client/Turns).
Logic.updateTeamStats = nil :: ((teams: any) -> ())?

export type Logic = typeof(setmetatable({}, Logic))

-- Modules that need Vars to be whole before they load.
local function call(): any
	return (require :: any)("../gen/Call")
end

local MapPreviewLoader: any = nil
local function checkPreviews()
	MapPreviewLoader = MapPreviewLoader or (require :: any)("../maps/MapPreviewLoader")
	MapPreviewLoader.checkPreviews()
end

local function isCore(build: any): boolean
	local CoreBlock = (require :: any)("../world/blocks/storage/CoreBlock")
	return (require :: any)("../entities/Building").instanceOf(build, CoreBlock.CoreBuild)
end

local function post(runnable: () -> ())
	if Core.app == nil then
		error("Logic: Core.app is nil, and this must run at the start of the next frame", 2)
	end
	Core.app:post(runnable)
end

local function manualSave()
	if Core.settings ~= nil then
		Core.settings:manualSave()
	end
end

local function checkCampaignStats(): boolean
	return Vars.state:isCampaign() and not Vars.net:client()
end

local function campaignStats(): any
	return Vars.state:getPlanet():getStats()
end

local function checkOverlappingPlans(team: any, tile: any)
	local data = team:data()
	local bounds = tile:block():bounds(tile.x, tile.y, Tmp.r1)
	-- Java removes through the queue's iterator, which goes on with the plan after the removed one.
	local i = 0
	while i < data.plans.size do
		local b = data.plans:get(i)
		if bounds:overlaps(b.block:bounds(b.x, b.y, Tmp.r2)) then
			b.removed = true
			data.plans:removeIndex(i)
		else
			i += 1
		end
	end
end

local function listen()
	Events.on(EventType.BlockDestroyEvent, function(event: any)
		-- skip if rule is off
		if not Vars.state.rules.ghostBlocks then
			return
		end

		-- blocks that get broken are appended to the team's broken block queue
		local tile = event.tile
		-- skip null entities or un-rebuildables, for obvious reasons
		if tile.build == nil or not tile:block().rebuildable then
			return
		end

		tile.build:addPlan(true)
	end)

	Events.on(EventType.BlockBuildEndEvent, function(event: any)
		if not event.breaking then
			checkOverlappingPlans(event.team, event.tile)

			if event.team == Vars.state.rules.defaultTeam then
				Vars.state.stats.placedBlockCount:increment(event.tile:block())
			end
		end
	end)

	Events.on(EventType.PayloadDropEvent, function(e: any)
		if e.build ~= nil then
			checkOverlappingPlans(e.build.team, e.build.tile)
		end
	end)

	-- when loading a 'damaged' sector, propagate the damage
	Events.on(EventType.SaveLoadEvent, function(e: any)
		local state = Vars.state
		if state:isCampaign() then
			state.rules.coreIncinerates = true
			state.rules.canGameOver = true
			state.rules.allowEditRules = false

			-- fresh map has no sector info
			if not e.isMap then
				local info = state.rules.sector.info
				info:write()

				state:getSector().planet:applyRules(state.rules)

				info.hasCore = true

				state.rules.sector:saveInfo()
			end
		end
	end)

	Events.on(EventType.PlayEvent, function(_: any)
		-- reset weather on play
		local randomWeather = Vars.state.rules.weather:copy():shuffle()
		local sum = 0
		for _, weather in randomWeather do
			weather.cooldown = f32(sum + Mathf.random(weather.maxFrequency))
			sum = f32(sum + weather.cooldown)
		end
		-- tick resets on new save play
		Vars.state.tick = 0
	end)

	Events.on(EventType.WorldLoadEvent, function(_: any)
		local state = Vars.state
		if state:isCampaign() then
			-- enable building AI on campaign unless the preset disables it
			state.rules.coreIncinerates = true
			state.rules.infiniteResources = false
			state.rules.allowEditRules = false
			state.rules.allowEditWorldProcessors = false
			state.rules.worldProcessorPlayerLink = false

			local planet, waveRules = state:getPlanet(), state.rules.waveTeam:rules()
			if planet.enemyInfiniteItems then
				waveRules.infiniteResources = true
				waveRules.fillItems = true
			end
			waveRules.buildSpeedMultiplier = f32(waveRules.buildSpeedMultiplier * planet.enemyBuildSpeedMultiplier)

			if planet.enemyFactoryActivationDelay > 0 and waveRules.unitFactoryActivationDelay == 0 then
				waveRules.unitFactoryActivationDelay = planet.enemyFactoryActivationDelay
			end
		end

		-- save settings
		manualSave()
	end)

	-- sync research
	Events.on(EventType.UnlockEvent, function(e: any)
		if Vars.net:server() then
			call().researched(e.content)
		end
	end)

	Events.on(EventType.SectorCaptureEvent, function(e: any)
		local state = Vars.state
		if not Vars.net:client() and e.sector == state:getSector() and e.sector:isBeingPlayed() then
			state.rules.waveTeam:data():destroyToDerelict()
		end

		if e.sector.planet.sectorCaptureReplacements.size > 0 then
			local any = false
			-- faster mapping, avoids objectmap per-tile
			local map: { [number]: any } = {}
			for _, entry in e.sector.planet.sectorCaptureReplacements:entries() do
				if Vars.indexer:isBlockPresent(entry.key) then
					map[entry.key.id] = entry.value:asFloor()
					any = true
				end
			end
			if any then
				Vars.world.tiles:eachTile(function(t: any)
					local result = map[t:floor().id]
					if result ~= nil then
						t:setFloor(result)
					end
				end)
			end
		end

		if not Vars.net:client() and e.sector.planet.generator ~= nil then
			e.sector.planet.generator:onSectorCaptured(e.sector)
		end

		if checkCampaignStats() then
			campaignStats().sectorsCaptured += 1
		end
	end)

	Events.on(EventType.SectorLoseEvent, function(e: any)
		if not Vars.net:client() and e.sector.planet.generator ~= nil then
			e.sector.planet.generator:onSectorLost(e.sector)
		end
	end)

	Events.on(EventType.BlockDestroyEvent, function(e: any)
		local core = e.tile.build
		if isCore(core) and core.team:isAI() and Vars.state.rules.coreDestroyClear then
			post(function()
				core.team:data():timeDestroy(core.x, core.y, Vars.state.rules.enemyCoreBuildRadius)
			end)
		end
	end)

	-- listen to core changes; if all cores have been destroyed, set to derelict.
	Events.on(EventType.CoreChangeEvent, function(e: any)
		-- Without an application to post to, the rules are read a frame early, and nothing is posted that would do
		-- nothing.
		if Core.app == nil and not (Vars.state.rules.cleanupDeadTeams and Vars.state.rules.pvp) then
			return
		end
		post(function()
			local rules, team = Vars.state.rules, e.core.team
			if
				rules.cleanupDeadTeams
				and rules.pvp
				and not e.core:isAdded()
				and team ~= Team.derelict
				and team:cores():isEmpty()
			then
				team:data():destroyToDerelict()
			end
		end)
	end)

	Events.on(EventType.BlockBuildEndEvent, function(e: any)
		local state = Vars.state
		if e.team == state.rules.defaultTeam or (e.unit ~= nil and e.unit.team == state.rules.defaultTeam) then
			if e.breaking then
				state.stats.buildingsDeconstructed += 1
			else
				state.stats.buildingsBuilt += 1
			end

			if checkCampaignStats() then
				local stats = campaignStats()
				local counts = if e.breaking then stats.buildingsDeconstructed else stats.buildingsBuilt
				counts:increment(e.tile:block())
			end
		end
	end)

	Events.on(EventType.BlockDestroyEvent, function(e: any)
		local state = Vars.state
		if e.tile:team() == state.rules.defaultTeam then
			state.stats.buildingsDestroyed += 1

			if checkCampaignStats() then
				campaignStats().buildingsDestroyed:increment(e.tile:block())
			end
		else -- ...should derelict blocks count as 'destroyed'? technically, they could be destroyed by the enemy, but
			-- that is very rare
			state.stats.destroyedBlockCount:increment(e.tile:block())

			if checkCampaignStats() then
				campaignStats().enemyBuildingsDestroyed:increment(e.tile:block())
			end
		end
	end)

	Events.on(EventType.UnitDestroyEvent, function(e: any)
		local enemy = e.unit.team ~= Vars.state.rules.defaultTeam
		if enemy then
			Vars.state.stats.enemyUnitsDestroyed += 1
		end

		if checkCampaignStats() then
			local stats = campaignStats()
			local counts = if enemy then stats.enemyUnitsDestroyed else stats.unitsDestroyed
			counts:increment(e.unit.type)
		end
	end)

	Events.on(EventType.UnitCreateEvent, function(e: any)
		if e.unit.team == Vars.state.rules.defaultTeam then
			Vars.state.stats.unitsCreated += 1

			if checkCampaignStats() then
				campaignStats().unitsProduced:increment(e.unit.type)
			end
		end
	end)

	Events.on(EventType.WaveEvent, function(_: any)
		if checkCampaignStats() then
			campaignStats().wavesLasted += 1
		end
	end)

	Events.on(EventType.GameOverEvent, function(_: any)
		if checkCampaignStats() then
			campaignStats().sectorsLost += 1
		end
	end)
end

-- Drops the last Logic's listeners.
local dropListeners: (() -> ())? = nil

function Logic.new(): Logic
	if dropListeners ~= nil then
		dropListeners()
	end
	dropListeners = Events.collect(listen)
	return setmetatable({}, Logic)
end

-- The campaign's wave time multiplier, or 1 outside the campaign.
local function waveTimeMultiplier(state: GameState.GameState): number
	return if state:isCampaign() then state:getPlanet().campaignRules.difficulty.waveTimeMultiplier else 1
end

-- Adds starting items, resets wave time, and sets state to playing.
function Logic.play(_self: Logic)
	local state = Vars.state
	state:set(GameState.State.playing)
	-- grace period of 2x wave time before game starts
	state.wavetime = f32(
		(
			if state.rules.initialWaveSpacing <= 0
				then f32(state.rules.waveSpacing * 2)
				else state.rules.initialWaveSpacing
		) * waveTimeMultiplier(state)
	)
	state.stats = GameStats.new()
	Events.fire(EventType.PlayEvent.new())
	state = Vars.state

	-- add starting items
	local sector = state.rules.sector
	if
		not state:isCampaign()
		or not sector.planet.allowLaunchLoadout
		or (sector.preset ~= nil and sector.preset.addStartingItems)
	then
		for _, team in state.teams:getActive() do
			if team:hasCore() then
				local entity = team:core()
				entity.items:clear()

				for _, stack in state.rules.loadout do
					-- make sure to cap storage
					entity.items:add(
						stack.item,
						math.min(stack.amount, entity.storageCapacity - entity.items:get(stack.item))
					)
				end
			end
		end
	end

	-- heal all cores on game start
	for _, team in state.teams:getActive() do
		for _, entity in team.cores do
			entity:heal()
		end
	end
end

function Logic.reset(_self: Logic)
	Groups.clear()
	Time.clear()
	Events.fire(EventType.ResetEvent.new())
	-- Java's world is there from its launch on. A game that has none yet has no tiles to drop.
	if (Vars :: any).world ~= nil then
		Vars.world.tiles = Tiles.new(0, 0)
	end

	Vars.state.data:unload()
	local prev = Vars.state:getState()
	-- recreate gamestate - sets state to menu
	Vars.state = GameState.new()
	-- fire change event, since it was technically changed
	Events.fire(EventType.StateChangeEvent.new(prev, GameState.State.menu))

	manualSave()
end

function Logic.skipWave(self: Logic)
	self:runWave()
end

function Logic.runWave(_self: Logic)
	-- A game without a world (Vars.initWorld) has nowhere to spawn them.
	if Vars.spawner ~= nil then
		Vars.spawner:spawnEnemies()
	end
	local state = Vars.state
	state.wave += 1
	state.wavetime = f32(state.rules.waveSpacing * waveTimeMultiplier(state))

	Events.fire(EventType.WaveEvent.new())
end

-- Whether the last wave to survive is here, and none of its enemies.
local function reachedWinWave(state: GameState.GameState): boolean
	return state.enemies == 0
		and state.rules.winWave > 0
		and state.wave >= state.rules.winWave
		and not Vars.spawner:isSpawning()
end

local function isAliveTeam(t: any): boolean
	return t:isAlive() and t.team ~= Team.derelict
end

function Logic.checkGameState(_self: Logic)
	local state = Vars.state
	-- campaign maps do not have a 'win' state!
	if state:isCampaign() then
		-- gameover only when cores are dead
		if state.teams:playerCores().size == 0 and not state.gameOver then
			state.gameOver = true
			Events.fire(EventType.GameOverEvent.new(state.rules.waveTeam))
			-- What hears of it may reset the game, which makes a new state.
			state = Vars.state
		end

		-- check if there are no enemy spawns
		if state.rules.waves and Vars.spawner:countSpawns() + state.teams:cores(state.rules.waveTeam).size <= 0 then
			-- if yes, waves get disabled
			state.rules.waves = false
		end

		-- if there's a "win" wave and no enemies are present, win automatically
		if
			(state.rules.waves and reachedWinWave(state))
			or (state.rules.attackMode and not state.rules.waveTeam:isAlive())
		then
			local preset = state.rules.sector.preset
			if preset ~= nil and preset.attackAfterWaves and not state.rules.attackMode then
				-- activate attack mode to destroy cores after waves are done.
				state.rules.attackMode = true
				state.rules.waves = false
				call().setRules(state.rules)
			else
				call().sectorCapture()
			end
		end
	else
		if not state.rules.attackMode and state.teams:playerCores().size == 0 and not state.gameOver then
			state.gameOver = true
			Events.fire(EventType.GameOverEvent.new(state.rules.waveTeam))
		elseif state.rules.attackMode then
			-- count # of teams alive
			local countAlive = state.teams:getActive():count(isAliveTeam)

			if
				(countAlive <= 1 or (not state.rules.pvp and state.rules.defaultTeam:core() == nil))
				and not state.gameOver
			then
				-- find team that won
				local left = state.teams:getActive():find(isAliveTeam)
				Events.fire(EventType.GameOverEvent.new(if left == nil then Team.derelict else left.team))
				Vars.state.gameOver = true
			end
		elseif not state.gameOver and state.rules.waves and reachedWinWave(state) then
			state.gameOver = true
			Events.fire(EventType.GameOverEvent.new(state.rules.defaultTeam))
		end
	end
end

function Logic.updateWeather(_self: Logic)
	local rules = Vars.state.rules
	rules.weather:removeAll(function(w: any): boolean
		return w.weather == nil
	end)

	for _, entry in rules.weather do
		-- update cooldown
		entry.cooldown = f32(entry.cooldown - Time.delta)

		-- create new event when not active
		if (entry.cooldown < 0 or entry.always) and not entry.weather:isActive() then
			local duration = if entry.always then math.huge else Mathf.random(entry.minDuration, entry.maxDuration)
			entry.cooldown = f32(duration + Mathf.random(entry.minFrequency, entry.maxFrequency))
			Tmp.v1:setToRandomDirection()
			call().createWeather(entry.weather, entry.intensity, duration, Tmp.v1.x, Tmp.v1.y)
		end
	end
end

-- The sector has been conquered. (Remote: called on the server.)
function Logic.sectorCapture()
	local state = Vars.state
	-- the sector has been conquered - waves get disabled
	state.rules.waves = false

	if state.rules.sector == nil then
		-- disable attack mode
		state.rules.attackMode = false
		return
	end

	local initial = not state.rules.sector.info.wasCaptured

	state.rules.sector.info.wasCaptured = true

	-- fire capture event
	Events.fire(EventType.SectorCaptureEvent.new(state.rules.sector, initial))
	state = Vars.state

	-- disable attack mode
	state.rules.attackMode = false

	-- map is over, no more world processor objective stuff
	state.rules.disableWorldProcessors = true
	state.markers:clear()

	call().clearObjectives()

	-- save, just in case
	if not Vars.headless and not Vars.net:client() then
		Vars.control.saves:saveSector(state.rules.sector)
	end
end

-- (Remote: called on both sides.)
function Logic.updateGameOver(winner: any)
	Vars.state.gameOver = true
	if not Vars.headless then
		Vars.state.won = Vars.player.team == winner
	end
end

-- (Remote: called on both sides.) What a client shows when the game ends.
function Logic.gameOver(winner: any)
	local state = Vars.state
	state.stats.wavesLasted = state.wave
	state.won = Vars.player.team == winner
	Time.run(60 * 3, function()
		Vars.ui.restart:show(winner)
	end)
	Vars.netClient:setQuiet()
end

-- Called when the remote server researches something. (Remote: called on the clients.)
function Logic.researched(content: any)
	if not Obj.instanceOf(content, (require :: any)("../ctype/UnlockableContent")) then
		return
	end

	local was = content:unlockedNowHost()
	Vars.state.rules.researched:add(content)

	if not was then
		Events.fire(EventType.UnlockEvent.new(content))
	end
end

-- The server's administration, where there is a server.
local function saveAdmins()
	if Vars.netServer ~= nil then
		Vars.netServer.admins:forceSave()
	end
end

function Logic.dispose(_self: Logic)
	-- save the settings before quitting
	saveAdmins()
	manualSave()
end

function Logic.updateEntities(_self: Logic)
	local editor = Vars.state:isEditor()

	PerfCounter.entityUpdate:begin()

	PerfCounter.entityMisc:begin()
	Groups.updatePooling()
	Groups.bullet:updatePhysics()
	Groups.unit:updatePhysics()
	Groups.player:update()
	if Logic.updateEffects ~= nil then
		Logic.updateEffects()
	else
		Groups.effect:update()
	end
	if not editor then
		if Logic.updateAll ~= nil then
			Logic.updateAll()
		else
			Groups.all:update()
		end
	end
	PerfCounter.entityMisc:end_()

	PerfCounter.unitUpdate:begin()
	if editor then
		Groups.unit:update(function(u: any): boolean
			return u:isPlayer() or u.spawnedByCore
		end)
	elseif Logic.updateUnits ~= nil then
		Logic.updateUnits()
	else
		Groups.unit:update()
	end
	PerfCounter.unitUpdate:end_()

	PerfCounter.powerUpdate:begin()
	if not editor then
		if Logic.updateGraphs ~= nil then
			Logic.updateGraphs()
		else
			Groups.powerGraph:update()
		end
	end
	PerfCounter.powerUpdate:end_()

	PerfCounter.buildingUpdate:begin()
	if not editor then
		if Logic.updateBuildings ~= nil then
			Logic.updateBuildings()
		else
			Groups.build:update()
		end
	end
	PerfCounter.buildingUpdate:end_()

	PerfCounter.bulletUpdate:begin()
	if not editor then
		if Logic.updateBullets ~= nil then
			Logic.updateBullets()
		else
			Groups.bullet:update()
			Groups.bullet:collide()
		end
	end
	PerfCounter.bulletUpdate:end_()

	PerfCounter.entityUpdate:end_()
end

-- update()'s loop over the teams: what the rules do for each active team, every update.
local function updateTeams(state: GameState.GameState)
	for _, data in state.teams:getActive() do
		local rules = data.team:rules()
		if rules.fillItems and data.cores.size > 0 then
			local core = data.cores:first()
			for _, i in Vars.content:items() do
				if i:isOnPlanet(Vars.state:getPlanet()) and not i:isHidden() then
					core.items:set(i, core:getMaximumAccepted(i))
				end
			end
		end
		-- does not work on PvP so built-in attack maps can have it on by default without issues
		if rules.buildAi and not state.rules.pvp then
			if data.buildAi == nil then
				data.buildAi = (require :: any)("../ai/BaseBuilderAI").new(data)
			end
			data.buildAi:update()
		end

		if rules.rtsAi then
			if data.rtsAi == nil then
				data.rtsAi = (require :: any)("../ai/RtsAI").new(data)
			end
			data.rtsAi:update()
		end

		-- spawn units for prebuild AI cores
		if rules.prebuildAi and not state:isEditor() then
			for _, core in data.cores do
				local unitType = core.block.unitType
				local units = data:getUnits(unitType)
				if
					units == nil
					or not units:containsBoolf(function(u: any): boolean
						return u.flag == core:pos()
					end)
				then
					local unit = unitType:spawn(core, data.team)
					unit.flag = core:pos()
					unit:add();
					(require :: any)("../entities/Units").notifyUnitSpawn(unit);
					(require :: any)("../content/Fx").spawn:at(unit)
				end
			end
		end
	end
end

function Logic.update(self: Logic)
	PerfCounter.frame:end_()
	PerfCounter.frame:begin()

	PerfCounter.stateUpdate:begin()

	Events.fire(Trigger.update)
	if Vars.universe ~= nil then
		Vars.universe:updateGlobal()
	end

	local state, net = Vars.state, Vars.net
	if Core.settings ~= nil and Core.settings:modified() and not state:isPlaying() then
		saveAdmins()
		Core.settings:forceSave()
	end

	local runStateCheck = not net:client()
		and not ((Vars :: any).world ~= nil and Vars.world:isInvalidMap())
		and not state:isEditor()
		and state.rules.canGameOver

	if state:isGame() then
		if not net:client() then
			state.enemies = Groups.unit:count(function(u: any): boolean
				return u.team == state.rules.waveTeam and u:isEnemy()
			end)
		end

		if not state:isPaused() then
			Events.fire(Trigger.beforeGameUpdate)
			-- What each step runs may reset the game, which makes a new state.
			state = Vars.state

			local delta = if Core.graphics ~= nil then Core.graphics:getDeltaTime() else nil
			if delta == nil then
				state.tick += Time.delta
			elseif delta == delta and math.abs(delta) ~= math.huge then
				state.tick += f32(delta * 60)
			end
			state.updateId += 1
			if Logic.updateTeamStats ~= nil then
				Logic.updateTeamStats(state.teams)
			else
				state.teams:updateTeamStats()
			end
			checkPreviews()

			if state.rules.fog then
				Vars.fogControl:update()
			end

			if state:isCampaign() then
				state.rules.sector.info:update()
			end

			if state:isCampaign() then
				Vars.universe:update()
			end
			Time.update()
			state = Vars.state

			if Vars.logicVars ~= nil then
				Vars.logicVars:update()
			end

			-- weather is serverside
			if not net:client() and not state:isEditor() then
				self:updateWeather()

				-- Not upstream's: what is left of a base that falls over some updates (Teams.FALLS).
				state.teams:fall()
				updateTeams(state)
			end

			if not state:isEditor() then
				state.rules.objectives:update()
				state = Vars.state
			end

			if state.rules.waves and state.rules.waveTimer and not state.gameOver then
				if not self:isWaitingWave() then
					state.wavetime = f32(math.max(state.wavetime - Time.delta, 0))
				end
			end

			if not net:client() and state.wavetime <= 0 and state.rules.waves then
				self:runWave()
				state = Vars.state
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
			self:checkGameState()
		end
	end
	-- Upstream also checks while the server waits for players, but never does so in the menu, so that changes nothing.

	PerfCounter.stateUpdate:end_(PerfCounter.entityUpdate:latestValueNs())
end

-- Whether the wave timer is paused due to enemies.
function Logic.isWaitingWave(_self: Logic): boolean
	local state = Vars.state
	return (state.rules.waitEnemies or (state.wave >= state.rules.winWave and state.rules.winWave > 0))
		and state.enemies > 0
end

return Logic
