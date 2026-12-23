--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/Vars.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: no loading of settings, languages or loggers.

-- The game's globals. Upstream keeps them as static fields that Vars.init() and the launcher fill in; here they are
-- this module's fields, which a host (and each test) sets up the same way.
--
-- tests/core/Vars.spec.luau holds the constants to Java's (world-vars.json).
--
-- Partial (port/status.json). Not yet ported:
-- - The launcher's part: loadSettings and the loggers, and the screens' languages (locales).
-- - The globals whose classes aren't: emptyMap (Map), mods, becontrol, service and netClient. (Vars.maps lists no maps.)
-- charset, mainExecutor, javaPath and the caches of the server list are Java's own, or the platform's.
local Color = require("./arc/graphics/Color")
local ContentLoader = require("./core/ContentLoader")
local ContentType = require("./ctype/ContentType")
local EntityCollisions = require("./entities/EntityCollisions")
local Env = require("./world/meta/Env")
local EventType = require("./game/EventType")
local Events = require("./arc/Events")
local GameState = require("./core/GameState")
local Net = require("./net/Net")
local PhysicsProcess = require("./async/PhysicsProcess")
local Rules = require("./game/Rules")
local Waves = require("./game/Waves")
local Version = require("./core/Version")
local World = require("./core/World")

local Vars = {}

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
-- Default accessible content types used for player-selectable icons.
Vars.defaultContentIcons =
	{ ContentType.item, ContentType.liquid, ContentType.block, ContentType.unit, ContentType.status }
-- Default rule environment.
Vars.defaultEnv = bit32.bor(Env.terrestrial, Env.spores, Env.groundOil, Env.groundWater, Env.oxygen)
-- IO buffer size.
Vars.bufferSize = 8192
-- main application name, capitalized
Vars.appName = "Mindustry"
-- maximum openGL errors logged
Vars.maxGlErrors = 100

-- The tile size in pixels. Java's constant 8.
Vars.tilesize = 8

-- Size of one tile payload (^2).
Vars.tilePayload = 8 * 8

-- The size an item is drawn at on a belt. Java's constant 5.
Vars.itemSize = 5
-- Maximum extra padding around deployment schematics. Java's constant 5.
Vars.maxLoadoutSchematicPad = 5

-- Maximum schematic size.
Vars.maxSchematicSize = 64

-- All schematic base64 starts with this string.
Vars.schematicBaseStart = "bXNjaA"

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

-- Default range for building. Java's constant 220f.
Vars.buildingRange = 220

-- How far a logic unit reaches to move items. Java's constant 45f.
Vars.logicItemTransferRange = 45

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

-- Whether the application is running on a mobile device, and on iOS or Android. Upstream's Vars.init() asks Core.app; false
-- until a host with touch controls says so.
Vars.mobile = false
Vars.ios = false
Vars.android = false

-- If true, game is set up in mobile mode, even on desktop. Used for debugging.
Vars.testMobile = false

-- Whether lights are drawn.
Vars.enableLight = true

-- Whether to draw shadows of blocks at map edges and static blocks.
Vars.enableDarkness = true

-- Whether to draw avoidance fields.
Vars.debugDrawAvoidance = false

-- If true, UI is not drawn.
Vars.disableUI = false

-- If true, most autosaving is disabled.
Vars.disableSave = false

-- Whether to clear sector saves when landing.
Vars.clearSectors = false

-- Whether to show sector info upon landing.
Vars.showSectorLandInfo = true

-- Whether to check for memory use before taking screenshots.
Vars.checkScreenshotMemory = true

-- Whether to prompt the user to confirm exiting.
Vars.confirmExit = true

-- Whether the graphical game client has loaded.
Vars.clientLoaded = false

-- Whether the serpulo campaign sectors were remapped (older save).
Vars.hadSerpuloRemaps = false

-- Max GL texture size.
Vars.maxTextureSize = 2048

-- For the map generator dialog.
Vars.updateEditorOnChange = false

-- Macbook screen notch height.
Vars.macNotchHeight = 32

-- Maximum delta time. If the actual delta time (*60) between frames is higher than this number, the game will start to
-- slow down.
Vars.maxDeltaClient = 4
Vars.maxDeltaServer = 4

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

-- The local player, which only a client has: nil here, as it is on upstream's server.
Vars.player = nil :: any

-- The client's input, saves and sound (upstream's Control). Upstream's launcher makes it on a client; nil until then.
Vars.control = nil :: any

-- The client's user interface. Upstream's launcher fills it in on a client; it stays nil here (the pure core
-- has no UI, and a headless game has none), as upstream's does until then.
Vars.ui = nil :: any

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
-- Multicast discovery's group and port.
Vars.multicastGroup = "227.2.7.7"
Vars.multicastPort = 20151
-- Maximum TCP packet size.
Vars.maxTcpSize = 1100
-- Maximum char length of mod subtitles in browser/viewer.
Vars.maxModSubtitleLength = 40
-- Maximum distance between mine and core that supports automatic transferring.
Vars.mineTransferRange = 220

