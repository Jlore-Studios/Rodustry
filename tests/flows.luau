--!strict
-- Rodustry: original file (GPL-3.0).
-- For specs of buildings that have their updates done from a list (LiquidFlow.luau, UnloadFlow.luau, WorkFlow.luau): plays a small world with and without,
-- and compares every number of every building after every tick.
local assert = require("./assert")
local Api = require("../src/api")
local DataPatcher: any = require("../src/core/mod/DataPatcher")
local Groups: any = require("../src/core/gen/Groups")
local Idle: any = require("../src/core/entities/Idle")
local Mathf: any = require("../src/core/arc/math/Mathf")
local PatchAsset: any = require("../src/core/mod/data/PatchAsset")
local Pools: any = require("../src/core/arc/util/pooling/Pools")
local Seq: any = require("../src/core/arc/struct/Seq")
local Team: any = require("../src/core/game/Team")
local Unloader: any = require("../src/core/world/blocks/storage/Unloader")
local Vars: any = require("../src/core/Vars")

local flows = {}

-- What of a building is the port's own.
local OWN: { [any]: boolean } = {
	id = true,
	index__build = true,
	countedIn = true,
	linksAt = true,
	pours = true,
	near = true,
	flow = true,
	belt = true,
	side = true,
	tail = true,
	trusts = true,
	held = true,
	flowAway = true,
	flowSlot = true,
	flowSuits = true,
	watch = true,
	watchKinds = true,
	watchLess = true,
	followers = true,
	-- what a turret keeps of its rest, and its target of that (AimRest, Marks)
	follows = true,
	mark = true,
	onto = true,
	-- a belt's place in BeltFlow and its last question, and a gate's
	askedSide = true,
}

-- Everything of a building that upstream has too, and that is a number or yes or no.
function flows.numbers(build: any): string
	Idle.settled(build)
	-- a belt has its numbers back once somebody asks for one
	local _ = build.clogHeat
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
	if build.possibleBlocks then
		-- an unloader's
		for i = 1, build.possibleBlocks.size do
			local pb = build.possibleBlocks.items[i]
			table.insert(
				out,
				`stat {i}={pb.building.tile.x}, {pb.building.tile.y} {pb.canLoad} {pb.canUnload} {pb.loadFactor} {pb.lastUsed} {pb.notStorage}`
			)
		end
		for _, name in { "dumpingFrom", "dumpingTo" } do
			local other = build[name] and build[name].building
			table.insert(out, `{name}={other and other.tile.x}, {other and other.tile.y}`)
		end
	end
	table.sort(out)
	return table.concat(out, "; ")
end

function flows.at(x: number, y: number): any
	local build = Vars.world:build(x, y)
	assert.truthy(build, `nothing stands at {x}, {y}`)
	return build
end

function flows.set(name: string, x: number, y: number, rotation: number?, team: any?)
	Vars.world:tile(x, y):setNet(Vars.content:block(name), team or Team.sharded, rotation or 0)
end

-- A patch as a world has it while it runs. It gives what takes it back.
function flows.patch(text: string): () -> ()
	local patcher, asset = DataPatcher.new(), PatchAsset.new(text)
	patcher:apply(Seq.with(asset), Seq.new(), false)
	assert.equal(asset.warnings.size, 0, asset.warnings:toString())
	return function()
		patcher:unapply(false)
	end
end

-- Name, x, y and rotation.
export type Placed = { any }
export type Played = {
	-- After each tick a line of each building, and the world's hash after the last one.
	lines: { { string } },
	-- After each tick what those who settle nobody read.
	raw: { string },
	hash: string,
	-- By kind: how often a building had a Flow after a tick.
	flows: { [string]: number },
}

-- Where those that touch nothing begin.
flows.ALONE = 30
-- The core's middle.
flows.CORE = { x = 26, y = 26 }

-- What the floor is from x = 5 on, up to where those are that touch nothing. The map's own if there is none.
flows.floor = nil :: string?

-- `does` has its turn before each tick, and says how long that is. Nobody reads a building in between if `quiet`.
function flows.play(
	flowing: boolean,
	placed: { Placed },
	ticks: number,
	does: ((tick: number) -> number?)?,
	quiet: boolean?
): Played
	Vars.headless = true
	Idle.on = flowing
	-- one that is taken from the pool again has its last use still, as upstream's does: a run may not see the last one's
	Pools.get(Unloader.ContainerStat, Unloader.ContainerStat.new):clear()
	local blocks: { any } = { { block = "core-shard", x = flows.CORE.x, y = flows.CORE.y, team = "sharded" } }
	for _, one in placed do
		table.insert(blocks, { block = one[1], x = one[2], y = one[3], team = "sharded", rotation = one[4] })
	end
	-- The net under a forgotten wake (Idle's tidy) asks one in each tick again, however few there are. With so many that are empty and touch
	-- nothing, something stale stays so for as long as in a large base.
	for i = 0, 139 do
		table.insert(
			blocks,
			{ block = "liquid-router", x = flows.ALONE + i % 10 * 2, y = 1 + i // 10 * 2, team = "sharded" }
		)
	end
	local world = Api.createWorld({
		map = {
			width = 50,
			height = 50,
			blocks = blocks,
			ground = {
				{ x = 0, y = 0, x2 = 3, y2 = 49, floor = "deep-water" },
				if flows.floor then { x = 5, y = 0, x2 = flows.ALONE - 1, y2 = 49, floor = flows.floor } else nil,
			},
		} :: any,
		mode = "survival",
		rules = { waves = false, waveTimer = false } :: any,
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
				if build.tile.x < flows.ALONE then
					local what = `{build.block.name} {build.tile.x}, {build.tile.y}`
					-- batteries have no updates, and so aren't among these
					local stored = build.power and build.power.graph:getBatteryStored()
					table.insert(
						raw,
						`{what}: {stored} {build.efficiency} {build.optionalEfficiency} {build:status().name} {build.items and build.items:total()}`
					)
					if not quiet or tick == ticks then
						table.insert(line, `{what}: {flows.numbers(build)}`)
					end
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
function flows.same(placed: { Placed }, ticks: number, does: (() -> (tick: number) -> number?)?, name: string?): Played
	local function run(flowing: boolean, quiet: boolean): Played
		return flows.play(flowing, placed, ticks, if does ~= nil then does() else nil, quiet)
	end
	local plain, flowed, unread = run(false, false), run(true, false), run(true, true)
	for tick, lines in plain.lines do
		for i, line in lines do
			if flowed.lines[tick][i] ~= line then
				local told, wrong = string.split(flowed.lines[tick][i], "; "), {}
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
		assert.equal(unread.raw[tick], raw, `{name or ""} tick {tick}, with nobody reading`)
	end
	assert.equal(flowed.hash, plain.hash, name)
	assert.equal(unread.hash, plain.hash, `{name or ""} with nobody reading`)
	for i, line in plain.lines[ticks] do
		assert.equal(unread.lines[ticks][i], line, `{name or ""} with nobody reading`)
	end
	return flowed
end

return flows
