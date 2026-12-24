--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/Administration.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the whitelist field is whitelistField; no Steam bans.

-- What a server knows of its players and how it treats them: bans, kicks, admins, the whitelist, the chat and action
-- filters that hold back spam, and the server's config.
--
-- The translation:
--   - The whitelist field shares its name with a method, so it is whitelistField. allowAction(player, type, tile,
--     setter) is one method with allowAction(player, type, setter), told apart by how many arguments it gets.
--   - PlayerAction.set takes a Tile or a Unit: set(player, type, tile) and setUnit(player, type, unit).
--   - A ChatFilter is a function (player, message) -> message or nil, an ActionFilter one (action) -> boolean.
--   - Times are Time.millis(), the simulation's own date (Time.setMillis), as numbers. Java's synchronized does
--     nothing: Luau runs one thread.
--   - Config's defaults that depend on Vars.headless are read as an Administration is made, where Java reads them as
--     the class loads, which is then: a module here can load long before a host sets it.
--   - isIPBanned doesn't ask SteamAdmin, which bans players from Steam lobbies: Vars.steam is always false.
local Core = require("../arc/Core")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Groups = require("../gen/Groups")
local Interval = require("../arc/util/Interval")
local JavaEnum = require("../java/JavaEnum")
local JavaString = require("../java/JavaString")
local Log = require("../arc/util/Log")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Pattern = require("../java/Pattern")
local Pool = require("../arc/util/pooling/Pool")
local Pools = require("../arc/util/pooling/Pools")
local Ratekeeper = require("../arc/util/Ratekeeper")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Structs = require("../arc/util/Structs")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")

local Administration = {}
Administration.__index = Administration

export type ChatFilter = (player: any, message: string) -> string?
export type ActionFilter = (action: any) -> boolean

export type Administration = typeof(setmetatable(
	{} :: {
		playerInfo: ObjectMap.ObjectMap,
		bannedIPs: Seq.Seq,
		whitelistField: Seq.Seq,
		chatFilters: Seq.Seq,
		actionFilters: Seq.Seq,
		-- Ours: whether a plan that the filters refuse only has to wait (NetServer.clientSnapshot).
		planWaits: ((player: any, tile: any, plan: any) -> boolean)?,
		subnetBans: Seq.Seq,
		dosBlacklist: ObjectSet.ObjectSet,
		kickedIPs: ObjectMap.ObjectMap,
		bannedNames: Seq.Seq,
		modified: boolean,
		loaded: boolean,
		encounteredIDsForIp: ObjectMap.ObjectMap,
	},
	Administration
))

local ActionType = table.freeze({
	breakBlock = JavaEnum.value("breakBlock", 0),
	placeBlock = JavaEnum.value("placeBlock", 1),
	rotate = JavaEnum.value("rotate", 2),
	configure = JavaEnum.value("configure", 3),
	withdrawItem = JavaEnum.value("withdrawItem", 4),
	depositItem = JavaEnum.value("depositItem", 5),
	control = JavaEnum.value("control", 6),
	buildSelect = JavaEnum.value("buildSelect", 7),
	command = JavaEnum.value("command", 8),
	removePlanned = JavaEnum.value("removePlanned", 9),
	commandUnits = JavaEnum.value("commandUnits", 10),
	commandBuilding = JavaEnum.value("commandBuilding", 11),
	respawn = JavaEnum.value("respawn", 12),
	pickupBlock = JavaEnum.value("pickupBlock", 13),
	dropPayload = JavaEnum.value("dropPayload", 14),
	pingLocation = JavaEnum.value("pingLocation", 15),
})
Administration.ActionType = ActionType

--------------------------------------------------------------------------------------------------------------------
-- Config

-- Server configuration definition. Each config value can be a string, boolean or number. Creating a new Config instance
-- implicitly adds it to the list of server configs. This can be used for custom plugin configuration.
local Config: { [string]: any } = {}
Config.__index = Config
Administration.Config = Config

export type Config = any