-- The application's data directory, and what is kept in it: screenshots, custom maps and their previews, temporary files,
-- saves, mods and schematics. init() makes them where the host has settings (Core.settings), whose data directory it is;
-- null until then, and where there are none.
Vars.dataDirectory = nil :: any
Vars.screenshotDirectory = nil :: any
Vars.customMapDirectory = nil :: any
Vars.mapPreviewDirectory = nil :: any
Vars.tmpDirectory = nil :: any
Vars.saveDirectory = nil :: any
Vars.modDirectory = nil :: any
Vars.schematicDirectory = nil :: any
-- The file used to store the launch ID.
Vars.launchIDFile = nil :: any

-- Map and save file extensions.
Vars.mapExtension = "msav"
Vars.saveExtension = "msav"

-- The maps. Null in upstream until init() runs, and the same here.
Vars.maps = nil :: any

-- The schematics. Upstream's launcher makes them (Schematics.new()) and loads them once the content is.
Vars.schematics = nil :: any

-- What finds the workshop's content, and the mods. Nil until a host has them.
Vars.platform = nil :: any
Vars.mods = nil :: any

-- All choosable player colors in join/host dialog.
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

-- Icons available to the user for customization in certain dialogs.
-- stylua: ignore
Vars.accessibleIcons = {
	"effect", "power", "logic", "units", "liquid", "production", "defense", "turret", "distribution", "crafting",
	"settings", "cancel", "zoom", "ok", "star", "home", "pencil", "up", "down", "left", "right",
	"hammer", "warning", "tree", "admin", "map", "modePvp", "terrain",
	"modeSurvival", "commandRally", "commandAttack",
}

-- Max chat message length.
Vars.maxTextLength = 150
-- Max player name length in bytes.
Vars.maxNameLength = 40

-- Maximum amount of plans to be sent as a preview of a player's queue.
Vars.maxPlayerPreviewPlans = 1000

-- Upstream's init() adds this, once in a process, where a process here can call init() many times.
Events.on(EventType.ContentInitEvent, function()
	Vars.emptyTile = (require :: any)("./world/Tile").new(32767 - 20, 32767 - 20)
end)

-- Drops the listeners of the last initWorld()'s objects.
local dropWorld: (() -> ())? = nil

-- What init() keeps on the host's files, which it can only where the host has made the settings and says where they are.
local function initDirectories()
	local Core = (require :: any)("./arc/Core")
	if Core.settings == nil or (Core.settings.dataDirectory == nil and Core.files == nil) then
		return
	end
	local dataDirectory = Core.settings:getDataDirectory()
	Vars.dataDirectory = dataDirectory
	Vars.screenshotDirectory = dataDirectory:child("screenshots/")
	Vars.customMapDirectory = dataDirectory:child("maps/")
	Vars.mapPreviewDirectory = dataDirectory:child("previews/")
	Vars.saveDirectory = dataDirectory:child("saves/")
	Vars.tmpDirectory = dataDirectory:child("tmp/")
	Vars.modDirectory = dataDirectory:child("mods/")
	Vars.assetCacheDirectory = dataDirectory:child("assetCache")
	Vars.schematicDirectory = dataDirectory:child("schematics/")
	Vars.modDirectory:mkdirs()
end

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
	-- Its block is the last content's.
	Vars.emptyTile = nil
	initDirectories()
	Rules.clearHolders()
	Vars.state = GameState.new()
	Vars.content = ContentLoader.new()
	Vars.waves = Waves.new()
	-- The default cache layers, which content loading reads off the module.
	local CacheLayer = (require :: any)("./graphics/CacheLayer")
	CacheLayer.init()
	Vars.maps = (require :: any)("./maps/Maps").new()
	Vars.bases = (require :: any)("./ai/BaseRegistry").new()
	Vars.logicVars = (require :: any)("./logic/GlobalVars").new()
	if Vars.assetCacheDirectory == nil then
		Vars.assetCacheDirectory = (require :: any)("./arc/files/Fi").new("assetCache")
	end
	Vars.assetCache = (require :: any)("./mod/DataAssetCache").new()
	Vars.assetCache:load()
	Vars.asyncCore = (require :: any)("./async/AsyncCore").new()
end

-- The rest of upstream's Vars.init(): the world and what listens for its events, made in upstream's order. It is apart
-- since most users of the content alone need no world. The last call's objects stop listening.
-- The universe reads its time from the settings, so it is made only where the host has made those.
function Vars.initWorld()
	if dropWorld ~= nil then
		dropWorld()
	end
	dropWorld = Events.collect(function()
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

return Vars
