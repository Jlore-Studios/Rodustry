--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/Control.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the package-private playSector has a name of its own; the campaign can be the player's own on a server (OwnedCampaign); a host can rest (Threads.rest) as a sector loads and as what stood in a lost one is put back.

-- Control module.
-- Handles all input, saving and keybinds.
-- Should not handle any logic-critical state.
-- This class is not created in the headless server.
--
-- The translation:
-- - A Control listens for its events for good, as Java's does: make one a game, and set Vars.control to it.
-- - Making one makes a SoundControl, so a host sets its sound engine first (arc/audio/Soloud).
-- - What it tells the screens and the platform goes to Vars.ui and Vars.platform, the host's, by upstream's names.
-- - The package-private playSector(origin, sector, reloader) is playSectorReloader. playSector(sector) and
--   playSector(origin, sector) are playSector(a, b?).
-- - input is null until createPlayer() makes it, as Java's is. A host with an input class of its own puts it in
--   Control.MobileInput or Control.DesktopInput.
-- - A SaveException is an error whose class, as Throwable.of() reads it, is mindustry.io.SaveIO$SaveException.
local AttackIndicators = require("../game/AttackIndicators")
local BaseDialog = require("../ui/dialogs/BaseDialog") :: any
local Build = require("../world/Build") :: any
local Building = require("../entities/Building") :: any
local Core = require("../arc/Core")
local CoreBlock = require("../world/blocks/storage/CoreBlock") :: any
local Dialog = require("../arc/scene/ui/Dialog") :: any
local Draw = require("../arc/graphics/g2d/Draw") :: any
local Effect = require("../entities/Effect") :: any
local Idle = require("../entities/Idle") :: any
local EventType = require("../game/EventType") :: any
local Events = require("../arc/Events")
local Fx = require("../content/Fx") :: any
local GameState = require("./GameState") :: any
local Interval = require("../arc/util/Interval")
local KeyCode = require("../arc/input/KeyCode") :: any
local Loadable = require("../arc/assets/Loadable")
local Locale = require("../java/Locale")
local Log = require("../arc/util/Log")
local Mathf = require("../arc/math/Mathf")
local Music = require("../arc/audio/Music") :: any
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Objectives = require("../game/Objectives") :: any
local OwnedCampaign = require("../net/OwnedCampaign")
local Player = require("../entities/Player") :: any
local PowerGraph = require("../world/blocks/power/PowerGraph") :: any
local SaveIO = require("../io/SaveIO")
local Saves = require("../game/Saves") :: any
local SectorDamage = require("../maps/SectorDamage")
local Seq = require("../arc/struct/Seq")
local SoundControl = require("../audio/SoundControl") :: any
local Sounds = require("../gen/Sounds") :: any
local Team = require("../game/Team") :: any
local TechTree = require("../content/TechTree") :: any
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")
local WorldParams = require("../world/WorldParams") :: any
local WorldReloader = require("../net/WorldReloader") :: any

local f32 = Num.f32
local State = GameState.State
local Trigger = EventType.Trigger

-- Player.deathDelay.
local DEATH_DELAY = 60

local Control = {}
Control.__index = Control

export type Control = any

-- A host's own, for input/MobileInput and input/DesktopInput.
Control.MobileInput = nil :: any
Control.DesktopInput = nil :: any

-- Loaded on first use: only a client has input.
local function DesktopInput(): any
	return Control.DesktopInput or (require :: any)("../input/DesktopInput")
end

local function MobileInput(): any
	return Control.MobileInput or (require :: any)("../input/MobileInput")
end

-- input instanceof DesktopInput.
local function isDesktop(input: any): boolean
	local class = getmetatable(input)
	while type(class) == "table" do
		if class == DesktopInput() then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

local function call(): any
	return (require :: any)("../gen/Call")
end

local function Binding(): any
	return (require :: any)("../input/Binding")
end

local function isCore(build: any): boolean
	return Building.instanceOf(build, CoreBlock.CoreBuild)
end

local function incomplete(o: any): boolean
	return not o:complete()
end

-- UnlockableContent.unlocked(), as the port names it.
local function unlocked(content: any): boolean
	return content:isUnlocked()
end

