--!strict
-- Rodustry: original file (GPL-3.0).
-- The net under a wake that somebody forgot (Idle.luau's tidy): a building whose surroundings change without anybody telling it goes on
-- after Idle.NET ticks at the latest, however long it said that it rests. The check finds such a change, and has no net.
local Api = require("../../../src/api")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local check = require("../../../tools/bases/check")
local keep = require("../../keep")

local function load(path: string): any
	return (require :: any)("../../../" .. path)
end

-- A bridge that is full, beside a container that is: it rests for as long as nothing changes. And so many without items.
local function base(others: number): (any, any, any)
	local blocks: { any } = {
		{ block = "core-shard", x = 30, y = 30, team = "sharded" },
		{ block = "bridge-conveyor", x = 10, y = 10, team = "sharded" },
		{ block = "container", x = 11, y = 10, team = "sharded" },
	}
	for i = 0, others - 1 do
		table.insert(blocks, { block = "bridge-conveyor", x = 35 + i % 20, y = 5 + i // 20, team = "sharded" })
	end
	local world = Api.createWorld({
		map = {
			width = 60,
			height = 40,
			blocks = blocks,
		} :: any,
		mode = "sandbox",
		seed = 1,
	})
	local bridge, container = Vars.world:build(10, 10), Vars.world:build(11, 10)
	local copper = Vars.content:item("copper")
	container.items:add(copper, container.block.itemCapacity)
	bridge.items:add(copper, bridge.block.itemCapacity)
	world:step(60)
	assert.truthy(Idle.rests(bridge), "it rests")
	return world, bridge, container
end

-- Takes what a container has out of its module's array, so that nobody is told.
local function steal(container: any)
	local items = container.items
	items.items[Vars.content:item("copper").id + 1] = 0
	items.totalField = 0
end

return keep({ Idle, Vars, Time }, {
	["one that nobody woke goes on before long"] = function()
		for _, length in { 1, 4 } do
			-- so many that to go by passes would take too long with 4 ticks in each
			local world, bridge, container = base(if length == 4 then 500 else 0)
			local full = bridge.items.totalField
			-- far past the time in which each is asked again, it rests on while nothing has changed
			local rested, updates = 0, 0
			local update = bridge.update
			bridge.update = function(self: any)
				updates += 1
				update(self)
			end
			for _ = 1, Idle.NET * 3, length do
				world:step(length, length)
				rested += if Idle.rests(bridge) then 1 else 0
			end
			assert.equal(updates, 0, "asked again, it still rests")
			assert.equal(rested, Idle.NET * 3 / length)
			-- right after its turn, so that it is the longest until the next
			local idle, place = Groups.build.idle, bridge.index__build + 1
			while idle.tidied ~= place do
				world:step(length, length)
			end
			steal(container)
			local ticks = 0
			while bridge.items.totalField == full and ticks < Idle.NET * 2 do
				world:step(length, length)
				ticks += length
			end
			-- it dumps an item in so many ticks once it is awake
			local most = Idle.NET + 10 * length + bridge.block.transportTime
			assert.truthy(ticks <= most, `{ticks} ticks at {length} an update, where {most} are the most`)
			assert.truthy(container.items.totalField > 0)
			world:close()
		end
	end,

	["the check finds the wake that was forgotten"] = function()
		local world, bridge, container = base(0)
		local checked = check(load)
		world:step(Idle.NET + 60)
		assert.equal(next(checked.wrong), nil)
		assert.truthy(Idle.rests(bridge), "the net leaves it alone")
		steal(container)
		world:step(30)
		checked:stop()
		local wrong = false
		for name in checked.wrong do
			wrong = wrong or string.find(name, "bridge-conveyor", 1, true) == 1
		end
		assert.truthy(wrong, "it is told of")
		world:close()
	end,
})
