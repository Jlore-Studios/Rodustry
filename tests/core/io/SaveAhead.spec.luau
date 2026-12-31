--!strict
-- Rodustry: original file (GPL-3.0).
-- A save whose long part was written ahead (SaveAhead) is, to the byte, the one that is written in one go: also if something was built,
-- configured, linked, paid or taken meanwhile. Only what plain buildings hold is as old as it was written, and hardly any is written in the end.
local Api = require("../../../src/api")
local Core: any = require("../../../src/core/arc/Core")
local LAccess: any = require("../../../src/core/logic/LAccess")
local LogicBlock: any = require("../../../src/core/world/blocks/logic/LogicBlock")
local SaveAhead = require("../../../src/core/io/SaveAhead")
local SaveIO: any = require("../../../src/core/io/SaveIO")
local Team: any = require("../../../src/core/game/Team")
local Threads: any = require("../../../src/core/arc/util/Threads")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")

local ROUTERS = 200

local function create(): any
	local blocks: { any } = {
		{ block = "core-shard", x = 10, y = 10 },
		{ block = "core-shard", x = 80, y = 70, team = "crux" },
		{ block = "sorter", x = 20, y = 10 },
		{ block = "copper-wall", x = 22, y = 10 },
		{ block = "vault", x = 30, y = 10 },
		{ block = "power-node", x = 20, y = 20 },
		{ block = "power-node", x = 24, y = 20 },
		{ block = "battery", x = 24, y = 24 },
		{ block = "battery", x = 20, y = 24 },
		{ block = "ground-factory", x = 40, y = 10 },
		{ block = "beam-node", x = 70, y = 20 },
		{ block = "world-processor", x = 60, y = 30 },
		{ block = "beam-node", x = 74, y = 20 },
		{ block = "conveyor", x = 50, y = 10 },
	}
	for i = 0, ROUTERS - 1 do
		table.insert(blocks, { block = "router", x = 2 + i % 90, y = 40 + 2 * (i // 90) })
	end
	return Api.createWorld({ map = { width = 101, height = 87, blocks = blocks }, seed = 3 })
end

local function closing(fn: (world: any) -> ()): () -> ()
	return function()
		local world = create()
		local ok, err = (pcall :: any)(fn, world)
		world:close()
		if not ok then
			error(err, 0)
		end
	end
end

-- Writes ahead, and does this each time that it rests, with whether something long comes next.
local function ahead(rests: (long: boolean?) -> ()): any
	return Threads.restingBy(rests, SaveAhead.write)
end

-- Does this once nothing but the rules is to be written ahead.
local function before(change: () -> ()): any
	local changed = false
	local options = ahead(function(long: boolean?)
		if long and not changed then
			changed = true
			change()
		end
	end)
	assert.truthy(changed)
	assert.truthy(options.ahead ~= nil, "it was written ahead")
	return options
end

-- Whether what is saved with that is what is saved without it.
local function same(options: any): boolean
	return buffer.tostring(SaveIO.capture(options)) == buffer.tostring(SaveIO.capture())
end

local function item(name: string): any
	return Vars.content:item(name)
end

local function build(x: number, y: number): any
	return Vars.world:build(x, y)
end

local function link(x: number, y: number, x2: number, y2: number)
	build(x, y):configure(build(x2, y2):pos())
end

local CHANGES: { { name: string, change: () -> () } } = {
	{ name = "nothing", change = function() end },
	{
		name = "a building placed",
		change = function()
			Vars.world:tile(60, 60):setNet(Vars.content:block("router"), Team.sharded, 0)
		end,
	},
	{
		name = "a building gone",
		change = function()
			Vars.world:tile(60, 60):setAir()
		end,
	},
	{
		name = "a config",
		change = function()
			build(20, 10):configure(item("lead"))
		end,
	},
	{
		name = "a team",
		change = function()
			build(22, 10):changeTeam(Team.crux)
		end,
	},
	{
		name = "one that is turned off",
		change = function()
			build(2, 40):control(LAccess.enabled, 0, 0, 0, 0)
		end,
	},
	{
		name = "one that is turned",
		change = function()
			local conveyor = build(50, 10)
			conveyor.rotation = 1
			conveyor:updateProximity()
		end,
	},
	{
		name = "links of two nodes, and of a node and what has none",
		change = function()
			link(20, 20, 24, 20)
			link(20, 20, 20, 24)
			assert.equal(build(24, 20).power.links.size, 1)
			assert.equal(build(20, 24).power.links.size, 1)
		end,
	},
	{
		name = "a link gone",
		change = function()
			link(20, 20, 20, 24)
			assert.equal(build(20, 24).power.links.size, 0)
		end,
	},
	{
		name = "a node gone, whose link the other had",
		change = function()
			Vars.world:tile(20, 20):setAir()
			assert.equal(build(24, 20).power.links.size, 0)
		end,
	},
	{
		name = "two beam nodes that find each other",
		change = function()
			assert.equal(build(74, 20).power.links.size, 0)
			build(70, 20):updateDirections()
			assert.equal(build(74, 20).power.links.size, 1)
		end,
	},
	{
		name = "and lose each other",
		change = function()
			Vars.world:tile(72, 20):setBlock(Vars.content:block("plastanium-wall"), Team.sharded, 0)
			build(70, 20):updateDirections()
			assert.equal(build(74, 20).power.links.size, 0)
		end,
	},
	{
		name = "what a core and a storage hold",
		change = function()
			build(10, 10).items:add(item("copper"), 100)
			build(30, 10).items:add(item("copper"), 100)
		end,
	},
	{
		name = "a factory",
		change = function()
			build(40, 10).progress = 77
		end,
	},
	{
		name = "what a map's program has got to",
		change = function()
			build(60, 30):updateCode("set done 0\nset done 1\nwait 1000")
			assert.truthy(same(before(function()
				build(60, 30).executor:runOnce()
				build(60, 30).executor:runOnce()
			end)))
			assert.equal(build(60, 30).executor:optionalVar("done").numval, 1)
		end,
	},
	{
		name = "the wave and the tick",
		change = function()
			Vars.state.wave += 1
			Vars.state.tick += 100
		end,
	},
}

return keep({ Core, Vars }, {
	["whatever changes meanwhile, but for what plain buildings hold, it is the save that is written in one go"] = closing(
		function()
			for _, one in CHANGES do
				assert.truthy(same(before(one.change)), one.name)
			end
		end
	),

	["a processor's program is deflated once, until it or a link changes"] = closing(function()
		local processor, compress, count = build(60, 30), LogicBlock.compress, 0
		LogicBlock.compress = function(...: any): any
			count += 1
			return compress(...)
		end
		local ok, err = pcall(function()
			local function written(times: number, what: string)
				count = 0
				local kept = SaveIO.capture()
				SaveIO.capture()
				assert.truthy(count == times, `{what}: {count}`)
				processor.packed = false
				assert.truthy(buffer.tostring(SaveIO.capture()) == buffer.tostring(kept), what)
			end
			processor:updateCode("set a 1")
			written(1, "a program")
			written(0, "the same")
			processor:updateCode("set a 2")
			written(1, "another")
			processor.links:add(LogicBlock.LogicLink.new(30, 10, "vault1", true))
			written(1, "a link")
			processor.links:first().name = "other"
			written(1, "its name")
		end)
		LogicBlock.compress = compress
		assert.truthy(ok, tostring(err))
	end),

	["a rule that changes after the rules were written is saved, too"] = closing(function()
		local longs = 0
		local options = ahead(function(long: boolean?)
			longs += if long then 1 else 0
			if longs == 2 then
				longs += 1
				Vars.state.rules.winWave = 37
			end
		end)
		assert.equal(longs, 3)
		assert.truthy(same(options))
	end),

	["what plain buildings hold is written a few at a time, and none of it in the end"] = closing(function()
		local since, most, all = 0, 0, 0
		for i = 0, ROUTERS - 1 do
			local router = build(2 + i % 90, 40 + 2 * (i // 90))
			local write = router.write
			router.write = function(self: any, writes: any)
				since += 1
				write(self, writes)
			end
		end
		local options = ahead(function()
			most, all, since = math.max(most, since), all + since, 0
		end)
		assert.equal(all, ROUTERS)
		assert.truthy(most <= 32, `{most} at a time`)
		build(2, 40).items:add(item("lead"), 1)
		build(3, 40).items:add(item("lead"), 1)
		local whole = SaveIO.capture()
		assert.equal(since, ROUTERS)
		since = 0
		local raw = SaveIO.capture(options)
		assert.equal(since, 0, "written in the end")
		-- What the two hold is as it was before.
		assert.equal(buffer.len(whole) - buffer.len(raw), 12)
	end),

	["if another save begins meanwhile, or another world, all of it is written in the end"] = closing(function()
		local first = SaveAhead.write()
		SaveAhead.write()
		link(20, 20, 24, 20)
		assert.truthy(same(first))
		local options = before(function()
			local tiles = Vars.world.tiles
			tiles.kept = nil
		end)
		assert.truthy(same(options), "a map that isn't kept")
		-- One that is made anew in the same tiles, while what its buildings hold is written.
		SaveIO.capture()
		local rests = 0
		options = ahead(function()
			rests += 1
			if rests == 3 then
				Vars.world.tiles.kept = nil
				for i = 0, ROUTERS - 1 do
					Vars.world:tile(2 + i % 90, 40 + 2 * (i // 90)):setAir()
				end
			end
		end)
		assert.equal(options.ahead, nil)
		assert.truthy(same(options), "a map that is made anew")
	end),
})
