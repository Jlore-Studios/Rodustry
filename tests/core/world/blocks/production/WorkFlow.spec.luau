--!strict
-- Rodustry: original file (GPL-3.0).
-- Drills, crafters, generators and landing pads that have their updates done from a list (WorkFlow.luau), on a server. That list is never out of
-- date: random works, in which buildings come, go, are turned off, boosted, slowed, filled, emptied and short of power, have the same numbers
-- in every building after every tick as where each has its own update. Each thing that a Flow keeps has a test of its own besides.
local assert = require("../../../../assert")
local flows = require("../../../../flows")
local heap = require("../../../../../tools/memory/heap")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Mathf: any = require("../../../../../src/core/arc/math/Mathf")
local Rand: any = require("../../../../../src/core/arc/math/Rand")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")

local at, set, ALONE = flows.at, flows.set, flows.ALONE

local function item(name: string): any
	return Vars.content:item(name)
end
local function liquid(name: string): any
	return Vars.content:getByName(Vars.content:liquid(0):getContentType(), name)
end

-- A player may not say so in this mode, only in a campaign.
local function awaits(pad: any, what: any)
	Idle.wake(pad)
	pad.configField = what
end

local WORKS = {
	"mechanical-drill",
	"pneumatic-drill",
	"laser-drill",
	"blast-drill",
	"blast-drill",
	"cryofluid-mixer",
	"cryofluid-mixer",
	"spore-press",
	"melter",
	"plastanium-compressor",
	"multi-press",
	"coal-centrifuge",
	"electrolyzer",
	"cultivator",
	"differential-generator",
	"differential-generator",
	"chemical-combustion-chamber",
	"impact-reactor",
	"landing-pad",
	"landing-pad",
}
local OTHERS = {
	"conveyor",
	"titanium-conveyor",
	"router",
	"unloader",
	"container",
	"bridge-conveyor",
	"conduit",
	"liquid-router",
	"liquid-tank",
	"bridge-conduit",
	"liquid-source",
	"item-source",
	"item-void",
	"liquid-void",
	"incinerator",
	"power-node",
	"silicon-smelter",
	"duo",
}
local SIZES: { [string]: number } = {
	["mechanical-drill"] = 2,
	["pneumatic-drill"] = 2,
	["laser-drill"] = 3,
	["blast-drill"] = 4,
	["cryofluid-mixer"] = 2,
	["spore-press"] = 2,
	["plastanium-compressor"] = 2,
	["multi-press"] = 3,
	["coal-centrifuge"] = 2,
	electrolyzer = 3,
	cultivator = 2,
	["differential-generator"] = 3,
	["chemical-combustion-chamber"] = 3,
	["impact-reactor"] = 4,
	["landing-pad"] = 4,
	container = 2,
	["liquid-tank"] = 3,
	["silicon-smelter"] = 3,
}

-- What a work needs, so that it runs: it is given to all in turns.
local function feed(build: any, much: boolean)
	local block = build.block
	for _, cons in block.consumers do
		if cons.items and build.items then
			for _, stack in cons.items do
				build.items:set(stack.item, if much then block.itemCapacity else stack.amount)
			end
		elseif cons.liquid and build.liquids then
			build.liquids:set(cons.liquid, if much then block.liquidCapacity else block.liquidCapacity / 8)
		elseif cons.liquids and build.liquids then
			for _, stack in cons.liquids do
				build.liquids:set(stack.liquid, if much then block.liquidCapacity else block.liquidCapacity / 8)
			end
		end
	end
end

-- Links it with all that take power or make it, however far away: what a node's setting does within its range.
local function powers(source: any)
	for _, build in Groups.build do
		if build ~= source and (build.block.consPower or build.block.outputsPower) then
			source.power.links:addUnique(build:pos())
			build.power.links:addUnique(source:pos())
			source.power.graph:addGraph(build.power.graph)
		end
	end
end

