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
-- own, and menuBuilderChoose.
local BuildPlan = require("../core/entities/units/BuildPlan")
local CallData = require("../core/gen/CallData")
local ContentType = require("../core/ctype/ContentType")
local EntityProcess = require("../core/entities/EntityProcess")
local Groups: any = require("../core/gen/Groups")
local Log = require("../core/arc/util/Log")
local Plain = require("./Plain")
local Point2 = require("../core/arc/math/geom/Point2")
local Queue = require("../core/arc/struct/Queue")
local Remote = require("../core/gen/Remote")
local Rounds = require("./Rounds")
local Time = require("../core/arc/util/Time")
local TypeIO: any = require("../core/io/TypeIO")
local Vars: any = require("../core/Vars")

local Intents = {}

export type Intent = { type: string, [string]: any }

-- TypeIO's limits: the longest array and queue of plans it reads. And as many plans as NetClient shows the others in one
-- packet.
local MAX_ARRAY, MAX_PLANS, MAX_SHOWN = 1000, 20, 75

type Read = Plain.Read

local refuse, config, content = Plain.refuse, Plain.config, Plain.content
local table_, int, float, boolean, text = Plain.table_, Plain.int, Plain.float, Plain.boolean, Plain.text
local list, point, vec = Plain.list, Plain.point, Plain.vec

--#region reading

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

local block = Plain.block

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

-- Plans that the player's team sees, and nobody builds. As in TypeIO.writeClientPlans, a config that isn't a number, a
-- boolean or content stays out: so nothing here is a text that would need a filter.
local function shownPlans(what: string, value: any): any
	local out = TypeIO.ClientBuildPlans.new()
	for i, one in list(what, value, MAX_SHOWN, plan) do
		local kind = type(one.config)
		if one.breaking then
			refuse(`{what}[{i}] is no block to build`)
		elseif kind == "string" or kind == "buffer" or (kind == "table" and one.config.getContentType == nil) then
			refuse(`{what}[{i}].config is a number, true, false or content`)
		end
		out:add(one)
	end
	return if out.size > 0 then out else nil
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
	Item = Plain.item,
	Object = config,
	["Queue<BuildPlan>"] = plans,
	String = text,
	Tile = tile,
	["TypeIO.ClientBuildPlans"] = shownPlans,
	Unit = unit,
	UnitCommand = Plain.command,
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
	clientPlanSnapshot = { optional = { plans = true } },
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

local RECEIVED = { type = true, ranges = true }
-- The most numbers of packets that one packetsReceived may name. A client says some ten times a second what came.
local MAX_RECEIVED = 4096

-- What a client with deltas has got: EntityDeltas.Reader's received().
local function packetsReceived(con: any, intent: any)
	if con.deltas == nil then
		refuse("this player's client is sent no deltas")
	end
	local ranges = list("ranges", table_(intent.type, intent, RECEIVED).ranges, MAX_ARRAY, int)
	if #ranges % 2 ~= 0 then
		refuse("ranges is pairs of numbers")
	end
	local count = 0
	for i, number in ranges do
		if number < 0 or number > 65535 then
			refuse(`ranges[{i}] is no packet's number`)
		elseif i % 2 == 0 then
			count += (number - ranges[i - 1]) % 65536 + 1
		end
	end
	if count > MAX_RECEIVED then
		refuse(`ranges has more than {MAX_RECEIVED} packets`)
	end
	for i = 1, #ranges, 2 do
		for n = 0, (ranges[i + 1] - ranges[i]) % 65536 do
			con.deltas:received((ranges[i] + n) % 65536)
		end
	end
end

-- Does what a player asks, now. Returns whether the server took it, and if not, why.
function Intents.apply(con: any, intent: any, round: any?): (boolean, string?)
	if con.kicked then
		return false, `kicked: {con.refusal}`
	end
	local ok, thrown: any = pcall(function()
		-- Also while they load a new round's world: it says nothing of the game.
		if type(intent) == "table" and intent.type == "packetsReceived" then
			packetsReceived(con, intent)
			return
		end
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
	elseif Plain.refused(thrown) ~= nil then
		return false, thrown.message
	elseif type(thrown) == "table" and thrown.className == "mindustry.net.ValidateException" then
		return false, thrown:getMessage()
	end
	-- Upstream's server logs what a packet broke, and goes on.
	Log.err("Error in the intent @ of @: @", { tostring(intent.type), con.uuid, tostring(thrown) })
	return false, "the game failed to do this"
end

return Intents