Config.all = Seq.new()

-- Config(name, description, def, key, changed), the last two optional, each told by its type.
function Config.new(name: string, description: string, def: any, a: (string | (() -> ()))?, b: (() -> ())?): Config
	local key = if type(a) == "string" then a else nil
	local changed = if type(a) == "function" then a else b
	local self = setmetatable({
		name = name,
		description = description,
		key = key or name,
		defaultValue = def,
		changed = changed or function() end,
	}, Config)
	Config.all:add(self)
	return self
end

function Config.isNum(self: Config): boolean
	return type(self.defaultValue) == "number"
end

function Config.isBool(self: Config): boolean
	return type(self.defaultValue) == "boolean"
end

function Config.isString(self: Config): boolean
	return type(self.defaultValue) == "string"
end

function Config.get(self: Config): any
	return Core.settings:get(self.key, self.defaultValue)
end

function Config.bool(self: Config): boolean
	return Core.settings:getBool(self.key, self.defaultValue)
end

function Config.num(self: Config): number
	return Core.settings:getInt(self.key, self.defaultValue)
end

function Config.string(self: Config): string
	return Core.settings:getString(self.key, self.defaultValue)
end

function Config.set(self: Config, value: any)
	Core.settings:put(self.key, value)
	self.changed()
end

function Config.isDefault(self: Config): boolean
	return Structs.eq(self:get(), self.defaultValue)
end

local function socketConfigChanged()
	Events.fire(EventType.Trigger.socketConfigChanged)
end

Config.serverName = Config.new("name", "The server name as displayed on clients.", "Server", "servername")
Config.desc = Config.new("desc", "The server description, displayed under the name. Max 100 characters.", "off")
Config.port = Config.new("port", "The port to host on.", Vars.port)
Config.autoUpdate =
	Config.new("autoUpdate", "Whether to auto-update and exit when a new bleeding-edge update arrives.", false)
Config.showConnectMessages = Config.new("showConnectMessages", "Whether to display connect/disconnect messages.", true)
Config.enableVotekick = Config.new("enableVotekick", "Whether votekick is enabled.", true)
Config.startCommands =
	Config.new("startCommands", "Commands run at startup. This should be a comma-separated list.", "")
Config.logging = Config.new("logging", "Whether to log everything to files.", true)
Config.strict =
	Config.new("strict", "Whether strict mode is on - corrects positions and prevents duplicate UUIDs.", true)
Config.antiSpam = Config.new("antiSpam", "Whether spammers are automatically kicked and rate-limited.", Vars.headless)
Config.interactRateWindow = Config.new("interactRateWindow", "Block interaction rate limit window, in seconds.", 6)
Config.interactRateLimit = Config.new("interactRateLimit", "Block interaction rate limit.", 25)
Config.interactRateKick =
	Config.new("interactRateKick", "How many times a player must interact inside the window to get kicked.", 60)
Config.messageRateLimit = Config.new("messageRateLimit", "Message rate limit in seconds. 0 to disable.", 0)
Config.messageSpamKick = Config.new(
	"messageSpamKick",
	"How many times a player must send a message before the cooldown to get kicked. 0 to disable.",
	3
)
Config.packetSpamLimit =
	Config.new("packetSpamLimit", "Limit for packet count sent within 3sec that will lead to a blacklist + kick.", 300)
Config.uuidChangeLimit = Config.new(
	"uuidChangeLimit",
	"Limit for how many UUID changes an IP can send in the time frame specified by uuidChangeTimePeriod before it gets banned.",
	10
)
Config.uuidChangeTimePeriod =
	Config.new("uuidChangeTimePeriod", "Time window for the uuidChangeLimit config, in hours.", 3)
