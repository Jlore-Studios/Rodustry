--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays data/upstream/vectors/world-buildings.json: the operations tools/extract/VectorsWorld.java ran on a small
-- headless world, in the same order, in the port. After each, the same line of text as Java's must come out: what the
-- operation returned, the events it fired and every building it changed. The first that differs is an error.

local fs = require("@lune/fs")

local Building: any = require("../src/core/entities/Building")
local Block = require("../src/core/world/Block")
local Call = require("../src/core/gen/Call")
local Events = require("../src/core/arc/Events")
local EventType: any = require("../src/core/game/EventType")
local Groups: any = require("../src/core/gen/Groups")
local Item = require("../src/core/type/Item")
local Items = require("../src/core/content/Items")
local LAccess: any = require("../src/core/logic/LAccess")
local Liquids = require("../src/core/content/Liquids")
local Mathf = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local Point2 = require("../src/core/arc/math/geom/Point2")
local PowerGraph = require("../src/core/world/blocks/power/PowerGraph")
local Senseable: any = require("../src/core/logic/Senseable")
local Team = require("../src/core/game/Team")
local Tile: any = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local Vars: any = require("../src/core/Vars")
local World = require("../src/core/core/World")
local json = require("../tools/json")

local f32 = Num.f32

local scratch = buffer.create(8)

local function toFloat(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

local function bits(value: number): string
	if value ~= value then
		return "2143289344"
	end
	buffer.writef32(scratch, 0, value)
	return string.format("%d", buffer.readu32(scratch, 0))
end

local function real(value: number): string
	if value ~= value then
		return "nan"
	end
	buffer.writef64(scratch, 0, value)
	return string.format("%08x%08x", buffer.readu32(scratch, 4), buffer.readu32(scratch, 0))
end

local function class(parent: any): any
	local made: any = setmetatable({}, parent)
	made.__index = made
	return made
end

-- Java's QuietBuild: takes what it is given, and dies without an explosion.
local QuietBuild = class(Building)
-- How often each building heard that its proximity changed.
local told: { [number]: number } = {}
function QuietBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)
	told[self:pos()] = (told[self:pos()] or 0) + 1
end
function QuietBuild.onDestroyed(_self: any) end
function QuietBuild.acceptItem(self: any, _source: any, item: any): boolean
	return self.block.hasItems and self.items:get(item) < self:getMaximumAccepted(item)
end
function QuietBuild.acceptLiquid(self: any, _source: any, _liquid: any): boolean
	return self.block.hasLiquids
end

-- Java's ConfigBuild: keeps the last value a handler was given.
local ConfigBuild = class(QuietBuild)
function ConfigBuild.config(self: any): any
	return self.last
end
function ConfigBuild.checkSolid(self: any): boolean
	return type(self.last) == "string"
end

-- The blocks VectorsWorld.java's testBlocks makes, in its order.
local function testBlocks()
	local function def(name: string, fields: { [string]: any }): any
		local block: any = Block.new(name)
		block.buildClass = QuietBuild
		for key, value in fields do
			block[key] = value
		end
		return block
	end
	def("w-wall", { size = 1, health = 80, solid = true, destructible = true, armor = 3 })
	def("w-box", { update = true, hasItems = true, itemCapacity = 7, rotate = true })
	local big = def("w-big", {
		size = 2,
		update = true,
		solid = true,
		hasItems = true,
		hasLiquids = true,
		itemCapacity = 12,
		liquidCapacity = 30,
		health = 333,
		rotate = true,
	})
	big:consumeItem(Items.copper, 2)
	big:consumeLiquid(Liquids.water, f32(0.7))
	big:consumeItem(Items.coal):boost()
	def("w-huge", { size = 3, update = true, hasLiquids = true, hasPower = true, liquidCapacity = 47, armor = 1.5 }):consumePower(
		f32(0.9)
	)
	def("w-tank", { update = true, hasLiquids = true, liquidCapacity = 13, rotate = true })
	def("w-batt", { update = true, hasPower = true }):consumePowerBuffered(55)
	def("w-cond", { destructible = true, hasPower = true, conductivePower = true, consumesPower = false })
	def("w-node", { destructible = true, hasPower = true, consumesPower = false, connectedPower = false })
	local config =
		def("w-config", { update = true, configurable = true, logicConfigurable = true, buildClass = ConfigBuild })
	for _, key in { Block.INTEGER, Block.STRING, Item } :: { any } do
		config:config(key, function(b: any, value: any)
			b.last = value
		end)
	end
	config:config(Block.POINT2_ARRAY, function(b: any, value: any)
		b.last = #value
	end)
	config:configClear(function(b: any)
		b.last = nil
	end)
