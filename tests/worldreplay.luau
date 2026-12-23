--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays data/upstream/vectors/world-buildings.json, world-construct.json and world-ruin.json: the operations
-- tools/extract/VectorsWorld.java ran on a small headless world, in the same order, in the port. After each, the same
-- line of text as Java's must come out: what the operation returned, the events it fired and every building it changed.
-- The first that differs is an error.

local fs = require("@lune/fs")

local Building: any = require("../src/core/entities/Building")
local Block = require("../src/core/world/Block")
local BlockFlag = require("../src/core/world/meta/BlockFlag")
local BlockGroup = require("../src/core/world/meta/BlockGroup")
local Build = require("../src/core/world/Build")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local Category = require("../src/core/type/Category")
local ConstructBlock: any = require("../src/core/world/blocks/ConstructBlock")
local DataInputStream = require("../src/core/java/DataInputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local ItemModule = require("../src/core/world/modules/ItemModule")
local ItemStack = require("../src/core/type/ItemStack")
local Rect = require("../src/core/arc/math/geom/Rect")
local Reads = require("../src/core/arc/util/io/Reads")
local Rules: any = require("../src/core/game/Rules")
local Writes = require("../src/core/arc/util/io/Writes")
local bullets = require("./bullets")
local longhex = require("./longhex")
local Call = require("../src/core/gen/Call")
local Events = require("../src/core/arc/Events")
local EnumSet = require("../src/core/arc/struct/EnumSet")
local EventType: any = require("../src/core/game/EventType")
local Groups: any = require("../src/core/gen/Groups")
local Item = require("../src/core/type/Item")
local Items = require("../src/core/content/Items")
local LAccess: any = require("../src/core/logic/LAccess")
local Liquids = require("../src/core/content/Liquids")
local Mathf = require("../src/core/arc/math/Mathf")
local Num = require("../src/core/java/Num")
local Puddles: any = require("../src/core/entities/Puddles")
local Point2 = require("../src/core/arc/math/geom/Point2")
local PowerGraph = require("../src/core/world/blocks/power/PowerGraph")
local PowerNode = require("../src/core/world/blocks/power/PowerNode")
local Senseable: any = require("../src/core/logic/Senseable")
local Team = require("../src/core/game/Team")
local Tile: any = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local Vars: any = require("../src/core/Vars")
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

-- The events of the operation in hand.
local events: { string } = {}

local function config(value: any): string
	return if value == nil then "null" else tostring(value)
end

local function listed(builds: any): string
	local names = {}
	for _, b in builds do
		table.insert(names, b:pos() .. b.block.name)
	end
	return table.concat(names, ",")
end

-- Java's PlaceBuild and PlaceBlock: they say what they were told of the blocks that came and went.
local PlaceBuild = class(ConfigBuild)
function PlaceBuild.overwrote(_self: any, previous: any)
	table.insert(events, "overwrote" .. listed(previous))
end
function PlaceBuild.onDeconstructed(self: any, builder: any)
	ConfigBuild.onDeconstructed(self, builder)
	table.insert(events, `deconstructed{self:pos()}`)
end
function PlaceBuild.placed(self: any)
	ConfigBuild.placed(self)
	table.insert(events, `placed{self:pos()}`)
end
function PlaceBuild.onRepaired(self: any)
	ConfigBuild.onRepaired(self)
	table.insert(events, `repaired{self:pos()}`)
end

local PlaceBlock = class(Block)
PlaceBlock.buildClass = PlaceBuild
function PlaceBlock.new(name: string): any
	local self: any = setmetatable({}, PlaceBlock)
	Block.construct(self, name)
	self.configurable = true
	self.health = 60
	self:config(Block.INTEGER, function(b: any, value: any)
		b.last = value
	end)
	self:configClear(function(b: any)
		b.last = nil
	end)
	return self
end
function PlaceBlock.beforePlaceBegan(_self: any, tile: any, previous: any)
	table.insert(events, `before{tile:pos()}{previous.name}`)
end
function PlaceBlock.placeBegan(_self: any, tile: any, previous: any, _builder: any)
	table.insert(events, `began{tile:pos()}{previous.name}`)
end
function PlaceBlock.placeEnded(_self: any, tile: any, _builder: any, rotation: number, value: any)
	table.insert(events, `ended{tile:pos()}r{rotation}{config(value)}`)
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
	local configBlock =
		def("w-config", { update = true, configurable = true, logicConfigurable = true, buildClass = ConfigBuild })
	for _, key in { Block.INTEGER, Block.STRING, Item } :: { any } do
		configBlock:config(key, function(b: any, value: any)
			b.last = value
		end)
	end
	configBlock:config(Block.POINT2_ARRAY, function(b: any, value: any)
		b.last = #value
	end)
	configBlock:configClear(function(b: any)
		b.last = nil
	end)

	local function place(name: string, category: any, costs: any, fields: { [string]: any })
		local made = PlaceBlock.new(name)
		made:setRequirements(category, ItemStack.with(table.unpack(costs)))
		for key, value in fields do
			made[key] = value
		end
	end
	local group = BlockGroup.transportation
	place(
		"c-belt",
		Category.distribution,
		{ Items.copper, 3, Items.lead, 1 },
		{ update = true, rotate = true, group = group }
	)
	place(
		"c-gate",
		Category.distribution,
		{ Items.titanium, 7 },
		{ destructible = true, group = group, deconstructThreshold = f32(0.3) }
	)
	place("c-mill", Category.crafting, { Items.copper, 41, Items.titanium, 25, Items.coal, 6 }, {
		size = 2,
		update = true,
		health = 211,
		group = group,
		buildCostMultiplier = f32(1.4),
		flags = EnumSet.of(BlockFlag.factory),
	})
	place(
		"c-hall",
		Category.crafting,
		{ Items.lead, 100 },
		{ size = 3, update = true, rotate = true, quickRotate = false, allowDerelictRepair = false }
	)
	place("c-cell", Category.power, { Items.copper, 2 }, { update = true, hasPower = true, connectedPower = false })
	Vars.content:block("c-cell"):consumePowerBuffered(20)
	place("c-gift", Category.effect, {}, { update = true, instantBuild = true, instantDeconstruct = true })
	local prop: any = Block.new("c-prop")
	prop.breakable, prop.alwaysReplace, prop.instantDeconstruct = true, true, true

	-- these die as upstream's do
	def("d-post", { solid = true, destructible = true, health = 25, baseExplosiveness = 6, buildClass = Building })
	def("d-pipe", {
		update = true,
		rotate = true,
		hasLiquids = true,
		liquidCapacity = 30,
		health = 12,
		buildClass = Building,
	})
	def("d-vault", {
		size = 2,
		update = true,
		solid = true,
		hasItems = true,
		hasLiquids = true,
		itemCapacity = 40,
		liquidCapacity = 120,
		health = 70,
		baseExplosiveness = 14,
		flammabilityScale = f32(1.3),
		explosivenessScale = f32(0.7),
		buildClass = Building,
	})
	def("d-tank", {
		size = 3,
		update = true,
		hasLiquids = true,
		liquidCapacity = 200,
		health = 110,
		deconstructDropAllLiquid = true,
		buildClass = Building,
	})
	def("d-cell", {
		update = true,
		hasItems = true,
		hasPower = true,
		outputsPower = true,
		itemCapacity = 9,
		health = 15,
		baseExplosiveness = 9,
		buildClass = Building,
	}):consumePowerBuffered(4300)
end

-- The game's content with the test blocks, initialized together, since init sets a block's offset.
local function loadContent()
	Vars.headless = true
	Vars.init()
	Vars.content:createBaseContent()
	testBlocks()
	Vars.content:init()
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

local function describeConstruct(c: any): string
	local s = { c.current.name, c.previous.name, bits(c.progressField), bits(c.buildCost), bits(c.constructColor) }
	local function add(...: string)
		for _, part in { ... } do
			table.insert(s, part)
		end
	end
	add((if c.wasConstructing then "w" else "-") .. (if c.activeDeconstruct then "a" else "-") .. object(c.lastConfig))
	add(if c.lastBuilder == nil then "-" else config(c.lastBuilder:getControllerName()))
	add(if c.prevBuild == nil then "-" else `[{listed(c.prevBuild)}]`)
	add(real(c:sense(LAccess.progress)), real(c:sense(LAccess.breaking)), object(c:senseObject(LAccess.building)))
	add(bits(c:progress()), tostring(c:checkSolid()))
	if c.accumulator == nil then
		add("none")
	else
		for i, due in c.accumulator do
			add(`{bits(due)}/{bits(c.totalAccumulator[i])}/{c.itemsLeft[i]}`)
		end
	end
	return table.concat(s, " ")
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
	add(`q{table.concat(near, ",")}`)
	if Building.instanceOf(b, ConfigBuild) then
		add(`o{object(b.last)}`)
	end
	if b.lastAccessed ~= nil then
		add(`by{b.lastAccessed}`)
	end
	if Building.instanceOf(b, ConstructBlock.ConstructBuild) then
		add(describeConstruct(b))
	end
	return table.concat(s, " ")
end

local function positions(of: any, sort: boolean): string
	local all = {}
	for _, b in of do
		table.insert(all, b:pos())
	end
	if sort then
		table.sort(all)
	end
	return table.concat(all, ",")
end

-- What the indexer and the teams know of the buildings.
local function registry(): string
	local indexer, blocks, present = Vars.indexer, {}, ""
	for _, of in Vars.content:blocks() do
		if string.find(of.name, "^[wcd]%-") or string.find(of.name, "^build[123]$") then
			table.insert(blocks, of)
			present ..= if indexer:isBlockPresent(of) then "1" else "0"
		end
	end
	local s = { present }
	for id = 0, 2 do
		local owner = Team.get(id)
		local data = owner:data()
		table.insert(s, `T{id}:{positions(data.buildings, false)}`)
		for _, of in blocks do
			if data:getCount(of) > 0 then
				table.insert(s, `{of.name}:{positions(data:getBuildings(of), false)}`)
			end
		end
		table.insert(s, "damaged" .. positions(indexer:getDamaged(owner), true))
		table.insert(s, "factory" .. positions(indexer:getFlagged(owner, BlockFlag.factory), false))
		local near = {}
		indexer:eachBlock(owner, 48, 40, 30, function(): boolean
			return true
		end, function(b: any)
			table.insert(near, b)
		end)
		table.insert(s, "near" .. positions(near, true))
		local plans = {}
		for i = 0, data.plans.size - 1 do
			local plan = data.plans:get(i)
			table.insert(plans, `{plan.x}/{plan.y}/{plan.rotation}/{plan.block.name}/{object(plan.config)}`)
		end
		table.insert(s, "plans" .. table.concat(plans, ","))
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
	local changed = {}
	for i = 1, arg() do
		changed[i] = arg()
	end
	Tile.setTeams(changed, team())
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

-- What Java's Builder and its detached CoreBuild are to a construct building.
local function makeBuilder(name: string?, player: boolean): any
	return {
		isPlayer = function(): boolean
			return player
		end,
		getControllerName = function(): string?
			return name
		end,
		getPlayer = function(): any
			return {
				coloredName = function(): string
					return `[#000000ff]{name}`
				end,
			}
		end,
	}
end
local builders = { [1] = makeBuilder(nil, false), [2] = makeBuilder("ann", false), [3] = makeBuilder("bo", true) }
local core: any = nil

local function builder(owner: any): any
	local found = builders[arg()]
	if found ~= nil then
		found.team = owner
	end
	return found
end

local function stock(): string
	local held = {}
	core.items:each(function(of: any, amount: number)
		table.insert(held, of.name .. amount)
	end)
	return "core" .. table.concat(held, ",")
end

function ops.place(): string
	local made, x, y, rotation = block(arg()), arg(), arg(), arg()
	local owner = team()
	local by = builder(owner)
	local value: any = if arg() then arg() else nil
	if by == builders[3] then
		value = nil
	end
	local valid = Build.validPlace(made, owner, x, y, rotation)
	Call.beginPlace(by, made, owner, x, y, rotation, value)
	return tostring(valid)
end

ops["break"] = function(): string
	local x, y = arg(), arg()
	local owner = team()
	local valid = Build.validBreak(owner, x, y)
	Call.beginBreak(builder(owner), owner, x, y)
	return tostring(valid)
end

function ops.stock(): string
	for _, of in { Items.copper, Items.lead, Items.titanium, Items.coal } do
		core.items:set(of, arg())
	end
	return stock()
end

function ops.rules(): string
	local rules = Vars.state.rules
	rules.infiniteResources = arg()
	rules.buildCostMultiplier = float()
	rules.deconstructRefundMultiplier = float()
	rules.derelictRepair = arg()
	local owner = team()
	rules.teams:get(owner).infiniteResources = arg()
	rules.blockLimits:put(block("c-gate"), arg())
	rules.ghostBlocks = arg()
	return ""
end

function ops.finish(): string
	local tile = Vars.world:tile(arg(), arg())
	local made, rotation = block(arg()), arg()
	local owner = team()
	local by = builder(owner)
	ConstructBlock.constructed(tile, made, by, rotation, owner, arg())
	return tile:floor().name .. tile:overlay().name
end

function ops.clear(): string
	local tile = Vars.world:tile(arg(), arg())
	ConstructBlock.deconstructFinish(tile, tile:block(), nil)
	return ""
end

function ops.build(): string
	if #args == 1 then
		return "none"
	end
	local site = build()
	local from, amount = if arg() then core else nil, float()
	local by = builder(site.team)
	local value: any = nil
	if by ~= builders[3] and arg() then
		value = arg()
	end
	site:constructUnit(by, from, amount, value)
	return stock()
end

function ops.unbuild(): string
	if #args == 1 then
		return "none"
	end
	local site = build()
	local from, amount = if arg() then core else nil, float()
	site:deconstruct(builder(site.team), from, amount)
	return stock()
end

function ops.save(): string
	if #args == 1 then
		return "none"
	end
	local site = build()
	local function bytes(method: string): any
		local stream = ByteArrayOutputStream.new()
		site[method](site, Writes.new(DataOutputStream.new(stream)))
		return stream:toByteArray()
	end
	local text = longhex.bytesToHex(bytes("writeAll"))
	for revision = 1, 0, -1 do
		local read = site.block:newBuilding():create(site.block, site.team)
		read.tile = site.tile
		read:read(Reads.new(DataInputStream.new(ByteArrayInputStream.new(bytes("write")))), revision)
		text ..= " " .. describeConstruct(read)
	end
	return text
end

-- The delays of what is set to run, in order.
local function pending(): string
	local delays = {}
	for _, run in Time.getRuns() do
		table.insert(delays, bits(run.delay))
	end
	return table.concat(delays, ",")
end

-- The puddles that changed since the last time, "-" for one that is gone.
local wet: { [number]: string } = {}
local function puddles(): string
	local all = {}
	for _, tile in Vars.world.tiles do
		local p = Puddles.get(tile)
		local now = "-"
		if p ~= nil then
			local floats = { p.amount, p.accepting, p.lastRipple, p.x, p.y }
			now = p.liquid.name
			for _, value in floats do
				now ..= "/" .. bits(value)
			end
		end
		if now ~= (wet[tile:pos()] or "-") then
			table.insert(all, `{tile:pos()}/{now}`)
		end
		wet[tile:pos()] = now
	end
	return table.concat(all, ",")
end

function ops.raise(): string
	return ops.put()
end

function ops.explosions(): string
	Vars.state.rules.damageExplosions = arg()
	return ""
end

function ops.wait(): string
	for _ = 1, arg() do
		Time.update()
	end
	return `{bits(Time.time)} {pending()}`
end

function ops.dry(): string
	for _ = 0, arg() do
		local p = Puddles.get(Vars.world:tile(arg(), arg()))
		if p ~= nil then
			p:remove()
		end
	end
	return ""
end

ops["fill-up"] = function(): string
	local b = build()
	local l = if b.liquids == nil then nil else liquid()
	if b.items ~= nil then
		local i = item()
		b.items:set(i, arg())
	end
	if l ~= nil then
		b.liquids:add(l, float())
	end
	return ""
end

function ops.pour(): string
	local b = build()
	if b.liquids ~= nil then
		local l = liquid()
		b:splashLiquid(l, float())
	end
	return ""
end

function ops.leak(): string
	local b = build()
	if b.liquids == nil then
		return ""
	end
	local l = liquid()
	return bits(b:moveLiquidForward(arg(), l))
end

function ops.drop(): string
	build():onDeconstructed(nil)
	return ""
end

function ops.die(): string
	build():kill()
	return pending()
end

function ops.fuse(): string
	local b = build()
	if b.liquids ~= nil then
		arg() -- drawn before Java looks at what this operation is
	end
	if b.items ~= nil then
		for _ = 1, 2 do
			local i = item()
			b.items:set(i, arg())
		end
	end
	if b.liquids ~= nil then
		b.liquids:add(Liquids.oil, float())
	end
	if b.power ~= nil then
		b.power.status = float()
	end
	b:kill()
	local left = pending()
	Time.clear()
	return left
end

-- What Logic's constructor listens for, here until the port's does: a destroyed building leaves its team a plan, and a
-- finished one clears the plans it overlaps.
local function listenAsLogic(listening: () -> boolean)
	Events.on(EventType.BlockDestroyEvent, function(e: any)
		local tile = e.tile
		if listening() and Vars.state.rules.ghostBlocks and tile.build ~= nil and tile:block().rebuildable then
			tile.build:addPlan(true)
		end
	end)
	Events.on(EventType.BlockBuildEndEvent, function(e: any)
		if not listening() or e.breaking then
			return
		end
		local plans = e.team:data().plans
		local bounds = e.tile:block():bounds(e.tile.x, e.tile.y, Rect.new())
		for i = plans.size - 1, 0, -1 do
			local plan = plans:get(i)
			if bounds:overlaps(plan.block:bounds(plan.x, plan.y, Rect.new())) then
				plans:removeIndex(i)
			end
		end
	end)
end

local worldreplay = {}

-- The build sounds' pitches: 41 up, then 41 down, the first of each after a pause.
function worldreplay.pitches(): ({ string }, { string })
	local log: any = json.decode(fs.readFile("data/upstream/vectors/world-construct.json"))
	Mathf.rand:setSeed(77)
	local ours, java = {}, {}
	local millis = Time.millis()
	Time.setMillis(1000000)
	for _, up in { true, false } do
		ConstructBlock.lastTime = 0
		for _ = 1, 41 do
			table.insert(ours, bits(ConstructBlock.calcPitch(up)))
			table.insert(java, string.format("%d", log.pitch[#ours]))
		end
	end
	Time.setMillis(millis)
	ConstructBlock.lastTime, ConstructBlock.pitchSeq = 0, 0
	return ours, java
end

-- Where units stop a block: Java's units, on the ported components they need (tests/bullets.luau), and for each block
-- the answer at every tile, by row. Returns ours and Java's.
function worldreplay.overlap(): ({ string }, { string })
	local log: any = json.decode(fs.readFile("data/upstream/vectors/world-ruin.json"))
	local ours, java = {}, {}
	bullets.headless(function()
		loadContent()
		-- UnitType.init reads this off an example unit, which the units lane brings
		Vars.content:unit("atrax").allowLegStep = true
		bullets.emptyWorld(log.w, log.h)
		for _, unit in log.overlap.units do
			local type_ = Vars.content:unit(unit[1])
			bullets.addUnit(
				type_,
				Team.crux,
				toFloat(unit[2]),
				toFloat(unit[3]),
				toFloat(unit[4]),
				toFloat(unit[5]),
				100
			)
		end
		Groups.unit:updatePhysics()
		for _, check in log.overlap.checks do
			local made = block(check[1])
			made.solidifes = check[2]
			local free = {}
			for y = 0, log.h - 1 do
				for x = 0, log.w - 1 do
					table.insert(free, if Build.checkNoUnitOverlap(made, x, y) then "1" else "0")
				end
			end
			table.insert(ours, table.concat(free))
			table.insert(java, check[3])
		end
	end)()
	return ours, java
end

-- Replays one of the three files: "world-buildings", "world-construct" or "world-ruin".
function worldreplay.run(name: string)
	local log: any = json.decode(fs.readFile(`data/upstream/vectors/{name}.json`))
	local maxRange = PowerNode.maxRange
	loadContent()
	Groups.clear()
	PowerGraph.new()
	Vars.initWorld()
	local world = Vars.world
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

	table.clear(events)
	core = { items = ItemModule.new(), storageCapacity = 70 }
	Vars.state.rules = Rules.new()
	ConstructBlock.lastPlayed = math.huge -- no build sound is due
	local listening = true
	local function on(event: string, tell: (e: any) -> string)
		Events.on(EventType[event], function(e: any)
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
	on("BlockBuildBeginEvent", function(e: any)
		return `begin{e.tile:pos()}t{e.team.id}{e.breaking}`
	end)
	on("BlockBuildEndEvent", function(e: any)
		return `end{e.tile:pos()}t{e.team.id}{e.breaking}{config(e.config)}`
	end)
	on("BuildRotateEvent", function(e: any)
		return `rotate{e.build:pos()}r{e.previous}`
	end)

	listenAsLogic(function(): boolean
		return listening
	end)

	local known: { [number]: string } = {}
	local registered = ""
	table.clear(wet)
	local ok, err = pcall(function()
		for i, op in log.ops do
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
			local now = if name == "world-construct" or i % 8 == 0 then registry() else registered
			if now ~= registered then
				line ..= " | " .. now
			end
			registered = now
			if name == "world-ruin" then
				now = puddles()
				if now ~= "" then
					line ..= " | puddles" .. now
				end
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
	ConstructBlock.lastPlayed = 0
	PowerNode.maxRange = maxRange
	Groups.clear()
	Time.clear()
	Time.setDeltaProvider(function(): number
		return 1
	end)
	Vars.headless = false
	Vars.init()
	if not ok then
		error(err, 0)
	end
end

return worldreplay