local function listen(self: Control)
	Events.on(EventType.BuildDamageEvent, function(e: any)
		if e.build.team == Vars.player.team then
			self.indicators:add(e.build:tileX(), e.build:tileY())
		end
	end)

	-- show dialog saying that mod loading was skipped.
	Events.on(EventType.ClientLoadEvent, function(_: any)
		if Vars.mods:skipModLoading() and Vars.mods:list():any() then
			Time.runTask(4, function()
				Vars.ui:showInfo("@mods.initfailed")
			end)
		end
		self:checkAutoUnlocks()
	end)

	Events.on(EventType.StateChangeEvent, function(event: any)
		if
			(event.from == State.playing and event.to == State.menu)
			or (event.from == State.menu and event.to ~= State.menu)
		then
			Time.runTask(5, function()
				Vars.platform:updateRPC()
			end)
		end
	end)

	Events.on(EventType.PlayEvent, function(_: any)
		Vars.player:setTeam(Vars.netServer:assignTeam(Vars.player))
		Vars.player:add()

		Vars.state:set(State.playing)
	end)

	Events.on(EventType.WorldLoadEvent, function(_: any)
		local player = Vars.player
		if Mathf.zero(player.x) and Mathf.zero(player.y) then
			local core = player:bestCore()
			if core ~= nil then
				player:set(core)
				Core.camera.position:set(core)
			end
		else
			Core.camera.position:set(player)
		end
	end)

	Events.on(EventType.SaveLoadEvent, function(_: any)
		self.input:checkUnit()
	end)

	Events.on(EventType.ResetEvent, function(_: any)
		Vars.player:reset()
		self.toBePlaced:clear()
		self.toBePlacedConfigs:clear()
		self.indicators:clear()

		self.hiscore = false
		self.saves:resetSave()
	end)

	Events.on(EventType.WaveEvent, function(_: any)
		local state = Vars.state :: any
		if state.map:getHighScore() < state.wave then
			self.hiscore = true
			state.map:setHighScore(state.wave)
		end

		Sounds.waveSpawn:play()
	end)

	Events.on(EventType.GameOverEvent, function(event: any)
		Vars.state.stats.wavesLasted = Vars.state.wave
		Effect.shake(5, 6, Core.camera.position.x, Core.camera.position.y)
		-- the restart dialog can show info for any number of scenarios
		call().gameOver(event.winner)
	end)

	-- add player when world loads regardless
	Events.on(EventType.WorldLoadEvent, function(_: any)
		Vars.player:add()
		-- make player admin on any load when hosting
		if Vars.net:active() and Vars.net:server() then
			Vars.player.admin = true
		end
	end)

	-- autohost for pvp maps, where a game can be hosted
	Events.on(EventType.WorldLoadEvent, function(_: any)
		Core.app:post(function()
			local state, net = Vars.state, Vars.net
			if
				state.rules.pvp
				and net:canHost()
				and not net:active()
				and not state.rules.pauseDisabled
				and not state:isEditor()
				and not Vars.ui.editor:isShown()
			then
				local ok, e = pcall(function()
					net:host(Vars.port)
					Vars.player.admin = true
				end)
				if not ok then
					if not Throwable.isIOException(e) then
						error(e, 0)
					end
					Vars.ui:showException("@server.error", Throwable.of(e))
					state:set(State.menu)
				end
			end
		end)
	end)

	Events.on(EventType.UnlockEvent, function(e: any)
		if e.content:showUnlock() then
			Vars.ui.hudfrag:showUnlock(e.content)
		end

		self:checkAutoUnlocks()

		if (require :: any)("../type/SectorPreset").instanceOf(e.content) then
			for _, node in TechTree.all do
				if
					not unlocked(node.content)
					and node.objectives:containsBoolf(function(o: any): boolean
						return getmetatable(o) == Objectives.SectorComplete and o.preset == e.content
					end)
					and not node.objectives:containsBoolf(incomplete)
				then
					local TextureRegionDrawable = (require :: any)("../arc/scene/style/TextureRegionDrawable")
					Vars.ui.hudfrag:showToast(
						TextureRegionDrawable.new(node.content.uiIcon),
						Vars.iconLarge,
						Core.bundle:get("available")
					)
				end
			end
		end
	end)

	Events.on(EventType.SectorCaptureEvent, function(e: any)
		Core.app:post(function()
			self:checkAutoUnlocks()
		end)

		if
			not OwnedCampaign.isGuest()
			and e.sector.preset ~= nil
			and e.sector.preset.isLastSector
			and e.initialCapture
		then
			Time.run(60 * 2, function()
				Vars.ui.campaignComplete:showPlanet(e.sector.planet)
			end)
		end
	end)

	-- delete save on campaign game over
	Events.on(EventType.GameOverEvent, function(_: any)
		if Vars.state:isCampaign() and not Vars.net:client() and not Vars.headless then
			-- save gameover state immediately
			if self.saves:getCurrent() ~= nil then
				self.saves:getCurrent():save()
			end
		end
	end)

	Events.run(Trigger.newGame, function()
		self:newGame()
	end)

	Events.on(EventType.SaveWriteEvent, function(_: any)
		if not Vars.net:client() and Vars.state:isCampaign() then
			Vars.state:getPlanet():saveStats()
		end
		self:forcePlaceAll()
	end)
	Events.on(EventType.HostEvent, function(_: any)
		self:forcePlaceAll()
	end)
	Events.on(EventType.HostEvent, function(_: any)
		Vars.state:set(State.playing)
	end)
