--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/Vars.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: no BeControl; init() is two functions, for a host without a world.

-- The game's globals. Upstream keeps them as static fields that Vars.init() and the launcher fill in; here they are
-- this module's fields, which a host (and each test) sets up the same way.
--
-- tests/core/Vars.spec.luau holds the constants to Java's (world-vars.json).
--
-- becontrol updates the program itself, and isn't ported (port/status.json).
-- charset, mainExecutor, javaPath, and the other web addresses are Java's own, or the platform's.
local Color = require("./arc/graphics/Color")
local ContentLoader = require("./core/ContentLoader")
local ContentType = require("./ctype/ContentType")
local EntityCollisions = require("./entities/EntityCollisions")
local Env = require("./world/meta/Env")
local EventType = require("./game/EventType")
local Events = require("./arc/Events")
local GameState = require("./core/GameState")
local Log = require("./arc/util/Log")
local Loadable = require("./arc/assets/Loadable")
local Net = require("./net/Net")
local Num = require("./java/Num")
local PhysicsProcess = require("./async/PhysicsProcess")
local Rules = require("./game/Rules")
local Seq = require("./arc/struct/Seq")
local Throwable = require("./java/Throwable")
local Waves = require("./game/Waves")
local Version = require("./core/Version")
local World = require("./core/World")

local f32 = Num.f32

local Vars = {}
Vars.__index = Vars

-- Whether to load locales.
Vars.loadLocales = true
-- Whether the logger is loaded.
Vars.loadedLogger = false
Vars.loadedFileLogger = false
-- Whether the game failed to launch last time.
Vars.failedToLaunch = false
-- Name of current Steam player.
Vars.steamPlayerName = ""
-- Min game version for all mods.
Vars.minModGameVersion = 136
-- Min game version for java mods specifically - this is higher, as Java mods have more breaking changes.
Vars.minJavaModGameVersion = 154
-- If true, a button to view sector submission threads is shown.
Vars.showSectorSubmissions = false
-- List of all locales that can be switched to. Null until init() reads them, where the host has the game's file of them.
Vars.locales = nil :: any
-- If true, the BE server list is always used.
Vars.forceBeServers = false
-- Default accessible content types used for player-selectable icons.
Vars.defaultContentIcons =
	{ ContentType.item, ContentType.liquid, ContentType.block, ContentType.unit, ContentType.status }
-- Default rule environment.
Vars.defaultEnv = bit32.bor(Env.terrestrial, Env.spores, Env.groundOil, Env.groundWater, Env.oxygen)
-- main application name, capitalized
Vars.appName = "Mindustry"
-- URLs to the JSON file containing all the BE servers. Only queried in BE.
Vars.serverJsonBeURLs = {
	"https://raw.githubusercontent.com/Anuken/MindustryServerList/master/servers_be.json",
	"https://cdn.jsdelivr.net/gh/anuken/mindustryserverlist/servers_be.json",
}
-- URLs to the JSON file containing all the stable servers.
Vars.serverJsonURLs = {
	"https://raw.githubusercontent.com/Anuken/MindustryServerList/master/servers_v8.json",
	"https://cdn.jsdelivr.net/gh/anuken/mindustryserverlist/servers_v8.json",
}
-- list of built-in servers, ServerGroups
Vars.defaultServers = Seq.new()
-- cached server list - only used if defaultServers have not been fetched
Vars.cachedServers = Seq.new()
-- Whether the cached server list was read.
Vars.loadedServerCache = false
-- Whether the server list has been fetched from Github.
Vars.fetchedServers = false
-- maximum openGL errors logged
Vars.maxGlErrors = 100
-- default range for building
Vars.buildingRange = 220
-- range for moving items for logic units
Vars.logicItemTransferRange = 45
-- size of one tile payload (^2)
Vars.tilePayload = 8 * 8
-- macbook screen notch height
Vars.macNotchHeight = 32
-- for map generator dialog
Vars.updateEditorOnChange = false
-- Icons available to the user for customization in certain dialogs.
-- stylua: ignore
Vars.accessibleIcons = {
	"effect", "power", "logic", "units", "liquid", "production", "defense", "turret", "distribution", "crafting",
	"settings", "cancel", "zoom", "ok", "star", "home", "pencil", "up", "down", "left", "right",
	"hammer", "warning", "tree", "admin", "map", "modePvp", "terrain",
	"modeSurvival", "commandRally", "commandAttack",
}
-- maximum TCP packet size
Vars.maxTcpSize = 1100
-- multicast discovery's group and port
Vars.multicastGroup = "227.2.7.7"
Vars.multicastPort = 20151
-- Maximum char length of mod subtitles in browser/viewer.
Vars.maxModSubtitleLength = 40
-- Maximum delta time. If the actual delta time (*60) between frames is higher than this number, the game will start to
-- slow down.
Vars.maxDeltaClient = 4
Vars.maxDeltaServer = 4
-- whether the serpulo campaign sectors were remapped (older save)
Vars.hadSerpuloRemaps = false
-- Whether to show sector info upon landing.
Vars.showSectorLandInfo = true
-- Whether to check for memory use before taking screenshots.
Vars.checkScreenshotMemory = true
-- Whether to prompt the user to confirm exiting.
Vars.confirmExit = true
-- if true, UI is not drawn
Vars.disableUI = false
-- if true, game is set up in mobile mode, even on desktop. used for debugging
Vars.testMobile = false
-- whether the game is running on an iOS device
Vars.ios = false
-- Whether to draw shadows of blocks at map edges and static blocks.
Vars.enableDarkness = true
-- Whether to draw avoidance fields.
Vars.debugDrawAvoidance = false

