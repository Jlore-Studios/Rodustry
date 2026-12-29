--!strict
-- Rodustry: original file (GPL-3.0).
-- A building that only passes liquid on has its flow done from a list (LiquidFlow.luau), on a server. That list is never out of date: random
-- waterworks, in which buildings come, go, are replaced, linked, turned off, boosted, slowed, drained and mixed, have the same numbers in
-- every building after every tick as where each has its own update. Each thing that a Flow keeps has a test of its own besides.
local assert = require("../../../../assert")
local heap = require("../../../../../tools/memory/heap")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local DataPatcher: any = require("../../../../../src/core/mod/DataPatcher")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Mathf: any = require("../../../../../src/core/arc/math/Mathf")
local Num = require("../../../../../src/core/java/Num")
local PatchAsset: any = require("../../../../../src/core/mod/data/PatchAsset")
local Rand: any = require("../../../../../src/core/arc/math/Rand")
local Seq: any = require("../../../../../src/core/arc/struct/Seq")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")

local f32 = Num.f32

-- Everything of a building that upstream has too, and that is a number or yes or no.
local OWN: { [any]: boolean } = {
	id = true,
	index__build = true,
	countedIn = true,
	linksAt = true,
	pours = true,
	near = true,
	flow = true,
	watch = true,
	watchKinds = true,
	followers = true,
	-- what a turret keeps of its rest, and its target of that (AimRest, Marks)
	follows = true,
	mark = true,
	onto = true,
}
local function numbers(build: any): string
	Idle.settled(build)
	local out = {}
	local function read(from: any, path: string)
		for key, value in from do
			if (type(value) == "number" or type(value) == "boolean") and not OWN[key] then
				table.insert(out, `{path}{key}={value}`)
			end
		end
	end
	read(build, "")
	read(build.timerField.times, "timer ")
	for _, name in { "items", "liquids", "power" } do
		local module = build[name]
		if module then
			read(module, name .. " ")
			if type(module[name]) == "table" then
				read(module[name], name .. " ")
			end
		end
	end
	if build.liquids then
		table.insert(out, build.liquids:current().name)
	end
	table.sort(out)
	return table.concat(out, "; ")
end

local function at(x: number, y: number): any
	local build = Vars.world:build(x, y)
	assert.truthy(build, `nothing stands at {x}, {y}`)
	return build
end
local function set(name: string, x: number, y: number, rotation: number?, team: any?)
	Vars.world:tile(x, y):setNet(Vars.content:block(name), team or Team.sharded, rotation or 0)
end
local function liquid(name: string): any
	return Vars.content:liquid(name)
end

-- A patch as a world has it while it runs. It gives what takes it back.
local function patch(text: string): () -> ()
	local patcher, asset = DataPatcher.new(), PatchAsset.new(text)
	patcher:apply(Seq.with(asset), Seq.new(), false)
	assert.equal(asset.warnings.size, 0, asset.warnings:toString())
	return function()
		patcher:unapply(false)
	end
end

type Placed = { any }
type Played = {
	-- After each tick a line of each building, and the world's hash after the last one.
	lines: { { string } },
	-- After each tick what those who settle nobody read.
	raw: { string },
	hash: string,
	-- By kind: how often a building had a Flow after a tick.
	flows: { [string]: number },
}

-- Where those that touch nothing begin.
local ALONE = 30

