--!strict
-- Rodustry: original file (GPL-3.0).
-- Control (src/core/core/Control.luau) against Java's: what it asks of the screens, the saves, the sound, the input, the
-- network and the world as things happen in a game, and how it leaves the game, from
-- data/upstream/vectors/liquids-control.json (tools/extract/VectorsLiquidsControl.java says what each step is). The
-- stand-ins here answer and note what Java's do.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")
local BaseDialog: any = require("../../../src/core/ui/dialogs/BaseDialog")
local Blocks: any = require("../../../src/core/content/Blocks")
local ContentType: any = require("../../../src/core/ctype/ContentType")
local Control = require("../../../src/core/core/Control") :: any
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw") :: any
local Effect = require("../../../src/core/entities/Effect") :: any
local Element: any = require("../../../src/core/arc/scene/Element")
local EventType = require("../../../src/core/game/EventType") :: any
local Events = require("../../../src/core/arc/Events") :: any
local Fx: any = require("../../../src/core/content/Fx")
local GameState = require("../../../src/core/core/GameState") :: any
local Groups = require("../../../src/core/gen/Groups")
local DesktopInput: any = require("../../../src/core/input/DesktopInput")
local InputHandler: any = require("../../../src/core/input/InputHandler")
local MobileInput: any = require("../../../src/core/input/MobileInput")
local JsonIO: any = require("../../../src/core/io/JsonIO")
local Locale = require("../../../src/core/java/Locale")
local Log = require("../../../src/core/arc/util/Log")
local MockAudio = require("../../../src/core/arc/mock/MockAudio") :: any
local Musics = require("../../../src/core/gen/Musics") :: any
local Num = require("../../../src/core/java/Num")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local PowerNode: any = require("../../../src/core/world/blocks/power/PowerNode")
local Remote: any = require("../../../src/core/gen/Remote")
local Rules = require("../../../src/core/game/Rules") :: any
local SaveIO = require("../../../src/core/io/SaveIO") :: any
local SectorInfo = require("../../../src/core/game/SectorInfo") :: any
local SectorPresets: any = require("../../../src/core/content/SectorPresets")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings") :: any
local Soloud = require("../../../src/core/arc/audio/Soloud") :: any
local SoundControl = require("../../../src/core/audio/SoundControl") :: any
local Sounds = require("../../../src/core/gen/Sounds") :: any
local Team = require("../../../src/core/game/Team") :: any
local Teams = require("../../../src/core/game/Teams") :: any
local TechTree: any = require("../../../src/core/content/TechTree")
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion") :: any
local Throwable = require("../../../src/core/java/Throwable")
local Tile = require("../../../src/core/world/Tile") :: any
local Time = require("../../../src/core/arc/util/Time") :: any
local Timer = require("../../../src/core/arc/util/Timer") :: any
local Vars: any = require("../../../src/core/Vars")

local NULL = "null"
local vectors: any = json.decode(fs.readFile("data/upstream/vectors/liquids-control.json"), { null = NULL })
local java = vectors.lives
local float, bits = Num.intBitsToFloat, Num.floatToRawIntBits
local State = GameState.State
local states = { State.paused, State.playing, State.menu }

-- The world's size in the vectors.
local SIZE = 40

local said: { any } = {}
local function say(...: any)
	local what = { ... }
	for i = 1, select("#", ...) do
		if what[i] == nil then
			what[i] = NULL
		end
	end
	table.insert(said, what)
end

local function sayer(...: any): () -> ()
	local what = { ... }
	return function()
		say(table.unpack(what))
	end
end

-- What the game answers when it is asked, as each step sets it.
local now: { [string]: any } = {}
local function answer(name: string): () -> any
	return function()
		return now[name]
	end
end

-- The worlds the step makes, the runnables posted to the application, and the timer's tasks.
local worlds: { any } = {}
local posted: { () -> () } = {}
local tasks: { () -> () } = {}
local control: any = nil

local function planet(name: string): any
	return Vars.content:getByName(ContentType.planet, name)
end

local function sectorAt(at: any): any
	return if at == NULL then nil else planet(at[1]).sectors:get(at[2])
end

local function where(s: any): any
	return if s == nil then NULL else { s.planet.name, s.id }
end

-- ---- worlds ----

local function decode(c: any): any
	if c == NULL then
		return nil
	elseif c[1] == "content" then
		return Vars.content:getByName(ContentType[c[2]], c[3])
	end
	return c[2]
end

local function encode(c: any): any
	if c == nil then
		return NULL
	elseif getmetatable(c) == Point2 then
		return { "point", c.x, c.y }
	elseif type(c) == "table" and c.getContentType ~= nil then
		return { "content", c:getContentType().name, c.name }
	elseif type(c) == "table" then
		local points: { any } = { "points" }
		for _, p in c do
			table.insert(points, p.x)
			table.insert(points, p.y)
		end
		return points
	end
	return c
end

