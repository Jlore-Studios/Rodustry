--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/EventType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: an event class is made from its constructor's parameter names.

-- The game's events (arc/Events). Each event class is a table that is also its instances' metatable, which is how
-- Events keys listeners by class; triggers are JavaEnum constants.
--
-- The translation: Java writes out each class with its fields and a constructor that sets them. Here event(...) makes
-- the class from the names of the constructor's parameters, which are its fields' names, in the constructor's order:
--   - event(...): final fields. new(...) sets them and freezes the event.
--   - mutable(...): fields that aren't final. new(...) sets them, any of them left out nil.
--   - reused(...): an event whose one instance is set again for each firing. new() is blank, and set(...) sets it and
--     returns it.
-- PickupEvent and PayloadDropEvent have two constructors, one for a unit and one for a building: new(carrier, unit) and
-- newBuilding(carrier, build).
local JavaEnum = require("../java/JavaEnum")

local EventType: { [string]: any } = {}

-- events that occur very often
EventType.Trigger = table.freeze({
	shock = JavaEnum.value("shock", 0),
	cannotUpgrade = JavaEnum.value("cannotUpgrade", 1),
	fireCreate = JavaEnum.value("fireCreate", 2),
	openConsole = JavaEnum.value("openConsole", 3),
	blastFreeze = JavaEnum.value("blastFreeze", 4),
	impactPower = JavaEnum.value("impactPower", 5),
	blastGenerator = JavaEnum.value("blastGenerator", 6),
	shockwaveTowerUse = JavaEnum.value("shockwaveTowerUse", 7),
	forceProjectorBreak = JavaEnum.value("forceProjectorBreak", 8),
	thoriumReactorOverheat = JavaEnum.value("thoriumReactorOverheat", 9),
	neoplasmReact = JavaEnum.value("neoplasmReact", 10),
	fireExtinguish = JavaEnum.value("fireExtinguish", 11),
	acceleratorUse = JavaEnum.value("acceleratorUse", 12),
	newGame = JavaEnum.value("newGame", 13),
	tutorialComplete = JavaEnum.value("tutorialComplete", 14),
	flameAmmo = JavaEnum.value("flameAmmo", 15),
	resupplyTurret = JavaEnum.value("resupplyTurret", 16),
	turretCool = JavaEnum.value("turretCool", 17),
	enablePixelation = JavaEnum.value("enablePixelation", 18),
	exclusionDeath = JavaEnum.value("exclusionDeath", 19),
	suicideBomb = JavaEnum.value("suicideBomb", 20),
	openWiki = JavaEnum.value("openWiki", 21),
	teamCoreDamage = JavaEnum.value("teamCoreDamage", 22),
	socketConfigChanged = JavaEnum.value("socketConfigChanged", 23),
	update = JavaEnum.value("update", 24),
	beforeGameUpdate = JavaEnum.value("beforeGameUpdate", 25),
	afterGameUpdate = JavaEnum.value("afterGameUpdate", 26),
	unitCommandChange = JavaEnum.value("unitCommandChange", 27),
	unitCommandPosition = JavaEnum.value("unitCommandPosition", 28),
	unitCommandAttack = JavaEnum.value("unitCommandAttack", 29),
	unitCommandBoost = JavaEnum.value("unitCommandBoost", 30),
	importMod = JavaEnum.value("importMod", 31),
	draw = JavaEnum.value("draw", 32),
	drawOver = JavaEnum.value("drawOver", 33),
	preDraw = JavaEnum.value("preDraw", 34),
	postDraw = JavaEnum.value("postDraw", 35),
	uiDrawBegin = JavaEnum.value("uiDrawBegin", 36),
	uiDrawEnd = JavaEnum.value("uiDrawEnd", 37),
	-- before/after bloom used, skybox or planets drawn
	universeDrawBegin = JavaEnum.value("universeDrawBegin", 38),
	-- skybox drawn and bloom is enabled - use Vars.renderer.planets
	universeDraw = JavaEnum.value("universeDraw", 39),
	-- planets drawn and bloom disabled
	universeDrawEnd = JavaEnum.value("universeDrawEnd", 40),
})

-- The class, and a function that sets an instance's fields, in names' order.
local function class(names: { string }): (any, (self: any, values: { any }) -> any)
	local Event = {}
	Event.__index = Event
	return Event,
		function(self: any, values: { any }): any
			for i = 1, #names do
				self[names[i]] = values[i]
			end
			return self
		end
end

local function event(...: string): any
	local Event, fill = class({ ... })
	function Event.new(...: any): any
		return table.freeze(fill(setmetatable({}, Event), { ... }))
	end
	return Event
end

local function mutable(...: string): any
	local Event, fill = class({ ... })
	function Event.new(...: any): any
		return fill(setmetatable({}, Event), { ... })
	end
	return Event
end