end

local function block(name: string): any
	local found = Vars.content:block(name)
	if found == nil or found.name ~= name then
		error(`no block {name}`, 0)
	end
	return found
end

local function byPos(a: any, b: any): boolean
	return a:pos() < b:pos()
end

local function buildings(): { any }
	local all: { any } = {}
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile:isCenter() then
			table.insert(all, tile.build)
		end
	end
	table.sort(all, byPos)
	return all
end

local function pos(x: any): string
	return if x == nil then "-" else tostring(x:pos())
end

local function object(x: any): string
	if x == nil then
		return "null"
	elseif x == Senseable.noSensed then
		return "none"
	elseif type(x) == "table" then
		return x.name
	end
	return tostring(x)
end

local function describe(b: any): string
	local s: { string } = {}
	local function add(...: string)
		for _, part in { ... } do
			table.insert(s, part)
		end
	end
	add(b.block.name, `t{b.team.id}`, `r{b.rotation}`, `h{bits(b.health)}`, bits(b.hitTime))
	add(
		(if b.enabled then "e" else "")
			.. (if b.dead then "d" else "")
			.. (if b:isAdded() then "a" else "")
			.. (if b.tile.build == b then "v" else "")
	)
	add(`x{bits(b.x)}`, `y{bits(b.y)}`, `c{b.cdump}`, `f{bits(b.efficiency)}`, bits(b.optionalEfficiency))
	add(bits(b.potentialEfficiency), if b.shouldConsumePower then "p" else "-")
	add(`s{bits(b.timeScale)}`, bits(b.timeScaleDuration))
	if b.items ~= nil then
		local held = {}
		b.items:each(function(item: any, amount: number)
			table.insert(held, item.name .. amount)
		end)
		add(`i{table.concat(held, ",")}`, `n{b.items:total()}`)
	end
	if b.liquids ~= nil then
		local held = {}
		b.liquids:each(function(liquid: any, amount: number)
			table.insert(held, liquid.name .. bits(amount))
		end)
		add(`l{table.concat(held, ",")}`, `u{b.liquids:current().name}`)
	end
	local function sorted(list: { number }): string
		table.sort(list)
		return table.concat(list, ",")
	end
	if b.power ~= nil then
		local graph, first = b.power.graph, math.huge
		for _, other in graph.all do
			first = math.min(first, other:pos())
		end
		local links = {}
		for i = 0, b.power.links.size - 1 do
			links[i + 1] = b.power.links:get(i)
		end
		add(`g{first}*{graph.all.size}`, `w{bits(b.power.status)}`, `k{sorted(links)}`)
	end
	local near = {}
	for _, other in b.proximity do
		table.insert(near, other:pos())
	end
	add(`q{sorted(near)}`)
	if Building.instanceOf(b, ConfigBuild) then
		add(`o{object(b.last)}`)
	end
	return table.concat(s, " ")
end

local SENSED = {
	"x",
	"y",
	"color",
	"dead",
	"solid",
	"team",
	"health",
	"maxHealth",
	"efficiency",
	"timescale",
	"range",
	"rotation",
	"totalItems",
	"totalLiquids",
	"totalPower",
	"itemCapacity",
	"liquidCapacity",
	"powerCapacity",
	"powerNetIn",
	"powerNetOut",
	"powerNetStored",
	"powerNetCapacity",
	"armor",
	"enabled",
	"controlled",
	"payloadCount",
	"size",
	"shooting",
	"cameraX",
}

