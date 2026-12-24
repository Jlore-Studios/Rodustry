--!strict
-- Rodustry: original file (GPL-3.0).
-- What a changed client could send, from a seeded random source: intents of every type that upstream's calls give, with
-- fields that are right, nearly right, or as odd as their type allows. And a world with something to aim them at: every
-- block and every unit there is, of two teams.
--
--   local world = Api.createWorld(hostile.options(seed))
--   local places = hostile.fill(rand)                 every block and unit, and what they hold; the blocks' places
--   local source = hostile.new(rand, places)
--   source:move(player)                               somewhere else, in another unit now and then
--   world:apply(id, source:intent(player))

local CallData = require("../src/core/gen/CallData") :: any
local ContentType = require("../src/core/ctype/ContentType") :: any
local Groups = require("../src/core/gen/Groups") :: any
local LogicBlock = require("../src/core/world/blocks/logic/LogicBlock") :: any
local Rand = require("../src/core/arc/math/Rand")
local Seq = require("../src/core/arc/struct/Seq")
local Team = require("../src/core/game/Team") :: any
local Vars = require("../src/core/Vars") :: any
local Zlib = require("../src/core/java/Zlib") :: any

local hostile = {}
hostile.__index = hostile

export type Place = { x: number, y: number }

export type Hostile = typeof(setmetatable({} :: { rand: Rand.Rand, places: { Place } }, hostile))

local SIZE = 200
hostile.CORES = { { x = 10, y = 10 }, { x = 190, y = 190 } } :: { Place }

-- What a world to be hostile in is made of. Each seed has other rules on.
function hostile.options(seed: number): any
	return {
		map = {
			width = SIZE,
			height = SIZE,
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "core-shard", x = 190, y = 190, team = "crux" },
			},
		},
		rules = {
			waves = seed % 3 == 0,
			fog = seed % 5 == 1,
			infiniteResources = seed % 2 == 0,
			polygonCoreProtection = seed % 7 == 2,
			canGameOver = false,
			enemyCoreBuildRadius = 0,
		},
		seed = seed,
	}
end

-- Puts every block that can be there side by side, for one team and then the other, and every unit somewhere. Returns
-- where the buildings are.
function hostile.fill(rand: Rand.Rand): { Place }
	local places = table.clone(hostile.CORES)
	local x, y, row = 20, 20, 0
	for _, team in { Team.sharded, Team.crux } do
		for _, block in Vars.content:blocks() do
			-- Upstream's legacy blocks read what they don't write, so no save has them.
			if
				not block:hasBuilding()
				or string.find(block.name, "^build%d") ~= nil
				or string.find(block.name, "^legacy") ~= nil
			then
				continue
			end
			if x + block.size > SIZE - 20 then
				x, y, row = 20, y + row, 0
			end
			local offset = (block.size - 1) // 2
			local at = { x = x + offset, y = y + offset }
			local tile = Vars.world:tile(at.x, at.y)
			tile:setBlock(block, team, rand:randomInt(3))
			table.insert(places, at)
			local build = tile.build
			if build ~= nil and build.items ~= nil then
				for _, item in Vars.content:items() do
					if rand:randomInt(1) == 0 and build:acceptItem(build, item) then
						build.items:add(item, 1 + rand:randomInt(4))
					end
				end
			end
			-- Some touch, and some don't.
			x += block.size + rand:randomInt(1)
			row = math.max(row, block.size + 1)
		end
	end
	for _, core in hostile.CORES do
		for _, item in Vars.content:items() do
			Vars.world:build(core.x, core.y).items:set(item, 3000)
		end
	end
	for _, kind in Vars.content:units() do
		if not kind.internal then
			for _, team in { Team.sharded, Team.crux } do
				kind:spawn(team, 8 * (15 + rand:randomInt(165)), 8 * (15 + rand:randomInt(165)))
			end
		end
	end
	return places
end

function hostile.new(rand: Rand.Rand, places: { Place }): Hostile
	return setmetatable({ rand = rand, places = places }, hostile)
end

-- From 0 to below count.
function hostile.part(self: Hostile, count: number): number
	return self.rand:randomInt(count - 1)
end

