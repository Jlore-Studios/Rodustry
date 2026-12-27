--!strict
-- Rodustry: original file (GPL-3.0).
-- Conduits, what gives through a liquid junction, bridges whose link leads nowhere, what waits for gates in a row, turrets that
-- are given coolant, crafters, unit factories and reconstructors rest while nothing comes of their updates (Idle.luau). Whatever
-- ends that wakes them: a base in which it all happens is the same in each tick whether its buildings rest or not, and each rest
-- is what the updates would have been (tools/bases/check.luau).
local Api = require("../../../src/api")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Mathf: any = require("../../../src/core/arc/math/Mathf")
local Team: any = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local keep = require("../../keep")

local function load(path: string): any
	return (require :: any)("../../../" .. path)
end

-- Those that have to rest for a part of the time, and in how many of their updates at the most they may be awake.
local KINDS: { [string]: number } = {
	conduit = 0.8,
	["plated-conduit"] = 0.8,
	["liquid-router"] = 0.8,
	["bridge-conveyor"] = 0.7,
	hail = 0.5,
	["silicon-smelter"] = 0.7,
	["cryofluid-mixer"] = 0.9,
	["ground-factory"] = 0.8,
	["additive-reconstructor"] = 0.9,
}

local UPDATES = 1100

local function play(resting: boolean, watching: boolean, length: number): ({ string }, any, { [string]: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 70, y = 70, team = "sharded" } }
	local function place(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded", rotation = rotation or 0 })
	end
	-- Conduits into a container that fills up, of each kind.
	for row, kind in { "conduit", "plated-conduit" } do
		local y = row * 4
		place("liquid-router", 5, y)
		for x = 6, 9 do
			place(kind, x, y)
		end
		place("liquid-container", 10, y)
	end
	-- Through junctions: to a conduit, to where nothing stands yet, and from a router.
	place("conduit", 20, 4)
	place("liquid-junction", 21, 4)
	place("conduit", 22, 4)
	place("liquid-router", 23, 4)
	place("conduit", 20, 8)
	place("liquid-junction", 21, 8)
	place("liquid-junction", 22, 8)
	place("liquid-router", 30, 4)
	place("liquid-junction", 31, 4)
	-- Two that find another liquid there.
	for y = 4, 8, 4 do
		place("conduit", 40, y)
		place("liquid-junction", 41, y)
		place("liquid-router", 42, y)
	end
	-- Two that are level with what stands there, behind two junctions: a change of that is told no further than two steps.
	for y = 8, 12, 4 do
		place(if y == 8 then "liquid-router" else "conduit", 30, y)
		place("liquid-junction", 31, y)
		place("liquid-junction", 32, y)
		place("liquid-router", 33, y)
	end
	-- A bridge that leads to a wall, one to where nothing stands, and one off the map. Each is full, and another waits for it.
	for row = 1, 3 do
		local y = 12 + row * 4
		place("bridge-conveyor", 3, y)
		place("bridge-conveyor", 6, y)
	end
	place("copper-wall", 9, 16)
	-- Bridges that dump into gates in a row, in front of what is full.
	place("bridge-conveyor", 20, 16)
	place("overflow-gate", 21, 16)
	place("inverted-sorter", 22, 16)
	place("container", 23, 16)
	place("bridge-conveyor", 20, 20)
	place("sorter", 21, 20)
	place("conveyor", 22, 20)
	-- far from what is not of its team
	place("hail", 70, 10)
	-- Crafters: one that nobody takes from, one beside a container, and one that makes a liquid.
	place("silicon-smelter", 5, 32)
	place("silicon-smelter", 15, 32)
	place("container", 17, 32)
	place("cryofluid-mixer", 25, 32)
	place("liquid-router", 27, 32)
	place("ground-factory", 35, 32)
	place("additive-reconstructor", 38, 32)
	place("ground-factory", 35, 40)
	for _, x in { 5, 15, 25, 36 } do
		place("power-source", x, 36)
	end
	local world = Api.createWorld({
		map = { width = 80, height = 80, blocks = blocks } :: any,
		mode = "survival",
		seed = 11,
	})
	local checked = if watching then check(load) else nil
	local lines, updates = {}, {}
	local ok, err = pcall(function()
		local content = Vars.content
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		local function put(block: string, x: number, y: number, team: any, rotation: number?)
			Vars.world:tile(x, y):setNet(content:block(block), team, rotation or 0)
		end
		local function give(x: number, y: number, item: string, amount: number)
			at(x, y).items:add(content:item(item), amount)
		end
		local function pour(x: number, y: number, liquid: string, amount: number)
			at(x, y).liquids:add(content:liquid(liquid), amount)
		end
		local sharded = at(70, 70).team
		for _, build in Groups.build do
			local name, update = build.block.name, build.updateTile
			build.updateTile = function(self: any)
				updates[name] = (updates[name] or 0) + 1
				update(self)
			end
		end
		for _, x in { 5, 15, 25 } do
			at(x, 36):configured(nil, at(x, 32):pos())
		end
		for _, to in { { 35, 32 }, { 38, 32 }, { 35, 40 } } do
			at(36, 36):configured(nil, at(to[1], to[2]):pos())
		end
		for _, y in { 4, 8 } do
			pour(5, y, "water", 20)
			pour(10, y, "water", at(10, y).block.liquidCapacity * 0.9)
		end
		for _, from in { { 20, 4 }, { 20, 8 }, { 30, 4 }, { 23, 4 } } do
			pour(from[1], from[2], "water", 9)
		end
		for y = 4, 8, 4 do
			pour(40, y, "water", 9)
			pour(42, y, "oil", 5)
		end
		for y = 8, 12, 4 do
			pour(30, y, "water", 5)
			pour(33, y, "water", 20)
		end
		for row = 1, 3 do
			local y = 12 + row * 4
			at(6, y).link = if row == 3 then Vars.world:packArray(-5, 3) else Vars.world:tile(9, y):pos()
			at(3, y):configured(nil, at(6, y):pos())
			give(3, y, "copper", 5)
			give(6, y, "copper", at(6, y).block.itemCapacity)
		end
		give(20, 16, "copper", 8)
		give(20, 20, "copper", 8)
		at(22, 20):handleStack(content:item("copper"), 4, nil)
		give(23, 16, "copper", 300)
		at(70, 10):handleItem(at(70, 70), content:item("graphite"))
		for x = 5, 15, 10 do
			give(x, 32, "coal", 10)
			give(x, 32, "sand", 20)
		end
		give(17, 32, "silicon", 299)
		give(25, 32, "titanium", 10)
		pour(25, 32, "water", 30)
		pour(27, 32, "cryofluid", 20)
		pour(25, 32, "cryofluid", 36)

		local events: { [number]: () -> () } = {
			-- what a conduit gives to is drained, turned off, and gone
			[300] = function()
				at(10, 4).liquids:remove(content:liquid("water"), 200)
				at(10, 8).liquids:remove(content:liquid("water"), 200)
			end,
			[420] = function()
				at(9, 4):control(LAccess.enabled, 0, 0, 0, 0)
			end,
			[430] = function()
				at(9, 4):control(LAccess.enabled, 1, 0, 0, 0)
			end,
			[500] = function()
				at(10, 8).tile:remove()
				at(8, 4).tile:remove()
			end,
			-- behind a junction something comes to stand: another team's, and one's own
			[310] = function()
				put("conduit", 23, 8, Team.crux)
			end,
			[400] = function()
				at(23, 8).tile:remove()
			end,
			[450] = function()
				put("conduit", 23, 8, sharded)
			end,
			[330] = function()
				put("liquid-router", 32, 4, Team.crux)
			end,
			[460] = function()
				at(32, 4).tile:remove()
			end,
			[480] = function()
				put("liquid-router", 32, 4, sharded)
			end,
			[470] = function()
				at(23, 4).liquids:clear()
			end,
			[410] = function()
				at(42, 4).liquids:clear()
				at(42, 8).tile:remove()
				at(33, 8).tile:remove()
				at(33, 12).tile:remove()
			end,
			[425] = function()
				put("liquid-router", 42, 8, sharded)
				put("liquid-router", 33, 8, sharded)
				put("liquid-router", 33, 12, sharded)
			end,
			-- the mixer is full, and what it gives to isn't any more
			[530] = function()
				at(27, 32).liquids:clear()
			end,
			[600] = function()
				at(21, 4):control(LAccess.enabled, 0, 0, 0, 0)
			end,
			[620] = function()
				at(23, 4).liquids:clear()
			end,
			[650] = function()
				at(21, 4):control(LAccess.enabled, 1, 0, 0, 0)
			end,
			-- the other end of each bridge is built
			[340] = function()
				at(9, 16).tile:remove()
			end,
			[360] = function()
				put("bridge-conveyor", 9, 16, sharded)
			end,
			[380] = function()
				put("bridge-conveyor", 9, 20, sharded)
			end,
			[390] = function()
				at(6, 24):configured(nil, -1)
				put("conveyor", 7, 24, sharded)
			end,
			-- the gates have somewhere to give to
			[350] = function()
				at(23, 16).items:remove(content:item("copper"), 50)
			end,
			[370] = function()
				at(22, 20).tile:remove()
			end,
			[385] = function()
				put("container", 22, 20, sharded)
			end,
			-- somebody takes what was made, and there is more to make it of
			[550] = function()
				at(5, 32).items:clear()
				at(17, 32).items:clear()
			end,
			[640] = function()
				give(5, 32, "coal", 6)
				give(5, 32, "sand", 12)
			end,
			[655] = function()
				-- as a player's team sees it for the first time
				local nothing = setmetatable({}, {
					__index = function()
						return function() end
					end,
				})
				local renderer, player = Vars.renderer, Vars.player
				Vars.renderer, Vars.player = { blocks = nothing, minimap = nothing }, { team = sharded }
				at(5, 32):updateFogVisibility()
				Vars.renderer, Vars.player = renderer, player
			end,
			[700] = function()
				at(5, 32):control(LAccess.enabled, 0, 0, 0, 0)
			end,
			[720] = function()
				at(5, 32):control(LAccess.enabled, 1, 0, 0, 0)
			end,
			[560] = function()
				at(27, 32).liquids:clear()
				at(25, 32).liquids:clear()
				pour(25, 32, "water", 30)
			end,
			-- a unit is ordered, built, and handed on; then it may not be built any more
			[355] = function()
				at(35, 32):configured(nil, content:unit("dagger"))
				at(35, 40):configured(nil, content:unit("dagger"))
				give(35, 32, "silicon", 10)
				give(35, 32, "lead", 10)
			end,
			[455] = function()
				-- nearly done
				local factory = at(35, 32)
				Idle.changed(factory)
				factory.progressField = factory.block.plans:get(factory.currentPlan).time - 50
			end,
			[520] = function()
				give(38, 32, "silicon", 40)
				give(38, 32, "graphite", 40)
			end,
			[740] = function()
				local reconstructor = at(38, 32)
				-- with more ticks in an update it was done long ago
				if reconstructor.payload ~= nil then
					Idle.changed(reconstructor)
					reconstructor.progressField = reconstructor.block.constructTime - 20
				end
			end,
			[900] = function()
				Vars.state.rules.bannedUnits:add(content:unit("dagger"))
			end,
		}
		for tick = 1, UPDATES do
			local event = events[tick]
			if event ~= nil then
				event()
			end
			if tick % 7 == 0 then
				-- coolant that a turret has no use for
				pour(70, 10, "water", 0.05)
			end
			world:step(length, length)
			local line = { `{Mathf.rand.seed0hi} {Mathf.rand.seed0lo}` }
			for _, build in Groups.build do
				Idle.settled(build)
				local held = if build.liquids ~= nil then build.liquids:current() else nil
				local payload = build.payload
				table.insert(
					line,
					`{build.block.name} {build.tile.x} {build.tile.y} {build.efficiency} {build.warmupField} {build.progressField} `
						.. `{build.totalProgressField} {build.cdump} {build.items and build.items:total()} {held and held.name} `
						.. `{held and build.liquids:get(held)} {build.smoothLiquid} {build.sleeping} {build.speedScl} {build.time} `
						.. `{build.currentPlan} {payload and payload.unit and payload.unit.type.name} {build.hadValidLink}`
				)
			end
			if tick % 50 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
		-- what was to happen did
		assert.equal(Groups.unit:size(), 1, "units")
		assert.equal(Groups.unit:first().type.name, "mace")
		assert.truthy(at(5, 32).items:get(content:item("silicon")) > 0, "silicon was made")
		assert.truthy(at(23, 8).liquids:currentAmount() > 0, "water came through the junctions")
		assert.truthy(at(32, 4).liquids:currentAmount() > 0, "and through the one")
		for y = 4, 8, 4 do
			assert.truthy(at(42, y).liquids:currentAmount() > 0, "and to where oil was")
			assert.truthy(at(33, y + 4).liquids:currentAmount() > 0, "and to what is new there")
		end
		for _, y in { 16, 20 } do
			assert.truthy(at(9, y).items:total() > 0, "the bridges lead somewhere")
		end
	end)
	if checked ~= nil then
		checked:stop()
	end
	world:close()
	assert.truthy(ok, err)
	return lines, checked, updates
end

-- The first line that two texts differ in.
local function differ(a: string, b: string): string?
	local ours, theirs = string.split(a, "\n"), string.split(b, "\n")
	for i = 1, math.max(#ours, #theirs) do
		if ours[i] ~= theirs[i] then
			return `{ours[i]}, not {theirs[i]}`
		end
	end
	return nil
end

local tests: { [string]: () -> () } = {}
for _, length in { 1, 4 } do
	tests[`all of it happens in the same tick whether they rest or not, with {length} in an update`] = function()
		local plain, _, all = play(false, false, length)
		local rested, _, some = play(true, false, length)
		for tick, line in plain do
			local wrong = differ(rested[tick], line)
			assert.truthy(wrong == nil, `after {tick} updates: {wrong}`)
		end
		for name, most in KINDS do
			assert.truthy((some[name] or 0) < all[name] * most, `{name}: {some[name]} updates of {all[name]}`)
		end
	end
	tests[`a rest of any of them is what the updates would have been, with {length} ticks in each`] = function()
		local _, checked = play(true, true, length)
		for name, wrong in checked.wrong do
			error(`{name}, {wrong.count} times: {wrong.first}`)
		end
		for name in KINDS do
			assert.truthy((checked.checked[name] or 0) > 50, `{name} was checked {checked.checked[name] or 0} times`)
		end
	end
end

-- A world processor's rule holds from its turn on: factories whose turn is still to come in that tick go by it, as those that never rest do.
tests["what a processor says that units cost, and which may be built, holds at once for a factory that rests"] = function()
	local function run(resting: boolean): string
		Idle.on = resting
		local blocks: { any } = {
			{ block = "ground-factory", x = 5, y = 5, team = "sharded", rotation = 0 },
			{ block = "world-processor", x = 5, y = 10, team = "sharded" },
			{ block = "ground-factory", x = 5, y = 15, team = "sharded", rotation = 0 },
			{ block = "core-shard", x = 30, y = 30, team = "sharded" },
		}
		for _, y in { 5, 15 } do
			table.insert(blocks, { block = "power-source", x = 7, y = y, team = "sharded" })
		end
		local world =
			Api.createWorld({ map = { width = 40, height = 40, blocks = blocks }, mode = "survival", seed = 3 })
		local lines, rested = {}, 0
		local ok, err = pcall(function()
			local function at(x: number, y: number): any
				return Vars.world:build(x, y)
			end
			local processor, last = at(5, 10), at(5, 15)
			for _, y in { 5, 15 } do
				at(5, y):configured(nil, Vars.content:unit("dagger"))
			end
			local says = {
				[20] = "setrule unitCost 0 @sharded",
				[40] = "setrule unitCost 1 @sharded",
				[60] = "setrule ban @dagger",
				[80] = "setrule unban @dagger",
			}
			for tick = 1, 100 do
				if says[tick] ~= nil then
					processor:updateCode(says[tick] .. "\nstop\n")
				end
				if tick == 90 then
					at(5, 5):configured(nil, Vars.content:unit("dagger"))
					last:configured(nil, Vars.content:unit("dagger"))
				end
				if Idle.rests(last) then
					rested += 1
				end
				world:step(1, 1)
				for _, y in { 5, 15 } do
					local factory = at(5, y)
					Idle.settled(factory)
					table.insert(
						lines,
						`{tick} {y}: {factory.currentPlan} {factory.efficiency} {factory.progressField} {factory.speedScl}`
					)
				end
			end
		end)
		world:close()
		assert.truthy(ok, err)
		assert.truthy((rested > 40) == resting, `it rested in {rested} ticks`)
		return table.concat(lines, "\n")
	end
	local difference = differ(run(false), run(true))
	assert.truthy(difference == nil, difference)
end

return keep({ Idle, Mathf, Time, Vars }, tests)