-- The application's data directory, and the folders init() makes there for screenshots and mods. init() has them where
-- the host has settings (Core.settings), whose data directory it is. Null until then.
Vars.dataDirectory = nil :: any
Vars.screenshotDirectory = nil :: any
Vars.modDirectory = nil :: any
-- file used to store launch ID
Vars.launchIDFile = nil :: any

-- The tile size in pixels. Java's constant 8.
Vars.tilesize = 8

-- The size an item is drawn at on a belt. Java's constant 5.
Vars.itemSize = 5
-- Maximum extra padding around deployment schematics. Java's constant 5.
Vars.maxLoadoutSchematicPad = 5

-- Maximum schematic size.
Vars.maxSchematicSize = 64

-- All schematic base64 starts with this string.
Vars.schematicBaseStart = "bXNjaA"

-- Github API URL.
Vars.ghApi = "https://api.github.com"
-- Link to the wiki's modding guide.
Vars.modGuideURL = "https://mindustrygame.github.io/wiki/modding/1-modding/"
-- URLs to the JSON files containing the list of mods.
Vars.modJsonURLs = {
	"https://raw.githubusercontent.com/Anuken/MindustryMods/master/mods.json",
	"https://cdn.jsdelivr.net/gh/anuken/mindustrymods/mods.json",
}

-- schematic file extension
Vars.schematicExtension = "msch"

-- The largest a block can be, in tiles: the construct blocks run from 1 to this. Java's constant 16.
Vars.maxBlockSize = 16
-- icon sizes for UI
Vars.iconXLarge = 8 * 6
Vars.iconLarge = 8 * 5
Vars.iconMed = 8 * 4
Vars.iconSmall = 8 * 3

-- The world the game runs in. Null in upstream until the game loads a map, and the same here.
Vars.world = (nil :: any) :: World.World

-- The longest text a ping shows, in characters. Java's constant 40.
Vars.maxPingTextLength = 40

-- How far a player reaches to give and take items, in world units. Java's constant 220f.
Vars.itemTransferRange = 220

-- Units are circles of this part of their hit size to each other's physics. Java's 0.6f.
Vars.unitCollisionRadiusScale = 0.6000000238418579

-- The default fog radius. Java's constant 4.
Vars.darkRadius = 4

-- The default world bounds. Java's constant 250.
Vars.finalWorldBounds = 250

-- min armor fraction damage; e.g. 0.05 = at least 5% damage
Vars.minArmorDamage = 0.10000000149011612 -- 0.1f