-- The next world of the step's.
local function build()
	local world = table.remove(worlds, 1) or error("Java made no world here")
	Vars.state.teams = Teams.new()
	Groups.clear()
	Vars.world:beginMapLoad()
	local tiles = Vars.world:resize(SIZE, SIZE)
	for i = 0, SIZE * SIZE - 1 do
		tiles:seti(i, Tile.new(i % SIZE, i // SIZE, Blocks.stone, Blocks.air, Blocks.air))
	end
	local configs = {}
	for _, b in world[1] do
		local tile = Vars.world:tile(b[2], b[3])
		tile:setBlock(Vars.content:block(b[1]), Team.get(b[5]), b[4])
		if b[6] ~= NULL then
			table.insert(configs, { tile.build, decode(b[6]) })
		end
	end
	Vars.world:endMapLoad()
	local active, server, client = now.active, now.server, now.client
	now.active, now.server, now.client = false, false, false
	for _, c in configs do
		c[1]:configureAny(c[2])
	end
	now.active, now.server, now.client = active, server, client
	for _, item in world[2] do
		Vars.world:build(world[1][1][2], world[1][1][3]).items:add(Vars.content:item(item), 5)
	end
	for _, p in world[3] do
		Vars.state.rules.defaultTeam
			:data().plans
			:addLast(Teams.BlockPlan.new(p[1], p[2], 1, Vars.content:block(p[3]), nil))
	end
end

-- Every building there is, and the plans of the player's team.
local function standing(): any
	local out, plans = {}, {}
	for _, tile in Vars.world.tiles do
		local b = tile.build
		if b ~= nil and b.tile == tile then
			table.insert(
				out,
				{
					b.block.name,
					tile.x,
					tile.y,
					b.rotation,
					b.team.id,
					if b.block.name == "world-switch" then NULL else encode(b:config()),
					if b.power == nil then -1 else b.power.links.size,
					if b.power == nil then -1 else b.power.graph.all.size,
					b.proximity.size,
				} :: { any }
			)
		end
	end
	for _, p in Vars.state.rules.defaultTeam:data().plans do
		table.insert(plans, { p.x, p.y, p.block.name } :: { any })
	end
	return { out, plans }
end

-- ---- the stand-ins ----

local function newPlayer(): any
	local player: any = { x = 0, y = 0, deathTimer = 0, admin = false, team = Team.sharded }
	player.add = sayer("player add")
	function player.reset(self: any)
		say("player reset")
		self.team = Vars.state.rules.defaultTeam
		self.admin = false
		self.x, self.y = 0, 0
	end
	function player.bestCore(_: any): any
		return Vars.state.rules.defaultTeam:core()
	end
	function player.setTeam(self: any, team: any)
		say("player team", team.id)
		self.team = team
	end
	player.dead = answer("playerDead")
	local unit = {
		kill = function()
			if now.client then
				return
			end
			say("kill")
			if now.server then
				say("send", "UnitDeathCallPacket", true)
			end
		end,
	}
	function player.set(self: any, x: any, y: any?)
		if type(x) == "table" then
			x, y = x:getX(), x:getY()
		end
		self.x, self.y = x, y
	end
	function player.getX(self: any): number
		return self.x
	end
	function player.getY(self: any): number
		return self.y
	end
	-- A player's unit is a field, and reading it is written down, as Java's unit() is.
	return setmetatable(player, {
		__index = function(_: any, field: string): any
			if field ~= "unit" then
				return nil
			end
			say("player unit")
			return unit
		end,
	})
end

local function newSlot(): any
	local slot: any = { auto = false, broken = false }
	slot.save = sayer("slot save")
	slot.delete = sayer("slot delete")
	function slot.load(self: any, context: any)
		say("slot load")
		assert.equal(context:getSector() ~= nil, true)
		if self.broken then
			error(Throwable.new("mindustry.io.SaveIO$SaveException", "broken"))
		end
		Vars.state.rules = Rules.new()
		build()
	end
	function slot.isAutosave(self: any): boolean
		return self.auto
	end
	function slot.setAutosave(_: any, save: boolean)
		say("slot auto", save)
	end
	return slot
end

local function newSaves(): any
	local saves: any = {}
	saves.load = sayer("saves load")
	saves.update = sayer("saves update")
	function saves.addSave(_: any, name: string)
		say("saves add", name)
	end
	function saves.resetSave(self: any)
		say("saves reset")
		self.now = nil
	end
	function saves.getCurrent(self: any): any
		return self.now
	end
	function saves.saveSector(_: any, sector: any)
		say("saves sector", sector.id)
	end
	return saves
end

local processors = Seq.new()

local function newInput(desktop: boolean): any
	local input: any = setmetatable({}, if desktop then DesktopInput else InputHandler)
	input.update = sayer("input update")
	input.updateState = sayer("input state")
	input.updateSelectQuadtree = sayer("input tree")
	input.checkUnit = sayer("input unit")
	function input.add(self: any)
		say("input add")
		processors:add(self)
	end
	function input.remove(self: any)
		say("input remove")
		processors:remove(self)
	end
	return input
end

local function newSong(): any
	return {
		play = sayer("music play"),
		stop = sayer("music stop"),
		setVolume = function(_: any, volume: number)
			say("music volume", bits(volume))
		end,
	}
end

local function spark(name: string): any
	local effect = Effect.new()
	effect.create = function(_: any, x: number, y: number, rotation: number, _color: any, data: any)
		say(
			"effect",
			name,
			bits(x),
			bits(y),
			bits(rotation),
			if type(data) == "table" and data.name then data.name else nil
		)
	end
	return effect
end

local function newReloader(): any
	return { begin = sayer("begin"), end_ = sayer("end") }
end

local function newChart(best: number): any
	return {
		best = best,
		getHighScore = function(self: any): number
			return self.best
		end,
		setHighScore = function(self: any, score: number)
			say("score", score)
			self.best = score
		end,
	}
end

local function newUi(): any
	return {
		loadAnd = function(_: any, run: () -> ())
			say("ui load")
			run()
		end,
		showInfo = function(_: any, info: string)
			say("ui info", info)
		end,
		showErrorMessage = function(_: any, text: string)
			say("ui error", text)
		end,
		showException = function(_: any, text: string, _e: any)
			say("ui exception", text)
		end,
		hudfrag = {
			showUnlock = function(_: any, content: any)
				say("hud unlock", content.name)
			end,
			showToast = function(_: any, icon: any, size: number, text: string)
				say("hud toast", icon:getRegion().width, bits(size), text)
			end,
			showPauseDisabled = sayer("hud pause"),
		},
		planet = { hide = sayer("planet hide") },
		editor = { isShown = answer("editorShown"), resumeAfterPlaytest = sayer("editor resume") },
		restart = {
			isShown = answer("restartShown"),
			show = function(_: any, winner: any)
				say("restart show", winner.id)
			end,
		},
		minimapfrag = { shown = answer("minimapShown") },
		chatfrag = { shown = answer("chatShown"), hide = sayer("chat hide") },
		paused = { isShown = answer("pausedShown"), show = sayer("paused show") },
		campaignComplete = {
			showPlanet = function(_: any, p: any)
				say("complete show", p.name)
			end,
		},
	}
end

local current = {
	update = function(_: any, run: () -> ())
		say("dialog update")
		run()
	end,
	toFront = sayer("dialog front"),
}

-- The rules there were as a map was loaded.
local loaded: any = nil

-- A game around a control: what it reaches is a stand-in, but for the content, the world and the settings.
local function game()
	Core.settings = Settings.new()
	Core.settings:setJson(JsonIO.json)
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.initWorld()
	Log.logger = function() end
	Core.app = {
		isDesktop = function(): boolean
			return true
		end,
		post = function(_: any, run: () -> ())
			table.insert(posted, run)
		end,
	}
	Timer.schedule = function(run: () -> (), delay: number, _interval: number?, count: number?)
		say("task", bits(delay), count or 0)
		table.insert(tasks, run)
	end
	Core.graphics = {
		setFullscreen = function(_: any, on: boolean)
			say("fullscreen", on)
		end,
	}
	Core.input = {
		keyTap = function(_: any, key: any): boolean
			return now.keys[key.name] == true
		end,
		setCatch = function(_: any, key: any, catch: boolean)
			say("catch", key.name, catch)
		end,
		getInputProcessors = function(): any
			return processors
		end,
	}
	Core.assets = {
		-- For the saves' pictures (Saves), which nothing asks for here.
		setLoader = function() end,
		update = function()
			say("assets update")
			if now.assetsFail then
				error("an asset")
			end
		end,
		getAll = function(_: any, _type: any, out: any): any
			out:add(newSong(), newSong())
			return out
		end,
	}
	Core.bundle = {
		get = function(_: any, key: string): string
			assert.equal(key, "available")
			return "it is there"
		end,
	}
	Core.atlas = {
		find = function(_: any, name: string): any
			say("atlas", name)
			return { width = 4 }
		end,
	}
	Core.camera = { position = (require("../../../src/core/arc/math/geom/Vec2") :: any).new() }
	local children = Seq.new()
	Core.scene = {
		root = {
			getChildren = function(): any
				return children
			end,
		},
		hasDialog = answer("dialog"),
		hasKeyboard = answer("keyboard"),
		hasField = answer("field"),
		getDialog = answer("current"),
	}
	Vars.net = {
		canHost = function(): boolean
			return true
		end,
		active = answer("active"),
		server = answer("server"),
		client = answer("client"),
		host = function(_: any, port: number)
			say("host", port)
			if now.hostFails then
				error("IOException: taken")
			end
		end,
		send = function(_: any, packet: any, reliable: boolean)
			say(
				"send",
				string.upper(string.sub(packet.call, 1, 1)) .. string.sub(packet.call, 2) .. "CallPacket",
				reliable
			)
		end,
		dispose = sayer("net dispose"),
		reset = sayer("net reset"),
	}
	local world = Vars.world
	world.loadSector = function(_: any, sector: any, params: any)
		say("load sector", sector.id, params.corePositionOverride, params.seedOffset, params.saveInfo)
		build()
	end
	world.loadMap = function()
		say("load map")
		loaded = Vars.state.rules
		build()
	end
	world.isInvalidMap = answer("invalidMap")
	Vars.logic = {
		reset = function()
			say("logic reset")
			Vars.state.rules = Rules.new()
			Vars.state.teams = Teams.new()
			Groups.clear()
		end,
		play = sayer("logic play"),
	}
	Vars.netServer = {
		assignTeam = answer("assigned"),
		admins = {
			allowAction = function(): boolean
				return true
			end,
		},
	}
	Vars.netClient = { setQuiet = sayer("quiet") }
	Vars.mods = {
		skipModLoading = answer("skipMods"),
		list = function(): any
			return if now.anyMods then Seq.with({}) else Seq.new()
		end,
	}
	Vars.platform = { updateRPC = sayer("rpc"), hide = sayer("platform hide") }
	Vars.renderer = {
		enableEffects = false,
		minimap = { updateAll = sayer("minimap all") },
		showLanding = function(_: any, core: any)
			say("landing", bits(core:launchDuration()))
		end,
		isCutscene = answer("cutscene"),
		takeMapScreenshot = sayer("screenshot"),
		shake = function(_: any, intensity: number, duration: number)
			say("shake", bits(intensity), bits(duration))
		end,
	}
	Vars.ui = newUi()
	Vars.player = newPlayer()
	Vars.headless = true
	Fx.coreBuildBlock, Fx.coreBuildShockwave = spark("block"), spark("shockwave")
	local place = spark("place")
	for _, b in Vars.content:blocks() do
		b.placeEffect = place
	end
	for _, node in TechTree.all do
		local region = TextureRegion.new()
		region.width = node.content:getContentType().ordinal * 1000 + node.content.id
		node.content.uiIcon = region
	end
	Sounds.waveSpawn = { play = sayer("sound wave") }
	-- What it does, SoundControl.spec says.
	SoundControl.new = function(): any
		return { update = sayer("sound update") }
	end
	Time.setDeltaProvider(function()
		return 1
	end)
end

local places: { any } = {}

-- A new life: the control of a new game, as the settings, the sectors and what is unlocked are when nothing has happened.
local function start(life: number): any
	Time.clear()
	table.clear(posted)
	table.clear(tasks)
	table.clear(worlds)
	processors:clear()
	local state = Vars.state
	state.rules = Rules.new()
	state.gameOver, state.afterGameOver = false, false
	state.map, state.playtestingMap = nil, nil
	state.state = State.menu
	-- The other answers stay as the last life left them, as Java's do.
	now.active, now.server, now.client, now.playerDead = false, false, false, false
	now.keys = {}
	Vars.player = newPlayer()
	Core.camera.position:set(0, 0)
	for _, node in TechTree.all do
		node.content:clearUnlock()
	end
	places = {
		SectorPresets.groundZero.sector,
		SectorPresets.frozenForest.sector,
		SectorPresets.planetaryTerminal.sector,
		SectorPresets.onset.sector,
		planet("serpulo").sectors:get(20),
		planet("erekir").sectors:get(3),
		SectorPresets.crateredBattleground.sector,
		SectorPresets.biomassFacility.sector,
	}
	for _, s in places do
		s.save = nil
		s.info = SectorInfo.new()
	end
	for _, key in { "skipcoreanimation", "backgroundpause", "fullscreen", "showperformance", "musicvol", "savecreate" } do
		Core.settings:remove(key)
	end
	local made, heard = listeners.capture(function(): any
		local own = Control.new()
		Events.on(EventType.RulesLoadEvent, function(e: any)
			say("rules", e.rules == Vars.state.rules, e.fromSave)
		end)
		Events.on(EventType.SectorLaunchEvent, function(e: any)
			say("launched", e.sector.id)
		end)
		return own
	end)
	made.saves = newSaves()
	made.input = newInput(life % 3 ~= 2)
	Blocks.coreShard.landMusic = if life % 4 == 1 then nil else newSong()
	Vars.control = made
	control = made
	return heard
end

-- ---- the steps: what each does, and what it has to say for its argument beside what Java's says ----

local function fire(event: any)
	Events.fire(event)
end

local does: { [string]: (arg: any, at: string) -> () } = {
	load = function(arg)
		control:loadAsync()
		assert.equal(bits(Draw.sclField), arg)
	end,
	world = build,
	damage = function(arg)
		if arg ~= NULL then
			-- It may be one of an earlier world, which was placed after this one was made.
			local built = {
				team = Team.get(arg[3]),
				tileX = function(): number
					return arg[1]
				end,
				tileY = function(): number
					return arg[2]
				end,
			}
			fire(EventType.BuildDamageEvent.new():set(built, nil))
		end
	end,
	clientLoad = function(arg)
		now.skipMods, now.anyMods = arg[1], arg[2]
		fire(EventType.ClientLoadEvent.new())
	end,
	set = function(arg)
		Vars.state:set(states[arg + 1])
	end,
	play = function(arg)
		now.assigned = Team.get(arg)
		fire(EventType.PlayEvent.new())
	end,
	worldLoad = function(arg)
		Vars.player.x, Vars.player.y = float(arg[1]), float(arg[2])
		Vars.state.rules.editor, now.editorShown, now.hostFails = arg[3], arg[4], arg[5]
		fire(EventType.WorldLoadEvent.new())
	end,
	saveLoad = function()
		fire(EventType.SaveLoadEvent.new(false))
	end,
	reset = function()
		fire(EventType.ResetEvent.new())
	end,
	wave = function(arg)
		Vars.state.map = newChart(arg[1])
		Vars.state.wave = arg[2]
		fire(EventType.WaveEvent.new())
	end,
	gameOver = function(arg, at)
		local with = arg[1]
		Vars.headless = with[1]
		control.saves.now = if with[2] then newSlot() else nil
		now.active, now.client = with[4], false
		Vars.state.wave = with[5]
		Vars.state.stats.wavesLasted = 0
		fire(EventType.GameOverEvent.new(Team.get(with[3])))
		assert.equal({ Vars.state.stats.wavesLasted, Vars.state.won }, { arg[2], arg[3] } :: { any }, at)
		Vars.headless = true
		control.saves.now = nil
	end,
	hold = function(arg)
		local s = sectorAt(arg[1])
		s.save = newSlot()
		s.info.hasCore, s.info.waves, s.info.attack = arg[2], arg[3], false
	end,
	unlock = function(arg)
		local content = Vars.content:getByName(ContentType[arg[1]], arg[2])
		if arg[3] then
			local sector = content.sector
			sector.save = newSlot()
			sector.info.waves, sector.info.attack, sector.info.hasCore = false, false, true
			content:clearUnlock()
		end
		content:unlock()
	end,
	capture = function(arg)
		fire(EventType.SectorCaptureEvent.new(sectorAt(arg[1]), arg[2]))
	end,
	newGame = function(arg, at)
		if #worlds > 0 then
			build()
		end
		local sector = Vars.state.rules.sector
		if sector ~= nil then
			sector.info.importRateCache = nil
			if arg[1] then
				local cache = table.create(Vars.content:items().size, 0)
				cache[1] = 5
				sector.info.importRateCache = cache
			end
		end
		fire(EventType.Trigger.newGame)
		assert.equal(if arg[1] then bits(sector.info.importRateCache[1]) else 0, arg[2], at)
	end,
	saveWrite = function(arg, at)
		local serpulo, erekir = "serpulo-campaign-stats", "erekir-campaign-stats"
		Core.settings:remove(serpulo)
		Core.settings:remove(erekir)
		fire(EventType.SaveWriteEvent.new())
		assert.equal({ Core.settings:has(serpulo), Core.settings:has(erekir) }, arg, at)
	end,
	host = function()
		fire(EventType.HostEvent.new())
	end,
	advance = function(arg)
		for _ = 1, arg do
			Time.update()
		end
		local due = table.clone(tasks)
		table.clear(tasks)
		for _, run in due do
			run()
		end
	end,
	update = function(arg)
		table.clear(now.keys)
		for _, key in arg[1] do
			now.keys[key] = true
		end
		now.dialog, now.keyboard, now.field = arg[2], arg[3], arg[4]
		now.restartShown, now.minimapShown, now.chatShown, now.pausedShown = arg[5], arg[6], arg[7], arg[8]
		now.assetsFail = arg[9]
		Vars.mobile = arg[10]
		if arg[11] then
			Vars.player.y = 0 / 0
		end
		if arg[12] then
			Core.camera.position:set(0 / 0, if arg[13] then 0 / 0 else 3)
		end
		local children = Core.scene.root:getChildren()
		children:clear()
		if arg[14] then
			children:add({})
		end
		control:update()
		Vars.mobile = false
	end,
	map = function(arg, at)
		local with = arg[1]
		now.invalidMap = with[2]
		now.current = if with[3] then current else nil
		Core.settings:put("savecreate", with[4])
		local rules = Rules.new()
		rules.sector = SectorPresets.groundZero.sector
		rules.editor = true
		local chart = newChart(0)
		Vars.state.playtestingMap = nil
		control:playMap(chart, rules, with[1])
		assert.equal(
			{
				Vars.state.rules == rules,
				Vars.state.playtestingMap == chart,
				rules.sector == nil,
				rules.editor,
				rules.spawns == loaded.spawns,
			} :: { any },
			{ arg[2], arg[3], arg[4], arg[5], arg[6] } :: { any },
			at
		)
	end,
}

local function wentTo(s: any, arg: any, at: string)
	assert.equal(
		{
			where(Vars.state.rules.sector),
			where(s.info.origin),
			where(s.info.destination),
			s.info.attempts,
			Vars.state.rules.cloudColor:rgba(),
		} :: { any },
		{ arg[2], arg[3], arg[4], arg[5], arg[6] } :: { any },
		at
	)
end

function does.newSector(arg, at)
	local s = sectorAt(arg[1][2])
	control:playNewSector(sectorAt(arg[1][1]), s, newReloader())
	wentTo(s, arg, at)
end

function does.sector(arg, at)
	local with = arg[1][1]
	local s = sectorAt(with[2])
	Vars.state:set(if with[3] then State.playing else State.menu)
	control.saves.now = if with[4] then newSlot() else nil
	local info = s.info
	info.hasCore, info.spawnPosition = with[6], with[7]
	info.lastPresetName = if s.preset == nil then nil else s.preset.name
	if s.preset ~= nil then
		info.lastWidth, info.lastHeight = s.preset.generator.map.width, s.preset.generator.map.height
	end
	if not with[8] then
		info.lastPresetName = "another"
	end
	s.planet.campaignRules.clearSectorOnLose = with[9]
	local onLose = s.planet.clearSectorOnLose
	if with[10] then
		s.planet.clearSectorOnLose = false
	end
	Vars.clearSectors = with[11]
	s.save = nil
	if with[5] ~= NULL then
		s.save = newSlot()
		s.save.broken = with[5][1]
	end
	control:playSectorReloader(sectorAt(with[1]), s, newReloader())
	assert.equal({ s.save ~= nil, s.planet:getLastSector().id } :: { any }, { arg[1][2], arg[1][3] } :: { any }, at)
	s.planet.campaignRules.clearSectorOnLose = false
	s.planet.clearSectorOnLose = onLose
	Vars.clearSectors = false
	control.saves.now = nil
	wentTo(s, arg, at)
end

function does.dispose(arg)
	control.saves.now = if arg then newSlot() else nil
	control:dispose()
	control.saves.now = nil
end

function does.pause()
	control:pause()
end

function does.resume()
	control:resume()
end

function does.init()
	control:init()
end

function does.input(arg, at)
	local with = arg[1]
	processors:clear()
	if with[2] then
		processors:add(control.input)
	end
	control.input.block = if with[3] then Blocks.router else nil
	control:setInput(newInput(with[1]))
	assert.equal(
		{ control.input.block ~= nil, processors:contains(control.input), processors.size } :: { any },
		{ arg[2], arg[3], arg[4] } :: { any },
		at
	)
end

function does.auto()
	control:checkAutoUnlocks()
end

function does.setting(arg)
	Core.settings:put(arg[1], arg[2])
end

local function unlockedCount(): number
	local count = 0
	for _, node in TechTree.all do
		if node.content:isUnlocked() then
			count += 1
		end
	end
	return count
end

local function step(made: any, at: string)
	local set = made[2]
	local state = Vars.state
	now.active, now.server = set[1], set[2]
	now.client = set[1] and not set[2]
	local rules = state.rules
	rules.pvp, rules.pauseDisabled = set[3], set[4]
	rules.sector = sectorAt(set[5])
	rules.enemyCoreBuildRadius = float(set[6])
	state.afterGameOver, now.cutscene, now.playerDead = set[7], set[8], set[9]
	worlds = table.clone(made[4])
	said = {}

	local ok, err = pcall(does[made[1]], made[3], at)
	if not ok then
		error(`{at}: {tostring(err)}`, 0)
	end
	if #posted > 0 then
		say("posted")
		local run = table.clone(posted)
		table.clear(posted)
		for _, each in run do
			each()
		end
	end

	assert.equal(said, made[5], `{at}: said`)
	assert.equal(#worlds, 0, `{at}: worlds left`)
	local player, position = Vars.player, Core.camera.position
	assert.equal(
		{
			state.state.ordinal,
			bits(player.x),
			bits(player.y),
			bits(player.deathTimer),
			player.admin,
			player.team.id,
			bits(position.x),
			bits(position.y),
			control:isHighScore(),
			control.indicators:list().size,
			control.toBePlaced.size,
			control.toBePlacedConfigs.size,
			control.wasPaused,
			control.backgroundPaused,
			Core.settings:getBool("fullscreen"),
			Core.settings:getBool("showperformance"),
			unlockedCount(),
		} :: { any },
		made[6],
		`{at}: the game`
	)
	if made[7] ~= NULL then
		assert.equal(standing(), made[7], `{at}: buildings`)
	end
end

-- Runs with a game around it, then puts back what keep() doesn't.
local function playing(run: () -> ())
	local maxRange, scl, runs = PowerNode.maxRange, Draw.sclField, Remote.runs.gameOver
	local ok, err = pcall(function()
		game()
		run()
	end)
	if Blocks.coreShard ~= nil then
		Blocks.coreShard.landMusic = Musics.land
	end
	PowerNode.maxRange, Draw.sclField, Remote.runs.gameOver = maxRange, scl, runs
	Time.clear()
	Groups.clear()
	if not ok then
		error(err, 0)
	end
end

local tests: { [string]: () -> () } = {}

tests["it does what Java's does as things happen in a game"] = function()
	playing(function()
		for l, life in java do
			local heard = start(l - 1)
			listeners.add(heard)
			for i, made in life do
				step(made, `life {l}, step {i}, {made[1]}`)
			end
			listeners.remove(heard)
		end
	end)
end

tests["the player is made from the settings, with an input for what they play on"] = function()
	local default = Locale.getDefault()
	playing(function()
		start(0)
		Locale.setDefault(Locale.new("fr", "CA"))
		for i, want in vectors.players do
			local label = `player {i - 1}`
			Core.settings:put("name", want[1])
			Core.settings:put("locale", want[2])
			Core.settings:put("color-0", want[3])
			Vars.mobile = want[4]
			Vars.state.state = if want[5] then State.paused else State.menu
			Groups.clear()
			local added = {}
			local function handler(name: string): any
				return {
					new = function(): any
						return {
							name = name,
							add = function(self: any)
								table.insert(added, self)
							end,
						}
					end,
				}
			end
			Control.DesktopInput, Control.MobileInput = handler("DesktopInput"), handler("MobileInput")
			local made, heard = listeners.capture(function(): any
				local own: any = setmetatable({}, Control)
				own:loadSync()
				return own
			end)
			local player = Vars.player
			assert.equal(#added, want[11], label)
			listeners.add(heard)
			Events.fire(EventType.ClientLoadEvent.new())
			listeners.remove(heard)
			assert.equal(#added == 1 and added[1] == made.input, want[12], label)
			assert.equal(
				{ player.name, player.locale, Num.int32(player.color:rgba()), made.input.name, Groups.player:size() } :: { any },
				{ want[6], want[7], want[8], want[9], want[10] } :: { any },
				label
			)
		end
	end)
	Locale.setDefault(default)
	Control.DesktopInput, Control.MobileInput = nil, nil
	Vars.mobile = false
end

tests["without a host's own, the input is DesktopInput or MobileInput"] = function()
	playing(function()
		start(0)
		for _, mobile in { false, true } do
			Vars.mobile = mobile
			local made = listeners.capture(function(): any
				local own: any = setmetatable({}, Control)
				own:loadSync()
				return own
			end)
			local class = if mobile then MobileInput else DesktopInput
			assert.truthy(rawequal(getmetatable(made.input), class), if mobile then "a phone" else "a computer")
		end
	end)
	Vars.mobile = false
end

tests["a game that is saved on its own is saved as it ends"] = function()
	playing(function()
		start(0)
		local made = listeners.capture(Control.new)
		assert.equal(made.input, nil, "until its player is made")
		local rules = Vars.state.rules
		made.saves = newSaves()
		made.input = newInput(true)

		-- A game that is saved on its own is saved as it ends, but not from the menu, nor a lost one, nor a server's.
		made.saves.now = newSlot()
		made.saves.now.auto = true
		made:dispose()
		Vars.state.state = State.playing
		Vars.control = made
		local save, file, failed = SaveIO.save, {}, false
		made.saves.now.file = file
		SaveIO.save = function(to: any)
			assert.equal(rawequal(to, file), true)
			say("saved")
			if failed then
				error("no room")
			end
		end
		said = {}
		-- One that can't be is logged, and the rest goes on.
		for _, fails in { false, true } do
			failed = fails
			made:dispose()
		end
		SaveIO.save = save
		local count = 0
		for _, what in said do
			count += if what[1] == "saved" then 1 else 0
		end
		assert.equal(count, 2)
		Vars.state.gameOver = true
		made:dispose()
		Vars.state.gameOver = false
		now.active, now.client = true, true
		made:dispose()
		now.active, now.client = false, false

		-- A new save is named for the day.
		Core.settings:put("savecreate", true)
		now.invalidMap = false
		worlds = { { {}, {}, {} } }
		local chart = newChart(0)
		function chart.name(): string
			return "a map"
		end
		local millis = Time.millis()
		Time.setMillis(1709210096000)
		said = {}
		made:playMap(chart, rules)
		Time.setMillis(millis)
		local added = {}
		for _, what in said do
			if what[1] == "saves add" then
				table.insert(added, what[2])
			end
		end
		assert.equal(added, { "a map Feb 29 12:34" })
	end)
end

tests["a sector is played from itself unless it says from where, and an error that isn't a save's goes on"] = function()
	playing(function()
		start(0)
		local s, from = places[5], places[6]
		local core = { { { "core-shard", 20, 20, 0, 1, NULL } }, {}, {} }
		worlds = { core, core }
		control:playSector(s)
		assert.equal(s.info.origin == s, true)
		control:playSector(from, s)
		assert.equal(s.info.origin == from, true)
		assert.equal(s.info.attempts, 2)

		s.save = newSlot()
		s.save.load = function()
			error("IllegalStateException: something else")
		end
		assert.errors(function()
			control:playSector(s)
		end, "something else")
		assert.equal(s.save ~= nil, true)
	end)
end

tests["it makes the sound first, so that hears of things before it does"] = function()
	local own = SoundControl.new
	-- A filter asks the engine even where nothing plays.
	for name in table.clone(Soloud) do
		Soloud[name] = function()
			return 1
		end
	end
	playing(function()
		start(0)
		local order: { string } = {}
		Core.audio = MockAudio.new()
		SoundControl.new = function(): any
			Events.on(EventType.WaveEvent, function()
				table.insert(order, "sound")
			end)
			return own()
		end
		Sounds.waveSpawn = {
			play = function()
				table.insert(order, "control")
			end,
		}
		local made, heard = listeners.capture(Control.new)
		assert.equal(getmetatable(made.sound) == SoundControl, true)
		Vars.state.map = newChart(0)
		listeners.add(heard)
		fire(EventType.WaveEvent.new())
		listeners.remove(heard)
		assert.equal(order, { "sound", "control" })
	end)
end

tests["what it tells others of what happens"] = function()
	playing(function()
		local heard = start(0)
		listeners.add(heard)
		local state = Vars.state

		-- What can be unlocked is, as a client loads and once a captured sector's listeners have run.
		local node = TechTree.roots:first().children:first()
		local content, requirements, objectives = node.content, node.requirements, node.objectives
		node.requirements, node.objectives = {}, Seq.new()
		now.skipMods = false
		assert.equal(content:isUnlocked(), false)
		fire(EventType.ClientLoadEvent.new())
		local loadedIt = content:isUnlocked()
		content:clearUnlock()
		table.clear(posted)
		fire(EventType.SectorCaptureEvent.new(places[1], false))
		local atOnce = content:isUnlocked()
		posted[1]()
		local captured = content:isUnlocked()
		node.requirements, node.objectives = requirements, objectives
		assert.equal({ loadedIt, atOnce, captured }, { true, false, true })

		-- How many waves a game lasted is known before anyone else hears that it is over.
		local lasted: any = nil
		Remote.runs.gameOver = function()
			lasted = state.stats.wavesLasted
		end
		state.wave, state.stats.wavesLasted = 17, 0
		fire(EventType.GameOverEvent.new(Team.crux))
		assert.equal(lasted, 17)

		control:loadAsync()
		assert.equal(
			{
				Core.settings:getDefault("ip"),
				Core.settings:getDefault("color-0"),
				Core.settings:getDefault("name"),
				Core.settings:getDefault("lastBuild"),
			} :: { any },
			{ "localhost", Vars.playerColors[9]:rgba(), "", 0 } :: { any }
		)
		listeners.remove(heard)
	end)
end

tests["a building that lands is picked up, and dropped where it was"] = function()
	playing(function()
		local heard = start(0)
		listeners.add(heard)
		local state = Vars.state
		state.rules = Rules.new()
		state.rules.sector = places[1]
		worlds = { { { { "core-shard", 20, 20, 0, 1, NULL }, { "router", 28, 20, 0, 1, NULL } }, {}, {} } }
		build()
		local router = Vars.world:build(28, 20)
		local order: { string } = {}
		for _, name in { "pickedUp", "dropped" } do
			local own = router[name]
			router[name] = function(self: any)
				table.insert(order, `{name} {self.tile.build == self}`)
				own(self)
			end
		end
		fire(EventType.Trigger.newGame)
		assert.equal(order, { "pickedUp true" })
		control:forcePlaceAll()
		assert.equal(order, { "pickedUp true", "dropped true" })
		assert.equal(Vars.world:build(28, 20) == router, true)
		listeners.remove(heard)
	end)
end

tests["a lost base's buildings leave their power graph, and are dropped once they are derelict"] = function()
	playing(function()
		start(0)
		local s = places[5]
		s.planet.campaignRules.clearSectorOnLose, s.planet.clearSectorOnLose = false, false
		s.save = newSlot()
		s.info.hasCore = false
		s.info.spawnPosition = Point2.pack(20, 20)
		s.info.lastPresetName = if s.preset == nil then nil else s.preset.name
		if s.preset ~= nil then
			s.info.lastWidth, s.info.lastHeight = s.preset.generator.map.width, s.preset.generator.map.height
		end
		-- The new map has an enemy core so near that nothing could be built there, on top of the last battery, and a plan
		-- where the first one goes.
		local core = { "core-shard", 20, 20, 0, 1, NULL } :: { any }
		worlds = {
			{
				{
					core,
					{ "battery", 28, 20, 0, 1, NULL },
					{ "battery", 29, 20, 0, 1, NULL },
					{ "battery", 31, 20, 0, 1, NULL },
				},
				{},
				{},
			},
			{ { core, { "core-shard", 32, 20, 0, 2, NULL } }, {}, { { 28, 20, "router" } } },
		}
		local lost: { any }, graphs: { any }, order: { { string } } = {}, {}, { {}, {} }
		local load = s.save.load
		s.save.load = function(self: any, context: any)
			load(self, context)
			lost = { Vars.world:build(28, 20), Vars.world:build(29, 20) }
			for i, b in lost do
				graphs[i] = b.power.graph
				for _, name in { "dropped", "updateProximity" } do
					local own = b[name]
					b[name] = function(at: any)
						table.insert(order[i], `{name} {at.team.name}`)
						own(at)
					end
				end
			end
		end
		local blocked: any = nil
		local loadIt = s.save.load
		s.save.load = function(self: any, context: any)
			loadIt(self, context)
			local battery = Vars.world:build(31, 20)
			blocked = { battery, battery.power.graph } :: { any }
		end
		control:playSectorReloader(nil, s, newReloader())
		assert.equal(Vars.world:build(31, 20).block, Blocks.coreShard)
		assert.equal(blocked[1].power.graph ~= blocked[2], true)
		local plans = {}
		for _, plan in Vars.state.rules.defaultTeam:data().plans do
			if plan.x == 28 then
				table.insert(plans, plan.block.name)
			end
		end
		assert.equal(plans, { "battery", "router" })
		for i, b in lost do
			assert.equal(Vars.world:build(27 + i, 20) == b, true)
			assert.equal(b.team, Team.derelict)
			assert.equal(b.power.graph ~= graphs[i], true)
		end
		-- As Tile.setBlock places it, as changeTeam turns it, dropped, and once all of them stand.
		local each =
			{ "updateProximity sharded", "updateProximity derelict", "dropped derelict", "updateProximity derelict" }
		assert.equal(order, { each, each })
	end)
end

tests["its indicators go on as the game does, and a game in the background stays paused"] = function()
	playing(function()
		start(0)
		local state = Vars.state
		control.indicators:add(3, 4)
		state.state = State.paused
		Time.delta = 100000
		control:update()
		assert.equal(control.indicators:list().size > 0, true)
		state.state = State.playing
		control:update()
		assert.equal(control.indicators:list().size, 0)

		control.backgroundPaused = true
		control:update()
		assert.equal(state:isPaused(), false)
		Core.settings:put("backgroundpause", true)
		state.rules.pauseDisabled = true
		control:update()
		assert.equal(state:isPaused(), false)
		state.rules.pauseDisabled = false
		control:update()
		assert.equal(state:isPaused(), true)
	end)
end

tests["a save that is broken is logged"] = function()
	playing(function()
		start(0)
		local logged: { string } = {}
		Log.logger = function(_: any, text: string)
			table.insert(logged, text)
		end
		local s = places[5]
		s.save = newSlot()
		s.save.broken = true
		s.info.hasCore = true
		worlds = { { { { "core-shard", 20, 20, 0, 1, NULL } }, {}, {} } }
		control:playSector(s)
		assert.equal(s.save, nil)
		assert.equal(#logged, 1)
		assert.equal(string.find(logged[1], "SaveException", 1, true) ~= nil, true)
	end)
end

tests["without assets there is nothing to update"] = function()
	playing(function()
		start(0)
		Core.assets = nil
		said = {}
		control:update()
		assert.equal(said, {})
	end)
end

tests["in the menu the back key hides the app, unless a dialog is the last on the stage"] = function()
	playing(function()
		start(0)
		local children = Core.scene.root:getChildren()
		now.dialog = false
		now.keys = { back = true }
		local function hides(): boolean
			said = {}
			control:update()
			for _, one in said do
				if one[1] == "platform hide" then
					return true
				end
			end
			return false
		end
		children:clear()
		assert.equal(hides(), false, "an empty stage")
		children:add(setmetatable({}, Element))
		assert.equal(hides(), true, "an element")
		children:add(setmetatable({}, BaseDialog))
		assert.equal(hides(), false, "a dialog")
		children:add(setmetatable({}, Element))
		assert.equal(hides(), true, "an element over a dialog")
		children:clear()
	end)
end

tests["an update goes by the state there is after what it ran"] = function()
	playing(function()
		start(0)
		local menu = Vars.state
		menu.state = State.playing
		local update = control.saves.update
		control.saves.update = function()
			Vars.state = GameState.new()
		end
		now.keys = { back = true }
		now.dialog = false
		local children = Core.scene.root:getChildren()
		children:clear()
		children:add(setmetatable({}, Element))
		said = {}
		control:update()
		control.saves.update = update
		children:clear()
		local hid = false
		for _, one in said do
			hid = hid or one[1] == "platform hide"
		end
		assert.equal(hid, true, "the new state is the menu's")
	end)
end

tests["a pvp map that can't be hosted says why, and only for an IOException"] = function()
	playing(function()
		local heard = start(0)
		listeners.add(heard)
		local shown: { any } = {}
		Vars.ui.showException = function(_: any, text: string, e: any)
			table.insert(shown, { text, e })
		end
		local thrown = "IOException: taken"
		Vars.net.host = function()
			error(thrown, 0)
		end
		now.active, now.editorShown = false, false
		local state = Vars.state
		state.rules.pvp = true
		state.state = State.playing
		table.clear(posted)
		Events.fire(EventType.WorldLoadEvent.new())
		local ran = table.clone(posted)
		local ok, err = pcall(function()
			for _, run in ran do
				run()
			end
		end)
		assert.equal(ok, true, tostring(err))
		assert.equal(#shown, 1)
		assert.equal(shown[1][1], "@server.error")
		assert.equal({ shown[1][2].className, shown[1][2]:getMessage() }, { "java.io.IOException", "taken" })
		assert.equal(state.state, State.menu)

		thrown = "IllegalArgumentException: a port"
		state.state = State.playing
		local failed = 0
		for _, run in ran do
			local fine, why = pcall(run)
			if not fine then
				failed += 1
				assert.equal(why, thrown)
			end
		end
		listeners.remove(heard)
		assert.equal({ failed, #shown }, { 1, 1 })
		assert.equal(state.state, State.playing)
	end)
end

tests["a pvp map isn't hosted where no game can be, and is played all the same"] = function()
	playing(function()
		local heard = start(0)
		listeners.add(heard)
		local can, hosted = false, 0
		Vars.net.canHost = function(): boolean
			return can
		end
		Vars.net.host = function()
			hosted += 1
		end
		now.active, now.editorShown = false, false
		local state = Vars.state
		state.rules.pvp = true
		state.state = State.playing
		local function load()
			table.clear(posted)
			Events.fire(EventType.WorldLoadEvent.new())
			for _, run in table.clone(posted) do
				run()
			end
		end
		load()
		assert.equal({ hosted, state.state == State.playing }, { 0, true } :: { any })
		can = true
		load()
		listeners.remove(heard)
		assert.equal(hosted, 1)
	end)
end

return keep({ Core, Vars, Fx, Log, Timer, InputHandler, Sounds, SoundControl, Soloud }, tests)