local function ask(b: any, other: any, item: any, liquid: any, team: any): string
	local s: { string } = {}
	local function add(...: any)
		for _, part in { ... } do
			table.insert(s, tostring(part))
		end
	end
	local tile = b.tile
	add(b:status().name, pos(b:front()), pos(b:back()), pos(b:left()), pos(b:right()))
	for i = 0, 3 do
		add(pos(b:nearby(i)), pos(tile:nearby(i)), pos(tile:nearbyBuild(i)))
	end
	add(pos(b:nearby(1, -2)), pos(tile:nearby(-1, 2)))
	add(b:relativeTo(other), b:relativeTo(other.tile), b:relativeToEdge(other.tile))
	add(b:acceptStack(item, 5, nil), b:getMaximumAccepted(item), b:acceptItem(other, item))
	add(b:acceptLiquid(other, liquid), b:canUnload(), b:canWithdraw(), b:interactable(team), b:isValid())
	add(b:canConsume(), b:shouldConsume(), b:allowUpdate(), b:conductsTo(other), b:isHealSuppressed())
	add(b:wasRecentlyHealed(9), b:wasRecentlyDamaged(), b:damaged(), bits(b:healthf()), bits(b:hitSize()))
	add(bits(b:edelta()), bits(b:getProgressIncrease(70)), tile:solid(), tile:passable(), tile:breakable())
	add(bits(tile:getFlammability()))
	local linked = {}
	tile:getLinkedTiles(function(t: any)
		table.insert(linked, t:pos())
	end)
	add(table.concat(linked, ","), bits(block("w-huge"):percentSolid(tile.x, tile.y)))
	for _, name in SENSED do
		add(real(b:sense(LAccess[name])))
	end
	for _, content in { item, liquid, block("w-box") } do
		add(real(b:senseContent(content)))
	end
	for _, name in { "type", "firstItem", "config", "payloadType", "name" } do
		add(object(b:senseObject(LAccess[name])))
	end
	return table.concat(s, " ")
end

type Args = { any }

-- Reads an operation's arguments in the order Java wrote them.
local at = 0
local args: Args = {}

local function arg(): any
	at += 1
	return args[at]
end

local function float(): number
	return toFloat(arg())
end

local function item(): any
	return Vars.content:item(arg())
end

local function liquid(): any
	return Vars.content:liquid(arg())
end

local function team(): any
	return Team.get(arg())
end

local function build(): any
	local p = arg()
	return assert(Vars.world:build(p), `no building at {p}`)
end

local ops: { [string]: () -> string } = {}

function ops.put(): string
	local made, x, y = block(arg()), arg(), arg()
	local owner = team()
	Vars.world:tile(x, y):setBlock(made, owner, arg())
	return ""
end

function ops.remove(): string
	Vars.world:tile(arg()):remove()
	return ""
end

function ops.floor(): string
	local tile = Vars.world:tile(arg(), arg())
	tile:setFloor(block(arg()):asFloor())
	return ""
end

function ops.overlay(): string
	local tile = Vars.world:tile(arg(), arg())
	tile:setOverlay(block(arg()))
	return ""
end

function ops.fill(): string
	local x, y = arg(), arg()
	local x2, y2 = x + arg(), y + arg()
	local made = block(arg())
	Tile.fillTileBlocks(x, y, x2, y2, made, team())
	return ""
end

function ops.health(): string
	local rules = Vars.state.rules
	rules.blockHealthMultiplier = float()
	local owner = team()
	rules.teams:get(owner).blockHealthMultiplier = float()
	return ""
end

function ops.teams(): string
	local positions = {}
	for i = 1, arg() do
		positions[i] = arg()
	end
	Tile.setTeams(positions, team())
	return ""
end

function ops.ask(): string
	local b, other = build(), build()
	local i, l = item(), liquid()
	return ask(b, other, i, l, team())
end

function ops.damage(): string
	local b, amount, kind = build(), float(), arg()
	if kind == 0 then
		b:damage(amount, arg())
	elseif kind == 1 then
		b:damagePierce(amount)
	elseif kind == 2 then
		b:damageContinuous(amount)
	elseif kind == 3 then
		b:damageContinuousPierce(amount)
	elseif kind == 4 then
		b:damageTeam(team(), amount)
	elseif kind == 5 then
		b:damageArmorMult(amount, 0.5)
	elseif kind == 6 or kind == 7 then
		local bulletType: any = { pierceArmor = arg(), armorMultiplier = float(), blockArmorMultiplier = float() }
		function bulletType.buildingDamage(_self: any, bullet: any): number
			return bullet.damage
		end
		return tostring(b:collision({ type = bulletType, damage = amount, team = team() }))
	else
		b:damage(amount)
	end
	return ""
end

function ops.heal(): string
	local b, kind = build(), arg()
	if kind == 0 then
		b:heal()
	elseif kind == 1 then
		b:healFract(float())
	elseif kind == 2 then
		b:recentlyHealed()
	else
		b:heal(float())
	end
	return ""
end

function ops.kill(): string
	local b = build()
	b:kill()
	return tostring(b:isValid())
end