-- Whether the game runs on a headless server. Java's static; always false here until servers come.
Vars.headless = false

-- max GL texture size
Vars.maxTextureSize = 2048

-- Whether the application is running on a mobile device, and on Android. Upstream's Vars.init() asks Core.app; false
-- until a host with touch controls says so.
Vars.mobile = false
Vars.android = false

-- Whether lights are drawn.
Vars.enableLight = true

-- What draws the game. Upstream's launcher makes it on a client; nil wherever there is no view, which draws nothing.
Vars.renderer = nil :: any

-- Whether Steam is enabled for this game. Java's static; there is no Steam here, so it stays false.
Vars.steam = false

-- The off-map tile a carried building sits on (Payload's read, BuildPayload). Upstream makes it on the
-- content-init event, at Short.MAX_VALUE - 20 in both axes. A game whose content isn't initialized has none: BuildPayload
-- makes it on first use then.
Vars.emptyTile = nil :: any

-- The fog-of-war controller, which initWorld() makes; nil in a game without a world.
Vars.fogControl = nil :: any

-- The campaign's universe, which initWorld() makes where the host has made Core.settings; nil without them.
Vars.universe = nil :: any

-- Duration of one turn in ticks. Java's 2 * Time.toMinutes.
Vars.turnDuration = 2 * 3600

-- Chance of an invasion per turn, 1 = 100%. Java's 1f / 100f.
Vars.baseInvasionChance = 0.009999999776482582

-- How many minutes have to pass before invasions in a *captured* sector start.
Vars.invasionGracePeriod = 20

-- The block indexer, which initWorld() makes; nil in a game without a world.
Vars.indexer = nil :: any

-- The wave spawner, the flow-field pathfinder and the unit pathfinder, which initWorld() makes.
Vars.spawner = nil :: any
Vars.pathfinder = nil :: any
Vars.controlPath = nil :: any

-- The parts enemy bases are built from. Null in upstream until init() runs, and the same here.
Vars.bases = nil :: any

-- A client's map editor: nil until a client makes it.
Vars.editor = nil :: any

-- Current game state.
Vars.state = GameState.new()

-- Default waves, made once the unit types are.
Vars.waves = Waves.new()

-- Moves entities against tiles and finds what they hit. Java's static, made with the class.
Vars.collisions = EntityCollisions.new()

-- The work beside the main loop. init() makes it, with fresh avoidance and unit physics.
Vars.asyncCore = nil :: any
Vars.avoidance = nil :: any
Vars.unitPhysics = PhysicsProcess.new()

-- Whether this game is hosted, joined or neither.
Vars.net = Net.new()

-- What a server does: its players' admins, commands and snapshots. Upstream's launcher makes it; nil until a host does.
Vars.netServer = nil :: any

-- The game's rules of waves, sectors and its end (Logic). Upstream's launcher makes it; nil until a host does.
Vars.logic = nil :: any

-- A client's side of a game on a server (core/NetClient). Upstream's launcher makes it; nil here until a host does.
Vars.netClient = nil :: any

-- The local player, which only a client has: nil here, as it is on upstream's server.
Vars.player = nil :: any

-- What achievements and stats a player has earned. Upstream makes a GameService that keeps nothing with the class, and a
-- launcher replaces it. Here nil stands for that one, which GameService.current() gives, since it requires this module.
Vars.service = nil :: any

-- Handles files in a modded context (FileTree). init() makes it with the mods, unless the host has.
Vars.tree = nil :: any

-- Whether a client has finished loading.
Vars.clientLoaded = false

-- The client's input, saves and sound (upstream's Control). Upstream's launcher makes it on a client; nil until then, and
-- no sound loops while it is.
Vars.control = nil :: any

-- The client's user interface. Upstream's launcher fills it in on a client; it stays nil here (the pure core
-- has no UI, and a headless game has none), as upstream's does until then.
Vars.ui = nil :: any

-- The list of maps. Null in upstream until init() runs, and the same here.
Vars.maps = nil :: any

-- All the content: items, blocks, units and the rest. Null in upstream until init() runs, and the same here.
Vars.content = (nil :: any) :: ContentLoader.ContentLoader

