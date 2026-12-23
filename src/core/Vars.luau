--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/Vars.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the globals the ported systems use.

-- The game's globals. Upstream keeps them as static fields that Vars.init() and the launcher fill in; here they are
-- this module's fields, which a host (and each test) sets up the same way.
--
-- Partial (port/status.json): the rest of upstream's globals (the modules, the constants) come with
-- the systems that use them. The modules a launcher adds (logic, netServer, ...) are not globals here yet: the caller
-- holds them.
local ContentLoader = require("./core/ContentLoader")
local EntityCollisions = require("./entities/EntityCollisions")
local GameState = require("./core/GameState")
local Net = require("./net/Net")
local PhysicsProcess = require("./async/PhysicsProcess")
local Rules = require("./game/Rules")
local Waves = require("./game/Waves")
local World = require("./core/World")

local Vars = {}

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

-- Whether to draw avoidance fields.
Vars.debugDrawAvoidance = false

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
-- content-init event, at Short.MAX_VALUE - 20 in both axes; BuildPayload makes it on first use here.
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

-- What achievements and stats a player has earned. Upstream makes a GameService that keeps nothing with the class, and a
-- launcher replaces it. Here nil stands for that one, which GameService.current() gives, since it requires this module.
Vars.service = nil :: any

-- Handles files in a modded context (FileTree). Upstream's launcher makes it; nil until a host does.
Vars.tree = nil :: any

-- Whether a client has finished loading.
Vars.clientLoaded = false

-- The client's input, saves and sound (upstream's Control). Upstream's launcher makes it on a client; nil until then, and
-- no sound loops while it is.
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

-- The list of maps. Null in upstream until init() runs, and the same here.
Vars.maps = nil :: any

-- The schematics. Upstream's launcher makes them (Schematics.new()) and loads them once the content is.
Vars.schematics = nil :: any

-- What finds the workshop's content, and the mods. Nil until a host has them.
Vars.platform = nil :: any
Vars.mods = nil :: any

-- Max chat message length.
Vars.maxTextLength = 150
-- Max player name length in bytes.
Vars.maxNameLength = 40

-- Maximum amount of plans to be sent as a preview of a player's queue.
Vars.maxPlayerPreviewPlans = 1000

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
	Rules.clearHolders()
	local function directory(name: string): any
		local Core = (require :: any)("./arc/Core")
		if Core.settings ~= nil and Core.files ~= nil then
			return Core.settings:getDataDirectory():child(name)
		end
		return (require :: any)("./arc/files/Fi").new(name)
	end
	Vars.customMapDirectory = directory("maps/")
	Vars.mapPreviewDirectory = directory("previews/")
	Vars.saveDirectory = directory("saves/")
	Vars.emptyMap = (require :: any)("./maps/Map").new((require :: any)("./arc/struct/StringMap").new())
	GameState.emptyMap = Vars.emptyMap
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

return Vars