Config.chatSpamLimit = Config.new(
	"chatSpamLimit",
	"Limit for chat packet count sent within 2sec that will lead to a blacklist + kick. Not the same as a rate limit.",
	20
)
Config.socketInput = Config.new(
	"socketInput",
	"Allows a local application to control this server through a local TCP socket.",
	false,
	"socket",
	socketConfigChanged
)
Config.socketInputPort = Config.new("socketInputPort", "The port for socket input.", 6859, socketConfigChanged)
Config.socketInputAddress =
	Config.new("socketInputAddress", "The bind address for socket input.", "localhost", socketConfigChanged)
Config.allowCustomClients = Config.new(
	"allowCustomClients",
	"Whether custom clients are allowed to connect.",
	not Vars.headless,
	"allow-custom"
)
Config.whitelist = Config.new("whitelist", "Whether the whitelist is used.", false)
Config.motd = Config.new("motd", "The message displayed to people on connection.", "off")
Config.autosave = Config.new("autosave", "Whether the periodically save the map when playing.", false)
Config.autosaveAmount = Config.new("autosaveAmount", "The maximum amount of autosaves. Older ones get replaced.", 10)
Config.autosaveSpacing = Config.new("autosaveSpacing", "Spacing between autosaves in seconds.", 60 * 5)
Config.debug = Config.new("debug", "Enable debug logging.", false, function()
	Log.level = if Config.debug:bool() then Log.LogLevel.debug else Log.LogLevel.info
end)
Config.snapshotInterval = Config.new("snapshotInterval", "Client entity snapshot interval in ms.", 200)
Config.autoPause = Config.new("autoPause", "Whether the game should pause when nobody is online.", false)
Config.roundExtraTime =
	Config.new("roundExtraTime", "Time before loading a new map after the gameover, in seconds.", 12)
Config.maxLogLength = Config.new("maxLogLength", "The Maximum log file size, in bytes.", 1024 * 1024 * 5)
Config.logCommands = Config.new("logCommands", "Whether player commands should be logged.", true)

--------------------------------------------------------------------------------------------------------------------
-- What is kept of a player

local PlayerInfo = {}
PlayerInfo.__index = PlayerInfo
Administration.PlayerInfo = PlayerInfo

export type PlayerInfo = typeof(setmetatable(
	{} :: {
		id: string,
		lastName: string,
		lastIP: string,
		ips: Seq.Seq,
		names: Seq.Seq,
		adminUsid: string?,
		timesKicked: number,
		timesJoined: number,
		banned: boolean,
		admin: boolean,
		lastKicked: number, -- last kicked time to expiration

		-- transient
		lastMessageTime: number,
		lastSyncTime: number,
		lastSentMessage: string?,
		messageInfractions: number,
		rate: Ratekeeper.Ratekeeper,
		messageTimer: Interval.Interval,
	},
	PlayerInfo
))

function PlayerInfo.new(id: string?): PlayerInfo
	return setmetatable({
		id = id :: any,
		lastName = "<unknown>",
		lastIP = "<unknown>",
		ips = Seq.new(),
		names = Seq.new(),
		adminUsid = nil,
		timesKicked = 0,
		timesJoined = 0,
		banned = false,
		admin = false,
		lastKicked = 0,
		lastMessageTime = 0,
		lastSyncTime = 0,
		lastSentMessage = nil,
		messageInfractions = 0,
		rate = Ratekeeper.new(),
		messageTimer = Interval.new(),
	}, PlayerInfo)
end

function PlayerInfo.plainLastName(self: PlayerInfo): string
	return Strings.stripColors(self.lastName)
end

local TraceInfo = {}
TraceInfo.__index = TraceInfo
Administration.TraceInfo = TraceInfo

export type TraceInfo = typeof(setmetatable(
	{} :: {
		ip: string,
		uuid: string,
		locale: string,
		modded: boolean,
		mobile: boolean,
		timesJoined: number,
		timesKicked: number,
		ips: { string },
		names: { string },
	},
	TraceInfo
))

function TraceInfo.new(
	ip: string,
	uuid: string,
	locale: string,
	modded: boolean,
	mobile: boolean,
	timesJoined: number,
	timesKicked: number,
	ips: { string },
	names: { string }
): TraceInfo
	return setmetatable({
		ip = ip,
		uuid = uuid,
		locale = locale,
		modded = modded,
		mobile = mobile,
		timesJoined = timesJoined,
		timesKicked = timesKicked,
		names = names,
		ips = ips,
	}, TraceInfo)
