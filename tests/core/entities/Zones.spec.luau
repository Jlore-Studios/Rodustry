--!strict
-- Rodustry: original file (GPL-3.0).
-- Turrets that rest until somebody comes (src/core/entities/Zones.luau, and idleFor of Turret, PointDefenseTurret and
-- TractorBeamTurret): a world in which units, bullets, buildings and fires come and go is the same whether its turrets
-- rest or not, tick by tick, and each rest is what the updates would have been (tools/bases/check.luau).
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local keep = require("../../keep")
local Api = require("../../../src/api")
local Fires: any = require("../../../src/core/entities/Fires")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Team: any = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local function load(path: string): any
	return (require :: any)("../../../" .. path)
end

local TURRETS = { "duo", "hail", "wave", "lancer", "segment", "parallax", "arc", "salvo" }

local function item(name: string): any
	return Vars.content:item(name)
end

-- What a turret is, to the bit.
local function told(build: any): string
	local target = build.target
	return `{build.reloadCounter} {build.rotationField} {build.shootWarmup} {build.strength} {build.totalAmmo} `
		.. `{build.timerField.times[build.block.timerTarget + 1]} {build.efficiency} `
		.. `{if target == nil then "-" else `{target.x},{target.y}`} {if build.ownUnit
			then build:ownUnit().health
			else 0}`
end