-- The global logic variables. Null in upstream until init() runs, and the same here. (GlobalVars requires this module.)
Vars.logicVars = nil :: any

-- Where data packs' assets are kept, and the cache that finds them there. Null in upstream until init() runs, and the
-- same here. They are on the host's files, or in memory without any (src/core/java/FileSystem.luau).
Vars.assetCacheDirectory = nil :: any
Vars.assetCache = nil :: any

-- The port a server listens on, unless its config says otherwise. Java's constant 6567.
Vars.port = 6567
-- Maximum distance between mine and core that supports automatic transferring.
Vars.mineTransferRange = 220
-- Where schematics and the workshop's temporary files are kept. Null in upstream until init() runs, from its data
-- directory; a host sets them here.
Vars.schematicDirectory = nil :: any
Vars.tmpDirectory = nil :: any

-- Where custom maps, their previews and saves are kept. Null in upstream until init() runs, and the same here: init()
-- makes them in the settings' data directory, or beside the asset cache where the host has made no settings or files.
Vars.customMapDirectory = nil :: any
Vars.mapPreviewDirectory = nil :: any
Vars.saveDirectory = nil :: any
-- The community's servers as they were last fetched.
Vars.serverCacheFile = nil :: any

-- Map file extension.
Vars.mapExtension = "msav"
-- Save file extension.
Vars.saveExtension = "msav"

-- The size of the buffers files are read and written through.
Vars.bufferSize = 8192

-- Whether most autosaving is disabled. Internal use only!
Vars.disableSave = false

-- Empty map, indicates no current map. Null in upstream until init() runs, and the same here.
Vars.emptyMap = nil :: any

-- The schematics. Upstream's launcher makes them (Schematics.new()) and loads them once the content is.
Vars.schematics = nil :: any

-- What finds the workshop's content. Nil until a host has it.
Vars.platform = nil :: any
-- The mods. init() makes and loads them where the host has settings, whose directory they are in.
Vars.mods = nil :: any

-- The colors a player can pick from.
Vars.playerColors = {
	Color.valueOf("82759a"),
	Color.valueOf("c0c1c5"),
	Color.valueOf("ffffff"),
	Color.valueOf("7d2953"),
	Color.valueOf("ff074e"),
	Color.valueOf("ff072a"),
	Color.valueOf("ff76a6"),
	Color.valueOf("a95238"),
	Color.valueOf("ffa108"),
	Color.valueOf("feeb2c"),
	Color.valueOf("ffcaa8"),
	Color.valueOf("008551"),
	Color.valueOf("00e339"),
	Color.valueOf("423c7b"),
	Color.valueOf("4b5ef1"),
	Color.valueOf("2cabfe"),
}

-- Whether to clear a sector's save each time it is played, for testing.
Vars.clearSectors = false

-- Max chat message length.
Vars.maxTextLength = 150
-- Max player name length in bytes.
Vars.maxNameLength = 40

-- Maximum amount of plans to be sent as a preview of a player's queue.
Vars.maxPlayerPreviewPlans = 1000

-- Upstream's init() adds this, once in a process, where a process here can call init() many times.
Events.onStatic(EventType.ContentInitEvent, function()
	Vars.emptyTile = (require :: any)("./world/Tile").new(32767 - 20, 32767 - 20)
end)

-- The settings' data directory. Nil where the host has made no settings, or no files to find the directory in.
local function findDataDirectory(): any
	local Core = (require :: any)("./arc/Core")
	local store = Core.settings
	if store == nil or (store.dataDirectory == nil and Core.files == nil) then
		return nil
	end
	return store:getDataDirectory()
end

-- What init() keeps in the settings' data directory, where the host has one, besides what it keeps anywhere.
local function initDirectories()
	local dataDirectory = findDataDirectory()
	if dataDirectory == nil then
		return
	end
	Vars.dataDirectory = dataDirectory
	Vars.screenshotDirectory = dataDirectory:child("screenshots/")
	Vars.tmpDirectory = dataDirectory:child("tmp/")
	Vars.modDirectory = dataDirectory:child("mods/")
	Vars.assetCacheDirectory = dataDirectory:child("assetCache")
	Vars.schematicDirectory = dataDirectory:child("schematics/")
	Vars.modDirectory:mkdirs()