local function pick(self: Hostile, list: { any }): any
	return list[1 + self:part(#list)]
end

local function listOf(self: Hostile, most: number, one: (self: Hostile, player: any) -> any, player: any): { any }
	local out = {}
	for i = 1, self:part(most + 1) do
		out[i] = one(self, player)
	end
	return out
end

local function content(self: Hostile, kind: any): string
	local all = Vars.content:getBy(kind)
	return all:get(self:part(all.size)).name
end

local function int(self: Hostile): number
	local edges = { 0, 1, -1, 2, 3, 255, 256, 1000, 32767, 32768, 65536, 2147483647, -2147483648 }
	return if self:part(3) == 0 then self:part(5000) else pick(self, edges)
end

local function float(self: Hostile): number
	if self:part(4) == 0 then
		return pick(self, { 3.4e38, -3.4e38, 1e30, 2147483647, -2147483648, 32767.5, -1, 0, 0.5, 1e-40 })
	end
	return self:part(SIZE * 80) / 10
end

-- Mostly a building, and one that the player is near to, if there is any.
local function tile(self: Hostile, player: any): Place
	local how = self:part(10)
	if how == 0 then
		return { x = self:part(SIZE), y = self:part(SIZE) }
	elseif how < 8 and player ~= nil and not player:dead() then
		-- What a unit takes from hand to hand is some three tiles away at most.
		local near, reach = {}, if how < 5 then 24 else 100
		for _, one in self.places do
			if math.abs(one.x * 8 - player.unit.x) < reach and math.abs(one.y * 8 - player.unit.y) < reach then
				table.insert(near, one)
			end
		end
		if #near > 0 then
			return pick(self, near)
		end
	end
	return pick(self, self.places)
end

local TEXTS = {
	"",
	"a",
	"[red]hi",
	"[",
	"[[",
	"[#",
	"[]]",
	"[accent",
	"@",
	"{0}",
	"\0",
	"\n\n\n",
	"%s%d",
	utf8.char(0x1F389),
	utf8.char(0x202E) .. "abc",
	utf8.char(0xE000, 0xF8FF, 0xFFFF),
	"-1",
	"nan",
	"1e999",
	"/help",
	"/help 99999999999999",
	"/help -1",
	"/vote y",
	"/votekick",
	"/votekick #1 x",
	"/votekick b why",
	"/t hello",
	"/a hello",
	"/",
	"//",
	string.rep("\n", 500),
	string.rep(utf8.char(0xE9), 5000),
	string.rep("x", 30000),
	string.rep("[red]", 2000),
}

local function text(self: Hostile): string
	return pick(self, TEXTS)
end

local PROGRAMS = {
	"",
	"noop",
	'print "x"\nprintflush message1',
	"ubind @flare\nucontrol move 1e300 0 0 0 0",
	"jump -5 always 0 0",
	"jump 99999 always 0 0",
	"set @counter 1e300",
	"set @counter -5",
	"setrate 1e9",
	"read r cell1 -1\nwrite 1 cell1 1e300\nwrite 1 cell1 -5",
	"draw rect 1e300 1e300 1e300 1e300 0 0\ndrawflush display1",
	"draw stroke 1e300 0 0 0 0 0\ndraw poly 0 0 1e9 1e9 0 0\ndrawflush display1",
	"control shoot turret1 1e300 1e300 1 0",
	"control config @this @this 0 0 0",
	"radar enemy any any distance turret1 1 r",
	"ulocate building core true @copper x y f b",
	"lookup block r 1e300\nlookup item r -1",
	"packcolor x 1e300 0 0 0",
	"wait 1e300",
	"getlink r 1e300\nsensor x r @config",
	"op idiv x 1 0\nop mod x 1 0\nop shl x 1 1e300",
	"ubind @poly\nucontrol build 1e300 1e300 @duo 1e300 @this\nucontrol getBlock 1e300 1e300 a b c",
	string.rep('print "aaaaaaaaaaaaaaaaaaaa"\n', 100) .. "printflush message1",
	string.rep("noop\n", 1200),
	"\0\0\0",
}

local function bytes(self: Hostile): buffer
	local how = self:part(5)
	if how <= 1 then
		return LogicBlock.compress(buffer.fromstring(pick(self, PROGRAMS)), Seq.new())
	end
	local out = buffer.create(pick(self, { 0, 1, 4, 100, 1800, 30000 }))
	if how >= 3 then
		for i = 0, math.min(buffer.len(out), 300) - 1 do
			buffer.writeu8(out, i, self:part(256))
		end
	end
	return if how == 4 then Zlib.deflate(out) else out
end

local function point(self: Hostile): Place
	local how = self:part(4)
	if how == 0 then
		return { x = int(self), y = int(self) }
	elseif how == 1 then
		return pick(self, self.places)
	end
	return { x = self:part(21) - 10, y = self:part(21) - 10 }
end

local CONFIGS: { (self: Hostile) -> any } = {
	function(self)
		return self:part(2) == 0
	end,
	int,
	function(self)
		local at = pick(self, self.places)
		return at.x * 65536 + at.y
	end,
	text,
	function(self)
		return { item = content(self, ContentType.item) }
	end,
	function(self)
		return { liquid = content(self, ContentType.liquid) }
	end,
	function(self)
		return { block = content(self, ContentType.block) }
	end,
	function(self)
		return { unit = content(self, ContentType.unit) }
	end,
	function(self)
		return { command = content(self, ContentType.unitCommand) }
	end,
	function(self)
		return { point = point(self) }
	end,
	function(self)
		return { points = listOf(self, 6, point, nil) }
	end,
	function(self)
		return { ints = listOf(self, 20, int, nil) }
	end,
	function(self)
		return { bytes = bytes(self) }
	end,
	function(self)
		return { bytes = bytes(self) }
	end,
}

local function config(self: Hostile): any
	return pick(self, CONFIGS)(self)
end

local function plan(self: Hostile, player: any): any
	local at = if self:part(3) == 0 then tile(self, player) else { x = self:part(SIZE), y = self:part(SIZE) }
	if self:part(4) == 0 then
		return { x = at.x, y = at.y, breaking = true }
	end
	return {
		x = at.x,
		y = at.y,
		block = content(self, ContentType.block),
		rotation = self:part(4),
		config = if self:part(2) == 0 then config(self) else nil,
	}
end

local function unit(self: Hostile, player: any): any
	local how, count = self:part(12), Groups.unit:size()
	if how == 0 then
		return tile(self, player)
	elseif how == 1 or count == 0 then
		return int(self)
	elseif how < 8 and player ~= nil and not player:dead() then
		local near = {}
		for _, one in Groups.unit do
			if one ~= player.unit and one:within(player.unit, 100) then
				table.insert(near, one.id)
			end
		end
		if #near > 0 then
			return pick(self, near)
		end
	end
	return Groups.unit:index(self:part(count)).id
end

local function unitId(self: Hostile): number
	local count = Groups.unit:size()
	return if count == 0 or self:part(10) == 0 then int(self) else Groups.unit:index(self:part(count)).id
end

-- By the Java type.
local TYPES: { [string]: (self: Hostile, player: any) -> any } = {
	Block = function(self)
		return content(self, ContentType.block)
	end,
	Building = tile,
	Tile = tile,
	Item = function(self)
		return content(self, ContentType.item)
	end,
	MenuResult = function(self)
		return { result = text(self), values = { { id = text(self), value = config(self) } } }
	end,
	Object = config,
	["Packets.AdminAction"] = function(self)
		return pick(self, { "kick", "ban", "trace", "wave", "switchTeam" })
	end,
	Player = function(self)
		local count = Groups.player:size()
		return if count == 0 then 0 else Groups.player:index(self:part(count)).id
	end,
	["Queue<BuildPlan>"] = function(self, player)
		return listOf(self, 20, plan, player)
	end,
	["TypeIO.ClientBuildPlans"] = function(self, player)
		return listOf(self, 75, plan, player)
	end,
	String = text,
	Unit = unit,
	UnitCommand = function(self)
		return content(self, ContentType.unitCommand)
	end,
	UnitStance = function(self)
		return content(self, ContentType.unitStance)
	end,
	Vec2 = function(self)
		return { x = float(self), y = float(self) }
	end,
	boolean = function(self)
		return self:part(2) == 0
	end,
	float = float,
	int = int,
}
-- By the field, where an intent has more to it than the type.
local FIELDS: { [string]: (self: Hostile, player: any) -> any } = {
	unitIds = function(self, player)
		return listOf(self, 60, unitId, player)
	end,
	buildings = function(self, player)
		return listOf(self, 20, tile, player)
	end,
	positions = function(self, player)
		return listOf(self, 20, tile, player)
	end,
	pos = tile,
	params = function(self)
		return pick(self, Team.baseTeams).name
	end,
}

-- The intents that are upstream's calls. Those with more to configure and to build come more often.
hostile.INTENTS = {
	"adminRequest",
	"buildingControlSelect",
	"clientPlanSnapshot",
	"clientSnapshot",
	"commandBuilding",
	"commandUnits",
	"deletePlans",
	"dropItem",
	"menuBuilderChoose",
	"menuChoose",
	"pingLocation",
	"requestBlockSnapshot",
	"requestBuildPayload",
	"requestDropPayload",
	"requestItem",
	"requestUnitPayload",
	"rotateBlock",
	"sendChatMessage",
	"setUnitCommand",
	"setUnitStance",
	"textInputResult",
	"tileConfig",
	"tileTap",
	"transferInventory",
	"unitClear",
	"unitControl",
}
-- What the server fills in itself.
local THEIRS = { player = true, snapshotID = true, unitID = true, dead = true, finalBatch = true }
local OPTIONAL =
	{ value = true, text = true, plans = true, mining = true, params = true, selectedBlock = true, buildTarget = true }
local TARGETS = { "buildTarget", "unitTarget", "posTarget" }

-- An intent of this type, or of any.
function hostile.intent(self: Hostile, player: any, name: string?): any
	local kind: string = name
		or (
			if self:part(5) == 0
				then "tileConfig"
				elseif self:part(8) == 0 then "clientSnapshot"
				else pick(self, hostile.INTENTS)
		)
	local intent: any = { type = kind }
	local target = if kind == "commandUnits" then pick(self, TARGETS) else nil
	for _, param in CallData[kind][1].params do
		local java, field = string.match(param, "^(%S+) (%S+)$")
		assert(java ~= nil and field ~= nil, "a parameter is a type and a name")
		if
			THEIRS[field]
			or (OPTIONAL[field] and self:part(4) == 0)
			or (kind == "clientSnapshot" and self:part(3) == 0)
			or (target ~= nil and target ~= field and table.find(TARGETS, field) ~= nil)
		then
			continue
		end
		intent[field] = (FIELDS[field] or TYPES[java])(self, player)
	end
	return intent
end

-- What an intent could never have been: a field that is of another kind, not a number, or isn't there.
function hostile.spoil(self: Hostile, intent: any): any
	local out, fields = table.clone(intent), {}
	for field in out do
		table.insert(fields, field)
	end
	table.sort(fields)
	out[pick(self, fields)] = pick(
		self,
		{
			0 / 0,
			math.huge,
			-math.huge,
			1e300,
			0.5,
			"",
			true,
			{},
			{ {} },
			{ x = 0 / 0, y = 1 },
			{ x = 1e9, y = -1e9 },
			buffer.create(3),
			table.create(1001, 1),
		} :: { any }
	)
	if self:part(4) == 0 then
		out[pick(self, fields)] = nil
	end
	return out
end

-- Puts a player near another building, in another unit now and then, and with something in it, or carrying it.
function hostile.move(self: Hostile, player: any)
	if player:dead() then
		return
	end
	-- Mostly the first half, which is the first team's.
	local at = self.places[1 + self:part(if self:part(4) == 0 then #self.places else math.max(1, #self.places // 2))]
	if self:part(3) == 0 then
		local kind = if self:part(3) == 0
			then Vars.content:getByName(ContentType.unit, pick(self, { "mega", "quad", "oct", "incite", "emanate" }))
			else Vars.content:unit(self:part(Vars.content:units().size))
		if not kind.internal then
			player:setUnit(kind:spawn(player.team, at.x * 8, at.y * 8))
		end
	end
	player.unit:set(at.x * 8 + self:part(20) - 10, at.y * 8 + self:part(20) - 10)
	if self:part(2) == 0 and player.unit.stack ~= nil then
		player.unit:addItem(Vars.content:item(content(self, ContentType.item)), 5)
	end
end

return hostile