local function play(resting: boolean, watching: boolean): ({ string }, any, { [string]: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 20, y = 30, team = "sharded" } }
	local at: { [string]: number } = {}
	for i, name in TURRETS do
		at[name] = 4 + i * 4
		table.insert(blocks, { block = name, x = at[name], y = 12, team = "sharded" })
		if i % 2 == 1 then
			table.insert(blocks, { block = "power-node", x = at[name] + 2, y = 15, team = "sharded" })
		end
	end
	table.insert(blocks, { block = "power-source", x = 20, y = 17, team = "sharded" })
	local world = Api.createWorld({ map = { width = 160, height = 60, blocks = blocks }, mode = "sandbox", seed = 3 })
	local checked = if watching then check(load) else nil
	local lines, updates = {}, {}
	local ok, err = pcall(function()
		local function turret(name: string): any
			local build = Vars.world:build(at[name], 12)
			assert.truthy(build ~= nil and build.block.name == name, name)
			return build
		end
		local source = Vars.world:build(20, 17)
		for _, name in { "lancer", "segment", "parallax", "arc" } do
			source:configured(nil, turret(name):pos())
		end
		local function unit(name: string, x: number, y: number): any
			return Vars.content:unit(name):spawn(Team.crux, x * 8, y * 8)
		end
		for _, name in TURRETS do
			local build = turret(name)
			local update = build.updateTile
			updates[name] = 0
			build.updateTile = function(self: any)
				updates[name] += 1
				update(self)
			end
		end
		local come: any = nil
		for tick = 1, 900 do
			if tick == 60 then
				turret("duo"):handleItem(nil, item("copper"))
				turret("hail"):handleItem(nil, item("graphite"))
				turret("wave"):handleLiquid(nil, Vars.content:liquid("water"), 10)
			elseif tick == 150 then
				come = unit("flare", 100, 14)
			elseif tick > 150 and tick <= 320 and come ~= nil and not come.dead then
				come:set((100 - (tick - 150) * 0.5) * 8, 14 * 8)
			elseif tick == 330 then
				Groups.unit:each(function(u: any)
					u:remove()
				end)
			elseif tick == 450 then
				Vars.world:tile(16, 22):setNet(Vars.content:block("copper-wall"), Team.crux, 0)
			elseif tick == 500 then
				Vars.world:tile(16, 22):remove()
			elseif tick == 510 then
				turret("wave"):handleLiquid(nil, Vars.content:liquid("water"), 10)
			elseif tick == 560 then
				Fires.create(Vars.world:tile(14, 18))
			elseif tick == 640 then
				turret("arc"):control(LAccess.shoot, 30, 30, 1, 0)
			elseif tick == 700 then
				turret("salvo"):damage(30)
				turret("salvo"):handleItem(nil, item("graphite"))
				turret("duo"):applyBoost(2, 50)
			elseif tick == 760 then
				-- a bullet of the other team's, over the segment
				Vars.content
					:block("hail").ammoTypes
					:get(item("graphite"))
					:create(nil, Team.crux, at.segment * 8 - 60, 12 * 8, 0)
			elseif tick == 800 then
				turret("lancer"):control(LAccess.enabled, 0, 0, 0, 0)
			elseif tick == 830 then
				unit("dagger", 14, 20)
			end
			world:step()
			local line = {}
			for _, name in TURRETS do
				local build = Vars.world:build(at[name], 12)
				if build ~= nil and build.block.name == name then
					Idle.settled(build)
					table.insert(line, `{name} {told(build)}`)
				end
			end
			if tick % 10 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	world:close()
	assert.truthy(ok, err)
	return lines, checked, updates
end

-- Somebody hovers near these, out of their range, and now and then comes in: each time as many ticks after they last looked as they can be.
local NEAR = { "duo", "hail", "lancer", "wave" }

local function hover(resting: boolean, watching: boolean, length: number): ({ string }, any, number)
	Idle.on = resting
	local blocks: { any } = {
		{ block = "core-shard", x = 60, y = 8, team = "sharded" },
		{ block = "power-source", x = 20, y = 17, team = "sharded" },
	}
	for i, name in NEAR do
		table.insert(blocks, { block = name, x = 10 + i * 4, y = 12, team = "sharded" })
	end
	local world = Api.createWorld({ map = { width = 120, height = 90, blocks = blocks }, mode = "sandbox", seed = 3 })
	local checked = if watching then check(load) else nil
	local lines, updates = {}, 0
	local ok, err = pcall(function()
		local turrets = {}
		for i in NEAR do
			local build = Vars.world:build(10 + i * 4, 12)
			local update = build.updateTile
			build.updateTile = function(self: any)
				updates += 1
				update(self)
			end
			turrets[i] = build
		end
		local duo, hail, lancer, wave = turrets[1], turrets[2], turrets[3], turrets[4]
		Vars.world:build(20, 17):configured(nil, lancer:pos())
		duo:handleItem(nil, item("copper"))
		hail:handleItem(nil, item("graphite"))
		wave:handleLiquid(nil, Vars.content:liquid("water"), 10)
		-- None has a weapon, and none dies: it is the turrets that this is about.
		local come: any = Vars.content:unit("dagger"):spawn(Team.crux, 20 * 8, 70 * 8)
		for tick = 1, if length == 1 and not watching then 1150 else 620 do
			local phase = tick % 53
			come.health = come.maxHealth
			-- 53 and 20 have no factor in common
			come:set(20 * 8, if phase < 7 and tick > 200 then 18 * 8 else (if tick < 60 then 70 else 50) * 8)
			come.vel:setZero()
			if tick == 300 then
				duo:applyBoost(2, 70)
			elseif tick == 400 then
				duo:handleItem(nil, item("graphite"))
			elseif tick == 450 then
				duo:control(LAccess.shoot, 14, 40, 1, 0)
			elseif tick == 700 then
				hail:control(LAccess.enabled, 0, 0, 0, 0)
			elseif tick == 730 then
				hail:control(LAccess.enabled, 1, 0, 0, 0)
			elseif tick == 800 then
				lancer.power:setStatus(0.5)
			elseif tick == 900 then
				wave:handleLiquid(nil, Vars.content:liquid("water"), 5)
			end
			if tick > 960 and tick <= 1040 then
				world:step(tick % 3 + 1, tick % 3 + 1)
			else
				world:step(length, length)
			end
			local line = {}
			for i, build in turrets do
				Idle.settled(build)
				table.insert(line, `{NEAR[i]} {told(build)}`)
			end
			if tick % 10 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	world:close()
	assert.truthy(ok, err)
	return lines, checked, updates
end

-- Two waves with water, and fires that start and end near the one, near the other and far from both. Returns what the waves are in each
-- tick, and how many updates each had by what burns: far away, near the first one, nothing.
local function burn(resting: boolean, watching: boolean): ({ string }, any, { [string]: { number } })
	Idle.on = resting
	local blocks: { any } = {
		{ block = "core-shard", x = 80, y = 8, team = "sharded" },
		{ block = "wave", x = 12, y = 12, team = "sharded" },
		{ block = "wave", x = 60, y = 12, team = "sharded" },
	}
	local world = Api.createWorld({ map = { width = 200, height = 60, blocks = blocks }, mode = "sandbox", seed = 3 })
	local checked = if watching then check(load) else nil
	local lines, updates = {}, {}
	local ok, err = pcall(function()
		local waves = { Vars.world:build(12, 12), Vars.world:build(60, 12) }
		local phase = "before"
		for i, build in waves do
			build:handleLiquid(nil, Vars.content:liquid("water"), 10)
			local update = build.updateTile
			build.updateTile = function(self: any)
				local counts = updates[phase]
				if counts == nil then
					counts = { 0, 0 }
					updates[phase] = counts
				end
				counts[i] += 1
				update(self)
			end
		end
		local far, near = Vars.world:tile(180, 40), { Vars.world:tile(12, 18), Vars.world:tile(12, 7) }
		for tick = 1, 900 do
			if tick == 150 then
				phase = "far"
				Fires.create(far)
			elseif tick == 400 then
				phase = "both"
				-- as near as each other, in one column: Java comes to the lower one first
				Fires.create(near[1])
				Fires.create(near[2])
			elseif tick == 560 then
				for _, tile in { far, near[1], near[2] } do
					local fire = Fires.get(tile)
					if fire ~= nil then
						fire:remove()
					end
				end
				phase = "settles"
			elseif tick == 700 then
				phase = "none"
			end
			if tick >= 400 and tick % 5 == 0 and tick < 600 then
				-- one that runs dry keeps the target it has
				waves[1].liquids:set(Vars.content:liquid("water"), 10)
			end
			if tick > 150 and tick < 560 and tick % 50 == 0 then
				Fires.create(far)
			end
			if tick > 400 and tick < 560 and tick % 10 == 0 then
				Fires.create(near[1])
				Fires.create(near[2])
			end
			world:step()
			if tick > 400 and tick <= 420 and waves[1].target ~= nil then
				assert.equal(waves[1].target.y, 7 * 8, "the fire that Java finds")
			end
			local line = {}
			for _, build in waves do
				Idle.settled(build)
				table.insert(line, told(build))
			end
			if tick % 10 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
		assert.equal(Vars.world.tiles.burning, 0)
		for at, count in Vars.world.tiles.burns do
			assert.equal(count, 0, `fires kept in square {at}`)
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	world:close()
	assert.truthy(ok, err)
	return lines, checked, updates
end

return keep({ Idle, Time, Vars }, {
	["a turret that puts out fires rests while one burns elsewhere, and sees one that starts near it"] = function()
		local plain, _, all = burn(false, false)
		local rested, _, some = burn(true, false)
		local seen = 0
		for tick, line in plain do
			assert.equal(rested[tick], line, `after {tick} ticks`)
			seen += if tick > 400 and tick <= 560 and string.find(line, " 96,56 ", 1, true) ~= nil then 1 else 0
		end
		assert.truthy(seen > 20, `it aimed at the fire in {seen} ticks`)
		assert.equal(all.far[1], 250)
		-- the net under a forgotten wake is all that may ask them
		assert.truthy(some.far == nil or some.far[1] + some.far[2] <= 8, "none has an update for a fire far away")
		assert.truthy(some.both[2] <= 16, `the other one had {some.both[2]} of {all.both[2]}`)
		assert.truthy(
			some.none == nil or some.none[1] <= 8,
			`and none after the last fire: {(some.none or { 0 })[1]} of {all.none[1]}`
		)
	end,

	["and its rests are what its updates would have been"] = function()
		local _, checked = burn(true, true)
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		assert.truthy((checked.checked.wave or 0) > 900, `{checked.checked.wave or 0} were checked`)
	end,

	["turrets are the same in every tick whether they rest or not"] = function()
		local plain, _, all = play(false, false)
		local rested, _, some = play(true, false)
		for tick, line in plain do
			assert.equal(rested[tick], line, `after {tick} ticks`)
		end
		for _, name in TURRETS do
			assert.truthy(some[name] < all[name] * 0.75, `{name}: {some[name]} updates of {all[name]}`)
		end
	end,

	["a turret's rest is what its updates would have been"] = function()
		local _, checked = play(true, true)
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		for _, name in TURRETS do
			assert.truthy((checked.checked[name] or 0) > 200, `{name} was checked {checked.checked[name] or 0} times`)
		end
	end,

	["a turret with somebody near looks when its timer comes round, and rests until then"] = function()
		for _, length in { 1, 3 } do
			local plain, _, all = hover(false, false, length)
			local rested, _, some = hover(true, false, length)
			local seen = 0
			for tick, line in plain do
				assert.equal(rested[tick], line, `after {tick} ticks of {length}`)
				seen += if string.find(line, " %d+%.?%d*,", 1) ~= nil then 1 else 0
			end
			assert.truthy(seen > 40, `one has a target in {seen} ticks only`)
			assert.truthy(some < all * 0.8, `{some} updates of {all}`)
		end
	end,

	["and that rest too is what its updates would have been"] = function()
		local _, checked = hover(true, true, 1)
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		for _, name in NEAR do
			assert.truthy((checked.checked[name] or 0) > 200, `{name} was checked {checked.checked[name] or 0} times`)
		end
	end,

	["no timer comes round before its time is up, however long a client has played"] = function()
		local f32 = function(x: number): number
			return vector.create(x, 0, 0).x
		end
		for _, start in { 0, 1000.3, 216000.7, 5184000.5, 15000001 } do
			for _, delta in { 1, 3, 0.25, 0.4, 0.99, 1.01, 1.7 } do
				local raw = start
				local now = f32(raw)
				local build = { timerField = { times = { now } } }
				local passes = 0
				Time.delta, Time.time = f32(delta), now
				local left = Idle.left(build, 0, 20)
				assert.truthy(left <= 20, `{left} of 20`)
				while f32(now - build.timerField.times[1]) < 20 and passes < 200 do
					raw += Time.delta
					now = f32(raw)
					passes += 1
				end
				assert.truthy(
					passes == 200 or passes * Time.delta >= left,
					`from {start} by {delta}: round after {passes * Time.delta}, and said {left}`
				)
			end
		end
		Time.time, Time.delta = 5, 1
		assert.equal(Idle.left({ timerField = { times = { 9 } } }, 0, 20), 0, "a clock that went back")
		Time.time = 14
		assert.equal(math.ceil(Idle.left({ timerField = { times = { 9 } } }, 0, 20)), 15)
	end,
})