end

-- Defines a (potentially dangerous) action that a player has done in the world. These objects are pooled; do not cache
-- them!
local PlayerAction = {}
PlayerAction.__index = PlayerAction;
(PlayerAction :: any)[Pool.Poolable] = true
Administration.PlayerAction = PlayerAction

export type PlayerAction = typeof(setmetatable(
	{} :: {
		player: any,
		type: any,
		tile: any?,
		-- valid for block placement events only
		block: any?,
		rotation: number,
		-- valid for configure and rotation-type events only.
		config: any,
		-- valid for item-type events only.
		item: any?,
		itemAmount: number,
		-- valid for unit-type events only, and even in that case may be null.
		unit: any?,
		-- valid only for payload events
		payload: any?,
		-- valid only for removePlanned events only; contains packed positions.
		plans: { number }?,
		-- valid only for command unit events
		unitIDs: { number }?,
		unitCommand: any?,
		-- valid only for command building events
		buildingPositions: { number }?,
		-- valid only for location pings
		pingText: string?,
		pingX: number,
		pingY: number,
	},
	PlayerAction
))

function PlayerAction.new(): PlayerAction
	return setmetatable({ rotation = 0, itemAmount = 0, pingX = 0, pingY = 0 } :: any, PlayerAction)
end

function PlayerAction.set(self: PlayerAction, player: any, type_: any, tile: any): PlayerAction
	self.player = player
	self.type = type_
	self.tile = tile
	return self
end

function PlayerAction.setUnit(self: PlayerAction, player: any, type_: any, unit: any): PlayerAction
	self.player = player
	self.type = type_
	self.unit = unit
	return self
end

function PlayerAction.reset(self: PlayerAction)
	self.item = nil
	self.itemAmount = 0
	self.config = nil
	self.player = nil
	self.type = nil
	self.tile = nil
	self.block = nil
	self.unit = nil
	self.plans = nil
end

local IdEncounterInfo = {}
IdEncounterInfo.__index = IdEncounterInfo
Administration.IdEncounterInfo = IdEncounterInfo

function IdEncounterInfo.new(): any
	return setmetatable({ initialTime = 0, ids = ObjectSet.new() }, IdEncounterInfo)
end

--------------------------------------------------------------------------------------------------------------------