end

function Control.construct(self: Control)
	self.saves = Saves.new()
	self.sound = SoundControl.new()
	self.input = nil
	self.indicators = AttackIndicators.new()
	self.lastDamagedCore = nil

	self.timer = Interval.new(2)
	self.hiscore = false
	self.wasPaused = false
	self.backgroundPaused = false
	self.toBePlaced = Seq.new(false)
	self.toBePlacedConfigs = Seq.new()

	listen(self)
end

function Control.new(): Control
	local self = setmetatable({}, Control)
	Control.construct(self)
	return self
end

-- The constructor's listener of Trigger.newGame.
function Control.newGame(self: Control)
	local state, player, kept, net = Vars.state, Vars.player, Core.settings, Vars.net
	local core = player:bestCore()
	if core == nil then
		return
	end

	Core.camera.position:set(core)
	player:set(core)

	local coreDelay = 0
	if not kept:getBool("skipcoreanimation") and not state.rules.pvp then
		coreDelay = core:launchDuration()
		-- delay player respawn so animation can play.
		player.deathTimer = f32(DEATH_DELAY - core:launchDuration())
		if kept:getInt("musicvol") > 0 then
			local music = core:landMusic()
			if music ~= nil then
				music:stop()
				music:play()
				music:setVolume(f32(kept:getInt("musicvol") / 100))
			end
		end

		Vars.renderer:showLanding(core)
	end

	if not state:isCampaign() then
		return
	end
	local sector = state.rules.sector
	if sector.info.importRateCache ~= nil then
		sector.info:refreshImportRates(sector.planet)
	end

	-- don't run when hosting, that doesn't really work.
	if not sector.planet.prebuildBase then
		return
	end
	self.toBePlaced:clear()
	local unitsPerTick = 2
	local buildRadius = f32(state.rules.enemyCoreBuildRadius * 1.5)

	-- if the save is unloaded or map is hosted, these blocks do not get built.
	local anyBuilds = false
	local maxDelay = 0

	for _, build in state.rules.defaultTeam:data().buildings do
		-- some blocks need to be configured later once everything is built
		if build.block.delayLandingConfig then
			self.toBePlacedConfigs:add({ build, build:config() })
		end
	end

	for _, build in state.rules.defaultTeam:data().buildings:copy() do
		if not isCore(build) and not build.block.privileged then
			local ccore = build:closestCore()

			if ccore ~= nil then
				anyBuilds = true

				if not net:active() and not state.rules.pauseDisabled then
					Idle.changed(build)
					build:pickedUp()
					build.tile:remove()

					self.toBePlaced:add(build)
					local delayTicks = f32(f32(build:dst(ccore) / unitsPerTick) + coreDelay)
					maxDelay = Num.max(delayTicks, maxDelay)

					Time.run(delayTicks, function()
						if build.tile.build ~= build then
							self:placeLandBuild(build)

							self.toBePlaced:remove(build)
						end
					end)
				else
					-- when already hosting, instantly build everything. this looks bad but it's better than a desync
					Fx.coreBuildBlock:at(build.x, build.y, 0, build.block)
					build.block.placeEffect:at(build.x, build.y, build.block.size)
				end
			end
		end
	end

	if anyBuilds then
		Time.run(f32(maxDelay + 1), function()
			self:configurePlaced()
		end)
		for _, ccore in state.rules.defaultTeam:data().cores do
			Time.run(coreDelay, function()
				Fx.coreBuildShockwave:at(ccore.x, ccore.y, buildRadius)
			end)
		end
	end
end