end

-- The locales the game's files list, by the names they are shown by, and the router's last.
local function initLocales()
	local files = (require :: any)("./arc/Core").files
	if not Vars.loadLocales or files == nil then
		return
	end
	local list = files:internal("locales")
	if not list:exists() then
		return
	end
	local JavaString = (require :: any)("./java/JavaString")
	local Locale = (require :: any)("./java/Locale")
	local LanguageDialog = (require :: any)("./ui/dialogs/LanguageDialog")
	local locales = Seq.new()
	for code in string.gmatch(list:readString(), "[^\n]+") do
		local parts = string.split(code, "_")
		locales:add(Locale.new(parts[1], parts[2]))
	end
	locales:sort(function(a: any, b: any): number
		return JavaString.compareToIgnoreCase(LanguageDialog.getDisplayName(a), LanguageDialog.getDisplayName(b))
	end)
	locales:add(Locale.new("router"))
	Vars.locales = locales:toArray()
end

-- A game's mods, from its data directory. Upstream's launcher makes them once; here each init() starts over.
local function initMods()
	if findDataDirectory() == nil then
		Vars.mods = nil
		return
	end
	if Vars.tree == nil then
		Vars.tree = (require :: any)("./core/FileTree").new()
	end
	Vars.mods = (require :: any)("./mod/Mods").new()
	Vars.mods:load()
end

-- Drops the listeners of the last initWorld()'s objects.
local dropWorld: (() -> ())? = nil

-- Vars.init()'s setup of what is ported so far: a fresh game state, an empty content loader and the default waves.
-- A game that has a world calls initWorld() next.
function Vars.init()
	if dropWorld ~= nil then
		dropWorld()
		dropWorld = nil
		Vars.world, Vars.spawner, Vars.indexer = nil :: any, nil, nil
		Vars.pathfinder, Vars.controlPath = nil, nil
		Vars.fogControl, Vars.universe = nil :: any, nil
	end
	initLocales()
	-- Its blocks are the last content's.
	Vars.emptyTile = nil
	Rules.clearHolders()
	local function directory(name: string): any
		local dataDirectory = findDataDirectory()
		if dataDirectory ~= nil then
			return dataDirectory:child(name)
		end
		return (require :: any)("./arc/files/Fi").new(name)
	end
	Vars.customMapDirectory = directory("maps/")
	Vars.mapPreviewDirectory = directory("previews/")
	Vars.saveDirectory = directory("saves/")
	Vars.serverCacheFile = directory("server_list.json")
	Vars.emptyMap = (require :: any)("./maps/Map").new((require :: any)("./arc/struct/StringMap").new())
	GameState.emptyMap = Vars.emptyMap
	initDirectories()
	Vars.state = GameState.new()
	Vars.content = ContentLoader.new()
	Vars.waves = Waves.new()
	Vars.maps = (require :: any)("./maps/Maps").new()
	-- The default cache layers, which content loading reads off the module.
	local CacheLayer = (require :: any)("./graphics/CacheLayer")
	CacheLayer.init()
	Vars.bases = (require :: any)("./ai/BaseRegistry").new()
	Vars.logicVars = (require :: any)("./logic/GlobalVars").new()
	if Vars.assetCacheDirectory == nil then
		Vars.assetCacheDirectory = (require :: any)("./arc/files/Fi").new("assetCache")
	end
	Vars.assetCache = (require :: any)("./mod/DataAssetCache").new()
	Vars.assetCache:load()
	initMods()
	Vars.asyncCore = (require :: any)("./async/AsyncCore").new()
end

