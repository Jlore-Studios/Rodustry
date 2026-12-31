--!strict
-- Rodustry: original file (GPL-3.0).
-- What the game's client tells its server, as intents (docs/API.md): the other way round from src/api/Intents.luau, which
-- reads them. A packet is gen/Remote's: the call's name and its arguments, which are the game's own objects. An intent
-- has them as plain data, so that a remote can carry it.
--
--   local outbox = Outbox.new(send)
--   outbox:put(packet)                send(intent), unless the packet has nothing for the world
--
-- The client says twice a second what its player plans to build, for the others to see (clientPlanSnapshot). An intent
-- arrives, so it goes only when the plans have changed: with the next packet, since a long list comes as several.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local arc = core:WaitForChild("arc")
local Asks = require(rodustry:WaitForChild("view"):WaitForChild("Asks")) :: any
local CallData = require(core:WaitForChild("gen"):WaitForChild("CallData")) :: any
local EntityProcess = require(core:WaitForChild("entities"):WaitForChild("EntityProcess")) :: any
local JavaArray = require(core:WaitForChild("java"):WaitForChild("JavaArray")) :: any
local MenuResult = require(core:WaitForChild("ui"):WaitForChild("builder"):WaitForChild("MenuResult")) :: any
local Log = require(arc:WaitForChild("util"):WaitForChild("Log")) :: any
local OwnerCampaign = require(rodustry:WaitForChild("view"):WaitForChild("OwnerCampaign")) :: any
local Point2 = require(arc:WaitForChild("math"):WaitForChild("geom"):WaitForChild("Point2")) :: any
local TypeIO = require(core:WaitForChild("io"):WaitForChild("TypeIO")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Watching = require(rodustry:WaitForChild("view"):WaitForChild("Watching")) :: any
local Views = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Views")) :: any

local Outbox = {}
Outbox.__index = Outbox

export type Intent = { type: string, [string]: any }

export type Outbox = typeof(setmetatable(
	{} :: {
		send: (intent: Intent) -> (),
		-- The units of the command whose last batch hasn't come yet.
		commanded: { number },
		told: { [string]: boolean },
		-- The plans the client shows, what they are as text, and what they were when they last went.
		shown: { Intent },
		shownText: string,
		sentText: string,
	},
	Outbox
))

-- The most units an intent may name.
local MAX_UNITS = 1000

-- How many of their plans a player shows the others. Upstream has 1000, which would be half of what the server takes
-- from a player.
Outbox.MOST_SHOWN = 300

function Outbox.new(send: (intent: Intent) -> ()): Outbox
	return setmetatable({
		send = send,
		commanded = {},
		told = {},
		shown = {} :: { Intent },
		shownText = "",
		sentText = "",
	}, Outbox)
end

type Write = (value: any) -> any

local function point(at: any): any
	return { x = at.x, y = at.y }
end

local function packed(position: number): any
	return { x = Point2.x(position), y = Point2.y(position) }
end

local function same(value: any): any
	return value
end

local function named(content: any): any
	return content.name
end

local function each(write: Write): Write
	return function(values: { any }): any
		local out = table.create(#values)
		for i, value in values do
			out[i] = write(value)
		end
		return out
	end
end

-- What a config of each kind of content is called.
local CONTENTS: { [string]: string } =
	{ block = "block", item = "item", liquid = "liquid", unit = "unit", unitCommand = "command" }

local function isPoint(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Point2
end

-- A Point2[]: one with a type says so, and a bare table is one if its first is a point, or if it's empty.
local function isPoints(value: any): boolean
	if getmetatable(value) == nil and #value == 0 then
		return next(value) == nil
	end
	return JavaArray.kind(value) == "Point2"
end

-- A config that an intent has no word for is an error: no block of upstream's is set to one by its player.
local function config(value: any): any
	local kind = type(value)
	if kind == "nil" or kind == "boolean" or kind == "string" or (kind == "number" and value % 1 == 0) then
		return value
	elseif kind == "buffer" then
		return { bytes = value }
	elseif isPoint(value) then
		return { point = point(value) }
	elseif kind == "table" and isPoints(value) then
		return { points = each(point)(value) }
	elseif kind == "table" and value.getContentType ~= nil then
		local called = CONTENTS[value:getContentType().name]
		if called ~= nil then
			return { [called] = value.name }
		end
	end
	return error(`no intent has a config such as {value}`, 0)
end

local function plan(one: any): any
	if one.breaking then
		return { x = one.x, y = one.y, breaking = true }
	end
	return {
		x = one.x,
		y = one.y,
		block = one.block.name,
		rotation = one.rotation % 4,
		config = config(one.config),
	}
end

-- As TypeIO writes them, no more than so many. A server refuses one that is off the map.
local function plans(queue: any): any
	local out = {}
	for i = 0, TypeIO.getMaxPlans(queue) - 1 do
		local one = queue:get(i)
		if Vars.world:tile(one.x, one.y) ~= nil then
			table.insert(out, plan(one))
		end
	end
	return out
end

-- The plans that the others are to see. As in TypeIO.writeClientPlans, only a config that is a number, a boolean or content
-- goes with them.
local function shownPlans(seq: any): any
	local out = {}
	for _, one in seq do
		if Vars.world:tile(one.x, one.y) ~= nil then
			local kind = type(one.config)
			local goes = kind == "boolean"
				or (kind == "number" and one.config % 1 == 0)
				or (kind == "table" and one.config.getContentType ~= nil)
			table.insert(out, {
				x = one.x,
				y = one.y,
				block = one.block.name,
				rotation = one.rotation % 4,
				config = if goes then config(one.config) else nil,
			})
		end
	end
	return out
end

-- As TypeIO.writeMenuResult, no more values than so many.
local function menuResult(result: any): any
	local values = {}
	for _, entry in result.values do
		if #values < MenuResult.maxTotalValues then
			table.insert(values, { id = entry.key, value = entry.value })
		end
	end
	return { token = { result.tokenHi, result.tokenLo }, result = result.result, values = values }
end

-- How each Java type is told.
local WRITES: { [string]: Write } = {
	Block = named,
	Building = function(build: any): any
		return point(build.tile)
	end,
	Item = named,
	MenuResult = menuResult,
	Object = config,
	["Packets.AdminAction"] = named,
	Player = function(player: any): any
		return player.id
	end,
	["Queue<BuildPlan>"] = plans,
	String = same,
	Tile = point,
	["TypeIO.ClientBuildPlans"] = shownPlans,
	Unit = function(unit: any): any
		-- The server has the unit of a turret in no group, so it goes by the turret, as TypeIO.writeUnit's does.
		if EntityProcess.is(unit, "BlockUnitComp") then
			return point(unit.tile.tile)
		end
		return unit.id
	end,
	UnitCommand = named,
	UnitStance = named,
	Vec2 = point,
	boolean = same,
	float = same,
	int = same,
}

type Kind = {
	-- parameters that the server fills in itself
	hidden: { [string]: boolean }?,
	-- parameters told another way than their type's
	writes: { [string]: Write }?,
}

local ids: Write = each(same)

-- The calls that are intents.
local KINDS: { [string]: Kind } = {
	-- A team, to switch to.
	adminRequest = { writes = { params = named } },
	buildingControlSelect = {},
	clientPlanSnapshot = {},
	clientSnapshot = { hidden = { snapshotID = true, unitID = true, dead = true } },
	commandBuilding = { writes = { buildings = each(packed) } },
	commandUnits = { hidden = { finalBatch = true }, writes = { unitIds = ids } },
	connectConfirm = {},
	deletePlans = { writes = { positions = each(packed) } },
	dropItem = {},
	menuBuilderChoose = {},
	menuChoose = {},
	pingLocation = {},
	requestBlockSnapshot = { writes = { pos = packed } },
	requestBuildPayload = {},
	requestDropPayload = {},
	requestItem = {},
	requestUnitPayload = {},
	rotateBlock = {},
	sendChatMessage = {},
	setUnitCommand = { writes = { unitIds = ids } },
	setUnitStance = { writes = { unitIds = ids } },
	textInputResult = {},
	tileConfig = {},
	tileTap = {},
	transferInventory = {},
	unitClear = {},
	unitControl = {},
}

type Param = { name: string, write: Write }

local SPECS: { [string]: { Param } } = {}
for name, kind in KINDS do
	local params: { Param } = {}
	for _, param in CallData[name][1].params do
		local java, field = string.match(param, "^(%S+) (%S+)$")
		assert(java ~= nil and field ~= nil, param)
		if
			(java == "Player" and string.sub(field, 1, 6) == "player") or (kind.hidden ~= nil and kind.hidden[field])
		then
			continue
		end
		local write = (if kind.writes ~= nil then kind.writes[field] else nil) or WRITES[java]
		assert(write ~= nil, `Outbox: {name}'s {param} has no writing`)
		table.insert(params, { name = field, write = write })
	end
	SPECS[name] = params
end

-- What the server has no use for: Roblox lets players in and says who they are, and the state comes without being asked for.
local QUIET: { [string]: boolean } = {
	ping = true,
	requestDebugStatus = true,
	requestWorld = true,
}

-- An intent of a command to so many units, for each MAX_UNITS of them.
local function command(self: Outbox, intent: Intent, last: boolean)
	for _, id in intent.unitIds do
		table.insert(self.commanded, id)
	end
	if not last then
		return
	end
	local all = self.commanded
	self.commanded = {}
	for from = 1, math.max(#all, 1), MAX_UNITS do
		local part = table.clone(intent)
		part.unitIds = table.move(all, from, math.min(from + MAX_UNITS - 1, #all), 1, {})
		self.send(part)
	end
end

-- Sends the plans to show, if they are others than the last.
local function show(self: Outbox)
	local shown, text = self.shown, self.shownText
	self.shown, self.shownText = {}, ""
	if #shown == 0 or text == self.sentText then
		return
	end
	self.sentText = text
	for _, intent in shown do
		self.send(intent)
	end
end

local function toShow(self: Outbox, intent: Intent)
	if self.shown[1] ~= nil and self.shown[1].groupId ~= intent.groupId then
		show(self)
	end
	local room = Outbox.MOST_SHOWN
	for _, one in self.shown do
		room -= #(one.plans or {})
	end
	if intent.plans ~= nil then
		intent.plans = table.move(intent.plans, 1, math.min(room, #intent.plans), 1, {})
	end
	local texts = { self.shownText }
	for _, one in intent.plans or {} do
		local value: any = if type(one.config) == "table" then select(2, next(one.config)) else one.config
		table.insert(texts, `{one.x} {one.y} {one.block} {one.rotation} {value}`)
	end
	self.shownText = table.concat(texts, "\n")
	table.insert(self.shown, intent)
end

function Outbox.put(self: Outbox, packet: any)
	local name = packet.call
	if name ~= "clientPlanSnapshot" then
		show(self)
	end
	if name == "connectConfirm" then
		-- A new world, whose server knows of no plans.
		self.sentText = ""
	end
	if name == nil or QUIET[name] then
		return
	end
	if name == OwnerCampaign.CALL or name == Watching.CALL or name == Asks.INTENT or name == Views.WHOLE then
		-- An intent already: upstream has no such call.
		self.send(packet.intent)
		return
	end
	local params = SPECS[name]
	if params == nil then
		if not self.told[name] then
			self.told[name] = true
			Log.warn("The server can't be asked: @", { name })
		end
		return
	end
	local intent: Intent = { type = name }
	for _, param in params do
		local value = packet[param.name]
		if value ~= nil then
			intent[param.name] = param.write(value)
		end
	end
	if name == "clientPlanSnapshot" then
		toShow(self, intent)
	elseif name == "commandUnits" then
		command(self, intent, packet.finalBatch)
	else
		self.send(intent)
	end
end

return Outbox