function Control.forcePlaceAll(self: Control)
	-- force set buildings when a save is done or map is hosted, to prevent desyncs
	for _, build in self.toBePlaced do
		self:placeLandBuild(build)
	end

	self:configurePlaced()
	self.toBePlaced:clear()
end

function Control.configurePlaced(self: Control)
	for _, obj in self.toBePlacedConfigs do
		obj[1]:configureAny(obj[2])
	end
	self.toBePlacedConfigs:clear()
end

function Control.placeLandBuild(_self: Control, build: any)
	build.tile:setBlock(build.block, build.team, build.rotation, function(): any
		return build
	end)
	build:dropped()

	Fx.coreBuildBlock:at(build.x, build.y, 0, build.block)
	build.block.placeEffect:at(build.x, build.y, build.block.size)
end

Control.getName = Loadable.getName
Control.getDependencies = Loadable.getDependencies

function Control.loadAsync(self: Control)
	Draw.sclField = f32(1 / Core.atlas:find("scale_marker").width)

	Core.input:setCatch(KeyCode.back, true)

	Core.settings:defaults({
		"ip",
		"localhost",
		"color-0",
		Vars.playerColors[9]:rgba(),
		"name",
		"",
		"lastBuild",
		0,
	} :: { any })

	self.saves:load()
end

function Control.loadSync(self: Control)
	self:createPlayer()
end

-- Automatically unlocks things with no requirements and no locked parents.
function Control.checkAutoUnlocks(_self: Control)
	if Vars.net:client() then
		return
	end

	for _, node in TechTree.all do
		if
			not unlocked(node.content)
			and (node.parent == nil or unlocked(node.parent.content))
			and #node.requirements == 0
			and not node.objectives:containsBoolf(incomplete)
		then
			node.content:unlock()
		end
	end
end

function Control.createPlayer(self: Control)
	local player = Player.create()
	Vars.player = player
	player.name = Core.settings:getString("name")

	local locale = Core.settings:getString("locale")
	if locale == "default" then
		locale = Locale.getDefault():toString()
	end
	player.locale = locale

	player.color:setInt(Core.settings:getInt("color-0"))

	if Vars.mobile then
		self.input = MobileInput().new()
	else
		self.input = DesktopInput().new()
	end

	if Vars.state:isGame() then
		player:add()
	end

	Events.on(EventType.ClientLoadEvent, function(_: any)
		self.input:add()
	end)
end

function Control.setInput(self: Control, newInput: any)
	local block = self.input.block
	local added = Core.input:getInputProcessors():contains(self.input)
	self.input:remove()
	self.input = newInput
	newInput.block = block
	if added then
		newInput:add()
	end
end

function Control.playMap(_self: Control, map: any, rules: any, playtest: boolean?)
	Vars.ui:loadAnd(function()
		local world = Vars.world
		Vars.logic:reset()
		world:loadMap(map, rules)
		-- a reset makes a new state
		local state: any = Vars.state
		local oldRules = state.rules
		rules:retainContentFields(oldRules)
		state.rules = rules
		if playtest then
			state.playtestingMap = map
		end
		state.rules.sector = nil
		state.rules.editor = false
		Events.fire(EventType.RulesLoadEvent.new(state.rules))
		Vars.logic:play()
		if Core.settings:getBool("savecreate") and not world:isInvalidMap() and not playtest then
			Vars.control.saves:addSave(`{map:name()} {Saves.nameFormat(Time.millis())}`)
		end
		Events.fire(Trigger.newGame)

		-- booted out of map, resume editing
		if world:isInvalidMap() and playtest then
			local current = Core.scene:getDialog()
			Vars.ui.editor:resumeAfterPlaytest(map)
			if current ~= nil then
				current:update(function()
					current:toFront()
				end)
			end
		end
	end)
end

-- playSector(sector) or playSector(origin, sector).
function Control.playSector(self: Control, a: any, b: any?)
	self:playSectorReloader(a, if b ~= nil then b else a, WorldReloader.new())
end

local function isSaveException(e: any): boolean
	return Throwable.of(e).className == "mindustry.io.SaveIO$SaveException"
end