-- The rest of upstream's Vars.init(): the world and what listens for its events, made in upstream's order. It is apart
-- since most users of the content alone need no world. The last call's objects stop listening.
-- The universe reads its time from the settings, so it is made only where the host has made those.
function Vars.initWorld()
	if dropWorld ~= nil then
		dropWorld()
	end
	dropWorld = (require :: any)("./arc/Events").collect(function()
		Vars.world = (require :: any)("./core/World").new()
		Vars.universe = if (require :: any)("./arc/Core").settings ~= nil
			then (require :: any)("./game/Universe").new()
			else nil
		Vars.spawner = (require :: any)("./ai/WaveSpawner").new()
		Vars.indexer = (require :: any)("./ai/BlockIndexer").new()
		Vars.pathfinder = (require :: any)("./ai/Pathfinder").new()
		local ControlPathfinder = (require :: any)("./ai/ControlPathfinder")
		-- Its listeners are static, and went with the last world's.
		ControlPathfinder.initialized = false
		Vars.controlPath = ControlPathfinder.new()
		Vars.fogControl = (require :: any)("./game/FogControl").new()
	end)
end

-- Checks if a launch failure occurred. If this is the case, failedToLaunch is set to true.
function Vars.checkLaunch()
	local store = (require :: any)("./arc/Core").settings
	store:setAppName(Vars.appName)
	Vars.launchIDFile = store:getDataDirectory():child("launchid.dat")

	if Vars.launchIDFile:exists() then
		Vars.failedToLaunch = true
	else
		Vars.failedToLaunch = false
		Vars.launchIDFile:writeString("go away")
	end
end

-- Cleans up after a successful launch.
function Vars.finishLaunch()
	local store = (require :: any)("./arc/Core").settings
	store:put("lastBuild", Version.build)
	store:put("lastBuildString", Version.buildString())

	if Vars.launchIDFile ~= nil then
		Vars.launchIDFile:delete()
	end
end

-- By a level's ordinal, from 1.
local TAGS = { "[green][D][]", "[royal][I][]", "[yellow][W][]", "[scarlet][E][]", "" }
local STAGS = { "&lc&fb[D]", "&lb&fb[I]", "&ly&fb[W]", "&lr&fb[E]", "" }

-- Prints what is logged, and shows it in the console, which gets what was logged before it was there once the client has
-- loaded.
function Vars.loadLogger()
	if Vars.loadedLogger then
		return
	end

	local ColorCodes = (require :: any)("./arc/util/ColorCodes")
	local OS = (require :: any)("./arc/util/OS")
	local Strings = (require :: any)("./arc/util/Strings")

	local logBuffer: { string } = {}
	Log.logger = function(level, text)
		local result = text
		print(Log.format(STAGS[level.ordinal + 1] .. "&fr " .. text))

		result = TAGS[level.ordinal + 1] .. " " .. result

		if not Vars.headless and (Vars.ui == nil or Vars.ui.consolefrag == nil) then
			table.insert(logBuffer, result)
		elseif not Vars.headless then
			if not OS.isWindows then
				for _, code in ColorCodes.values do
					result = Strings.replace(result, code, "")
				end
			end

			Vars.ui.consolefrag:addMessage(Log.removeColors(result))
		end
	end

	Events.on(EventType.ClientLoadEvent, function()
		for _, message in logBuffer do
			Vars.ui.consolefrag:addMessage(message)
		end
	end)

	Vars.loadedLogger = true
end

-- Writes what is logged to a file too: last_log.txt in the data directory without one.
function Vars.loadFileLogger(to: any?)
	if Vars.loadedFileLogger then
		return
	end

	local file: any = to
	if file == nil then
		local store = (require :: any)("./arc/Core").settings
		store:setAppName(Vars.appName)

		file = store:getDataDirectory():child("last_log.txt")
	end

	if not file:parent():exists() then
		file:parent():mkdirs()
	end

	local ok, e = pcall(function()
		local writer = file:writer(false)
		local log = Log.logger
		Log.logger = function(level, text)
			log(level, text)

			-- A line that can't be written is ignored. Upstream prints the error.
			pcall(function()
				writer:write(`[{string.upper(string.sub(level.name, 1, 1))}] {Log.removeColors(text)}\n`)
				writer:flush()
			end)
		end
	end)
	if not ok then
		-- handle log file not being found
		Log.errThrowable(Throwable.of(e))
	end

	Vars.loadedFileLogger = true
end