local function works(seed: number): { flows.Placed }
	local rand = Rand.new(seed)
	local placed: { flows.Placed } = {}
	local taken: { [number]: boolean } = {}
	local function put(name: string, x: number, y: number)
		local size = SIZES[name] or 1
		local low, under = x - (size - 1) // 2, y - (size - 1) // 2
		for i = low, low + size - 1 do
			for j = under, under + size - 1 do
				if i < 5 or j < 1 or i > 28 or j > 28 or taken[i * 100 + j] or (i > 23 and j > 23) then
					return
				end
			end
		end
		for i = low, low + size - 1 do
			for j = under, under + size - 1 do
				taken[i * 100 + j] = true
			end
		end
		table.insert(placed, { name, x, y, rand:randomInt(3) })
	end
	put("battery-large", 12, 25)
	put("power-source", 12, 27)
	for _ = 1, 260 do
		local name = if rand:chance(0.35)
			then WORKS[rand:randomInt(#WORKS - 1) + 1]
			else OTHERS[rand:randomInt(#OTHERS - 1) + 1]
		put(name, 5 + rand:randomInt(20), 3 + rand:randomInt(18))
	end
	return placed
end

local LIQUIDS = { "water", "cryofluid", "oil", "slag" }
local ITEMS = { "titanium", "coal", "sand", "scrap", "spore-pod", "pyratite", "copper" }

local function happens(seed: number, uneven: boolean): (tick: number) -> number?
	local rand = Rand.new(seed + 1000)
	local function any_(): any
		local build
		repeat
			build = Groups.build:index(rand:randomInt(Groups.build:size() - 1))
		until build.tile.x < ALONE
		return build
	end
	local function some(): any
		return item(ITEMS[rand:randomInt(#ITEMS - 1) + 1])
	end
	local function flowing(): any
		return liquid(LIQUIDS[rand:randomInt(#LIQUIDS - 1) + 1])
	end
	local function sets(build: any)
		local name = build.block.name
		if name == "landing-pad" then
			awaits(build, some())
		elseif name == "item-source" then
			build:configured(nil, some())
		elseif name == "liquid-source" then
			build:configured(nil, flowing())
		end
	end
	return function(tick: number): number?
		local source = Vars.world:build(12, 27)
		if tick == 1 then
			Vars.state.rules.reactorExplosions = false
			powers(source)
			for _, build in Groups.build do
				sets(build)
				feed(build, true)
			end
		elseif tick % 5 == 0 then
			-- so that some have all that they need for a while, and lack it then
			local i = 0
			for _, build in Groups.build do
				i += 1
				if build.tile.x < ALONE and (i + tick // 5) % 4 == 0 and (i + tick // 100) % 5 ~= 0 then
					feed(build, i % 3 ~= 0)
				end
			end
		end
		if tick > 10 and tick % (if tick < 160 then 2 else 7) == 0 then
			local build, what = any_(), rand:randomInt(14)
			if build.block.name == "core-shard" then
				what = 7
			end
			if what == 0 then
				build.tile:remove()
			elseif what == 1 then
				local list = if rand:chance(0.6) then WORKS else OTHERS
				local x, y = 6 + rand:randomInt(16), 4 + rand:randomInt(15)
				set(list[rand:randomInt(#list - 1) + 1], x, y, rand:randomInt(3))
				sets(at(x, y))
				feed(at(x, y), true)
			elseif what == 2 then
				build:changeTeam(if build.team == Team.crux then Team.sharded else Team.crux)
			elseif what == 3 then
				build:control(LAccess.enabled, rand:randomInt(1), 0, 0, 0)
			elseif what == 4 or what == 5 or what == 6 then
				build:applyBoost(1 + rand:randomInt(3) / 2, 3 + rand:random(40))
			elseif what == 7 and build.items and build.len == nil then
				build.items:set(some(), rand:randomInt(12))
			elseif what == 8 and build.items and build.len == nil then
				build.items:clear()
			elseif what == 9 then
				sets(build)
			elseif what == 10 and build.liquids then
				build.liquids:set(flowing(), rand:random(build.block.liquidCapacity))
			elseif what == 11 and build.liquids then
				build.liquids:clear()
			elseif what == 12 then
				build:applySlowdown(0.5, 3 + rand:random(20))
			elseif what == 13 and source then
				-- the battery lasts for a while, and then all have less than they need
				source.tile:remove()
			elseif what == 14 and build.items then
				build:removeStack(some(), 1 + rand:randomInt(5))
			end
		end
		return if uneven then 1 + rand:randomInt(3) else nil
	end
end

local tests: { [string]: () -> () } = {}
local MINE = {
	"mechanical-drill",
	"pneumatic-drill",
	"laser-drill",
	"blast-drill",
	"cryofluid-mixer",
	"spore-press",
	"melter",
	"plastanium-compressor",
	"multi-press",
	"coal-centrifuge",
	"differential-generator",
	"landing-pad",
}
local function mine(played: flows.Played): number
	local turns = 0
	for _, name in MINE do
		turns += played.flows[name] or 0
	end
	return turns
end
local function same(
	placed: { flows.Placed },
	ticks: number,
	does: (() -> (tick: number) -> number?)?,
	name: string
): flows.Played
	flows.floor = "sand-floor"
	local ok, played = pcall(flows.same, placed, ticks, does, name)
	flows.floor = nil
	if not ok then
		error(played, 0)
	end
	return played
end
-- 4 has a drill that uses up its last water as its list ends, 11 one that gets another liquid while it has none
for _, seed in { 1, 2, 4, 6, 11, 12 } do
	tests[`works {seed} are the same with flows as without`] = function()
		local played = same(works(seed), 240, function()
			return happens(seed, seed % 2 == 0)
		end, `works {seed}`)
		assert.truthy(mine(played) > 200, `only {mine(played)} turns were a flow's`)
	end
end

--#region what a Flow keeps

-- `events` by the tick before which each happens, and `always` before each. Those of `kind` have to have had a Flow for `least` turns in all.
local function kept(
	name: string,
	placed: { flows.Placed },
	ticks: number,
	events: { [number]: () -> () },
	kind: string,
	least: number,
	always: ((tick: number) -> ())?
)
	tests[name] = function()
		local turns = same(placed, ticks, function()
			return function(tick: number): number?
				if always ~= nil then
					always(tick)
				end
				if events[tick] ~= nil then
					events[tick]()
				end
				return nil
			end
		end, name).flows[kind] or 0
		assert.truthy(turns >= least, `{turns} turns with a Flow`)
	end
end

-- Each kind with what it needs all the time, and with somebody who takes what it makes.
do
	local placed: { flows.Placed } = { { "power-source", 5, 27 } }
	for i, name in MINE do
		local x, y = 7 + (i - 1) % 4 * 6, 3 + (i - 1) // 4 * 6
		table.insert(placed, { name, x, y })
		local beside = x + (SIZES[name] or 1) // 2 + 1
		table.insert(placed, { "item-void", beside, y })
		table.insert(placed, { "liquid-void", x, y + (SIZES[name] or 1) // 2 + 1 })
	end
	tests["each kind is in a list while it has what it needs"] = function()
		local played = same(placed, 300, function()
			return function(tick: number): number?
				if tick == 1 then
					powers(at(5, 27))
				end
				for _, build in Groups.build do
					if build.block.name == "landing-pad" then
						if tick == 1 then
							awaits(build, item("coal"))
							build.items:set(item("coal"), 100)
						end
						build.liquids:set(liquid("water"), build.block.liquidCapacity)
					elseif build.tile.x < ALONE and table.find(MINE, build.block.name) then
						feed(build, true)
					end
				end
				return nil
			end
		end, "each kind")
		for _, name in MINE do
			assert.truthy((played.flows[name] or 0) > 40, `{name}: {played.flows[name]} turns with a Flow`)
		end
	end
end

kept(
	"a drill has more ore or less, water or none, room or none, and power or none",
	{
		{ "power-source", 5, 27 },
		{ "laser-drill", 10, 10 },
		{ "item-void", 12, 10 },
		{ "blast-drill", 10, 15 },
		{ "container", 13, 15 },
	},
	420,
	{
		[1] = function()
			powers(at(5, 27))
		end,
		[60] = function()
			for x = 9, 11 do
				Vars.world:tile(x, 9):setFloor(Vars.content:block("stone"))
			end
			at(10, 10):onProximityUpdate()
		end,
		[90] = function()
			at(10, 10).liquids:set(liquid("water"), 3)
			at(10, 15).liquids:set(liquid("water"), 5)
		end,
		[150] = function()
			at(10, 10).liquids:set(liquid("cryofluid"), 3)
		end,
		[180] = function()
			at(12, 10).tile:remove()
			at(13, 15).items:set(item("sand"), 300)
		end,
		[290] = function()
			set("item-void", 12, 10)
			at(13, 15).items:clear()
		end,
		[330] = function()
			at(5, 27).tile:remove()
		end,
		[360] = function()
			set("power-source", 5, 27)
			powers(at(5, 27))
		end,
	},
	"blast-drill",
	200
)

kept(
	"a mixer has others to give to, is full, and lacks something",
	{
		{ "power-source", 5, 27 },
		{ "cryofluid-mixer", 10, 10 },
		{ "liquid-tank", 13, 10 },
		{ "bridge-conduit", 10, 12 },
		{ "bridge-conduit", 10, 15 },
		{ "liquid-void", 10, 16 },
		{ "bridge-conduit", 12, 15 },
	},
	420,
	{
		[1] = function()
			powers(at(5, 27))
			at(10, 12):configured(nil, at(10, 15):pos())
		end,
		[50] = function()
			at(13, 10).tile:remove()
		end,
		[80] = function()
			set("liquid-router", 12, 10)
			at(10, 15):configured(nil, at(12, 15):pos())
		end,
		[110] = function()
			at(10, 12):configured(nil, -1)
			at(10, 10).liquids:set(liquid("cryofluid"), 35.9)
		end,
		[160] = function()
			at(12, 10).liquids:clear()
			at(10, 10).items:clear()
		end,
		[200] = function()
			at(10, 10).liquids:set(liquid("water"), 0.2)
			at(12, 10).liquids:clear()
		end,
		[250] = function()
			set("liquid-void", 9, 9)
			set("liquid-void", 12, 11)
		end,
		[300] = function()
			at(12, 10):changeTeam(Team.crux)
			at(5, 27).tile:remove()
		end,
		[330] = function()
			set("power-source", 5, 27)
			powers(at(5, 27))
		end,
	},
	"cryofluid-mixer",
	150,
	function(tick: number)
		local mixer = Vars.world:build(10, 10)
		if tick % 40 == 0 and tick ~= 200 and mixer ~= nil then
			mixer.items:set(item("titanium"), 3)
			mixer.liquids:set(liquid("water"), 30)
		end
	end
)

-- A pad with enough water rests while more comes, but not once some is taken.
kept(
	"a landing pad's water rises, is short and is taken while nobody takes its items",
	{
		{ "landing-pad", 10, 10 },
		{ "container", 13, 10 },
		{ "liquid-source", 10, 13 },
		{ "landing-pad", 20, 10 },
		{ "item-void", 23, 10 },
	},
	460,
	{
		[1] = function()
			at(10, 13):configured(nil, liquid("water"))
			for _, x in { 10, 20 } do
				awaits(at(x, 10), item("coal"))
				at(x, 10).items:set(item("coal"), 90)
				at(x, 10).cooldown = 0.7
			end
			at(13, 10).items:set(item("coal"), 280)
			at(20, 10).liquids:set(liquid("water"), 5000)
		end,
		[130] = function()
			at(10, 13).tile:remove()
		end,
		[150] = function()
			at(10, 10).liquids:set(liquid("water"), 5)
		end,
		[190] = function()
			at(10, 10).liquids:set(liquid("water"), 3000)
			at(20, 10).items:set(item("coal"), 60)
			at(20, 10).items:set(item("sand"), 20)
		end,
		[230] = function()
			at(10, 10).liquids:remove(liquid("water"), 2999)
			at(20, 10).liquids:clear()
			at(20, 10).items:set(item("coal"), 60)
		end,
		[260] = function()
			at(13, 10).items:set(item("coal"), 250)
			awaits(at(20, 10), item("sand"))
		end,
		[300] = function()
			at(13, 10).items:clear()
		end,
	},
	"landing-pad",
	100
)

-- It is asked in the same update in which the last item goes whether it waits for the next landing.
kept(
	"a landing pad that has nothing left waits for a landing",
	{ { "landing-pad", 10, 10 }, { "item-void", 13, 10 }, { "landing-pad", 20, 10 }, { "item-void", 23, 10 } },
	420,
	{
		[1] = function()
			for i, x in { 10, 20 } do
				awaits(at(x, 10), item("coal"))
				at(x, 10).items:set(item("coal"), 20 + 7 * i)
			end
			at(20, 10):applyBoost(2.5, 400)
		end,
	},
	"landing-pad",
	40,
	function()
		at(10, 10).liquids:set(liquid("water"), 5000)
		at(20, 10).liquids:set(liquid("water"), 5000)
	end
)

-- The battery shows who took power, and when. The container has room for an item now and then, so that the drill is full and goes on giving.
kept(
	"a full drill takes no power, and shows when there is none",
	{ { "battery", 5, 27 }, { "laser-drill", 10, 10 }, { "container", 12, 10 } },
	500,
	{
		[1] = function()
			powers(at(5, 27))
			at(5, 27).power.status = 1
		end,
		-- it rests between two items until then, and what it takes is kept
		[130] = function()
			at(10, 10).items:set(item("sand"), 8)
			feed(at(10, 10), true)
			at(12, 10).items:set(item("sand"), 300)
		end,
		[230] = function()
			feed(at(10, 10), true)
		end,
		[262] = function()
			at(5, 27).power.status = 0
		end,
		[320] = function()
			at(5, 27).power.status = 1
		end,
		[450] = function()
			at(10, 10).items:set(item("sand"), 2)
		end,
	},
	"laser-drill",
	100,
	function(tick: number)
		if tick < 130 then
			at(12, 10).items:clear()
		elseif tick % 45 == 0 then
			at(12, 10).items:set(item("sand"), 299)
		end
	end
)

kept(
	"a press has too few of an item, or no room for what it makes",
	{ { "power-source", 5, 27 }, { "multi-press", 10, 10 }, { "spore-press", 15, 10 } },
	300,
	{
		[1] = function()
			powers(at(5, 27))
		end,
		[50] = function()
			at(10, 10).items:set(item("coal"), 1)
		end,
		[90] = function()
			feed(at(10, 10), true)
		end,
		[120] = function()
			at(10, 10).items:set(item("graphite"), at(10, 10).block.itemCapacity)
		end,
		[160] = function()
			at(10, 10).items:set(item("graphite"), 0)
			at(10, 10).items:set(item("titanium"), 0)
		end,
		[200] = function()
			feed(at(10, 10), true)
			feed(at(15, 10), true)
		end,
	},
	"multi-press",
	60,
	function(tick: number)
		if tick < 50 then
			feed(at(10, 10), true)
		end
	end
)

kept(
	"a team begins to cheat, and stops",
	{ { "power-source", 5, 27 }, { "laser-drill", 10, 10 }, { "item-void", 12, 10 }, { "cryofluid-mixer", 16, 10 } },
	260,
	{
		[1] = function()
			powers(at(5, 27))
			feed(at(16, 10), true)
		end,
		[70] = function()
			Vars.state.rules.teams:get(Team.sharded).cheat = true
		end,
		[150] = function()
			Vars.state.rules.teams:get(Team.sharded).cheat = false
		end,
	},
	"laser-drill",
	100,
	function(tick: number)
		if tick < 200 and tick % 30 == 0 then
			feed(at(10, 10), true)
		end
	end
)

local patched: () -> ()
-- As beside an overdrive dome, which boosts again as the last boost ends, a tick before or a tick after.
kept(
	"boosts that end and come again",
	{
		{ "power-source", 5, 27 },
		{ "blast-drill", 8, 6 },
		{ "item-void", 11, 6 },
		{ "cryofluid-mixer", 15, 6 },
		{ "liquid-void", 17, 6 },
		{ "differential-generator", 21, 6 },
		{ "landing-pad", 8, 13 },
		{ "item-void", 11, 13 },
	},
	360,
	{
		[1] = function()
			powers(at(5, 27))
			at(8, 13).items:set(item("coal"), 100)
			patched = flows.patch('{"block": {"landing-pad": {"canOverdrive": true}}}')
		end,
		[350] = function()
			patched()
		end,
		[300] = function()
			at(15, 6):applySlowdown(0.5, 20)
			at(21, 6):applySlowdown(0.5, 20)
		end,
	},
	"cryofluid-mixer",
	200,
	function(tick: number)
		for i, x in { 8, 15, 21, 8 } do
			local build = at(x, if i == 4 then 13 else 6)
			if tick % 30 == 0 then
				feed(build, true)
			end
			if tick % 60 == 0 and i == 4 then
				build.items:set(item("coal"), 100)
			end
			if tick < 240 and tick % 20 == i then
				build:applyBoost(1 + i / 2, 18.7 + tick // 20 % 4)
			end
		end
	end
)

kept(
	"a patch of the blocks reaches a Flow",
	{
		{ "power-source", 5, 27 },
		{ "blast-drill", 8, 6 },
		{ "item-void", 11, 6 },
		{ "cryofluid-mixer", 15, 6 },
		{ "liquid-void", 17, 6 },
		{ "differential-generator", 21, 6 },
	},
	260,
	{
		[1] = function()
			powers(at(5, 27))
		end,
		[60] = function()
			patched = flows.patch(
				'{"block": {"blast-drill": {"drillTime": 200, "itemCapacity": 3, "liquidBoostIntensity": 2}, '
					.. '"cryofluid-mixer": {"craftTime": 50, "liquidCapacity": 20, "outputLiquid": {"liquid": "cryofluid", "amount": 0.3}}, '
					.. '"differential-generator": {"itemDuration": 90, "warmupSpeed": 0.1}}}'
			)
		end,
		[160] = function()
			patched()
		end,
	},
	"cryofluid-mixer",
	120,
	function(tick: number)
		if tick % 30 == 0 then
			for _, x in { 8, 15, 21 } do
				feed(at(x, 6), true)
			end
		end
	end
)

tests["nothing of a world with flows is left once it is closed"] = function()
	Vars.headless = true
	local probe: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
	local blocks: { any } = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
	for i, name in { "blast-drill", "cryofluid-mixer", "differential-generator", "landing-pad" } do
		table.insert(blocks, { block = name, x = 6 * i, y = 6, team = "sharded" })
	end
	table.insert(blocks, { block = "power-source", x = 6, y = 20, team = "sharded" })
	table.insert(blocks, { block = "item-void", x = 24, y = 9, team = "sharded" })
	table.insert(blocks, { block = "liquid-void", x = 12, y = 8, team = "sharded" })
	local function run(looks: boolean)
		local world = Api.createWorld({
			map = {
				width = 40,
				height = 40,
				blocks = blocks,
				ground = { { x = 0, y = 0, x2 = 10, y2 = 10, floor = "sand-floor" } },
			} :: any,
			seed = 1,
		})
		powers(at(6, 20))
		for i = 1, 4 do
			feed(at(6 * i, 6), true)
		end
		at(24, 6).items:set(item("coal"), 90)
		-- each is asked in a tick of its own, so not all have one in the same
		for _ = 1, 40 do
			world:step()
			for _, build in Groups.build do
				if looks and build.pours then
					probe[build], probe[build.pours] = build.block.name, `the Flow of {build.block.name}`
				end
			end
		end
		world:close()
	end
	run(true)
	local found: { [string]: boolean } = {}
	for _, name in probe do
		found[name] = true
	end
	for _, name in { "blast-drill", "cryofluid-mixer", "differential-generator", "landing-pad" } do
		assert.truthy(found[name], `{name} had no Flow`)
	end
	-- one like it, so that what modules hold of the last world they saw is of this one
	Idle.on = false
	run(false)
	heap.collect()
	local left = {}
	for _, name in probe do
		table.insert(left, name)
	end
	assert.equal(table.concat(left, ", "), "")
end

--#endregion

return keep({ Idle, Mathf, Time, Vars }, tests)