-- Puts the lost base's buildings, derelict, and its plans into the new sector.
local function repopulate(previousPlans: { any }, previousBuildings: { any }, previousDerelicts: { any })
	local state, world = Vars.state, Vars.world
	local teamData = state.rules.defaultTeam:data()

	local function free(build: any, team: any): any
		local tile = world:tile(build:tileX(), build:tileY())
		if
			tile ~= nil
			and tile.build == nil
			and Build.validPlace(build.block, team, build:tileX(), build:tileY(), build.rotation, false, false)
		then
			return tile
		end
		return nil
	end

	-- all the derelicts from the new save have to be removed.
	for _, generatedDerelict in Team.derelict:data().buildings:toArray() do
		generatedDerelict.tile:remove()
		Threads.rest()
	end

	-- retain old derelicts from the previous save.
	for _, build in previousDerelicts do
		local tile = free(build, Team.derelict)
		if tile ~= nil then
			tile:setBlock(build.block, Team.derelict, build.rotation, function(): any
				return build
			end)
		end
		Threads.rest()
	end

	-- all the derelict power graphs are invalid
	for _, build in previousBuildings do
		if build.power ~= nil then
			build.power.graph = PowerGraph.new()
			build.power.links:clear()
		end
	end

	-- copy over all buildings from the previous save, retaining config and health, and making them derelict
	for _, build in previousBuildings do
		local tile = free(build, state.rules.defaultTeam)
		if tile ~= nil then
			build:addPlan(false, true)
			tile:setBlock(build.block, state.rules.defaultTeam, build.rotation, function(): any
				return build
			end)
			build:changeTeam(Team.derelict)
			build:dropped()
		end
		Threads.rest()
	end

	for _, build in previousBuildings do
		if build:isValid() then
			build:updateProximity()
		end
		Threads.rest()
	end

	-- carry over all previous plans that don't already have the corresponding block at their position
	for _, plan in previousPlans do
		local build = world:build(plan.x, plan.y)
		if
			not (
				build ~= nil
				and build.block == plan.block
				and build:tileX() == plan.x
				and build:tileY() == plan.y
				and build.team ~= state.rules.waveTeam
			)
		then
			teamData.plans:add(plan)
		end
	end
end

function Control.playSectorReloader(self: Control, origin: any?, sector: any, reloader: any)
	Vars.ui:loadAnd(function()
		local world = Vars.world
		if self.saves:getCurrent() ~= nil and Vars.state:isGame() then
			self.saves:getCurrent():save()
			self.saves:resetSave()
			Threads.rest()
		end

		if sector.preset ~= nil then
			sector.preset:quietUnlock()
		end

		Vars.ui.planet:hide()
		local slot = sector.save
		sector.planet:setLastSector(sector)

		local clearSave = sector.planet.clearSectorOnLose or sector.planet.campaignRules.clearSectorOnLose

		if slot == nil or Vars.clearSectors or (clearSave and not sector.info.hasCore) then
			self:playNewSector(origin, sector, reloader)
			return
		end

		-- Whether Java's lambda returned from inside the try.
		local returned = false
		local ok: boolean, e: any = pcall(function(): any
			local hadNoCore = not sector.info.hasCore
			reloader:begin()
			-- pass in a sector context to make absolutely sure the correct sector is written; it may differ from what's
			-- in the meta due to remapping.
			slot:load(world:makeSectorContext(sector))
			slot:setAutosave(true)
			-- a reset makes a new state
			local state = Vars.state
			state.rules.sector = sector
			state.rules.cloudColor = sector.planet.landCloudColor

			-- if there is no base, simulate a new game and place the right loadout at the spawn position
			if state.rules.defaultTeam:cores():isEmpty() or hadNoCore then
				-- don't carry over the spawn position and plans if the sector preset name or map size changed
				if clearSave or sector.info.spawnPosition == 0 or not sector.info:sectorDataMatches(sector) then
					self:playNewSector(origin, sector, reloader)
				else
					local spawnPos = sector.info.spawnPosition

					-- set spawn for sector damage to use
					local spawnTile = world:tile(spawnPos)
					if spawnTile == nil then
						self:playNewSector(origin, sector, reloader)
						returned = true
						return nil
					end
					spawnTile:setBlock(sector.planet.defaultCore, state.rules.defaultTeam)

					-- apply damage to simulate the sector being lost
					SectorDamage.apply(1)

					-- save the plans and buildings from the previous save; they will be used to re-populate the sector
					local data = state.rules.defaultTeam:data()
					local previousPlans = {}
					for _, plan in data.plans do
						table.insert(previousPlans, plan)
					end
					local previousBuildings = data.buildings:toArray()
					local previousDerelicts = Team.derelict:data().buildings:toArray()

					Vars.logic:reset()

					-- now, load a fresh save; the old one was only used to grab previous building data
					local params = WorldParams.new()
					params.corePositionOverride = spawnPos
					self:playNewSector(origin, sector, reloader, params, function()
						repopulate(previousPlans, previousBuildings, previousDerelicts)
					end)

					Core.app:post(function()
						-- blocks placed after WorldLoadEvent didn't queue an update, so fix that.
						-- A server that hosts a campaign has no view.
						if Vars.renderer ~= nil then
							Vars.renderer.minimap:updateAll()
						end
					end)
				end
			else
				Events.fire(EventType.RulesLoadEvent.new(state.rules, true))
				state:set(State.playing)
				reloader:end_()
			end
			return nil
		end)
		if returned then
			return
		end
		if not ok then
			if not isSaveException(e) then
				error(e, 0)
			end
			Log.errThrowable(Throwable.of(e))
			sector.save = nil
			Time.runTask(10, function()
				Vars.ui:showErrorMessage("@save.corrupted")
			end)
			slot:delete()
			self:playSector(origin, sector)
		end
		Vars.ui.planet:hide()
	end)
