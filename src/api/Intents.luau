--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player may ask of a world (docs/API.md): the calls that upstream's client sends its server, by their names there
-- and with their parameters' names, but told in plain data. A tile is { x, y }, a building a tile it is on, a unit its
-- id, and content its name.
--
-- In Java, TypeIO reads such a call off the wire, so its types and sizes are right before anything looks at it. read()
-- does that here: it takes nothing from outside on trust, and copies what it keeps. Then the call runs as any client's
-- does, through Remote.handleServer, where the game's own rules are.
--
-- Not here: what a client's transport sends (ping, requestDebugStatus), the packets mods define, and adminRequest and
-- setPlayerTeamEditor, which are the host's to do. Not yet: requestAssets and requestWorld, for maps with files of their
-- own, menuBuilderChoose, and clientPlanSnapshot, which shows a player's plans to the others.
local BuildPlan = require("../core/entities/units/BuildPlan")
local CallData = require("../core/gen/CallData")
local ContentType = require("../core/ctype/ContentType")
local EntityProcess = require("../core/entities/EntityProcess")
local Groups: any = require("../core/gen/Groups")
local Log = require("../core/arc/util/Log")
local Num = require("../core/java/Num")
local Point2 = require("../core/arc/math/geom/Point2")
local Queue = require("../core/arc/struct/Queue")
local Remote = require("../core/gen/Remote")
local Rounds = require("./Rounds")
local Time = require("../core/arc/util/Time")
local Vars: any = require("../core/Vars")
local Vec2 = require("../core/arc/math/geom/Vec2")

local Intents = {}

export type Intent = { type: string, [string]: any }

-- TypeIO's limits: the longest array, byte array and queue of plans it reads, and the longest string of Java's writeUTF.
local MAX_ARRAY, MAX_BYTES, MAX_PLANS, MAX_STRING = 1000, 40000, 20, 65535
local INT_MIN, INT_MAX = -2147483648, 2147483647
local FLOAT_MAX = 3.4028234663852886e38

-- A refusal: what is wrong, thrown.
local Refusal = {}

local function refuse(message: string): never
	error(setmetatable({ message = message }, Refusal), 0)
end

--#region reading

type Read = (what: string, value: any) -> any

local function table_(what: string, value: any, keys: { [string]: boolean }): { [string]: any }
	if type(value) ~= "table" then
		refuse(`{what} is a table`)
	end
	for key in value do
		if type(key) ~= "string" or not keys[key] then
			refuse(`{what} has a field it can't have`)
		end
	end
	return value
end

local function int(what: string, value: any): number
	if type(value) ~= "number" or value % 1 ~= 0 or value < INT_MIN or value > INT_MAX then
		refuse(`{what} is a whole number`)
	end
	return value
end

local function float(what: string, value: any): number
	if type(value) ~= "number" or value ~= value or math.abs(value) > FLOAT_MAX then
		refuse(`{what} is a number`)
	end
	return Num.f32(value)
end

local function boolean(what: string, value: any): boolean
	if type(value) ~= "boolean" then
		refuse(`{what} is true or false`)
	end
	return value
end

local function text(what: string, value: any): string
	if type(value) ~= "string" or #value > MAX_STRING or utf8.len(value) == nil then
		refuse(`{what} is a text`)
	end
	return value
end

