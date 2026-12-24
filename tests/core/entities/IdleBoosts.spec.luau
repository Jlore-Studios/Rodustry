--!strict
-- Rodustry: original file (GPL-3.0).
-- A building that rests, rests on when it is boosted and when the boost ends (Idle.luau's settle, faster and more). What goes by
-- its time scale has to change speed in the very pass in which upstream's does, wherever that pass is among those that it
-- is settled for at once: the first of them, one in the middle or the last.
local Api = require("../../../src/api")
local Idle: any = require("../../../src/core/entities/Idle")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")

-- How many passes a boost takes, and after how many the building is settled, from the pass of the boost.
type Case = { passes: number, settles: { number }, ending: string }
local MANY = 14
local CASES: { Case } = {
	-- One pass is always the first that there is to settle, and the last too if it is asked right after it.
	{ passes = 1, settles = { 1, 6 }, ending = "last" },
	{ passes = 1, settles = { 9 }, ending = "first" },
	{ passes = 2, settles = { 1, 7 }, ending = "first" },
	{ passes = 2, settles = { 7 }, ending = "middle" },
	{ passes = 2, settles = { 2, 7 }, ending = "last" },
	{ passes = MANY, settles = { MANY - 1, MANY + 6 }, ending = "first" },
	{ passes = MANY, settles = { MANY + 6 }, ending = "middle" },
	{ passes = MANY, settles = { MANY, MANY + 6 }, ending = "last" },
}
local AFTER = MANY + 8

-- A drill's progress, a mender's charge, a generator's and a crafter's time, an unloader's and a bridge's timers all go by the scale.
-- Those without power aren't told when their boost ends, and find it when they are settled.
local KINDS = { "mechanical-drill", "mender", "rtg-generator", "silicon-smelter", "unloader", "bridge-conveyor" }

-- Every number of a building and of what it holds, but for ids and what upstream has no part in.
local OWN: { [any]: boolean } = { id = true, index__build = true, countedIn = true, linksAt = true }
local function numbers(build: any): string
	local out = {}
	local function read(from: any, path: string)
		for key, value in from do
			if type(value) == "number" and not OWN[key] then
				table.insert(out, `{path}{key}={value}`)
			end
		end
	end
	read(build, "")
	read(build.timerField.times, "timer ")
	for _, name in { "items", "liquids", "power" } do
		local module = build[name]
		if module ~= nil then
			read(module, name)
			if type(module[name]) == "table" then
				read(module[name], name)
			end
		end
	end
	table.sort(out)
	return table.concat(out, " ")
end

type Seen = {
	rested: { [string]: number },
	lines: { [string]: string },
	updates: { [string]: number },
	scales: { [string]: number },
	hash: string,
}

-- A boost ends `short` ticks before the pass does.
local function play(resting: boolean, delta: number, short: number): Seen
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 90, y = 60, team = "sharded" } }
	local ground: { any } = {}
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	for i in CASES do
		local x = i * 9
		place("mechanical-drill", x, 5)
		table.insert(ground, { x = x, y = 5, x2 = x + 1, y2 = 6, floor = "stone", overlay = "ore-copper" })
		place("mender", x, 12)
		place("power-source", x, 15)
		place("rtg-generator", x, 22)
		place("silicon-smelter", x, 30)
		place("power-source", x, 34)
		place("unloader", x, 40)
		-- this and a bridge, whose rest only a wake ends, live on what a battery holds, which shows what they took in each pass
		place("silicon-smelter", x, 54)
		place("battery-large", x + 3, 54)
		place("phase-conveyor", x + 3, 56)
		place("phase-conveyor", x + 3, 60)
		place("bridge-conveyor", x, 46)
		place("bridge-conveyor", x + 3, 46)
	end
	local world = Api.createWorld({
		map = { width = 100, height = 70, blocks = blocks, ground = ground } :: any,
		mode = "survival",
		seed = 5,
	})
	local out: Seen = { rested = {}, lines = {}, updates = {}, scales = {}, hash = "" }
	local ok, err = pcall(function()
		local content = Vars.content
		local rows = {
			["mechanical-drill"] = 5,
			mender = 12,
			["rtg-generator"] = 22,
			["silicon-smelter"] = 30,
			unloader = 40,
			["bridge-conveyor"] = 46,
		}
		local function at(kind: string, i: number): any
			local build = Vars.world:build(i * 9, rows[kind])
			assert.equal(build.block.name, kind)
			return build
		end
		for i in CASES do
			Vars.world:build(i * 9, 15):configured(nil, at("mender", i):pos())
			Vars.world:build(i * 9, 34):configured(nil, at("silicon-smelter", i):pos())
			at("rtg-generator", i).items:add(content:item("thorium"), 10)
			at("silicon-smelter", i).items:add(content:item("coal"), 20)
			at("silicon-smelter", i).items:add(content:item("sand"), 30)
			local fed = Vars.world:build(i * 9, 54)
			fed.items:add(content:item("coal"), 20)
			fed.items:add(content:item("sand"), 30)
			Vars.world:build(i * 9 + 3, 54).power.status = 1
			Vars.world:build(i * 9 + 3, 56):configured(nil, Vars.world:build(i * 9 + 3, 60):pos())
			at("bridge-conveyor", i):configured(nil, Vars.world:build(i * 9 + 3, 46):pos())
			at("bridge-conveyor", i).items:add(content:item("copper"), 3)
		end
		for _ = 1, 300 do
			world:step(delta, delta)
		end
		-- three times, so that what a boost comes to is different: a charge, a craft, a drilled item
		for round = 1, 3 do
			for i, case in CASES do
				for _, kind in KINDS do
					local build = at(kind, i)
					if resting and Idle.rests(build) then
						out.rested[kind] = (out.rested[kind] or 0) + 1
					end
					if kind == "silicon-smelter" then
						for _, fed in { Vars.world:build(i * 9, 54), Vars.world:build(i * 9 + 3, 56) } do
							fed:applyBoost(if round == 2 then 1.5 else 2.5, case.passes * delta - short)
						end
					end
					build:applyBoost(if round == 2 then 1.5 else 2.5, case.passes * delta - short)
					local update = build.updateTile
					build.updateTile = function(self: any)
						out.updates[kind] = (out.updates[kind] or 0) + 1
						update(self)
					end
				end
			end
			for pass = 1, AFTER do
				world:step(delta, delta)
				for i, case in CASES do
					local battery = Vars.world:build(i * 9 + 3, 54).power
					out.lines[`battery {i}, round {round}, pass {pass}`] = `{battery.status}`
					if table.find(case.settles, pass) ~= nil then
						for _, kind in KINDS do
							local build = at(kind, i)
							Idle.settled(build)
							local name =
								`{kind}, {case.passes} passes that end in the {case.ending}, round {round}, pass {pass}`
							out.lines[name] = numbers(build)
							out.scales[name] = build.timeScale
						end
					end
				end
			end
			for _, kind in KINDS do
				for i in CASES do
					rawset(at(kind, i), "updateTile", nil)
				end
			end
			for _ = 1, 37 * round do
				world:step(delta, delta)
			end
		end
		out.hash = world:hash()
	end)
	world:close()
	assert.truthy(ok, err)
	return out
