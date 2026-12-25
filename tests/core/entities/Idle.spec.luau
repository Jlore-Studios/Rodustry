--!strict
-- Rodustry: original file (GPL-3.0).
-- The buildings that rest (src/core/entities/Idle.luau). First that Groups.build gives each of them the passes it had
-- before, whatever wakes and leaves in between, with stand-ins that log what they get. Then that a rest leaves a building
-- as its updates would: the worlds that Java ran (tests/distributionreplay.luau), with every update that would be passed
-- over held to what is made up for it (tools/bases/check.luau), and that this finds one that isn't.
-- Each kind of block that can rest has its worlds here.
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local json = require("../../../tools/json")
local keep = require("../../keep")
local replay = require("../../distributionreplay")
local Api = require("../../../src/api")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Num = require("../../../src/core/java/Num")
local Rand = require("../../../src/core/arc/math/Rand")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local fs = require("@lune/fs")

local function load(path: string): any
	return (require :: any)("../../../" .. path)
end

-- What a pass gives a stand-in, in order: the deltas that it has seen, by an update or by catchUp.
type Stub = { [any]: any }

local function stub(log: { number }, updated: { number }): Stub
	return {
		dead = false,
		timeScale = 1,
		timeScaleDuration = 0,
		remove = function() end,
		update = function(self: Stub)
			table.insert(log, Time.delta)
			self.timeScaleDuration = Num.f32(self.timeScaleDuration - Time.delta)
			updated[1] += 1
			if self.act ~= nil then
				self.act()
			end
		end,
		idleFor = function(self: Stub): number
			return self.rest
		end,
		catchUp = function(_self: Stub, idle: any, from: number, to: number)
			for pass = from + 1, to do
				table.insert(log, idle.deltas[pass % Idle.KEPT + 1])
			end
		end,
	}
end

local function put(build: Stub)
	build.index__build = Groups.build:addIndex(build)
end

-- 200 passes over 60 stand-ins, of which ten wake others and take some out as they are updated. Filtered, those ten have a delta of
-- their own, and only every other pass (as src/view/Turrets.luau has it), and most deltas are whole. After its passes a log has
-- what is left of the stand-in's timeScaleDuration.
local function play(resting: boolean, filtered: boolean?): ({ { number } }, { number })
	Idle.on = resting
	local rand = Rand.new(5)
	local logs: { { number } }, builds: { Stub }, updated = {}, {}, { 0 }
	for i = 1, 60 do
		logs[i] = {}
		local build = stub(logs[i], updated)
		builds[i] = build
		build.rest = i % 7 * 9
		put(build)
		if i % 6 == 0 then
			build.idleFor = nil
			build.act = function()
				local other = builds[rand:randomInt(59) + 1]
				if rand:randomInt(9) == 0 then
					Idle.changed(other)
				end
				if rand:randomInt(80) == 0 and other.index__build >= 0 and other ~= build then
					Groups.build:removeIndex(other, other.index__build)
					other.index__build = -1
				elseif rand:randomInt(40) == 0 and other.index__build == -1 then
					put(other)
				end
			end
		end
	end
	for pass = 1, 200 do
		local delta = if not filtered then 0.5 + pass % 3 elseif pass % 40 == 0 then 0.3 else 1 + pass % 3
		Time.delta = delta
		if filtered then
			Groups.build:update(function(build: any): boolean
				local rests = build.idleFor ~= nil
				Time.delta = if rests then delta else 100
				return rests or pass % 2 == 0
			end)
			Time.delta = delta
		else
			Groups.build:update()
		end
	end
	for i, build in builds do
		Idle.settled(build)
		table.insert(logs[i], build.timeScaleDuration)
	end
	Groups.build:clear()
	return logs, updated
end