function ops.team(): string
	local b, kind = build(), arg()
	if kind == 0 then
		b:changeTeam(team())
	elseif kind == 1 then
		local next = team()
		b:changeTeam(next, arg())
	else
		Tile.setTeam(b, team())
	end
	return ""
end

function ops.link(): string
	local b, other = build(), build()
	if b.power == nil or other.power == nil or b == other or b.power.links:contains(other:pos()) then
		return "no"
	end
	b.power.links:add(other:pos())
	if b.team == other.team then
		other.power.links:add(b:pos())
	end
	b.power.graph:addGraph(other.power.graph)
	return "yes"
end

function ops.graph(): string
	local b = build()
	if b.power == nil then
		return "no"
	end
	if arg() == 0 then
		b:updatePowerGraph()
	else
		b:powerGraphRemoved()
	end
	return "yes"
end

function ops.stack(): string
	local b = build()
	if b.items == nil then
		return "no"
	end
	local i, amount = item(), arg()
	if arg() then
		return tostring(b:removeStack(i, amount))
	end
	local accepted = b:acceptStack(i, amount, nil)
	b:handleStack(i, accepted, nil)
	return tostring(accepted)
end

-- "other" is drawn by Java but not written: every such building accepts from any source alike.
function ops.items(): string
	local b = build()
	if b.items == nil then
		return "no"
	end
	local i, kind = item(), arg()
	local result: boolean
	if kind == 0 then
		result = b:put(i)
	elseif kind == 1 then
		b:offload(i)
		result = true
	elseif kind == 2 then
		result = b:dump()
	elseif kind == 3 then
		result = b:dump(i)
	elseif kind == 4 then
		result = b:dumpAccumulate(i)
	elseif kind == 5 then
		result = b.items:has(i) and b:moveForward(i)
	else
		result = b:acceptItem(b, i)
		if result then
			b:handleItem(b, i)
		end
	end
	return tostring(result)
end

function ops.liquids(): string
	local b = build()
	if b.liquids == nil then
		return "no"
	end
	local l, kind = liquid(), arg()
	if kind == 0 then
		b:dumpLiquid(l)
	elseif kind == 1 then
		local scaling = float()
		b:dumpLiquid(l, scaling, arg())
	elseif kind == 2 then
		return bits(b:moveLiquid(build(), l))
	elseif kind == 3 then
		return bits(b:moveLiquidForward(false, l))
	elseif kind == 4 then
		local other = build()
		if other.liquids == nil then
			return "no"
		end
		b:transferLiquid(other, float(), l)
	else
		b:handleLiquid(b, l, float())
	end
	return ""
end

function ops.update(): string
	local b = build()
	Time.update()
	b:update()
	return bits(Time.time)
end

function ops.consume(): string
	local b = build()
	b:updateConsumption()
	if b.efficiency > 0 then
		b:consume()
	end
	return bits(b:efficiencyScale())
end

function ops.scale(): string
	local b, amount, duration, kind = build(), float(), float(), arg()
	if kind == 0 then
		b:applyBoost(amount, duration)
	elseif kind == 1 then
		b:applySlowdown(amount, duration)
	else
		b:applyHealSuppression(duration)
	end
	return ""
end

function ops.prop(): string
	local b, kind = build(), arg()
	if kind == 0 then
		local value = float()
		b:setProp(LAccess.health, value - float())
	elseif kind == 1 then
		b:setProp(LAccess.team, arg())
	elseif kind == 2 then
		b:setPropObject(LAccess.team, team())
	elseif kind == 3 then
		b:setProp(LAccess.totalPower, float())
	elseif kind == 4 then
		local i = item()
		b:setPropContent(i, arg())
	elseif kind == 5 then
		local l = liquid()
		b:setPropContent(l, float())
	elseif kind == 6 then
		b:control(LAccess.enabled, arg(), 0, 0, 0)
	else
		b.enabled = true
		b:checkAllowUpdate()
	end
	return ""
end

function ops.config(): string
	local b, kind = build(), arg()
	local value: any = nil
	if kind == 1 or kind == 2 then
		value = arg()
	elseif kind == 3 then
		value = item()
	elseif kind == 4 then
		value = {}
		for i = 0, arg() do
			value[i + 1] = Point2.new(i, 2)
		end
	elseif kind == 5 then
		value = { 4, 5 }
	elseif kind == 6 then
		value = true
	elseif kind == 7 then
		value = build()
	end
	local way = arg()
	if way == 0 then
		b:configured(nil, value)
	elseif way == 1 then
		b:controlObject(LAccess.config, value, 0, 0, 0)
	else
		Call.tileConfig(nil, b, value)
	end
	return ""