end

local tests: { [string]: () -> () } = {}
for delta, short in { [1] = 0, [3] = 1, [4] = 0 } do
	tests[`a boost ends in the pass that it should, with {delta} ticks in each`] = function()
		local plain, rested = play(false, delta, short), play(true, delta, short)
		local boosted, over = 0, 0
		for name, line in plain.lines do
			assert.equal(rested.lines[name], line, name)
			local scale = plain.scales[name]
			if scale == nil then
				continue
			elseif scale > 1 then
				boosted += 1
			else
				over += 1
			end
		end
		assert.truthy(boosted >= 30 and over >= 100, `{boosted} seen with their boost, and {over} after it`)
		assert.equal(rested.hash, plain.hash)
		for _, kind in KINDS do
			local all, some = plain.updates[kind], rested.updates[kind] or 0
			assert.truthy(some < all * 0.5, `{kind}: {some} updates of {all}`)
			local rests = rested.rested[kind] or 0
			assert.truthy(rests > #CASES * 3 / 2, `{kind}: {rests} of {#CASES * 3} rested when they were boosted`)
		end
	end
end

-- No more than Idle.KEPT passes' deltas are kept, and a rest that only a wake ends may be longer.
tests["a rest may be longer than what is kept of the passes"] = function()
	local function long(resting: boolean): { string }
		Idle.on = resting
		local blocks: { any } = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
		for x = 5, 20, 5 do
			table.insert(blocks, { block = "unloader", x = x, y = 5, team = "sharded" })
		end
		local world =
			Api.createWorld({ map = { width = 40, height = 40, blocks = blocks }, mode = "survival", seed = 5 })
		local out = {}
		local ok, err = pcall(function()
			-- the deltas that would be lost aren't like those that would be taken for them
			for pass = 1, Idle.KEPT + 600 do
				local delta = if pass % 7 < 3 and pass < 1500 then 2 else 1
				world:step(delta, delta)
			end
			for x = 5, 20, 5 do
				local build = Vars.world:build(x, 5)
				assert.equal(Idle.rests(build), resting)
				Idle.settled(build)
				table.insert(out, numbers(build))
			end
		end)
		world:close()
		assert.truthy(ok, err)
		return out
	end
	local plain, rested = long(false), long(true)
	for i, line in plain do
		assert.equal(rested[i], line)
	end
end

return keep({ Idle, Time, Vars }, tests)