local function reused(a: string, b: string?, c: string?): any
	local Event = {}
	Event.__index = Event
	function Event.new(): any
		return setmetatable({}, Event)
	end
	-- Fired for every bullet and tile change, so it allocates nothing.
	function Event.set(self: any, va: any, vb: any, vc: any): any
		self[a] = va
		if b ~= nil then
			self[b] = vb
		end
		if c ~= nil then
			self[c] = vc
		end
		return self
	end
	return Event
end

-- PickupEvent and PayloadDropEvent: a carrier with a unit, or with a building.
local function carried(): any
	local Event = {}
	Event.__index = Event
	function Event.new(carrier: any, unit: any): any
		return table.freeze(setmetatable({ carrier = carrier, unit = unit }, Event))
	end
	function Event.newBuilding(carrier: any, build: any): any
		return table.freeze(setmetatable({ carrier = carrier, build = build }, Event))
	end
	return Event
end

EventType.WinEvent = event()
EventType.LoseEvent = event()
EventType.ResizeEvent = event()
EventType.MapMakeEvent = event()
EventType.MapPublishEvent = event()
EventType.SaveWriteEvent = event()
EventType.ClientCreateEvent = event()
EventType.ServerLoadEvent = event()
EventType.DisposeEvent = event()
EventType.PlayEvent = event()
EventType.ResetEvent = event()
EventType.HostEvent = event()
EventType.WaveEvent = event()
EventType.TurnEvent = event()

-- Called when the player places a line, mobile or desktop.
EventType.LineConfirmEvent = event()

-- Called when the player opens info for a specific block.
EventType.BlockInfoEvent = event()

-- Called *after* all content has been initialized.
EventType.ContentInitEvent = event()

-- Called *after* all content has been added to the atlas, but before its pixmaps are disposed.
EventType.AtlasPackEvent = event("multiPacker")

-- Called *after* all mod content has been loaded, but before it has been initialized.
EventType.ModContentLoadEvent = event()

-- Called when the client game is first loaded.
EventType.ClientLoadEvent = event()

-- Called after SoundControl registers its music.
EventType.MusicRegisterEvent = event()

-- Called *after* all the modded files have been added into Vars.tree
EventType.FileTreeInitEvent = event()

-- Called when a game begins and the world tiles are loaded, just set `generating = false`. Entities are not yet
-- loaded at this stage.
EventType.WorldLoadEvent = event()

-- Called when the world begin to load, just set `generating = true`.
EventType.WorldLoadBeginEvent = event()

-- Called when a game begins and the world tiles are initiated. About to updates tile proximity and sets up physics
-- for the world(Before WorldLoadEvent)
EventType.WorldLoadEndEvent = event()

-- Called when a save loads custom data patches. assets can be modified in the event handler. The array may be empty.
EventType.DataPatchLoadEvent = event("assets")

-- Called when a new texture is received from the server via mindustry.core.NetServer#sendTexture.
EventType.TextureStreamEvent = event("name")

EventType.SaveLoadEvent = event("isMap")

-- Called when a sector is destroyed by waves when you're not there.
EventType.SectorLoseEvent = event("sector")

-- Called when a sector is destroyed by waves when you're not there.
EventType.SectorInvasionEvent = event("sector")

EventType.LaunchItemEvent = event("stack")

EventType.SectorLaunchEvent = event("sector")

EventType.SectorLaunchLoadoutEvent = event("sector", "from", "loadout")

EventType.SchematicCreateEvent = event("schematic")

EventType.ClientPreConnectEvent = event("host")

EventType.ClientServerConnectEvent = event("ip", "port")

-- Consider using Menus.registerMenu instead.
EventType.MenuOptionChooseEvent = event("player", "menuId", "option")

-- Consider using Menus.registerMenu instead.
EventType.MenuBuilderOptionChooseEvent = event("player", "menuId", "result")

-- Consider using Menus.registerTextInput instead.
EventType.TextInputEvent = event("player", "textInputId", "text")

EventType.PlayerChatEvent = event("player", "message")

-- Called when the client sends a chat message. This only fires clientside!
EventType.ClientChatEvent = event("message")

-- Called when a sector is conquered, e.g. a boss or base is defeated.
EventType.SectorCaptureEvent = event("sector", "initialCapture")

-- Called when the player withdraws items from a block.
EventType.WithdrawEvent = event("tile", "player", "item", "amount")

-- Called when a player deposits items to a block.
EventType.DepositEvent = event("tile", "player", "item", "amount")

-- Called when a specific building has its configuration changed.
EventType.ConfigEvent = event("tile", "player", "value")

-- Called when a player taps any tile.
EventType.TapEvent = event("player", "tile")

EventType.PickupEvent = carried()

EventType.PayloadDropEvent = carried()

EventType.UnitControlEvent = event("player", "unit")

EventType.BuildingCommandEvent = event("player", "building", "position")

EventType.GameOverEvent = event("winner")