end

local worldreplay = {}

function worldreplay.run()
	local log: any = json.decode(fs.readFile("data/upstream/vectors/world-buildings.json"))
	Vars.headless = true
	Vars.init()
	Vars.content:createBaseContent()
	testBlocks()
	Vars.content:init()
	Groups.clear()
	PowerGraph.new()
	local world = World.new()
	Vars.world = world
	world:loadGenerator(log.w, log.h, function(tiles: any)
		tiles:fill()
		for _, tile in tiles do
			tile:setFloor(block("stone"):asFloor())
		end
	end)
	Time.clear()
	for _, delta in { math.huge, 1.25 } do
		Time.setDeltaProvider(function(): number
			return delta
		end)
		if delta == math.huge then
			Time.update()
		end
	end
	Mathf.rand:setSeed(20261224)

	local events: { string } = {}
	local listening = true
	local function on(name: string, tell: (e: any) -> string)
		Events.on(EventType[name], function(e: any)
			if listening then
				table.insert(events, tell(e))
			end
		end)
	end
	on("TilePreChangeEvent", function(e: any)
		return `pre{e.tile:pos()}`
	end)
	on("TileChangeEvent", function(e: any)
		return `tile{e.tile:pos()}`
	end)
	on("TileFloorChangeEvent", function(e: any)
		return `floor{e.tile:pos()}{e.previous.name}{e.floor.name}`
	end)
	on("TileOverlayChangeEvent", function(e: any)
		return `overlay{e.tile:pos()}{e.previous.name}{e.overlay.name}`
	end)
	on("BuildTeamChangeEvent", function(e: any)
		return `team{e.build:pos()},{e.previous.id}`
	end)
	on("BuildDamageEvent", function(e: any)
		return `hit{e.build:pos()}`
	end)
	on("BlockDestroyEvent", function(e: any)
		return `destroy{e.tile:pos()}`
	end)
	on("BuildingBulletDestroyEvent", function(e: any)
		return `shot{e.build:pos()}`
	end)
	on("ConfigEvent", function(e: any)
		return `config{e.tile:pos()}`
	end)

	local known: { [number]: string } = {}
	local ok, err = pcall(function()
		for i, op in log.ops do
			for _, b in buildings() do
				b.proximity:sort(function(x: any, y: any): number
					return x:pos() - y:pos()
				end)
			end
			args, at = op, 1
			table.clear(events)
			table.clear(told)
			local good, result = xpcall(ops[op[1]], function(message: any): string
				return `{message}\n{debug.traceback()}`
			end)
			local written = {}
			for j, value in op do
				written[j] = tostring(value)
			end
			local what = `operation {i}, {table.concat(written, " ")}`
			if not good then
				error(`{what}: {result}`, 0)
			end
			local line = `{result} | {table.concat(events, " ")} |`
			local heard = {}
			for p in told do
				table.insert(heard, p)
			end
			table.sort(heard)
			for _, p in heard do
				line ..= ` {p}*{told[p]}`
			end
			local seen: { [number]: boolean } = {}
			for _, b in buildings() do
				local now = describe(b)
				seen[b:pos()] = true
				if now ~= known[b:pos()] then
					known[b:pos()] = now
					line ..= ` | {b:pos()}: {now}`
				end
			end
			local gone = {}
			for p in known do
				if not seen[p] then
					table.insert(gone, p)
				end
			end
			table.sort(gone)
			for _, p in gone do
				known[p] = nil
				line ..= ` | -{p}`
			end
			if line ~= log.out[i] then
				error(`{what}:\n{line}\nnot\n{log.out[i]}`, 0)
			end
		end
		for half = 0, 1 do
			local hi, lo = Mathf.rand:getState(half)
			local state = if hi == 0 then string.format("%x", lo) else string.format("%x%08x", hi, lo)
			if state ~= log.rand[half + 1] then
				error(`the random state at the end: {state}, not {log.rand[half + 1]}`, 0)
			end
		end
		if Groups.build:size() ~= log.groups then
			error(`Groups.build holds {Groups.build:size()}, not {log.groups}`, 0)
		end
	end)
	listening = false
	Groups.clear()
	Time.setDeltaProvider(function(): number
		return 1
	end)
	Vars.world = nil
	Vars.headless = false
	Vars.init()
	if not ok then
		error(err, 0)
	end
end

return worldreplay
