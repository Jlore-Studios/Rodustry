--!strict
-- Rodustry: original file (GPL-3.0).
-- A mender's pulse and an overdrive projector's boost end no rest (Idle.lapse): each is done in its turn, in the very tick in which it is
-- when nothing rests, and so is what it uses up. The world is what it is when nothing rests, whatever comes in between: items that run out
-- or arrive, a grid that fails, damage, one boosting the other, and one that is taken down.
local Api = require("../../../src/api")
local Idle: any = require("../../../src/core/entities/Idle")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")

local KINDS = { "mender", "mend-projector", "overdrive-projector", "overdrive-dome" }
-- Those of the first row and the last have items to boost them, and the grids of the last fail.
local ROWS, STEP = 3, 14
local PASSES = 900

local function play(resting: boolean, delta: number): ({ string }, { [string]: number }, { [string]: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 72, y = 8, team = "sharded" } }
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	for row = 1, ROWS do
		for i, kind in KINDS do
			place(kind, i * STEP, row * STEP)
			place("power-source", i * STEP + 4, row * STEP)
			place("titanium-wall", i * STEP, row * STEP + 4)
		end
	end
	local world = Api.createWorld({
		map = { width = 80, height = 60, blocks = blocks } :: any,
		mode = "survival",
		seed = 5,
	})
	local lines, updates, pulses = {}, {}, {}
	local ok, err = pcall(function()
		local content = Vars.content
		local phase, silicon = content:item("phase-fabric"), content:item("silicon")
		local all: { any } = {}
		local function at(i: number, row: number): any
			return Vars.world:build(i * STEP, row * STEP)
		end
		local function supply(build: any, many: number)
			local kind = build.block.name
			if kind == "mender" then
				build.items:add(silicon, many)
			else
				build.items:add(phase, many)
				if kind == "overdrive-dome" then
					build.items:add(silicon, many)
				end
			end
		end
		for row = 1, ROWS do
			for i, kind in KINDS do
				local build = at(i, row)
				assert.equal(build.block.name, kind)
				Vars.world:build(i * STEP + 4, row * STEP):configured(nil, build:pos())
				if row ~= 2 or kind == "overdrive-dome" then
					supply(build, 2)
				end
				table.insert(all, build)
				local class = getmetatable(build)
				build.update = function(self: any)
					updates[kind] = (updates[kind] or 0) + 1
					class.update(self)
				end
				build.updateTile = function(self: any)
					local before = self.charge
					class.updateTile(self)
					if self.charge < before then
						pulses[kind] = (pulses[kind] or 0) + 1
					end
				end
			end
		end
		for pass = 1, PASSES do
			if pass % 170 == 0 then
				for row = 1, ROWS do
					for i in KINDS do
						local wall = Vars.world:build(i * STEP, row * STEP + 4)
						if wall ~= nil then
							wall:damage(wall.maxHealth / 3)
						end
					end
				end
			end
			if pass == 500 then
				-- between two passes, in the middle of a rest
				for i in KINDS do
					supply(at(i, 1), 1)
				end
			elseif pass == 600 then
				for i in KINDS do
					Vars.world:build(i * STEP + 4, ROWS * STEP).tile:remove()
				end
			elseif pass == 700 then
				at(2, 2).tile:remove()
			end
			world:step(delta, delta)
			local line = {}
			for i, build in all do
				if build.dead or not build.added then
					continue
				elseif resting and (pass + i) % 7 > 0 and pass % 97 > 0 then
					-- it goes on resting, and owes what it would have done
					table.insert(line, "rests")
					continue
				end
				if resting then
					Idle.settled(build)
				end
				table.insert(
					line,
					table.concat({
						build.block.name,
						build.charge,
						build.heat,
						build.phaseHeat,
						build.smoothEfficiency,
						build.useProgress or 0,
						build.timerField.times[build.block.timerUse and build.block.timerUse + 1 or 1] or 0,
						build.timeScale,
						build.timeScaleDuration,
						build.efficiency,
						build.optionalEfficiency,
						build.items:total(),
					}, " ")
				)
			end
			for row = 1, ROWS do
				for i in KINDS do
					local wall = Vars.world:build(i * STEP, row * STEP + 4)
					table.insert(line, `wall {if wall ~= nil then wall.health else "gone"}`)
				end
			end
			table.insert(lines, table.concat(line, "\n"))
		end
		table.insert(lines, world:hash())
	end)
	world:close()
	assert.truthy(ok, err)
	return lines, updates, pulses