end

function Control.playNewSector(
	self: Control,
	origin: any?,
	sector: any,
	reloader: any,
	params: any?,
	beforePlay: (() -> ())?
)
	reloader:begin()
	Threads.rest()
	Vars.world:loadSector(sector, params or WorldParams.new())
	-- a reset, and a preset's map, make a new state
	Vars.state.rules.sector = sector
	sector.info.origin = origin
	sector.info.destination = origin
	sector.info.attempts += 1

	if beforePlay ~= nil then
		beforePlay()
	end

	Events.fire(EventType.RulesLoadEvent.new(Vars.state.rules))
	Vars.logic:play()
	Threads.rest()
	self.saves:saveSector(sector)
	Threads.rest()
	Events.fire(EventType.SectorLaunchEvent.new(sector))
	Events.fire(Trigger.newGame)
	reloader:end_()
	Vars.state:set(State.playing)
end

function Control.isHighScore(self: Control): boolean
	return self.hiscore
end

function Control.dispose(self: Control)
	local state = Vars.state
	-- try to save when exiting
	if
		self.saves ~= nil
		and self.saves:getCurrent() ~= nil
		and self.saves:getCurrent():isAutosave()
		and not Vars.net:client()
		and not state:isMenu()
		and not state.gameOver
	then
		local ok, err = pcall(function()
			local current = Vars.control.saves:getCurrent()
			-- What waits to be deflated is older.
			current.raw = nil
			SaveIO.save(current.file)
			Core.settings:forceSave()
			Log.info("Saved on exit.")
		end)
		if not ok then
			Log.errThrowable(Throwable.of(err))
		end
	elseif self.saves ~= nil and self.saves:getCurrent() ~= nil and self.saves:getCurrent().raw ~= nil then
		-- An autosave from a moment ago may still wait to be deflated.
		self.saves:getCurrent():settle()
	end

	for _, music in Core.assets:getAll(Music, Seq.new()) do
		music:stop()
	end

	Vars.net:dispose()
end

function Control.pause(self: Control)
	local state = Vars.state
	if Core.settings:getBool("backgroundpause", true) and not Vars.net:active() and not state.rules.pauseDisabled then
		self.backgroundPaused = true
		self.wasPaused = state:is(State.paused)
		if state:is(State.playing) then
			state:set(State.paused)
		end
	end
end

function Control.resume(self: Control)
	local state = Vars.state
	if
		state:is(State.paused)
		and not self.wasPaused
		and Core.settings:getBool("backgroundpause", true)
		and not Vars.net:active()
		and not state.rules.pauseDisabled
	then
		state:set(State.playing)
	end
	self.backgroundPaused = false
end

function Control.init(_self: Control)
	Vars.platform:updateRPC()

	-- display UI scale changed dialog
	if Core.settings:getBool("uiscalechanged", false) then
		Core.app:post(function()
			Core.app:post(function()
				local dialog = BaseDialog.new("@confirm")
				dialog:setFillParent(true)

				local countdown = 60 * 11
				local function exit()
					Core.settings:put("uiscale", 100)
					Core.settings:put("uiscalechanged", false)
					dialog:hide()
					Core.app:exit()
				end

				dialog.cont
					:label(function(): string
						if countdown <= 0 then
							exit()
						end
						countdown = f32(countdown - Time.delta)
						return Core.bundle:format("uiscale.reset", { Num.toInt(countdown / 60) })
					end)
					:pad(10)
					:expand()
					:center()

				dialog.buttons:defaults():size(200, 60)
				dialog.buttons:button("@uiscale.cancel", exit)

				dialog.buttons:button("@ok", function()
					Core.settings:put("uiscalechanged", false)
					dialog:hide()
				end)

				dialog:show()
			end)
		end)
	end