function Administration.new(): Administration
	Config.antiSpam.defaultValue = Vars.headless
	Config.allowCustomClients.defaultValue = not Vars.headless

	local self: Administration = setmetatable({
		-- All player info. Maps UUIDs to info. This persists throughout restarts. Do not modify directly.
		playerInfo = ObjectMap.new(),
		bannedIPs = Seq.new(),
		whitelistField = Seq.new(),
		chatFilters = Seq.new(),
		actionFilters = Seq.new(),
		subnetBans = Seq.new(),
		dosBlacklist = ObjectSet.new(),
		kickedIPs = ObjectMap.new(),
		bannedNames = Seq.new(),
		modified = false,
		loaded = false,
		encounteredIDsForIp = ObjectMap.new(),
	}, Administration)
	self:load()

	-- anti-spam
	self:addChatFilter(function(player, message)
		local resetTime = Config.messageRateLimit:num() * 1000
		if Config.antiSpam:bool() and not player:isLocal() and not player.admin then
			-- prevent people from spamming messages quickly
			if resetTime > 0 and Time.timeSinceMillis(player:getInfo().lastMessageTime) < resetTime then
				-- supress message
				player:sendMessage(`[scarlet]You may only send messages every {Config.messageRateLimit:num()} seconds.`)
				player:getInfo().messageInfractions += 1
				-- kick player for spamming and prevent connection if they've done this several times
				if
					player:getInfo().messageInfractions >= Config.messageSpamKick:num()
					and Config.messageSpamKick:num() ~= 0
				then
					player.con:kick("You have been kicked for spamming.", 1000 * 60 * 2)
				end
				return nil
			else
				player:getInfo().messageInfractions = 0
			end

			-- prevent players from sending the same message twice in the span of 10 seconds
			if
				message == player:getInfo().lastSentMessage
				and Time.timeSinceMillis(player:getInfo().lastMessageTime) < 1000 * 10
			then
				player:sendMessage("[scarlet]You may not send the same message twice.")
				return nil
			end

			player:getInfo().lastSentMessage = message
			player:getInfo().lastMessageTime = Time.millis()
		end

		return message
	end)

	-- block interaction rate limit
	self:addActionFilter(function(action)
		if
			action.type ~= ActionType.breakBlock
			and action.type ~= ActionType.placeBlock
			and action.type ~= ActionType.commandUnits
			and Config.antiSpam:bool()
			and not action.player:isLocal()
		then
			local rate = action.player:getInfo().rate
			if rate:allow(Config.interactRateWindow:num() * 1000, Config.interactRateLimit:num()) then
				return true
			else
				if rate.occurences > Config.interactRateKick:num() then
					action.player:kick("You are interacting with too many blocks.", 1000 * 30)
				elseif action.player:getInfo().messageTimer:get(60 * 2) then
					action.player:sendMessage("[scarlet]You are interacting with blocks too quickly.")
				end

				return false
			end
		end
		return true
	end)

	return self
end

function Administration.blacklistDos(self: Administration, address: string)
	self.dosBlacklist:add(address)
end

function Administration.unBlacklistDos(self: Administration, address: string)
	self.dosBlacklist:remove(address)
end

function Administration.isDosBlacklisted(self: Administration, address: string): boolean
	return self.dosBlacklist:contains(address)
end

-- Returns the time at which a player would be pardoned for a kick (0 means they were never kicked)
function Administration.getKickTime(self: Administration, uuid: string, ip: string): number
	return math.max(self:getInfo(uuid).lastKicked, self.kickedIPs:get(ip, 0))
end

-- Sets up kick duration for a player.
function Administration.handleKicked(self: Administration, uuid: string, ip: string, duration: number)
	self.kickedIPs:put(ip, math.max(self.kickedIPs:get(ip, 0), Time.millis() + duration))

	local info = self:getInfo(uuid)
	info.timesKicked += 1
	info.lastKicked = math.max(Time.millis() + duration, info.lastKicked)
end

function Administration.getSubnetBans(self: Administration): Seq.Seq
	return self.subnetBans
end

function Administration.removeSubnetBan(self: Administration, ip: string)
	self.subnetBans:remove(ip)
	self:save()
end

function Administration.addSubnetBan(self: Administration, ip: string)
	self.subnetBans:add(ip)
	self:save()
end

