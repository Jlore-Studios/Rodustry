--!strict
-- Rodustry: original file (GPL-3.0).
-- What rests though something goes on around it (Idle.luau): projectors and generators whose items come and go while they still
-- have one, routers that are as level as a float shows, lights, and factories before their time. Each is what it would be if
-- nothing rested, with one tick in an update and with four, and each rest is what the updates would have been
-- (tools/bases/check.luau).
local Api = require("../../../src/api")
local Drawf: any = require("../../../src/core/graphics/Drawf")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Mathf: any = require("../../../src/core/arc/math/Mathf")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local keep = require("../../keep")

local function load(path: string): any
	return (require :: any)("../../../" .. path)
end

-- In how many of their updates they may be awake at the most. The projectors' items change in every other one.
local KINDS: { [string]: number } = {
	["mend-projector"] = 0.25,
	["force-projector"] = 0.4,
	["rtg-generator"] = 0.15,
	["liquid-router"] = 0.3,
	illuminator = 0.1,
	["ground-factory"] = 0.6,
}

local UPDATES = 700

-- With `two`, a mend projector takes two of its items at once.
local function play(
	resting: boolean,
	watching: boolean,
	length: number,
	two: boolean?
): ({ string }, any, { [string]: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 50, y = 50, team = "sharded" } }
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	place("mend-projector", 5, 5)
	place("mend-projector", 10, 5)
	place("force-projector", 16, 5)
	place("rtg-generator", 22, 5)
	place("illuminator", 28, 5)
	place("overdrive-projector", 32, 5)
	place("ground-factory", 40, 5)
	for _, x in { 5, 10, 16, 28, 32, 40 } do
		place("power-source", x, 9)
	end
	for x = 5, 12 do
		place("liquid-router", x, 20)
	end
	local world = Api.createWorld({
		map = { width = 60, height = 60, blocks = blocks } :: any,
		mode = "survival",
		seed = 5,
	})
	local checked = if watching then check(load) else nil
	local lines, updates = {}, {}
	local mender = Vars.content:block("mend-projector")
	local stacks: { any } = {}
	for _, cons in mender.consumers do
		if cons.items ~= nil then
			table.insert(stacks, cons.items[1])
		end
	end
	local ok, err = pcall(function()
		local content, rules = Vars.content, Vars.state.rules
		assert.equal(#stacks, 1)
		if two then
			stacks[1].amount = 2
			mender.consumePlan = nil
		end
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		for _, build in Groups.build do
			local name, update = build.block.name, build.updateTile
			build.updateTile = function(self: any)
				updates[name] = (updates[name] or 0) + 1
				update(self)
			end
		end
		for _, x in { 5, 10, 16, 28, 32, 40 } do
			at(x, 9):configured(nil, at(x, 5):pos())
		end
		rules.unitFactoryActivationDelay = 500 * length
		at(40, 5):configured(nil, content:unit("dagger"))
		at(40, 5).items:add(content:item("silicon"), 10)
		at(40, 5).items:add(content:item("lead"), 10)
		local phase, thorium = content:item("phase-fabric"), content:item("thorium")
		at(5, 5).items:add(phase, 4)
		at(16, 5).items:add(phase, 6)
		at(22, 5).items:add(thorium, 6)
		at(5, 20).liquids:add(content:liquid("water"), 17.3)
		local began: number? = nil
		for tick = 1, UPDATES do
			-- as unloaders pass them around, down to none and up again
			local many = if tick % 100 < 60 then 2 else 0
			for _, one in { { at(5, 5), phase }, { at(10, 5), phase }, { at(16, 5), phase }, { at(22, 5), thorium } } do
				local items, item = one[1].items, one[2]
				if tick % 2 == 0 then
					items:add(item, 1)
				elseif items:get(item) > many then
					items:remove(item, 1)
				end
			end
			if tick == 200 then
				at(32, 5).tile:remove()
			elseif tick == 350 then
				-- they may begin sooner than it was said
				rules.unitFactoryActivationDelay = 400 * length
			elseif tick == 300 then
				at(9, 20).liquids:remove(content:liquid("water"), 1)
			elseif tick == 450 then
				at(28, 9).tile:remove()
			end
			world:step(length, length)
			if began == nil and at(40, 5).progressField > 0 then
				began = tick
			end
			-- it is drawn as it is by now, before anyone else has it settled
			local light, radius = at(28, 5), -1
			local draws = Drawf.light
			Drawf.light = function(_x: number, _y: number, of: number)
				radius = of
			end
			local drawn, why = pcall(light.drawLight, light)
			Drawf.light = draws
			assert.truthy(drawn, why)
			local line = { `{Mathf.rand.seed0hi} {Mathf.rand.seed0lo} {radius}` }
			for _, build in Groups.build do
				table.insert(line, `{build:sense(LAccess.progress)}`)
				Idle.settled(build)
				table.insert(
					line,
					`{build.block.name} {build.tile.x} {build.efficiency} {build.optionalEfficiency} {build.timeScale} {build.phaseHeat} {build.charge} `
						.. `{build.generateTime} {build.productionEfficiency} {build.smoothTime} {build.speedScl} {build.progressField} `
						.. `{build.items and build.items:total()} {build.liquids and build.liquids:currentAmount()}`
				)
			end
			if tick % 50 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
		assert.truthy(began == 400 or began == 401, `the factory began after {began} updates`)
		assert.truthy(at(5, 5).phaseHeat > 0)
	end)
	for _, stack in stacks do
		stack.amount = 1
	end
	mender.consumePlan = nil
	if checked ~= nil then
		checked:stop()
	end
	world:close()
	assert.truthy(ok, err)
	return lines, checked, updates
end

local tests: { [string]: () -> () } = {}
for _, length in { 1, 4 } do
	tests[`a base is the same whether its buildings rest or not, with {length} ticks in an update`] = function()
		local plain, _, all = play(false, false, length)
		local rested, _, some = play(true, false, length)
		for tick, line in plain do
			assert.equal(rested[tick], line, `after {tick} updates`)
		end
		for name, most in KINDS do
			assert.truthy(some[name] < all[name] * most, `{name}: {some[name]} updates of {all[name]}`)
		end
	end
	tests[`a rest is what the updates would have been, with {length} ticks in each`] = function()
		local _, checked = play(true, true, length)
		for _, wrong in checked.wrong do
			error(`{wrong.count} times: {wrong.first}`)
		end
		for name in KINDS do
			assert.truthy((checked.checked[name] or 0) > 50, `{name} was checked {checked.checked[name] or 0} times`)
		end
	end
end

tests["one that takes two of an item at once goes by how many there are"] = function()
	local plain = play(false, false, 1, true)
	local rested = play(true, false, 1, true)
	for tick, line in plain do
		assert.equal(rested[tick], line, `after {tick} updates`)
	end
end

-- The updates in which a factory's progress changes, when it may begin after so many ticks.
local function begins(resting: boolean, length: number, delay: number): ({ string }, number)
	Idle.on = resting
	local world = Api.createWorld({
		map = {
			width = 30,
			height = 30,
			blocks = {
				{ block = "core-shard", x = 20, y = 20, team = "sharded" },
				{ block = "ground-factory", x = 5, y = 5, team = "sharded" },
				{ block = "power-source", x = 5, y = 9, team = "sharded" },
			},
		} :: any,
		mode = "survival",
		seed = 5,
	})
	local lines, updates = {}, 0
	local ok, err = pcall(function()
		local factory = Vars.world:build(5, 5)
		Vars.state.rules.unitFactoryActivationDelay = delay
		Vars.world:build(5, 9):configured(nil, factory:pos())
		factory:configured(nil, Vars.content:unit("dagger"))
		factory.items:add(Vars.content:item("silicon"), 10)
		factory.items:add(Vars.content:item("lead"), 10)
		local update = factory.updateTile
		factory.updateTile = function(self: any)
			updates += 1
			update(self)
		end
		for tick = 1, delay // length + 5 do
			world:step(length, length)
			Idle.settled(factory)
			lines[tick] = `{factory.progressField} {factory.speedScl} {factory.efficiency}`
		end
		assert.truthy(factory.progressField > 0, `{length} ticks an update: it never began after {delay} ticks`)
	end)
	world:close()
	assert.truthy(ok, err)
	return lines, updates
end

-- The time comes between two updates, or in one, and nothing else asks the factory again before it does.
tests["a factory begins in the update in which its time comes, however long the updates are"] = function()
	for length = 1, 4 do
		for delay = 100, 104 do
			local plain, all = begins(false, length, delay)
			local rested, some = begins(true, length, delay)
			for tick, line in plain do
				assert.equal(rested[tick], line, `{length} ticks an update, from {delay} on: after {tick} updates`)
			end
			assert.truthy(some < all * 0.7, `{length} ticks an update, from {delay} on: {some} updates of {all}`)
		end
	end
end

return keep({ Idle, Mathf, Time, Vars }, tests)