end

-- The game's part of update().
local function updateGame(self: Control)
	local state, net, kept, ui = Vars.state, Vars.net, Core.settings, Vars.ui
	local input, scene, renderer = Core.input, Core.scene, Vars.renderer
	local binding = Binding()

	self.input:update()
	self.input:updateSelectQuadtree()
	if not state:isPaused() then
		self.indicators:update()
	end

	-- auto-update rpc every 5 seconds
	if self.timer:get(0, 60 * 5) then
		Vars.platform:updateRPC()
	end

	-- unlock core items
	local core = state.rules.defaultTeam:core()
	if not net:client() and core ~= nil and state:isCampaign() then
		core.items:each(function(i: any, _: number)
			i:unlock()
		end)
	end

	if
		self.backgroundPaused
		and kept:getBool("backgroundpause")
		and not net:active()
		and not state.rules.pauseDisabled
	then
		state:set(State.paused)
	end

	-- cannot launch while paused
	if state:isPaused() and renderer:isCutscene() then
		state:set(State.playing)
	end

	if
		not net:client()
		and input:keyTap(binding.pause)
		and not (state:isCampaign() and state.afterGameOver)
		and not renderer:isCutscene()
		and not scene:hasDialog()
		and not scene:hasKeyboard()
		and not ui.restart:isShown()
		and (state:is(State.paused) or state:is(State.playing))
	then
		if state.rules.pauseDisabled then
			ui.hudfrag:showPauseDisabled()
		else
			state:set(if state:isPaused() then State.playing else State.paused)
		end
	end

	if state:isCampaign() and state.afterGameOver then
		state:set(State.paused)
	end

	if
		input:keyTap(if isDesktop(self.input) then binding.menu else KeyCode.back)
		and not ui.restart:isShown()
		and not ui.minimapfrag:shown()
	then
		if ui.chatfrag:shown() then
			ui.chatfrag:hide()
		elseif not ui.paused:isShown() and not scene:hasDialog() then
			ui.paused:show()
			if not net:active() and not state.rules.pauseDisabled then
				state:set(State.paused)
			end
		end
	end

	if not Vars.mobile and input:keyTap(binding.screenshot) and not scene:hasField() and not scene:hasKeyboard() then
		renderer:takeMapScreenshot()
	end
end

function Control.update(self: Control)
	-- this happens on Android and nobody knows why
	if Core.assets == nil then
		return
	end
	local kept, player, camera = Core.settings, Vars.player, Core.camera

	self.saves:update()

	-- update and load any requested assets
	pcall(function(): any
		return Core.assets:update()
	end)

	self.input:updateState()

	self.sound:update()

	if Core.input:keyTap(Binding().fullscreen) then
		local full = kept:getBool("fullscreen")
		Core.graphics:setFullscreen(not full)
		kept:put("fullscreen", not full)
	end

	if player.x ~= player.x or player.y ~= player.y then
		player:set(0, 0)
		if not player:dead() then
			player.unit:kill()
		end
	end
	local position = camera.position
	if position.x ~= position.x then
		position.x = f32(Vars.world:unitWidth() / 2)
	end
	if position.y ~= position.y then
		position.y = f32(Vars.world:unitHeight() / 2)
	end

	if not Core.scene:hasKeyboard() then
		if Core.input:keyTap(Binding().performanceMetrics) then
			kept:toggle("showperformance")
		end
	end

	-- What the updates above run may reset the game, which makes a new state.
	local state = Vars.state
	if state:isGame() then
		updateGame(self)
	else
		-- this runs in the menu
		if not state:isPaused() then
			Time.update()
		end

		local children = Core.scene.root:getChildren()
		if
			not Core.scene:hasDialog()
			and not children:isEmpty()
			and not Obj.instanceOf(children:peek(), Dialog)
			and Core.input:keyTap(KeyCode.back)
		then
			Vars.platform:hide()
		end
	end
end

return Control