-- Called when a bullet damages a building. May not be called for all damage events! This event is re-used! Never do
-- anything to re-raise this event in the listener.
EventType.BuildDamageEvent = reused("build", "source")

-- Called when a bullet has been created. WARNING! This event is special: its instance is reused! Do not cache or use
-- with a timer. Do not modify any tiles inside listeners that use this tile.
EventType.BulletCreateEvent = reused("bullet")

-- Called *before* a tile has changed. WARNING! This event is special: its instance is reused! Do not cache or use
-- with a timer. Do not modify any tiles inside listeners that use this tile.
EventType.TilePreChangeEvent = reused("tile")

-- Called *after* a tile has changed. WARNING! This event is special: its instance is reused! Do not cache or use with
-- a timer. Do not modify any tiles inside listener code.
EventType.TileChangeEvent = reused("tile")

-- Called when a tile changes its floor. Do not cache or use with a timer. Do not modify any tiles inside listener
-- code.
EventType.TileFloorChangeEvent = reused("tile", "previous", "floor")

-- Called when a tile changes its overlay. Do not cache or use with a timer. Do not modify any tiles inside listener
-- code.
EventType.TileOverlayChangeEvent = reused("tile", "previous", "overlay")

-- Called after a building's team changes. Event object is reused, do not nest!
EventType.BuildTeamChangeEvent = reused("previous", "build")

-- Called when a core block is placed/removed or its team is changed.
EventType.CoreChangeEvent = mutable("core")

EventType.StateChangeEvent = event("from", "to")

EventType.UnlockEvent = event("content")

EventType.ResearchEvent = event("content")

-- Called when all rules of the current map are loaded.
local RulesLoadEvent = event("rules", "fromSave")
local newRulesLoadEvent = RulesLoadEvent.new
function RulesLoadEvent.new(rules: any, fromSave: boolean?): any
	return newRulesLoadEvent(rules, fromSave == true)
end
EventType.RulesLoadEvent = RulesLoadEvent

-- Called when block building begins by placing down the ConstructBlock. The tile's block will nearly always be a
-- ConstructBlock.
EventType.BlockBuildBeginEvent = event("tile", "team", "unit", "breaking")

EventType.BlockBuildEndEvent = event("tile", "unit", "team", "breaking", "config")

EventType.BuildRotateEvent = event("build", "unit", "previous")

-- Called when a player or drone begins building something. This does not necessarily happen when a new ConstructBlock
-- is created.
EventType.BuildSelectEvent = event("tile", "team", "builder", "breaking")

-- Called right before a block is destroyed. The building of the tile in this event cannot be null when this happens.
EventType.BlockDestroyEvent = event("tile")

-- Called when a neoplasia (or other pressure-based block, from mods) reactor explodes due to pressure.
EventType.GeneratorPressureExplodeEvent = event("build")

-- Called when a building is directly killed by a bullet. May not fire in all circumstances.
EventType.BuildingBulletDestroyEvent = mutable("build", "bullet")

EventType.UnitDestroyEvent = event("unit")

-- Called when a unit is directly killed by a bullet. May not fire in all circumstances.
EventType.UnitBulletDestroyEvent = mutable("unit", "bullet")

-- Called when a unit is hit by a bullet. This event is REUSED, do not nest invocations of it (e.g. damage units in
-- its event handler)
EventType.UnitDamageEvent = reused("unit", "bullet")

EventType.UnitDrownEvent = event("unit")

-- Called when a unit is created in a reconstructor, factory or other unit.
EventType.UnitCreateEvent = event("unit", "spawner", "spawnerUnit")

-- Called when a unit is spawned by wave.
EventType.UnitSpawnEvent = event("unit")

-- Called when a unit is dumped from any payload block.
EventType.UnitUnloadEvent = event("unit")

EventType.UnitChangeEvent = event("player", "unit")

-- Called when a connection is established to a client.
EventType.ConnectionEvent = event("connection")

-- Called when a player sends a connection packet.
EventType.ConnectPacketEvent = event("connection", "packet")

-- Called after player confirmed it has received world data and is ready to play. Note that if this is the first world
-- receival, then player.con.hasConnected is false.
EventType.PlayerConnectionConfirmed = event("player")

-- Called after connecting; when a player receives world data and is ready to play. Fired only once, after initial
-- connection.
EventType.PlayerJoin = event("player")

-- Called when a player connects, but has not joined the game yet.
EventType.PlayerConnect = event("player")

-- Called before a player leaves the game.
EventType.PlayerLeave = event("player")

EventType.PlayerBanEvent = event("player", "uuid")

EventType.PlayerUnbanEvent = event("player", "uuid")

EventType.PlayerIpBanEvent = event("ip")

EventType.PlayerIpUnbanEvent = event("ip")

EventType.AdminRequestEvent = event("player", "other", "action")

return table.freeze(EventType)