function Administration.isSubnetBanned(self: Administration, ip: string): boolean
	return self.subnetBans:containsBoolf(function(subnet)
		return string.sub(ip, 1, #subnet) == subnet
	end)
end

-- Throws a Throwable of PatternSyntaxException if the regex is bad.
function Administration.addNameBan(self: Administration, regex: string)
	self.bannedNames:add(Pattern.compile(regex, Pattern.CASE_INSENSITIVE))
	self:save()
end

-- Adds a chat filter. This will transform the chat messages of every player. This functionality can be used to implement
-- things like swear filters and special commands. Note that commands (starting with /) are not filtered.
function Administration.addChatFilter(self: Administration, filter: ChatFilter)
	self.chatFilters:add(filter)
end

-- Filters out a chat message.
function Administration.filterMessage(self: Administration, player: any, message: string): string?
	local current: string? = message
	for _, f in self.chatFilters do
		current = f(player, current)
		if current == nil then
			return nil
		end
	end
	return current
end

-- Add a filter to actions, preventing things such as breaking or configuring blocks.
function Administration.addActionFilter(self: Administration, filter: ActionFilter)
	self.actionFilters:add(filter)
end

-- Returns whether this action is allowed by the action filters: allowAction(player, type, tile, setter) or
-- allowAction(player, type, setter), where the setter fills in the PlayerAction.
function Administration.allowAction(self: Administration, player: any, type_: any, ...: any): boolean
	local setter: (action: PlayerAction) -> ...any = (...)
	if select("#", ...) > 1 then
		local tile, set = ...
		setter = function(action)
			set(action:set(player, type_, tile))
		end
	end

	-- some actions are done by the server (null player) and thus are always allowed
	if player == nil then
		return true
	end

	local act: PlayerAction = Pools.obtain(PlayerAction, PlayerAction.new)
	act.player = player
	act.type = type_
	setter(act)
	for _, filter in self.actionFilters do
		if not filter(act) then
			Pools.free(act)
			return false
		end
	end
	Pools.free(act)
	return true
end

function Administration.getPlayerLimit(_self: Administration): number
	return Core.settings:getInt("playerlimit", if Vars.headless then 30 else 0)
end

function Administration.setPlayerLimit(_self: Administration, limit: number)
	Core.settings:put("playerlimit", limit)
end

function Administration.isStrict(_self: Administration): boolean
	return Config.strict:bool()
end

function Administration.allowsCustomClients(_self: Administration): boolean
	return Config.allowCustomClients:bool()
end

-- Call when a player joins to update their information here.
function Administration.updatePlayerJoined(self: Administration, id: string, ip: string, name: string)
	local info = self:getCreateInfo(id)
	info.lastName = name
	info.lastIP = ip
	info.timesJoined += 1
	if not info.names:contains(name, false) then
		info.names:add(name)
	end
	if not info.ips:contains(ip, false) then
		info.ips:add(ip)
	end
end

function Administration.banPlayer(self: Administration, uuid: string): boolean
	return self:banPlayerID(uuid) or self:banPlayerIP(self:getInfo(uuid).lastIP)
end

-- Bans a player by IP; returns whether this player was already banned. If there are players who at any point had this IP,
-- they will be UUID banned as well.
function Administration.banPlayerIP(self: Administration, ip: string): boolean
	if self.bannedIPs:contains(ip, false) then
		return false
	end

	for _, info in self.playerInfo:values() do
		if info.ips:contains(ip, false) then
			info.banned = true
		end
	end

	self.bannedIPs:add(ip)
	self:save()
	Events.fire(EventType.PlayerIpBanEvent.new(ip))
	return true
end

local function byUuid(id: string): any
	return Groups.player:find(function(p)
		return id == p:uuid()
	end)
end

-- Bans a player by UUID; returns whether this player was already banned.
function Administration.banPlayerID(self: Administration, id: string): boolean
	if self.playerInfo:containsKey(id) and self.playerInfo:get(id).banned then
		return false
	end

	self:getCreateInfo(id).banned = true

	self:save()
	Events.fire(EventType.PlayerBanEvent.new(byUuid(id), id))
	return true
end

-- Unbans a player by IP; returns whether this player was banned in the first place. This method also unbans any player
-- that was banned and had this IP.
function Administration.unbanPlayerIP(self: Administration, ip: string): boolean
	local found = self.bannedIPs:contains(ip, false)

	for _, info in self.playerInfo:values() do
		if info.ips:contains(ip, false) then
			info.banned = false
			found = true
		end
	end

	self.bannedIPs:remove(ip, false)

	if found then
		self:save()
		Events.fire(EventType.PlayerIpUnbanEvent.new(ip))
	end
	return found
end

-- Unbans a player by ID; returns whether this player was banned in the first place. This also unbans all IPs the player
-- used.
function Administration.unbanPlayerID(self: Administration, id: string): boolean
	local info = self:getCreateInfo(id)

	if not info.banned then
		return false
	end

	info.banned = false
	self.bannedIPs:removeAll(info.ips, false)
	self:save()
	Events.fire(EventType.PlayerUnbanEvent.new(byUuid(id), id))
	return true
end

function Administration.checkUuidChanges(self: Administration, address: string, uuid: string): boolean
	if Config.uuidChangeLimit:num() <= 1 then
		return false
	end

	local set = self.encounteredIDsForIp:getProv(address, IdEncounterInfo.new)
	-- clear encountered list every hour
	if Time.timeSinceMillis(set.initialTime) > 1000 * 60 * 60 * Config.uuidChangeTimePeriod:num() then
		set.ids:clear()
		set.initialTime = Time.millis()
	end
	set.ids:add(uuid)

	if set.ids.size > Config.uuidChangeLimit:num() then
		self:banPlayerIP(address)
		return true
	end
	return false
end

-- The players whose info passes, in the map's order.
local function select_(self: Administration, test: (info: PlayerInfo) -> boolean): Seq.Seq
	local result = Seq.new()
	for _, info in self.playerInfo:values() do
		if test(info) then
			result:add(info)
		end
	end
	return result
end

-- Returns list of all players with admin status
function Administration.getAdmins(self: Administration): Seq.Seq
	return select_(self, function(info)
		return info.admin
	end)
end

-- Returns list of all players which are banned
function Administration.getBanned(self: Administration): Seq.Seq
	return select_(self, function(info)
		return info.banned
	end)
end

-- Returns all banned IPs. This does not include the IPs of ID-banned players.
function Administration.getBannedIPs(self: Administration): Seq.Seq
	return self.bannedIPs
end

-- Makes a player an admin. Returns whether this player was already an admin.
function Administration.adminPlayer(self: Administration, id: string, usid: string?): boolean
	local info = self:getCreateInfo(id)

	local wasAdmin = info.admin

	info.adminUsid = usid
	info.admin = true
	self:save()

	return wasAdmin
end

-- Makes a player no longer an admin. Returns whether this player was an admin in the first place.
function Administration.unAdminPlayer(self: Administration, id: string): boolean
	local info = self:getCreateInfo(id)

	if not info.admin then
		return false
	end

	info.admin = false
	self:save()

	return true
end

function Administration.isWhitelistEnabled(_self: Administration): boolean
	return Config.whitelist:bool()
end

-- What the whitelist holds: usid + id, where Java's null joins as "null".
local function whitelistId(usid: string?, id: string): string
	return (usid or "null") .. id
end

function Administration.isWhitelisted(self: Administration, id: string, usid: string?): boolean
	return not self:isWhitelistEnabled() or self.whitelistField:contains(whitelistId(usid, id))
end

function Administration.whitelist(self: Administration, id: string): boolean
	local info = self:getCreateInfo(id)
	if self.whitelistField:contains(whitelistId(info.adminUsid, id)) then
		return false
	end
	self.whitelistField:add(whitelistId(info.adminUsid, id))
	self:save()
	return true
end

function Administration.unwhitelist(self: Administration, id: string): boolean
	local info = self:getCreateInfo(id)
	if self.whitelistField:contains(whitelistId(info.adminUsid, id)) then
		self.whitelistField:remove(whitelistId(info.adminUsid, id))
		self:save()
		return true
	end
	return false
end

function Administration.isIPBanned(self: Administration, ip: string): boolean
	if self.bannedIPs:contains(ip, false) then
		return true
	end
	local info = self:findByIP(ip)
	return info ~= nil and info.banned
end

function Administration.isIDBanned(self: Administration, uuid: string): boolean
	return self:getCreateInfo(uuid).banned
end

function Administration.isNameBanned(self: Administration, name: string): boolean
	return self.bannedNames.size > 0
		and self.bannedNames:containsBoolf(function(p)
			return p:matcher(name):find()
		end)
end

function Administration.isAdmin(self: Administration, id: string, usid: string): boolean
	local info = self:getCreateInfo(id)
	-- Java throws for a null usid: here it is nobody's, even an admin's who has none saved.
	return info.admin and usid ~= nil and usid == info.adminUsid
end

-- Finds player info by IP, UUID and name.
function Administration.findByName(self: Administration, name: string): ObjectSet.ObjectSet
	local result = ObjectSet.new()

	for _, info in self.playerInfo:values() do
		if
			JavaString.equalsIgnoreCase(info.lastName, name)
			or info.names:contains(name, false)
			or Strings.stripColors(Strings.stripColors(info.lastName)) == name
			or info.ips:contains(name, false)
			or info.id == name
		then
			result:add(info)
		end
	end

	return result
end

-- Finds by name, using contains().
function Administration.searchNames(self: Administration, name: string): ObjectSet.ObjectSet
	local result = ObjectSet.new()
	local lower = JavaString.toLowerCase(name)

	for _, info in self.playerInfo:values() do
		if
			info.names:containsBoolf(function(n)
				return string.find(JavaString.toLowerCase(n), lower, 1, true) ~= nil
					or string.find(JavaString.toLowerCase(JavaString.trim(Strings.stripColors(n))), name, 1, true)
						~= nil
			end)
		then
			result:add(info)
		end
	end

	return result
end

function Administration.findByIPs(self: Administration, ip: string): Seq.Seq
	return select_(self, function(info)
		return info.ips:contains(ip, false)
	end)
end

function Administration.getInfo(self: Administration, id: string): PlayerInfo
	return self:getCreateInfo(id)
end

function Administration.getInfoOptional(self: Administration, id: string): PlayerInfo?
	return self.playerInfo:get(id)
end

function Administration.findByIP(self: Administration, ip: string): PlayerInfo?
	for _, info in self.playerInfo:values() do
		if info.ips:contains(ip, false) then
			return info
		end
	end
	return nil
end

function Administration.getWhitelisted(self: Administration): Seq.Seq
	return select_(self, function(p)
		return self:isWhitelisted(p.id, p.adminUsid)
	end)
end

function Administration.getCreateInfo(self: Administration, id: string): PlayerInfo
	if self.playerInfo:containsKey(id) then
		return self.playerInfo:get(id)
	else
		local info = PlayerInfo.new(id)
		self.playerInfo:put(id, info)
		self:save()
		return info
	end
end

function Administration.save(self: Administration)
	self.modified = true
end

function Administration.forceSave(self: Administration)
	if self.modified and self.loaded then
		Core.settings:putJson("player-data", self.playerInfo)
		Core.settings:putJson("ip-kicks", self.kickedIPs)
		Core.settings:putJson("ip-bans", "java.lang.String", self.bannedIPs)
		Core.settings:putJson("whitelist-ids", "java.lang.String", self.whitelistField)
		Core.settings:putJson("banned-subnets", "java.lang.String", self.subnetBans)
		Core.settings:putJson(
			"banned-names",
			"java.lang.String",
			self.bannedNames:map(function(p)
				return p:pattern()
			end)
		)
		self.modified = false
	end
end

function Administration.load(self: Administration)
	self.loaded = true
	-- load default data
	self.playerInfo = Core.settings:getJson("player-data", ObjectMap, nil, ObjectMap.new)
	self.kickedIPs = Core.settings:getJson("ip-kicks", ObjectMap, nil, ObjectMap.new)
	self.bannedIPs = Core.settings:getJson("ip-bans", Seq, nil, Seq.new)
	self.whitelistField = Core.settings:getJson("whitelist-ids", Seq, nil, Seq.new)
	self.subnetBans = Core.settings:getJson("banned-subnets", Seq, nil, Seq.new)

	local nameRegexes = Core.settings:getJson("banned-names", Seq, "java.lang.String", Seq.new)
	for _, regex in nameRegexes do
		local ok, pattern: any = pcall(Pattern.compile, regex, Pattern.CASE_INSENSITIVE)
		if ok then
			self.bannedNames:add(pattern)
		elseif type(pattern) == "string" then
			error(pattern, 0) -- not an exception of Java's: a regex Pattern can't take yet
		end
	end
end

return Administration
