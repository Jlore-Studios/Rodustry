--!strict
-- Rodustry: original file (GPL-3.0).
-- What is kept for the buildings that rest, and for those that are asked often, goes with them: once a world is closed and another
-- there, or a building is removed, nothing holds it. Luau has no ephemerons, so a table with weak keys whose values lead back to
-- the key holds both for ever.
local Api = require("../../../src/api")
local Idle: any = require("../../../src/core/entities/Idle")
local LandingPad: any = require("../../../src/core/world/blocks/campaign/LandingPad")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")

local function weak(): { [any]: string }
	return setmetatable({}, { __mode = "k" }) :: any
end

-- Has the collector run, for which Lune has no call, until nothing is left or it went over everything several times.
local function collected(probe: { [any]: string }): string
	for _ = 1, 60 do
		if next(probe) == nil then
			break
		end
		for _ = 1, 100000 do
			local _ = { {} }
		end
	end
	local left = {}
	for _, name in probe do
		if table.find(left, name) == nil then
			table.insert(left, name)
		end
	end
	table.sort(left)
	return table.concat(left, ", ")
end

local function open(): any
	local blocks: { any } = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
	local function place(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded", rotation = rotation })
	end
	-- an unloader and a conveyor that ask a gate, which leads to a turret and a bridge
	place("container", 5, 5)
	place("unloader", 7, 5)
	place("overflow-gate", 8, 5)
	place("duo", 9, 5)
	place("bridge-conveyor", 8, 6)
	place("conveyor", 8, 4, 1)
	place("overdrive-projector", 12, 5)
	place("power-source", 12, 8)
	place("mender", 15, 5)
	place("landing-pad", 20, 20)
	local world = Api.createWorld({ map = { width = 40, height = 40, blocks = blocks }, mode = "sandbox", seed = 1 })
	local container, source = Vars.world:build(5, 5), Vars.world:build(12, 8)
	container.items:add(Vars.content:item("graphite"), 100)
	source:configured(nil, Vars.world:build(12, 5):pos())
	return world
end

type Placed = { string | number }

-- What is left of a world of these once it is closed, and one with nothing but a core has run in its place: that one overwrites nothing
-- that a module still holds, as a world like the first would.
local function leftOf(placed: { Placed }, prepare: () -> ()): string
	local core = { block = "core-shard", x = 30, y = 30, team = "sharded" }
	local blocks: { any } = { core }
	for _, one in placed do
		table.insert(blocks, { block = one[1], x = one[2], y = one[3], team = "sharded", rotation = one[4] })
	end
	local probe = weak()
	local function run(list: { any }, steps: number, before: (() -> ())?)
		local world = Api.createWorld({ map = { width = 40, height = 40, blocks = list }, mode = "sandbox", seed = 1 })
		if before ~= nil then
			before()
			for _, one in placed do
				local build = Vars.world:build(one[2], one[3])
				probe[build] = build.block.name
			end
		end
		world:step(steps)
		return world
	end
	run(blocks, 150, prepare):close()
	assert.truthy(next(probe) ~= nil)
	local empty = run({ core }, 240)
	local left = collected(probe)
	empty:close()
	return left
end

local function fill(x: number, y: number, item: string, amount: number)
	Vars.world:build(x, y).items:add(Vars.content:item(item), amount)
end

return keep({ Idle, Time, Vars }, {
	["an empty world holds nothing of one with bridges that nobody takes anything of"] = function()
		local placed: { Placed } = {}
		for row = 0, 2 do
			local y = 5 + row * 6
			table.insert(placed, { "container", 5, y })
			table.insert(placed, { "unloader", 7, y })
			table.insert(placed, { "bridge-conveyor", 8, y })
			table.insert(placed, { "bridge-conveyor", 11, y })
			table.insert(placed, { "duo", 12, y })
			table.insert(placed, { "conveyor", 11, y + 1, 1 })
		end
		local left = leftOf(placed, function()
			for row = 0, 2 do
				local y = 5 + row * 6
				fill(5, y, "graphite", 200)
				fill(11, y, "graphite", 10)
				Vars.world:build(8, y):configured(nil, Vars.world:build(11, y):pos())
			end
		end)
		assert.equal(left, "")
	end,

	["nor of one with an unloader between vaults"] = function()
		local left = leftOf(
			{ { "vault", 5, 5 }, { "unloader", 7, 5 }, { "vault", 9, 5 }, { "conveyor", 7, 6, 1 } },
			function()
				for _, item in { "copper", "lead", "graphite" } do
					fill(5, 5, item, 1000)
					fill(9, 5, item, 1000)
				end
			end
		)
		assert.equal(left, "")
	end,

	["nor of one with a power graph, or crafters that are full"] = function()
		local left = leftOf({
			{ "power-source", 12, 8 },
			{ "mender", 13, 8 },
			{ "silicon-smelter", 15, 9 },
			{ "conveyor", 17, 9, 0 },
			{ "graphite-press", 20, 9 },
		}, function()
			fill(15, 9, "silicon", 10)
			fill(20, 9, "graphite", 10)
			local source = Vars.world:build(12, 8)
			for _, at in { { 13, 8 }, { 15, 9 } } do
				source:configured(nil, Vars.world:build(at[1], at[2]):pos())
			end
		end)
		assert.equal(left, "")
	end,

	["nothing holds a building of a world that is gone"] = function()
		local probe = weak()
		for round = 1, 3 do
			local world = open()
			if round < 3 then
				for x = 0, 39 do
					for y = 0, 39 do
						local build = Vars.world:build(x, y)
						if build ~= nil then
							probe[build] = build.block.name
						end
					end
				end
				assert.truthy(next(probe) ~= nil)
			end
			world:step(150)
			if round == 3 then
				assert.equal(collected(probe), "")
			end
			world:close()
		end
	end,

	["nor does a landing pad's class, which keeps one that never rests"] = function()
		local world = open()
		LandingPad.keeper = Vars.world:build(20, 20)
		world:close()
		open():close()
		assert.equal(LandingPad.keeper, nil)
	end,

	["nor one that was removed"] = function()
		local world = open()
		local probe = weak()
		world:step(100)
		local source = Vars.world:build(12, 8)
		-- Each waits for the container, or for enemies that never come, or keeps what it boosts.
		for _ = 1, 20 do
			for name, at in { unloader = { 4, 5 }, duo = { 4, 12 }, ["overdrive-projector"] = { 12, 11 } } do
				local tile = Vars.world:tile(at[1], at[2])
				tile:setNet(Vars.content:block(name), Vars.state.rules.defaultTeam, 0)
				local build = tile.build
				if name == "duo" then
					build:handleItem(build, Vars.content:item("graphite"))
				elseif name == "overdrive-projector" then
					source:configured(nil, build:pos())
				end
				probe[build] = name
				world:step(100)
				if name == "overdrive-projector" then
					assert.truthy(build.boostedOnes ~= nil, "it found what it boosts")
				end
				tile:remove()
			end
		end
		world:step(40)
		collected(probe)
		local left: { [string]: number } = {}
		for _, name in probe do
			left[name] = (left[name] or 0) + 1
		end
		world:close()
		for name, count in left do
			-- A list of those that wait drops who is gone each time that it has grown by eight.
			assert.truthy(count <= 8, `{count} of 20 are held: {name}`)
		end
	end,
})
