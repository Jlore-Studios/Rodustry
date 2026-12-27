--!strict
-- Rodustry: original file (GPL-3.0).
-- An unloader has its updates done from a list (UnloadFlow.luau), on a server. That list is never out of date: random stores, in which
-- buildings come, go, are replaced, set to an item, turned off, boosted, slowed, filled and emptied, have the same numbers in every
-- building after every tick as where each has its own update. Each thing that a Flow keeps has a test of its own besides.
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
local function give(x: number, y: number, name: string, amount: number)
	at(x, y).items:add(item(name), amount)
end

local ITEMS = { "copper", "sand", "coal", "silicon", "titanium", "phase-fabric", "scrap", "graphite" }
local KINDS = { "unloader", "unloader", "unloader", "container", "vault" }
local OTHERS = {
	"silicon-smelter",
	"graphite-press",
	"kiln",
	"conveyor",
	"titanium-conveyor",
	"plastanium-conveyor",
	"router",
	"distributor",
	"sorter",
	"inverted-sorter",
	"overflow-gate",
	"underflow-gate",
	"overflow-gate",
	"underflow-gate",
	"junction",
	"bridge-conveyor",
	"phase-conveyor",
	"duo",
	"mender",
	"mend-projector",
	"incinerator",
	"ground-factory",
	"combustion-generator",
	"duct-router",
	"copper-wall",
	"item-void",
	"item-source",
	"power-node",
}
-- Those larger than a tile. There is no content yet when the stores are drawn.
local SIZES: { [string]: number } = {
	container = 2,
	vault = 3,
	["silicon-smelter"] = 3,
	["graphite-press"] = 2,
	kiln = 2,
	distributor = 2,
	["mend-projector"] = 2,
	["ground-factory"] = 3,
}