-- `does` has its turn before each tick. Nobody reads a building in between if `quiet`.
local function play(
	flowing: boolean,
	placed: { Placed },
	ticks: number,
	does: ((tick: number) -> number?)?,
	quiet: boolean?
): Played
	Vars.headless = true
	Idle.on = flowing
	local blocks: { any } = { { block = "core-shard", x = 44, y = 44, team = "sharded" } }
	for _, one in placed do
		table.insert(blocks, { block = one[1], x = one[2], y = one[3], team = "sharded", rotation = one[4] })
	end
	-- The net under a forgotten wake (Idle's tidy) asks one in each tick again, however few there are. With so many that are empty and touch
	-- nothing, something stale stays so for as long as in a large base.
	for i = 0, 139 do
		table.insert(blocks, { block = "liquid-router", x = 30 + i % 10 * 2, y = 1 + i // 10 * 2, team = "sharded" })
	end
	local world = Api.createWorld({
		map = {
			width = 50,
			height = 50,
			blocks = blocks,
			ground = { { x = 0, y = 0, x2 = 9, y2 = 49, floor = "deep-water" } },
		} :: any,
		mode = "sandbox",
		seed = 7,
	})
	local out: Played = { lines = {}, raw = {}, hash = "", flows = {} }
	local ok, err = pcall(function()
		for tick = 1, ticks do
			local delta = if does ~= nil then does(tick) else nil
			if delta ~= nil then
				world:step(1, delta)
			else
				world:step()
			end
			local line, raw = {}, {}
			for _, build in Groups.build do
				if build.pours then
					out.flows[build.block.name] = (out.flows[build.block.name] or 0) + 1
				end
				if build.tile.x < ALONE then
					table.insert(
						raw,
						`{build.block.name} {build.tile.x}, {build.tile.y}: {build.efficiency} {build.optionalEfficiency} {build:status().name}`
					)
				end
				if (not quiet or tick == ticks) and build.tile.x < ALONE then
					table.insert(line, `{build.block.name} {build.tile.x}, {build.tile.y}: {numbers(build)}`)
				end
			end
			table.insert(
				line,
				`random {Mathf.rand.seed0hi} {Mathf.rand.seed0lo} {Mathf.rand.seed1hi} {Mathf.rand.seed1lo}`
			)
			out.lines[tick], out.raw[tick] = line, table.concat(raw, "\n")
		end
		out.hash = world:hash()
	end)
	world:close()
	assert.truthy(ok, err)
	return out
end

-- The same with and without. It gives the one with.
local function same(placed: { Placed }, ticks: number, does: (() -> (tick: number) -> number?)?, name: string?): Played
	local function run(flowing: boolean, quiet: boolean): Played
		return play(flowing, placed, ticks, if does ~= nil then does() else nil, quiet)
	end
	local plain, flows, unread = run(false, false), run(true, false), run(true, true)
	for tick, lines in plain.lines do
		for i, line in lines do
			if flows.lines[tick][i] ~= line then
				local told, wrong = string.split(flows.lines[tick][i], "; "), {}
				for word, wanted in string.split(line, "; ") do
					if told[word] ~= wanted then
						table.insert(wrong, `{told[word]} for {wanted}`)
					end
				end
				error(`{name or ""} tick {tick}, {string.split(line, ":")[1]}: {table.concat(wrong, ", ")}`)
			end
		end
	end
	for tick, raw in plain.raw do
		assert.equal(unread.raw[tick], raw, `{name or ""} tick {tick}, efficiency`)
	end
	assert.equal(flows.hash, plain.hash, name)
	assert.equal(unread.hash, plain.hash, `{name or ""} with nobody reading`)
	for i, line in plain.lines[ticks] do
		assert.equal(unread.lines[ticks][i], line, `{name or ""} with nobody reading`)
	end
	return flows
end

local KINDS = {
	"mechanical-pump",
	"rotary-pump",
	"water-extractor",
	"liquid-router",
	"liquid-container",
	"liquid-tank",
	"bridge-conduit",
	"phase-conduit",
}

-- A net of pumps, extractors, bridges and whatever takes liquid, close together, and what happens to it. All goes by `seed`.
local OTHERS = {
	"liquid-junction",
	"liquid-junction",
	"conduit",
	"pulse-conduit",
	"wave",
	"copper-wall",
	"cryofluid-mixer",
	"liquid-void",
	"liquid-source",
	"power-node",
	"steam-generator",
	"cultivator",
}
-- Those larger than a tile. There is no content yet when the waterworks are drawn.
local SIZES: { [string]: number } = {
	["rotary-pump"] = 2,
	["water-extractor"] = 2,
	["liquid-container"] = 2,
	["liquid-tank"] = 3,
	wave = 2,
	["cryofluid-mixer"] = 2,
	["steam-generator"] = 2,
	cultivator = 2,
}
local function waterworks(seed: number): { Placed }
	local rand = Rand.new(seed)
	local placed: { Placed } = {}
	local taken: { [number]: boolean } = {}
	local function put(name: string, x: number, y: number, size: number, rotation: number?): boolean
		local low = x - (size - 1) // 2
		local under = y - (size - 1) // 2
		for i = low, low + size - 1 do
			for j = under, under + size - 1 do
				if i < 1 or j < 1 or taken[i * 100 + j] then
					return false
				end
			end
		end
		for i = low, low + size - 1 do
			for j = under, under + size - 1 do
				taken[i * 100 + j] = true
			end
		end
		table.insert(placed, { name, x, y, rotation or 0 })
		return true
	end
	put("battery-large", 25, 25, 3)
	put("power-source", 25, 28, 1)
	for _ = 1, 90 do
		local name = if rand:chance(0.72)
			then KINDS[rand:randomInt(#KINDS - 1) + 1]
			else OTHERS[rand:randomInt(#OTHERS - 1) + 1]
		local size = SIZES[name] or 1
		local x = if string.find(name, "pump", 1, true) then 5 + rand:randomInt(4) else 9 + rand:randomInt(13)
		put(name, x, 3 + rand:randomInt(20), size, rand:randomInt(3))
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
	-- more seldom as it goes on, so that some of them come to rest
	return function(tick: number): number?
		if tick == 1 then
			local source = Vars.world:build(25, 28)
			for _, build in Groups.build do
				if build.block.hasPower and build ~= source and build.block.consPower ~= nil then
					source:configured(nil, build:pos())
				end
				if build.liquids and rand:chance(0.7) then
					local much = f32(build.block.liquidCapacity * rand:random(1))
					build.liquids:add(liquid(if rand:chance(0.93) then "water" else "oil"), much)
				end
			end
		end
		if tick < 4 or tick % 6 == 0 then
			-- links of bridges, mostly to one in reach
			for _ = 1, if tick < 4 then 60 else 1 do
				local from = any_()
				if from.linkValid ~= nil then
					local to = any_()
					for _ = 1, 40 do
						if from.block:linkValid(from.tile, to.tile) then
							break
						end
						to = any_()
					end
					from:configured(nil, if rand:chance(0.1) then -1 else to:pos())
				end
			end
		end
		if tick > 10 and tick % (if tick < 160 then 1 else 7) == 0 then
			local build, what = any_(), rand:randomInt(14)
			for _ = 1, 5 do
				if not build.liquids then
					build = any_()
				end
			end
			local x, y = build.tile.x, build.tile.y
			if build.block.name == "core-shard" then
				what = -1
			end
			if what == 0 then
				build.tile:remove()
			elseif what == 1 or what == 13 then
				-- in place of this one, or somewhere
				local name = if rand:chance(0.7)
					then KINDS[rand:randomInt(#KINDS - 1) + 1]
					else OTHERS[rand:randomInt(#OTHERS - 1) + 1]
				if (SIZES[name] or 1) ~= build.block.size then
					x, y = 5 + rand:randomInt(17), 3 + rand:randomInt(20)
				end
				set(name, x, y, rand:randomInt(3))
				if rand:chance(0.6) and at(x, y).liquids then
					at(x, y).liquids:add(liquid("water"), rand:random(10))
				end
			elseif what == 2 then
				build:changeTeam(if build.team == Team.crux then Team.sharded else Team.crux)
			elseif what == 3 then
				build:control(LAccess.enabled, rand:randomInt(1), 0, 0, 0)
			elseif what == 4 or what == 5 then
				build:applyBoost(1 + rand:randomInt(3) / 2, 3 + rand:random(40))
			elseif what == 6 then
				build:applySlowdown(0.5, 3 + rand:random(20))
			elseif what == 7 and build.liquids then
				local held = build.liquids:current()
				build.liquids:remove(held, f32(build.liquids:get(held) * rand:random(1)))
			elseif what == 8 and build.liquids then
				build.liquids:reset(liquid(if rand:chance(0.7) then "water" else "slag"), rand:random(20))
			elseif what == 9 then
				-- the power goes, or comes back
				local source = Vars.world:build(25, 28)
				source:control(LAccess.enabled, rand:randomInt(1), 0, 0, 0)
			elseif what == 10 then
				Vars.world:build(25, 25).power.status = rand:random(1)
			elseif what == 11 and build.liquids then
				build:handleLiquid(build, liquid("water"), rand:random(1))
			elseif what == 12 then
				build:damage(1)
			end
		end
		return if uneven then 1 + rand:randomInt(3) else nil
	end
end

local tests: { [string]: () -> () } = {}
for seed = 1, 6 do
	tests[`waterworks {seed} are the same with flows as without`] = function()
		local flows = same(waterworks(seed), 240, function()
			return happens(seed, seed % 2 == 0)
		end, `waterworks {seed}`).flows
		local all = 0
		for _, count in flows do
			all += count
		end
		assert.truthy(all > 1500, `only {all} turns were a flow's`)
	end
end

--#region what a Flow keeps

-- `events` by the tick before which each happens. Each of `kinds` has to have had a Flow for so many turns.
local function kept(
	name: string,
	placed: { Placed },
	ticks: number,
	events: { [number]: () -> () },
	kinds: { [string]: number },
	always: (() -> ())?
)
	tests[name] = function()
		local flows = same(placed, ticks, function()
			return function(tick: number): number?
				if always ~= nil then
					always()
				end
				if events[tick] ~= nil then
					events[tick]()
				end
				return nil
			end
		end, name).flows
		for kind, least in kinds do
			assert.truthy((flows[kind] or 0) >= least, `{kind}: {flows[kind] or 0} turns with a Flow`)
		end
	end
end

local function give(x: number, y: number, amount: number, what: string?)
	at(x, y).liquids:add(liquid(what or "water"), amount)
end
local function take(x: number, y: number, amount: number)
	at(x, y).liquids:remove(at(x, y).liquids:current(), amount)
end

kept(
	"whom it gives to is asked again when a neighbor goes, comes, is another or has another team",
	{
		{ "mechanical-pump", 5, 5 },
		{ "liquid-router", 6, 5 },
		{ "liquid-router", 5, 6 },
		{ "liquid-tank", 8, 5 },
	},
	200,
	{
		[40] = function()
			at(5, 6).tile:remove()
		end,
		[70] = function()
			set("liquid-router", 5, 6)
		end,
		[100] = function()
			at(8, 5):changeTeam(Team.crux)
		end,
		[130] = function()
			set("copper-wall", 5, 6)
		end,
		[160] = function()
			at(8, 5):changeTeam(Team.sharded)
		end,
	},
	{ ["mechanical-pump"] = 100, ["liquid-router"] = 100 }
)

-- A router beside a bridge, whose links say from which side it accepts. That router isn't at either end of them.
kept(
	"whether a bridge accepts is asked again when a link changes",
	{
		{ "liquid-tank", 12, 10 },
		{ "liquid-router", 14, 10 },
		{ "rotary-pump", 7, 20 },
		{ "bridge-conduit", 15, 10 },
		{ "bridge-conduit", 18, 10 },
		{ "bridge-conduit", 15, 13 },
		{ "bridge-conduit", 6, 20 },
		{ "bridge-conduit", 3, 20 },
		{ "bridge-conduit", 6, 17 },
		{ "power-source", 9, 25 },
	},
	260,
	{
		[1] = function()
			at(9, 25):configured(nil, at(7, 20):pos())
			give(12, 10, 1000)
			at(15, 10):configured(nil, at(18, 10):pos())
			at(6, 20):configured(nil, at(3, 20):pos())
		end,
		[60] = function()
			-- now it is the end of a line that comes from there, and gives back
			at(15, 10):configured(nil, -1)
			at(6, 20):configured(nil, -1)
		end,
		[90] = function()
			at(15, 13):configured(nil, at(15, 10):pos())
			at(6, 17):configured(nil, at(6, 20):pos())
		end,
		[150] = function()
			at(15, 10):configured(nil, at(18, 10):pos())
			at(6, 20):configured(nil, at(3, 20):pos())
		end,
		[200] = function()
			at(15, 10):control(LAccess.enabled, 0, 0, 0, 0)
			at(6, 20):control(LAccess.enabled, 0, 0, 0, 0)
		end,
		[215] = function()
			at(18, 10).tile:remove()
		end,
	},
	{ ["liquid-router"] = 100, ["rotary-pump"] = 60, ["bridge-conduit"] = 100 },
	function()
		if Vars.world:build(18, 10) then
			take(18, 10, 1)
		end
		take(3, 20, 1)
	end
)

kept(
	"who is behind a junction is asked again when one of them changes",
	{
		{ "liquid-tank", 12, 10 },
		{ "liquid-junction", 14, 10 },
		{ "liquid-junction", 15, 10 },
		{ "liquid-junction", 16, 10 },
		{ "liquid-tank", 18, 10 },
		{ "liquid-tank", 12, 20 },
		{ "liquid-junction", 14, 20 },
		{ "liquid-junction", 15, 20 },
		{ "liquid-router", 16, 20 },
	},
	330,
	{
		[1] = function()
			give(12, 10, 1200)
			give(12, 20, 1200)
		end,
		[40] = function()
			at(18, 10).tile:remove()
		end,
		[60] = function()
			set("liquid-container", 17, 10)
		end,
		[90] = function()
			at(15, 10).tile:remove()
		end,
		[120] = function()
			set("liquid-junction", 15, 10)
		end,
		[150] = function()
			at(17, 10):changeTeam(Team.crux)
		end,
		[170] = function()
			at(17, 10):changeTeam(Team.sharded)
			at(15, 20):control(LAccess.enabled, 0, 0, 0, 0)
		end,
		[200] = function()
			at(15, 20):control(LAccess.enabled, 1, 0, 0, 0)
		end,
		[230] = function()
			set("liquid-router", 15, 10)
		end,
		[260] = function()
			at(16, 20):changeTeam(Team.crux)
		end,
	},
	{ ["liquid-tank"] = 200 },
	function()
		if Vars.world:build(16, 20) then
			take(16, 20, 3)
		end
		if Vars.world:build(17, 10) then
			take(17, 10, 3)
		end
	end
)

-- Another liquid comes into one that has a Flow, by a hand, a source or a save.
kept(
	"a Flow is of the liquid that is there",
	{
		{ "mechanical-pump", 5, 5 },
		{ "liquid-tank", 7, 5 },
		{ "bridge-conduit", 12, 10 },
		{ "bridge-conduit", 15, 10 },
		{ "liquid-tank", 17, 10 },
		{ "liquid-router", 12, 20 },
		{ "liquid-tank", 14, 20 },
		{ "bridge-conduit", 12, 40 },
		{ "liquid-router", 13, 40 },
		{ "bridge-conduit", 12, 30 },
		{ "bridge-conduit", 15, 30 },
		{ "liquid-tank", 17, 30 },
	},
	200,
	{
		[1] = function()
			at(12, 10):configured(nil, at(15, 10):pos())
			at(12, 30):configured(nil, at(15, 30):pos())
			give(12, 10, 10)
			give(12, 20, 10)
			give(12, 30, 10)
			give(12, 40, 10)
		end,
		[41] = function()
			at(5, 5).liquids:reset(liquid("oil"), 3)
			at(12, 10).liquids:reset(liquid("oil"), 10)
			at(12, 20).liquids:reset(liquid("oil"), 10)
			at(12, 40).liquids:reset(liquid("oil"), 10)
			at(13, 40).liquids:reset(liquid("water"), 0)
			-- what it leads to has another one
			at(15, 30).liquids:reset(liquid("oil"), 4)
			at(12, 30).liquids:reset(liquid("water"), 9)
		end,
		[81] = function()
			at(15, 30).liquids:reset(liquid("slag"), 4)
			at(12, 30).liquids:reset(liquid("water"), 9)
			at(12, 10).liquids:reset(liquid("water"), 10)
		end,
	},
	{ ["mechanical-pump"] = 40, ["bridge-conduit"] = 60, ["liquid-router"] = 20 }
)

-- One that is slowed down gets no Flow, and rests soon. The others are still for a while, and have one yet.
kept(
	"who rests is told of what flows in a Flow",
	{
		{ "liquid-router", 12, 10 },
		{ "liquid-router", 13, 10 },
		{ "liquid-container", 14, 10 },
		{ "liquid-router", 12, 20 },
		{ "liquid-router", 13, 20 },
		{ "liquid-router", 14, 20 },
		{ "liquid-router", 15, 20 },
	},
	160,
	{
		[1] = function()
			for x = 12, 14 do
				give(x, 10, at(x, 10).block.liquidCapacity)
			end
			at(12, 10):applySlowdown(0.5, 10000)
			at(14, 20):applySlowdown(0.5, 10000)
		end,
		[45] = function()
			if Idle.on then
				assert.truthy(Idle.rests(at(12, 10)) and not at(12, 10).pours and at(13, 10).pours, "the full ones")
				assert.truthy(Idle.rests(at(14, 20)) and not at(14, 20).pours and at(13, 20).pours, "the empty ones")
			end
			take(14, 10, 300)
			give(12, 20, 20)
		end,
	},
	{ ["liquid-container"] = 60, ["liquid-router"] = 100 }
)

-- What a graph has is what is left in the batteries. An extractor that is full needs nothing.
kept(
	"power comes, goes and is needed as it is without",
	{
		{ "battery", 12, 10 },
		{ "water-extractor", 14, 10 },
		{ "liquid-container", 16, 10 },
		{ "phase-conduit", 12, 13 },
		{ "phase-conduit", 20, 13 },
		{ "power-node", 13, 12 },
		{ "rotary-pump", 7, 12 },
		{ "battery", 20, 20 },
		{ "phase-conduit", 20, 22 },
		{ "phase-conduit", 28, 22 },
		{ "water-extractor", 22, 20 },
	},
	420,
	{
		[1] = function()
			for _, to in { { 12, 10 }, { 14, 10 }, { 12, 13 }, { 7, 12 } } do
				at(13, 12):configured(nil, at(to[1], to[2]):pos())
			end
			at(12, 13):configured(nil, at(20, 13):pos())
			at(20, 22):configured(nil, at(28, 22):pos())
			at(12, 10).power.status = 1
			at(20, 20).power.status = 0.05
			give(12, 13, 10)
			give(14, 10, 29.5)
			give(16, 10, 690)
		end,
		[60] = function()
			take(16, 10, 500)
		end,
		[90] = function()
			at(12, 10).power.status = 0.001
			give(12, 13, 5)
		end,
		[130] = function()
			at(12, 10).power.status = 0.5
		end,
		[170] = function()
			at(12, 10).tile:remove()
			give(12, 13, 5)
		end,
		[210] = function()
			set("battery", 12, 10)
			at(13, 12):configured(nil, at(12, 10):pos())
			at(12, 10).power.status = 1
		end,
		[260] = function()
			at(12, 10).power.status = 0
			Vars.state.rules.teams:get(Team.sharded).cheat = true
		end,
		[300] = function()
			Vars.state.rules.teams:get(Team.sharded).cheat = false
		end,
	},
	{ ["water-extractor"] = 200, ["rotary-pump"] = 100, ["phase-conduit"] = 100 }
)

-- When a pump is full, it wants no power any more, until less is there. Another one waits for the same, and is told each time.
kept(
	"a pump that somebody else drains goes on at once",
	{
		{ "mechanical-pump", 5, 5 },
		{ "liquid-router", 6, 6 },
	},
	300,
	{},
	{ ["mechanical-pump"] = 100 },
	function()
		local pumping = at(5, 5)
		if Idle.on and pumping.pours then
			assert.truthy(table.find(pumping.liquids.watch or {}, pumping) ~= nil, "it waits no more")
			Idle.watch(pumping.liquids, at(6, 6))
		end
		if pumping.liquids:currentAmount() >= 7 then
			take(5, 5, 2)
		end
	end
)

kept(
	"one that is woken by what it gives has had its turn",
	{
		{ "mechanical-pump", 5, 5 },
		{ "liquid-tank", 7, 5 },
		{ "bridge-conduit", 12, 10 },
		{ "bridge-conduit", 15, 10 },
		{ "liquid-tank", 17, 10 },
	},
	300,
	{
		[1] = function()
			at(12, 10):configured(nil, at(15, 10):pos())
			give(12, 10, 10)
		end,
	},
	{ ["mechanical-pump"] = 10, ["bridge-conduit"] = 10 },
	function()
		give(12, 10, 0.5)
		if Idle.on and at(5, 5).pours then
			Idle.watch(at(7, 5).liquids, at(5, 5))
		end
		if Idle.on and at(12, 10).pours then
			Idle.watch(at(15, 10).liquids, at(12, 10))
		end
	end
)

-- A bridge gives nothing to the side from which another leads to it. The far end has had its turn when the near one tells it, and may have got
-- a Flow in it: that is so for one of eight ticks.
kept(
	"the far end of a new link knows of it",
	{
		{ "bridge-conduit", 15, 10 },
		{ "liquid-tank", 13, 10 },
		{ "bridge-conduit", 15, 13 },
		{ "liquid-router", 15, 11 },
		{ "liquid-router", 16, 10 },
	},
	400,
	{},
	{ ["bridge-conduit"] = 200 },
	function()
		local tick = math.round(Vars.state.tick)
		if at(15, 10).liquids:currentAmount() < 5 then
			give(15, 10, 5)
		end
		if tick % 43 == 20 then
			at(15, 13):configured(nil, at(15, 10):pos())
		elseif tick % 43 == 40 then
			at(15, 13):configured(nil, -1)
		end
		take(15, 11, 1)
		take(16, 10, 1)
	end
)

-- Another bridge beside it changes its link, and accepts from it no more, or does again.
kept(
	"what is beside the end of a line is asked again when a link changes",
	{
		{ "bridge-conduit", 12, 10 },
		{ "bridge-conduit", 15, 10 },
		{ "bridge-conduit", 15, 11 },
		{ "bridge-conduit", 15, 14 },
		{ "bridge-conduit", 15, 8 },
		{ "power-source", 12, 20 },
		{ "water-extractor", 14, 20 },
		{ "bridge-conduit", 16, 20 },
		{ "bridge-conduit", 19, 20 },
		{ "bridge-conduit", 13, 20 },
	},
	260,
	{
		[1] = function()
			at(12, 20):configured(nil, at(14, 20):pos())
			at(12, 10):configured(nil, at(15, 10):pos())
			at(15, 11):configured(nil, at(15, 14):pos())
			at(16, 20):configured(nil, at(19, 20):pos())
		end,
		[100] = function()
			at(15, 11):configured(nil, at(15, 8):pos())
			at(16, 20):configured(nil, at(13, 20):pos())
		end,
		[180] = function()
			at(15, 11):configured(nil, at(15, 14):pos())
			at(16, 20):configured(nil, at(19, 20):pos())
		end,
	},
	{ ["bridge-conduit"] = 200, ["water-extractor"] = 100 },
	function()
		give(12, 10, 1)
		take(15, 14, 1)
		take(15, 8, 1)
		take(19, 20, 1)
		take(13, 20, 1)
	end
)

-- Its consumers have their turn each consumeTime, though it uses no items.
kept("a pump that runs for long", {
	{ "mechanical-pump", 5, 5 },
	{ "liquid-tank", 7, 5 },
}, 700, {}, { ["mechanical-pump"] = 600 })

kept(
	"a boost and a slowdown last as long",
	{
		{ "mechanical-pump", 5, 5 },
		{ "liquid-tank", 7, 5 },
		{ "power-source", 12, 10 },
		{ "water-extractor", 14, 10 },
		{ "liquid-tank", 17, 10 },
		{ "liquid-router", 19, 10 },
	},
	260,
	{
		[1] = function()
			at(12, 10):configured(nil, at(14, 10):pos())
		end,
		[20] = function()
			at(5, 5):applyBoost(1.5, 30)
			at(14, 10):applyBoost(1.5, 30.4)
			at(19, 10):applyBoost(2, 10)
		end,
		[40] = function()
			-- a lower one, a greater one, and one as great that lasts longer
			at(5, 5):applyBoost(1.2, 200)
			at(14, 10):applyBoost(2.5, 5)
		end,
		[48] = function()
			at(5, 5):applyBoost(1.5, 40)
		end,
		[120] = function()
			at(5, 5):applySlowdown(0.5, 20)
			at(14, 10):applySlowdown(0.25, 33)
		end,
		[200] = function()
			at(5, 5):applyBoost(3, 7)
			at(14, 10):applyBoost(3, 7)
		end,
	},
	{ ["mechanical-pump"] = 180, ["water-extractor"] = 160 }
)

-- Pumps whose boosts end around the tick in which their consumers have their turn, for which each has an update of its own.
local many: { Placed } = {}
for i = 0, 14 do
	table.insert(many, { "mechanical-pump", 5, 2 + i * 2 })
	table.insert(many, { "liquid-void", 6, 2 + i * 2 })
end
kept("a boost ends as it needs an update of its own", many, 330, {
	[200] = function()
		for i = 0, 14 do
			at(5, 2 + i * 2):applyBoost(1.5, 59 + i)
		end
	end,
}, { ["mechanical-pump"] = 3000 })

local patched: () -> ()
kept(
	"a patch of the blocks reaches a Flow",
	{
		{ "mechanical-pump", 5, 5 },
		{ "liquid-router", 6, 5 },
		{ "liquid-tank", 8, 5 },
		{ "mechanical-pump", 5, 15 },
		{ "power-source", 12, 10 },
		{ "water-extractor", 14, 10 },
		{ "bridge-conduit", 12, 20 },
		{ "bridge-conduit", 15, 20 },
	},
	160,
	{
		[1] = function()
			at(12, 10):configured(nil, at(14, 10):pos())
			at(12, 20):configured(nil, at(15, 20):pos())
			give(12, 20, 10)
		end,
		[30] = function()
			patched = patch(
				'{"block": {"mechanical-pump": {"liquidCapacity": 4, "pumpAmount": 0.3}, "liquid-router": {"liquidCapacity": 5},'
					.. ' "water-extractor": {"liquidCapacity": 12, "pumpAmount": 0.3}, "bridge-conduit": {"liquidCapacity": 6}}}'
			)
		end,
		[110] = function()
			patched()
		end,
	},
	{ ["mechanical-pump"] = 100, ["water-extractor"] = 60, ["bridge-conduit"] = 20 }
)

tests["nothing of a world with flows is left once it is closed"] = function()
	Vars.headless = true
	local probe: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
	local function run(blocks: { any }, ticks: number, looks: boolean)
		local world = Api.createWorld({
			map = {
				width = 40,
				height = 40,
				blocks = blocks,
				ground = { { x = 3, y = 3, x2 = 5, y2 = 7, floor = "deep-water" } },
			} :: any,
			mode = "sandbox",
			seed = 1,
		})
		if looks then
			at(6, 5):configured(nil, at(9, 5):pos())
		end
		world:step(ticks)
		if looks then
			for _, build in Groups.build do
				if build.pours then
					probe[build] = build.block.name
					probe[build.pours] = "a Flow"
				end
			end
		end
		world:close()
	end
	local core = { block = "core-shard", x = 30, y = 30, team = "sharded" }
	local likewise = {
		core,
		{ block = "mechanical-pump", x = 5, y = 5, team = "sharded" },
		{ block = "bridge-conduit", x = 6, y = 5, team = "sharded" },
		{ block = "bridge-conduit", x = 9, y = 5, team = "sharded" },
		{ block = "liquid-junction", x = 10, y = 5, team = "sharded" },
		{ block = "liquid-tank", x = 12, y = 5, team = "sharded" },
	}
	run(likewise, 60, true)
	assert.truthy(next(probe) ~= nil)
	-- one like it, so that what modules hold of the last world they saw is of this one
	Idle.on = false
	run(likewise, 60, false)
	heap.collect()
	local left = {}
	for _, name in probe do
		table.insert(left, name)
	end
	assert.equal(table.concat(left, ", "), "")
end

--#endregion

return keep({ Idle, Mathf, Time, Vars }, tests)