local tests: { [string]: () -> () } = {
	["each gets every pass once, by an update or by catchUp"] = function()
		local plain, all = play(false)
		local rested, some = play(true)
		for i, log in plain do
			assert.equal(table.concat(rested[i], " "), table.concat(log, " "), `stand-in {i}`)
		end
		assert.truthy(some[1] < all[1] * 0.6, `{some[1]} updates of {all[1]}`)
	end,

	["with a filter those that rest still do, by the pass's own delta"] = function()
		local plain, all = play(false, true)
		local rested, some = play(true, true)
		for i, log in plain do
			assert.equal(table.concat(rested[i], " "), table.concat(log, " "), `stand-in {i}`)
		end
		assert.truthy(some[1] < all[1] * 0.6, `{some[1]} updates of {all[1]}`)
	end,

	["one that a filter lets by only now and then is asked all the same, wherever it stands"] = function()
		Idle.on = true
		for _, delta in { 1, 2, 3, 4 } do
			for _, every in { 1, 2, 3, 8, 12 } do
				local owed: { [Stub]: number } = {}
				local builds: { Stub } = {}
				for i = 1, 24 do
					local build = stub({}, { 0 })
					build.rest = 1e9
					builds[i], owed[build] = build, 0
					put(build)
				end
				Time.delta = delta
				-- Asked twice, once in EVERY ticks or in each of its updates, and as many passes again to begin with.
				local passes = 3 * math.max(8, every * delta) // delta + 2 * every
				for pass = 1, passes do
					Groups.build:update(function(build: any): boolean
						if pass % every ~= 0 then
							owed[build] += delta
							return false
						end
						Time.delta = delta + owed[build]
						owed[build] = 0
						return true
					end)
				end
				for i, build in builds do
					assert.truthy(Idle.rests(build), `stand-in {i} of {delta} ticks a pass, updated in one of {every}`)
				end
				Groups.build:clear()
			end
		end
	end,

	["a change in a module that it watches wakes a building, before its turn in the same pass or for the next"] = function()
		local log: { number }, updated = {}, { 0 }
		local module: any = { watch = false }
		local first, last = stub({}, { 0 }), stub({}, { 0 })
		first.idleFor, last.idleFor = nil, nil
		local build = stub(log, updated)
		build.rest = 100
		build.idleFor = function()
			Idle.watch(module, build)
			return 100
		end
		put(first)
		put(build)
		put(last)
		Time.delta = 1
		for _ = 1, 20 do
			Groups.build:update()
		end
		local before = updated[1]
		Groups.build:update()
		assert.equal(updated[1], before, "it rests")

		first.act = function()
			Idle.stir(module)
			first.act = nil
		end
		Groups.build:update()
		assert.equal(updated[1], before + 1, "its turn was still to come")
		assert.equal(#log, 22)
		for _ = 1, 20 do
			Groups.build:update()
		end
		before = updated[1]
		last.act = function()
			Idle.stir(module)
			last.act = nil
		end
		Groups.build:update()
		assert.equal(updated[1], before, "its turn was over")
		assert.equal(#log, 43, "but it holds what this pass gave it")
		Groups.build:update()
		assert.equal(updated[1], before + 1)
		assert.equal(module.watch, false)
		Groups.build:clear()
	end,

	["it wakes when its time is up, in the pass whose delta takes it past"] = function()
		local updated = { 0 }
		local build = stub({}, updated)
		-- It charges for 100 ticks, and then does something.
		local charge, fired, clock = 0, {}, 0
		build.act = function()
			charge += Time.delta
			if charge >= 100 then
				charge = 0
				table.insert(fired, clock)
			end
		end
		build.catchUp = function(_self: Stub, idle: any, from: number, to: number)
			for pass = from + 1, to do
				charge += idle.deltas[pass % Idle.KEPT + 1]
			end
		end
		build.idleFor = function()
			return 100 - charge - 0.5
		end
		put(build)
		for pass = 1, 300 do
			Time.delta = 0.5 + pass % 3
			clock = pass
			Groups.build:update()
		end
		Groups.build:clear()
		charge = 0
		local expected = {}
		for pass = 1, 300 do
			charge += 0.5 + pass % 3
			if charge >= 100 then
				charge = 0
				table.insert(expected, pass)
			end
		end
		assert.equal(table.concat(fired, " "), table.concat(expected, " "))
		assert.truthy(updated[1] < 80, `{updated[1]} updates`)
	end,

	["the check finds an update that catchUp doesn't make up for"] = function()
		local checked = check(load)
		local build: Stub = stub({}, { 0 })
		build.rest = 100
		build.block = { name = "clock" }
		build.count = 0
		build.act = function()
			build.count += 1
		end
		put(build)
		Time.delta = 1
		local ok, err = pcall(function()
			for _ = 1, 20 do
				Groups.build:update()
			end
		end)
		checked:stop()
		Groups.build:clear()
		assert.truthy(ok, err)
		assert.truthy(checked.checked.clock > 5)
		assert.truthy(checked.wrong["clock.count"] ~= nil)
		assert.equal(checked.wrong["clock.timeScaleDuration"], nil)
	end,
}

-- Worlds that rest in the blocks named, which the check has to have seen.
local function held(file: string, names: { string })
	local data: any = json.decode(fs.readFile(`data/upstream/vectors/{file}.json`), { null = "null" } :: any)
	tests[`in {file}, a rest is what the updates would have been`] = function()
		local checked = check(load)
		local ok, err = pcall(function()
			for _, scenario in data.scenarios do
				replay.run(scenario)
			end
		end)
		checked:stop()
		assert.truthy(ok, err)
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		for _, name in names do
			assert.truthy((checked.checked[name] or 0) > 10, `{name} was checked {checked.checked[name] or 0} times`)
		end
	end
end
held("distributionbridges", { "bridge-conveyor", "phase-conveyor" })
held("distributionmixed", { "bridge-conveyor", "junction" })

-- What a processor may ask of a building that a rest could leave behind.
local SENSORS = { LAccess.progress, LAccess.efficiency, LAccess.heat, LAccess.timescale, LAccess.progress }

-- A base that things happen to: its world's hash after each ten ticks, and how many updates its buildings had.
local function base(resting: boolean, watching: boolean, sensing: boolean?): ({ string }, any)
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 20, y = 20, team = "sharded" } }
	local function place(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded", rotation = rotation })
	end
	for i = 0, 5 do
		place("mender", 4 + i * 3, 8)
		place("copper-wall", 4 + i * 3, 9)
		place("copper-wall", 5 + i * 3, 7)
		place("junction", 4 + i, 13)
		place("bridge-conveyor", 26 + i * 2, 12)
	end
	place("duo", 3, 13)
	place("container", 11, 13)
	-- half of the menders have power, and so charge
	place("power-source", 7, 4)
	-- Unloaders between a container, a turret, a crafter and a conveyor.
	place("container", 6, 30)
	place("unloader", 8, 30)
	place("duo", 9, 30)
	place("unloader", 6, 32)
	place("silicon-smelter", 6, 34)
	place("unloader", 6, 28)
	place("conveyor", 6, 27)
	place("unloader", 30, 30)
	local world = Api.createWorld({ map = { width = 40, height = 40, blocks = blocks }, mode = "sandbox", seed = 3 })
	local checked = if watching then check(load) else nil
	local hashes = {}
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		for i = 0, 4 do
			at(26 + i * 2, 12):configured(nil, at(28 + i * 2, 12):pos())
		end
		at(6, 28):configured(nil, Vars.content:item("lead"))
		for i = 0, 2 do
			at(7, 4):configured(nil, at(4 + i * 3, 8):pos())
		end
		for tick = 1, 700 do
			local stock = at(6, 30)
			if tick == 100 then
				stock:handleStack(Vars.content:item("graphite"), 60, nil)
			elseif tick == 230 then
				stock:handleStack(Vars.content:item("sand"), 40, nil)
				stock:handleStack(Vars.content:item("coal"), 40, nil)
			elseif tick == 330 then
				stock:handleStack(Vars.content:item("lead"), 9, nil)
			elseif tick == 450 then
				at(8, 30):configured(nil, Vars.content:item("sand"))
			elseif tick == 520 then
				at(9, 30):useAmmo()
				at(9, 30):useAmmo()
			elseif tick == 600 then
				at(8, 30):configured(nil, nil)
			end
			if tick % 150 == 40 then
				at(4 + tick % 4 * 3, 9):damage(100)
			elseif tick == 200 then
				at(4, 8).items:add(Vars.content:item("silicon"), 5)
				at(7, 8):applyBoost(2, 100)
			elseif tick == 300 or tick == 420 then
				at(26, 12):handleItem(at(26, 12), Vars.content:item("lead"))
				at(9, 13):handleItem(at(11, 13), Vars.content:item("graphite"))
			elseif tick == 350 then
				at(10, 8):control(LAccess.enabled, 0, 0, 0, 0)
				at(13, 8):applyHealSuppression(50)
			elseif tick == 400 then
				at(10, 8):control(LAccess.enabled, 1, 0, 0, 0)
				at(30, 12).tile:remove()
			elseif tick == 500 then
				at(26, 12):configured(nil, -1)
			end
			world:step()
			if sensing and tick % 7 == 0 then
				-- One sensor for each, since the first settles it.
				local line = {}
				for i, build in Groups.build do
					local sensor = SENSORS[(tick // 7 + i) % #SENSORS + 1]
					table.insert(line, `{build.block.name} {build.tile.x} {sensor.name}: {build:sense(sensor)}`)
				end
				table.insert(hashes, table.concat(line, "\n"))
			end
			if tick % 10 == 0 then
				for _, build in Groups.build do
					Idle.settled(build)
				end
				table.insert(hashes, world:hash())
				for _, build in Groups.build do
					if build.charge ~= nil then
						hashes[#hashes] ..= ` {build.charge} {build.heat}`
					elseif build.unloadTimer ~= nil then
						hashes[#hashes] ..= ` {build.unloadTimer} {build.rotations}`
					elseif build.totalAmmo ~= nil then
						hashes[#hashes] ..= ` {build.totalAmmo}`
					end
				end
			end
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	world:close()
	assert.truthy(ok, err)
	return hashes, checked
end

tests["a base goes the same way whether its buildings rest or not"] = function()
	local rested, plain = base(true, false), base(false, false)
	for i, hash in plain do
		assert.equal(rested[i], hash, `after {i * 10} ticks`)
	end
end

tests["a processor senses of one that rests what it would of one that doesn't"] = function()
	local rested, plain = base(true, false, true), base(false, false, true)
	for i, line in plain do
		assert.equal(rested[i], line)
	end
end

tests["in a base, a rest is what the updates would have been"] = function()
	local _, checked = base(true, true)
	for _, wrong in checked.wrong do
		error(`{wrong.count} times: {wrong.first}`)
	end
	for _, name in { "mender", "bridge-conveyor", "junction", "unloader" } do
		assert.truthy((checked.checked[name] or 0) > 500, `{name} was checked {checked.checked[name] or 0} times`)
	end
end

-- When two that stand before others in the group die in the midst of an update, as of a blast, the loop goes two places back, so whoever stands just
-- before the one that has it has a second turn in that tick (EntityGroup.removeIndex, as upstream's). One that rests has it as well.
tests["one that rests has a second turn, too, when two before it die in the midst of an update"] = function()
	local function run(resting: boolean): string
		Idle.on = resting
		-- The menders stand where nothing else is in their reach, for all that goes on there wakes them.
		local blocks: { any } = {
			{ block = "router", x = 50, y = 5, team = "sharded" },
			{ block = "router", x = 50, y = 7, team = "sharded" },
			{ block = "mender", x = 5, y = 5, team = "sharded" },
			{ block = "router", x = 50, y = 50, team = "sharded" },
			{ block = "mender", x = 5, y = 50, team = "sharded" },
			{ block = "core-shard", x = 30, y = 30, team = "sharded" },
			{ block = "power-source", x = 6, y = 5, team = "sharded" },
			{ block = "power-source", x = 6, y = 50, team = "sharded" },
			{ block = "router", x = 50, y = 25, team = "sharded" },
			{ block = "router", x = 50, y = 27, team = "sharded" },
		}
		local world = Api.createWorld({
			map = { width = 60, height = 60, floor = "stone", blocks = blocks } :: any,
			mode = "survival",
			seed = 3,
		})
		local lines = {}
		local ok, err = pcall(function()
			local function at(x: number, y: number): any
				return Vars.world:build(x, y)
			end
			local before, blast, after = at(5, 5), at(50, 50), at(5, 50)
			before.charge, after.charge = 0, 0
			for tick = 1, 330 do
				if tick == 300 then
					Idle.changed(blast)
					assert.equal(Idle.rests(before), resting, "whether it rests")
					blast.updateTile = function(self: any)
						-- its class's from now on
						self.updateTile = nil
						at(50, 5):kill()
						at(50, 7):kill()
					end
				end
				world:step(1, 1)
				Idle.settled(before)
				Idle.settled(after)
				table.insert(lines, `{tick}: {before.charge} {after.charge}`)
			end
			assert.truthy(before.charge > after.charge + 0.9, "a turn more")
		end)
		world:close()
		assert.truthy(ok, err)
		return table.concat(lines, "\n")
	end
	assert.equal(run(true), run(false))
end

return keep({ Idle, Time, Vars }, tests)