-- Loads the settings and the key bindings, and the text of the player's language.
function Vars.loadSettings()
	local Core = (require :: any)("./arc/Core")
	local I18NBundle = (require :: any)("./arc/util/I18NBundle")
	local KeyBind = (require :: any)("./arc/input/KeyBind")
	local Locale = (require :: any)("./java/Locale")
	local Scl = (require :: any)("./arc/scene/ui/layout/Scl")
	local Time = (require :: any)("./arc/util/Time")
	local store = Core.settings
	store:setJson((require :: any)("./io/JsonIO").json)
	store:setAppName(Vars.appName)

	if Vars.steam or Version.isSteam then
		store:setDataDirectory(Core.files:localString("saves/"))
	end

	--needed to make sure binding values are correct
	Vars.android = Core.app:isAndroid()
	store:defaults({ "locale", "default", "blocksync", true } :: { any })
	store:setAutosave(false)
	store:load()

	--this should not be necessary, but in case Binding is initialized before Settings#load(), do that here
	for _, bind in KeyBind.all do
		bind:load()
	end

	local Binding = (require :: any)("./input/Binding")
	Binding.init()

	--https://github.com/Anuken/Mindustry/issues/8483
	if store:getInt("uiscale") == 5 then
		store:put("uiscale", 100)
	end

	Scl.setProduct(f32(math.max(store:getInt("uiscale", 100), 25) / 100))

	if not Vars.loadLocales then
		return
	end

	--try loading external bundle
	local handle = Core.files:localString("bundle")
	local external = pcall(function()
		Core.bundle = I18NBundle.createBundle(handle, Locale.ENGLISH)

		Log.info("NOTE: external translation bundle has been loaded.")

		if not Vars.headless then
			Time.run(10, function()
				Vars.ui:showInfo(Core.bundle:format("bundle.external", { handle:absolutePath() }))
			end)
		end
	end)
	if not external then
		--no external bundle found

		handle = Core.files:internal("bundles/bundle")
		local locale
		local loc = store:getString("locale")
		if loc == "default" then
			locale = Locale.getDefault()
		elseif string.find(loc, "_", 1, true) ~= nil then
			local split = string.split(loc, "_")
			locale = Locale.new(split[1], split[2])
		else
			locale = Locale.new(loc)
		end

		Locale.setDefault(locale)
		Core.bundle = I18NBundle.createBundle(handle, locale)

		--router
		if locale:toString() == "router" then
			local Strings = (require :: any)("./arc/util/Strings")
			local defBundle = I18NBundle.createBundle(Core.files:internal("bundles/bundle"))
			local router = utf8.char((require :: any)("./gen/Iconc").blockRouter)
			for _, s in Core.bundle:getKeys() do
				local text = string.gsub(Strings.stripColors(defBundle:get(s)), utf8.charpattern, function(char)
					return if string.find(char, "%s") ~= nil then char else router
				end)
				Core.bundle:getProperties():put(s, text)
			end
		end
	end

	local globalBundle = (require :: any)("./arc/struct/StringMap").new()
	local PropertiesUtils = (require :: any)("./arc/util/io/PropertiesUtils")
	PropertiesUtils.load(globalBundle, Core.files:internal("bundles/global.properties"):reader("UTF-8"))
	Core.bundle:getProperties():putAll(globalBundle)

	if not Vars.headless then
		Core.app:post(function()
			(require :: any)("./ui/Fonts").loadExtraFonts()
		end)
	end
end

-- new Vars(), which a client's launcher gives its assets to load. Vars is a Loadable.
function Vars.new(): any
	local Class = (require :: any)("./java/Class")
	if Class.ofModule(Vars) == nil then
		Class.define(Vars, { name = "mindustry.Vars", kind = "class", interfaces = { "arc.assets.Loadable" } })
	end
	return setmetatable({}, Vars :: any)
end

function Vars.loadAsync(_self: any)
	Vars.loadSettings()
	Vars.init()
end

Vars.loadSync = Loadable.loadSync
Vars.getName = Loadable.getName
Vars.getDependencies = Loadable.getDependencies

return Vars