-- An array of up to `max`, each read by `one`.
local function list(what: string, value: any, max: number, one: Read): { any }
	if type(value) ~= "table" or #value > max then
		refuse(`{what} is a list of up to {max}`)
	end
	local out = table.create(#value)
	for i = 1, #value do
		out[i] = one(`{what}[{i}]`, value[i])
	end
	return out
end

local POINT = { x = true, y = true }

local function point(what: string, value: any): any
	local at = table_(what, value, POINT)
	return Point2.new(int(`{what}.x`, at.x), int(`{what}.y`, at.y))
end

local function vec(what: string, value: any): any
	local at = table_(what, value, POINT)
	return Vec2.new(float(`{what}.x`, at.x), float(`{what}.y`, at.y))
end

local function tile(what: string, value: any): any
	local at = point(what, value)
	return Vars.world:tile(at.x, at.y) or refuse(`{what} is off the map`)
end

local function position(what: string, value: any): number
	local on = tile(what, value)
	return Point2.pack(on.x, on.y)
end

local function building(what: string, value: any): any
	return tile(what, value).build or refuse(`{what}: no building is there`)
end

local function unit(what: string, value: any): any
	return Groups.unit:getByID(int(what, value)) or refuse(`{what}: no unit has this id`)
end

local function content(kind: any, called: string): Read
	return function(what: string, value: any): any
		local found = if type(value) == "string" then Vars.content:getByName(kind, value) else nil
		return found or refuse(`{what} is the name of {called}`)
	end
end

local block = content(ContentType.block, "a block")

-- What a building can be set to, besides a text, a number, a boolean or nothing: { item = "copper" }.
local CONFIGS: { [string]: Read } = {
	block = block,
	bytes = function(what: string, value: any): any
		if type(value) ~= "buffer" or buffer.len(value) > MAX_BYTES then
			refuse(`{what} is a buffer of up to {MAX_BYTES} bytes`)
		end
		local copy = buffer.create(buffer.len(value))
		buffer.copy(copy, 0, value)
		return copy
	end,
	command = content(ContentType.unitCommand, "a unit command"),
	item = content(ContentType.item, "an item"),
	liquid = content(ContentType.liquid, "a liquid"),
	point = point,
	points = function(what: string, value: any): any
		return list(what, value, MAX_ARRAY, point)
	end,
	unit = content(ContentType.unit, "a unit type"),
}
local CONFIG_KEYS: { [string]: boolean } = {}
for key in CONFIGS do
	CONFIG_KEYS[key] = true
end

local function config(what: string, value: any): any
	if value == nil or type(value) == "boolean" then
		return value
	elseif type(value) == "number" then
		-- No block takes a float.
		return int(what, value)
	elseif type(value) == "string" then
		return text(what, value)
	end
	local fields = table_(what, value, CONFIG_KEYS)
	local kind, inner = next(fields)
	if kind == nil or next(fields, kind) ~= nil then
		refuse(`{what} is one thing`)
	end
	return CONFIGS[kind :: string](`{what}.{kind}`, inner)
end

local PLAN = { x = true, y = true, block = true, rotation = true, config = true, breaking = true }

local function plan(what: string, value: any): any
	local fields = table_(what, value, PLAN)
	local x, y = int(`{what}.x`, fields.x), int(`{what}.y`, fields.y)
	if Vars.world:tile(x, y) == nil then
		refuse(`{what} is off the map`)
	end
	if fields.breaking ~= nil and boolean(`{what}.breaking`, fields.breaking) then
		return BuildPlan.new(x, y)
	end
	local rotation = int(`{what}.rotation`, fields.rotation or 0)
	if rotation < 0 or rotation > 3 then
		refuse(`{what}.rotation is 0 to 3`)
	end
	return BuildPlan.new(x, y, rotation, block(`{what}.block`, fields.block), config(`{what}.config`, fields.config))
end

local function plans(what: string, value: any): any
	local queue = Queue.new()
	for _, one in list(what, value, MAX_PLANS, plan) do
		queue:add(one)
	end
	return queue
end

local function ints(one: Read): Read
	return function(what: string, value: any): any
		return list(what, value, MAX_ARRAY, one)
	end
end

-- How each Java type is read.
local READS: { [string]: Read } = {
	Block = block,
	Building = building,
	Item = CONFIGS.item,
	Object = config,
	["Queue<BuildPlan>"] = plans,
	String = text,
	Tile = tile,
	Unit = unit,
	UnitCommand = CONFIGS.command,
	UnitStance = content(ContentType.unitStance, "a unit stance"),
	Vec2 = vec,
	boolean = boolean,
	float = float,
	int = int,
}

--#endregion
--#region intents

type Kind = {
	-- fields that may be left out: Java's null, or what `fill` puts there
	optional: { [string]: boolean }?,
	-- parameters that take another reading than their type's
	reads: { [string]: Read }?,
	-- sets fields the player doesn't, or left out; may refuse
	fill: ((fields: { [string]: any }, player: any, con: any) -> ())?,
	-- fields that aren't the player's to give
	hidden: { [string]: boolean }?,
	-- upstream's method returns without a word when it can't be done, and else makes a call of its own. This says so.
	otherwise: string?,
}

local function alive(_fields: any, player: any)
	if player:dead() then
		refuse("the player has no unit")
	end
end

local function carrier(fields: any, player: any)
	alive(fields, player)
	if not EntityProcess.is(player.unit, "PayloadComp") then
		refuse("the player's unit can't carry any")
	end
end

local KINDS: { [string]: Kind } = {
	buildingControlSelect = { fill = alive, otherwise = "the player can't control this building" },
	clientSnapshot = {
		optional = {
			x = true,
			y = true,
			pointerX = true,
			pointerY = true,
			rotation = true,
			baseRotation = true,
			xVelocity = true,
			yVelocity = true,
			mining = true,
			boosting = true,
			shooting = true,
			chatting = true,
			building = true,
			selectedBlock = true,
			selectedRotation = true,
			plans = true,
			viewX = true,
			viewY = true,
			viewWidth = true,
			viewHeight = true,
		},
		hidden = { snapshotID = true, unitID = true, dead = true },
		-- Whoever doesn't move stays, and what isn't said to go on ends.
		fill = function(fields: { [string]: any }, player: any, con: any)
			local dead = player:dead()
			local body = if dead then player else player.unit
			fields.snapshotID = con.lastReceivedClientSnapshot + 1
			fields.unitID = if dead then -1 else body.id
			fields.dead = dead
			local function default(name: string, value: any)
				if fields[name] == nil then
					fields[name] = value
				end
			end
			default("x", body.x)
			default("y", body.y)
			default("pointerX", player.mouseX)
			default("pointerY", player.mouseY)
			default("rotation", if dead then 0 else body.rotation)
			default("baseRotation", if dead then 0 else body.baseRotation or 0)
			default("xVelocity", if dead then 0 else body.vel.x)
			default("yVelocity", if dead then 0 else body.vel.y)
			default("building", fields.plans ~= nil and fields.plans.size > 0)
			for _, name in { "boosting", "shooting", "chatting" } do
				default(name, false)
			end
			for _, name in { "selectedRotation", "viewX", "viewY", "viewWidth", "viewHeight" } do
				default(name, 0)
			end
		end,
	},
	connectConfirm = {
		fill = function(_fields: any, _player: any, con: any)
			-- Once for each world they are sent: a new round's too.
			if con.player:isAdded() then
				refuse("the player is in the game already")
			end
		end,
	},
	commandBuilding = { reads = { buildings = ints(position) } },
	commandUnits = {
		optional = { buildTarget = true, unitTarget = true, posTarget = true, queueCommand = true },
		reads = { unitIds = ints(int) },
		hidden = { finalBatch = true },
		fill = function(fields: { [string]: any })
			if fields.buildTarget == nil and fields.unitTarget == nil and fields.posTarget == nil then
				refuse("commandUnits has a buildTarget, a unitTarget or a posTarget")
			end
			fields.queueCommand = fields.queueCommand == true
			-- A client sends many units in batches. An intent has them all.
			fields.finalBatch = true
		end,
	},
	deletePlans = { reads = { positions = ints(position) } },
	dropItem = { fill = alive },
	menuChoose = {},
	pingLocation = { optional = { text = true } },
	requestBlockSnapshot = { reads = { pos = position } },
	requestBuildPayload = { fill = carrier, otherwise = "the player's unit can't pick this up" },
	requestDropPayload = { fill = carrier, otherwise = "the player's unit carries nothing" },
	requestItem = { fill = alive, otherwise = "the player can't take this from here" },
	requestUnitPayload = { fill = carrier, otherwise = "the player's unit can't pick this up" },
	rotateBlock = {},
	sendChatMessage = {
		fill = function(_fields: any, _player: any, con: any)
			-- The server drops these without a word.
			if Time.timeSinceMillis(con.connectTime) < 500 then
				refuse("the player has only just joined")
			end
		end,
	},
	setUnitCommand = { reads = { unitIds = ints(int) } },
	setUnitStance = {
		optional = { enable = true },
		reads = { unitIds = ints(int) },
		fill = function(fields: { [string]: any })
			fields.enable = fields.enable ~= false
		end,
	},
	textInputResult = { optional = { text = true } },
	tileConfig = { optional = { value = true } },
	tileTap = {},
	transferInventory = { fill = alive, otherwise = "the player can't put anything in here" },
	unitClear = {},
	unitControl = {},
}

type Param = { name: string, read: Read, optional: boolean }
type Spec = { kind: Kind, params: { Param }, keys: { [string]: boolean } }

local SPECS: { [string]: Spec } = {}
for name, kind in KINDS do
	local params: { Param } = {}
	local keys = { type = true }
	for _, param in CallData[name][1].params do
		local java, field = string.match(param, "^(%S+) (%S+)$")
		assert(java ~= nil and field ~= nil, param)
		if java == "Player" or (kind.hidden ~= nil and kind.hidden[field]) then
			continue
		end
		local read = (if kind.reads ~= nil then kind.reads[field] else nil) or READS[java]
		assert(read ~= nil, `Intents: {name}'s {param} has no reading`)
		keys[field] = true
		local optional = kind.optional ~= nil and kind.optional[field] == true
		table.insert(params, { name = field, read = read, optional = optional })
	end
	SPECS[name] = { kind = kind, params = params, keys = keys }
end

-- The packet that a player's client would have sent.
local function packetOf(intent: any, con: any): (any, Kind)
	local spec = if type(intent) == "table" and type(intent.type) == "string" then SPECS[intent.type] else nil
	if spec == nil then
		return refuse("an intent's type is one of those in docs/API.md")
	end
	table_(intent.type, intent, spec.keys)
	local packet: { [string]: any } = { call = intent.type }
	for _, param in spec.params do
		local value = intent[param.name]
		if value ~= nil or not param.optional then
			packet[param.name] = param.read(param.name, value)
		end
	end
	if spec.kind.fill ~= nil then
		spec.kind.fill(packet, con.player, con)
	end
	return packet, spec.kind
end

local VOTE, CAST = { type = true, tile = true }, { type = true, yes = true }

-- The two intents that are no call of upstream's: Tower Defense's votes to let anyone take a building down.
local function vote(con: any, intent: any, round: any)
	if round == nil or round.mode.guard == nil then
		refuse("this world has no votes")
	end
	local problem: string?
	if intent.type == "breakVote" then
		local at = tile("tile", table_(intent.type, intent, VOTE).tile)
		problem = Rounds.callVote(round, con.uuid, at.x, at.y)
	else
		problem = Rounds.castVote(round, con.uuid, boolean("yes", table_(intent.type, intent, CAST).yes))
	end
	if problem ~= nil then
		refuse(problem)
	end
end

-- Does what a player asks, now. Returns whether the server took it, and if not, why.
function Intents.apply(con: any, intent: any, round: any?): (boolean, string?)
	if con.kicked then
		return false, `kicked: {con.refusal}`
	end
	local ok, thrown: any = pcall(function()
		-- Net.handleServerReceived drops it.
		if
			(not con.hasConnected or not con.player:isAdded())
			and (type(intent) ~= "table" or intent.type ~= "connectConfirm")
		then
			refuse("the player's client is still loading the world")
		end
		if type(intent) == "table" and (intent.type == "breakVote" or intent.type == "castBreakVote") then
			vote(con, intent, round)
			return
		end
		local packet, kind = packetOf(intent, con)
		-- What the server sends on as it came doesn't count.
		local forwarded = if CallData[packet.call][1].forward == "all" then 1 else 0
		local sent = con.provider.sent + forwarded
		Remote.handleServer(packet, con)
		if kind.otherwise ~= nil and con.provider.sent <= sent then
			refuse(kind.otherwise)
		end
	end)
	if con.kicked then
		return false, `kicked: {con.refusal}`
	elseif ok then
		return true
	elseif getmetatable(thrown) == Refusal then
		return false, thrown.message
	elseif type(thrown) == "table" and thrown.className == "mindustry.net.ValidateException" then
		return false, thrown:getMessage()
	end
	-- Upstream's server logs what a packet broke, and goes on.
	Log.err("Error in the intent @ of @: @", { tostring(intent.type), con.uuid, tostring(thrown) })
	return false, "the game failed to do this"
end

return Intents