end

local tests: { [string]: () -> () } = {}
for _, delta in { 1, 2, 3 } do
	tests[`pulses and boosts come in the same tick and end no rest, with {delta} ticks in each pass`] = function()
		local plain, all, pulses = play(false, delta)
		local rested, some, seen = play(true, delta)
		for pass, line in plain do
			local want, got = string.split(line, "\n"), string.split(rested[pass], "\n")
			assert.equal(#got, #want)
			for i, one in got do
				if one ~= "rests" then
					assert.equal(one, want[i], `pass {pass}`)
				end
			end
		end
		for _, kind in KINDS do
			assert.equal(seen[kind], pulses[kind], kind)
			assert.truthy(pulses[kind] >= 8, `{kind}: {pulses[kind]} pulses`)
			assert.truthy(some[kind] < all[kind] * 0.25, `{kind}: {some[kind]} updates of {all[kind]}`)
		end
	end
end

tests["one that is left alone has no update for its pulses"] = function()
	Idle.on = true
	local blocks: { any } = { { block = "core-shard", x = 40, y = 8, team = "sharded" } }
	-- Idle asks one of all buildings again in each pass, whatever it said: so many that no turn comes twice
	for i = 0, 1199 do
		table.insert(blocks, { block = "junction", x = 60 + i % 40, y = 5 + i // 40, team = "sharded" })
	end
	for i, kind in KINDS do
		table.insert(blocks, { block = kind, x = i * 8, y = 20, team = "sharded" })
		table.insert(blocks, { block = "power-source", x = i * 8 + 3, y = 24, team = "sharded" })
	end
	local world =
		Api.createWorld({ map = { width = 105, height = 40, blocks = blocks } :: any, mode = "survival", seed = 5 })
	local updates, pulses = {}, {}
	local ok, err = pcall(function()
		for i, kind in KINDS do
			local build = Vars.world:build(i * 8, 20)
			assert.equal(build.block.name, kind)
			Vars.world:build(i * 8 + 3, 24):configured(nil, build:pos())
			if kind == "overdrive-dome" then
				build.items:add(Vars.content:item("phase-fabric"), 10)
				build.items:add(Vars.content:item("silicon"), 10)
			end
		end
		-- until they are charged up, and rest
		for _ = 1, 400 do
			world:step(1, 1)
		end
		for i, kind in KINDS do
			local build = Vars.world:build(i * 8, 20)
			local class = getmetatable(build)
			updates[kind], pulses[kind] = 0, 0
			build.update = function(self: any)
				updates[kind] += 1
				class.update(self)
			end
			build.updateTile = function(self: any)
				local before = self.charge
				class.updateTile(self)
				if self.charge < before then
					pulses[kind] += 1
				end
			end
		end
		for _ = 1, 1000 do
			world:step(1, 1)
		end
	end)
	world:close()
	assert.truthy(ok, err)
	for _, kind in KINDS do
		assert.truthy(pulses[kind] >= 4, `{kind}: {pulses[kind]} pulses`)
		-- a few come in the tick in which a boost ends, and have one
		assert.truthy(updates[kind] < pulses[kind], `{kind}: {updates[kind]} updates for {pulses[kind]} pulses`)
	end
end

return keep({ Idle, Time, Vars }, tests)