-- Unloaders among whatever holds or takes items, close together, and what happens to them. All goes by `seed`.
local function stores(seed: number): { flows.Placed }
	local rand = Rand.new(seed)
	local placed: { flows.Placed } = {}
	local taken: { [number]: boolean } = {}
	local function put(name: string, x: number, y: number)
		local size = SIZES[name] or 1
		local low, under = x - (size - 1) // 2, y - (size - 1) // 2
		for i = low, low + size - 1 do
			for j = under, under + size - 1 do
				-- the core is in the corner
				if i < 5 or j < 1 or i > 28 or j > 28 or taken[i * 100 + j] or (i > 24 and j > 24) then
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
	-- around the core, too: a container there is part of it
	put("container", 23, 26)
	put("unloader", 22, 26)
	put("unloader", 26, 24)
	put("overflow-gate", 26, 23)
	for _ = 1, 260 do
		local name = if rand:chance(0.55)
			then KINDS[rand:randomInt(#KINDS - 1) + 1]
			else OTHERS[rand:randomInt(#OTHERS - 1) + 1]
		put(name, 5 + rand:randomInt(16), 3 + rand:randomInt(17))
	end
	return placed
end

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
	local function sets(build: any)
		local name = build.block.name
		if string.find(name, "sorter", 1, true) or name == "item-source" or name == "duct-router" then
			build:configured(nil, some())
		elseif name == "unloader" then
			build:configured(nil, if rand:chance(0.6) then nil else some())
		end
	end
	-- more seldom as it goes on, so that some of them come to rest
	return function(tick: number): number?
		if tick == 1 then
			local source = Vars.world:build(12, 27)
			for _, build in Groups.build do
				if build.block.hasPower and build ~= source and build.block.consPower ~= nil then
					source:configured(nil, build:pos())
				end
				sets(build)
				if build.block.itemCapacity >= 100 and build.block.name ~= "core-shard" then
					for _ = 1, 3 do
						build.items:set(some(), rand:randomInt(60))
					end
				end
			end
		end
		if tick < 4 then
			for _ = 1, 60 do
				local from = any_()
				if from.linkValid ~= nil then
					for _ = 1, 40 do
						local to = any_()
						if from.block:linkValid(from.tile, to.tile) then
							from:configured(nil, to:pos())
							break
						end
					end
				end
			end
		end
		if tick > 10 and tick % (if tick < 160 then 1 else 7) == 0 then
			local build, what = any_(), rand:randomInt(16)
			for _ = 1, 3 do
				if build.block.name ~= "unloader" then
					build = any_()
				end
			end
			local x, y = build.tile.x, build.tile.y
			if build.block.name == "core-shard" then
				what = 7
			end
			if what == 0 then
				build.tile:remove()
			elseif what == 1 or what == 13 then
				-- in place of this one, or somewhere
				local name = if rand:chance(0.6)
					then KINDS[rand:randomInt(#KINDS - 1) + 1]
					else OTHERS[rand:randomInt(#OTHERS - 1) + 1]
				if (SIZES[name] or 1) ~= build.block.size then
					x, y = 6 + rand:randomInt(14), 4 + rand:randomInt(15)
				end
				set(name, x, y, rand:randomInt(3))
				sets(at(x, y))
			elseif what == 2 then
				build:changeTeam(if build.team == Team.crux then Team.sharded else Team.crux)
			elseif what == 3 then
				build:control(LAccess.enabled, rand:randomInt(1), 0, 0, 0)
			elseif what == 4 or what == 5 then
				build:applyBoost(1 + rand:randomInt(3) / 2, 3 + rand:random(40))
			elseif what == 6 then
				build:applySlowdown(0.5, 3 + rand:random(20))
			elseif (what == 7 or what == 14) and build.items then
				build.items:set(some(), rand:randomInt(12))
			elseif what == 8 and build.items then
				build.items:clear()
			elseif what == 9 then
				sets(build)
			elseif what == 10 and build.items then
				local one = some()
				if build:acceptItem(build, one) then
					build:handleItem(build, one)
				end
			elseif what == 11 and build.items then
				build:removeStack(some(), 1 + rand:randomInt(5))
			elseif what == 12 then
				Vars.state.rules.allowCoreUnloaders = rand:chance(0.5)
			elseif what == 15 then
				-- one beside the core, so that it goes in or out of it
				if Vars.world:build(23, 26) then
					Vars.world:build(23, 26).tile:remove()
				else
					set("container", 23, 26)
				end
			elseif what == 16 then
				-- more room or less, all around
				for _, other in build.proximity do
					if other.items then
						other.items:set(some(), rand:randomInt(3))
					end
				end
			end
		end
		return if uneven then 1 + rand:randomInt(3) else nil
	end
end

local tests: { [string]: () -> () } = {}
for seed = 1, 6 do
	tests[`stores {seed} are the same with flows as without`] = function()
		local turns = flows.same(stores(seed), 240, function()
			return happens(seed, seed % 2 == 0)
		end, `stores {seed}`).flows.unloader or 0
		assert.truthy(turns > 1000, `only {turns} turns were a flow's`)
	end
end

--#region what a Flow keeps

-- `events` by the tick before which each happens. Unloaders have to have had a Flow for `least` turns in all.
local function kept(
	name: string,
	placed: { flows.Placed },
	ticks: number,
	events: { [number]: () -> () },
	least: number,
	always: (() -> ())?
)
	tests[name] = function()
		local turns = flows.same(placed, ticks, function()
			return function(tick: number): number?
				if always ~= nil then
					always()
				end
				if events[tick] ~= nil then
					events[tick]()
				end
				return nil
			end
		end, name).flows.unloader or 0
		assert.truthy(turns >= least, `{turns} turns with a Flow`)
	end
end

local function fill(x: number, y: number, amount: number)
	for _, name in ITEMS do
		at(x, y).items:set(item(name), amount)
	end
end

kept(
	"whom it trades with is asked again when a neighbor goes, comes, is another or has another team",
	{ { "container", 10, 10 }, { "unloader", 12, 10 }, { "silicon-smelter", 14, 10 }, { "conveyor", 12, 11, 1 } },
	260,
	{
		[1] = function()
			fill(10, 10, 200)
		end,
		[40] = function()
			at(12, 11).tile:remove()
		end,
		[70] = function()
			set("conveyor", 12, 11, 1)
		end,
		[100] = function()
			at(14, 10):changeTeam(Team.crux)
		end,
		[130] = function()
			set("incinerator", 12, 11)
		end,
		[160] = function()
			at(14, 10):changeTeam(Team.sharded)
		end,
		[200] = function()
			at(10, 10).tile:remove()
		end,
		[220] = function()
			set("vault", 10, 10)
			fill(10, 10, 5)
		end,
	},
	120,
	function()
		local smelter = Vars.world:build(14, 10)
		if smelter then
			smelter.items:clear()
		end
	end
)

kept(
	"a container goes in and out of the core, and the core may be emptied or not",
	{
		{ "container", 23, 26 },
		{ "unloader", 22, 26 },
		{ "router", 21, 26 },
		{ "unloader", 26, 24 },
		{ "conveyor", 26, 23, 3 },
	},
	300,
	{
		[1] = function()
			fill(26, 26, 300)
		end,
		[50] = function()
			Vars.state.rules.allowCoreUnloaders = false
		end,
		[90] = function()
			Vars.state.rules.allowCoreUnloaders = true
		end,
		[140] = function()
			-- it is one of its own then
			at(23, 26).tile:remove()
			set("container", 23, 28)
		end,
		[160] = function()
			set("container", 23, 26)
		end,
		[200] = function()
			at(26, 26):changeTeam(Team.crux)
		end,
		[240] = function()
			at(26, 26):changeTeam(Team.sharded)
		end,
	},
	100,
	function()
		at(21, 26).items:clear()
	end
)

-- A gate says for those behind it what it ever takes, and those change without the unloader's neighbors changing.
kept(
	"who is behind a gate is asked again when one of them changes",
	{
		{ "container", 10, 10 },
		{ "unloader", 12, 10 },
		{ "overflow-gate", 13, 10 },
		{ "duo", 14, 10 },
		{ "container", 10, 15 },
		{ "unloader", 12, 15 },
		{ "underflow-gate", 13, 15 },
		{ "graphite-press", 14, 15 },
	},
	330,
	{
		[1] = function()
			fill(10, 10, 250)
			fill(10, 15, 250)
		end,
		[60] = function()
			-- takes coal, which the turret never does
			set("graphite-press", 14, 10)
		end,
		[100] = function()
			set("conveyor", 13, 11, 1)
			set("incinerator", 13, 14)
		end,
		[140] = function()
			at(13, 11).tile:remove()
			at(14, 15):changeTeam(Team.crux)
		end,
		[190] = function()
			set("silicon-smelter", 15, 10)
			set("mender", 13, 16)
		end,
		[250] = function()
			at(13, 10):control(LAccess.enabled, 0, 0, 0, 0)
			at(14, 15):changeTeam(Team.sharded)
		end,
	},
	150,
	function()
		for _, build in Groups.build do
			if build.tile.x >= 13 and build.tile.x < 17 and build.items and build.items:total() > 6 then
				build.items:clear()
			end
		end
	end
)

kept(
	"it is set to an item and to none, and what beside it is set to another",
	{
		{ "container", 10, 10 },
		{ "unloader", 12, 10 },
		{ "ground-factory", 14, 10 },
		{ "sorter", 12, 11 },
		{ "conveyor", 12, 12, 1 },
	},
	300,
	{
		[1] = function()
			fill(10, 10, 250)
			at(12, 11):configured(nil, item("coal"))
		end,
		[50] = function()
			at(12, 10):configured(nil, item("silicon"))
		end,
		[70] = function()
			at(14, 10):configured(nil, 0)
		end,
		[110] = function()
			at(12, 11):configured(nil, item("silicon"))
		end,
		[150] = function()
			at(14, 10):configured(nil, 1)
			at(12, 10):configured(nil, nil)
		end,
		[200] = function()
			at(12, 11):configured(nil, item("scrap"))
			at(14, 10):configured(nil, -1)
		end,
	},
	150,
	function()
		at(14, 10).items:clear()
	end
)

-- It rests without anything to move, and goes on with the list that it had once there is: at the time scale that it has by then.
kept(
	"one that rested goes on when items come or there is room",
	{
		{ "container", 10, 10 },
		{ "unloader", 12, 10 },
		{ "silicon-smelter", 14, 10 },
		{ "vault", 10, 15 },
		{ "unloader", 12, 15 },
		{ "kiln", 13, 15 },
	},
	520,
	{
		[60] = function()
			give(10, 10, "coal", 3)
		end,
		[90] = function()
			at(12, 10):applyBoost(2.5, 30)
		end,
		[111] = function()
			give(10, 10, "sand", 9)
		end,
		[150] = function()
			fill(10, 15, 100)
		end,
		[200] = function()
			at(12, 15):applyBoost(1.5, 61)
		end,
		[240] = function()
			at(13, 15).items:clear()
		end,
		[258] = function()
			at(13, 15).items:clear()
			at(12, 15):applyBoost(1.5, 61)
		end,
		[330] = function()
			at(12, 15):applySlowdown(0.5, 80)
		end,
		[345] = function()
			at(13, 15).items:clear()
			give(10, 10, "coal", 20)
		end,
		[400] = function()
			at(12, 15):control(LAccess.enabled, 0, 0, 0, 0)
			at(13, 15).items:clear()
		end,
		[430] = function()
			at(12, 15):control(LAccess.enabled, 1, 0, 0, 0)
		end,
		[480] = function()
			give(10, 10, "sand", 20)
		end,
	},
	40
)

-- As beside an overdrive dome, which boosts again as the last boost ends, a tick before or a tick after.
local ticked = 0
kept(
	"a boost that ends and comes again",
	{
		{ "container", 10, 10 },
		{ "unloader", 12, 10 },
		{ "incinerator", 13, 10 },
		{ "conveyor", 12, 11, 1 },
		{ "unloader", 12, 9 },
		{ "router", 13, 9 },
	},
	400,
	{
		[1] = function()
			ticked = 0
			fill(10, 10, 300)
		end,
		[250] = function()
			at(12, 10):applySlowdown(0.5, 20)
		end,
		[301] = function()
			-- its list goes in the same tick as its boost
			at(12, 9):applyBoost(2.25, 10)
		end,
		[310] = function()
			set("conveyor", 11, 9, 2)
		end,
		[311] = function()
			at(12, 11).tile:remove()
		end,
	},
	500,
	function()
		ticked += 1
		at(13, 9).items:clear()
		if ticked < 240 and ticked % 20 == 0 then
			at(12, 10):applyBoost(2.5, 19 + ticked // 20 % 4)
			at(12, 9):applyBoost(1.5, 19.7 + ticked // 20 % 3)
		end
	end
)

-- The core comes to a container that is there, and goes: the unloader on the container's far side has the same neighbors all along.
kept(
	"a container's items are the core's once it joins one",
	{
		{ "container", 11, 10 },
		{ "unloader", 13, 10 },
		{ "item-void", 14, 10 },
		{ "container", 11, 16 },
		{ "unloader", 13, 16 },
		{ "item-void", 14, 16 },
	},
	240,
	{
		[1] = function()
			Vars.state.rules.canGameOver = false
			Vars.state.rules.cleanupDeadTeams = false
			fill(11, 10, 200)
			fill(11, 16, 200)
		end,
		[40] = function()
			set("core-shard", 9, 10)
		end,
		[90] = function()
			at(9, 10).items:clear()
			give(9, 10, "sand", 30)
		end,
		[130] = function()
			at(9, 10).tile:remove()
			set("core-shard", 9, 16)
		end,
		[170] = function()
			Vars.state.rules.allowCoreUnloaders = false
		end,
		[200] = function()
			at(9, 16).tile:remove()
		end,
	},
	150
)

-- What a belt holds isn't in its items while BeltFlow has it. This one is never as empty as the smelter, which gets all.
kept(
	"a belt that runs by, and holds some",
	{
		{ "container", 10, 10 },
		{ "unloader", 12, 10 },
		{ "silicon-smelter", 14, 10 },
		{ "item-source", 8, 12 },
		{ "conveyor", 9, 12, 0 },
		{ "conveyor", 10, 12, 0 },
		{ "conveyor", 11, 12, 0 },
		{ "titanium-conveyor", 12, 12, 3 },
		{ "titanium-conveyor", 12, 11, 0 },
		{ "titanium-conveyor", 13, 11, 1 },
		{ "titanium-conveyor", 13, 12, 1 },
		{ "item-void", 13, 13 },
	},
	300,
	{
		[1] = function()
			fill(10, 10, 300)
			at(8, 12):configured(nil, item("coal"))
			at(12, 10):configured(nil, item("coal"))
		end,
	},
	200,
	function()
		at(14, 10).items:clear()
	end
)

local patched: () -> ()
kept(
	"a patch of the blocks reaches a Flow",
	{
		{ "container", 10, 10 },
		{ "unloader", 12, 10 },
		{ "container", 14, 10 },
		{ "unloader", 12, 11 },
		{ "router", 12, 12 },
	},
	200,
	{
		[1] = function()
			fill(10, 10, 100)
		end,
		[40] = function()
			patched = flows.patch(
				'{"block": {"container": {"itemCapacity": 90}, "unloader": {"speed": 3}, "router": {"itemCapacity": 2}}}'
			)
		end,
		[140] = function()
			patched()
		end,
	},
	100,
	function()
		at(12, 12).items:clear()
	end
)

tests["nothing of a world with flows is left once it is closed"] = function()
	Vars.headless = true
	local probe: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
	local function run(looks: boolean)
		local world = Api.createWorld({
			map = {
				width = 40,
				height = 40,
				blocks = {
					{ block = "core-shard", x = 30, y = 30, team = "sharded" },
					{ block = "unloader", x = 30, y = 28, team = "sharded" },
					{ block = "underflow-gate", x = 30, y = 27, team = "sharded" },
					{ block = "incinerator", x = 30, y = 26, team = "sharded" },
					{ block = "incinerator", x = 31, y = 28, team = "sharded" },
					-- one that rests, with the list it had
					{ block = "container", x = 10, y = 10, team = "sharded" },
					{ block = "unloader", x = 12, y = 10, team = "sharded" },
					{ block = "duo", x = 13, y = 10, team = "sharded" },
				},
			} :: any,
			seed = 1,
		})
		give(30, 30, "copper", 500)
		give(10, 10, "copper", 5)
		world:step(90)
		if looks then
			local idle = Groups.build.idle
			for _, build in Groups.build do
				local place = build.index__build + 1
				local flow = idle.pours[place] or idle.pauses[place]
				if flow then
					probe[build], probe[flow] = build.block.name, if build.pours then "a Flow" else "a rest"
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
	assert.truthy(found["a Flow"] and found["a rest"], "none had a Flow, or none rested")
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
