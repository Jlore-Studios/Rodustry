--!strict
-- Rodustry: original file (GPL-3.0).
-- How long a client's far building waits goes by what it passes on (src/view/FarBuildings): one that works fast, or that gives to what
-- takes a single item at a time, puts as much on a conveyor far away as it does in view. A turret that reaches nothing in view waits
-- too, and always gets its turn. And a client's power graphs take turns (src/view/PowerGraphs).
local Api = require("../../src/api")
local Camera: any = require("../../src/core/arc/graphics/Camera")
local Core: any = require("../../src/core/arc/Core")
local EntityGroup: any = require("../../src/core/entities/EntityGroup")
local FarBuildings = require("../../src/view/FarBuildings")
local Groups: any = require("../../src/core/gen/Groups")
local Horizon = require("../../src/view/Horizon")
local Idle: any = require("../../src/core/entities/Idle")
local PowerGraphs = require("../../src/view/PowerGraphs")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

local FAR, NEAR = -4000, 160

type Block = { any }
type At = (x: number, y: number) -> any

-- A world of these in a client's frames of so many ticks, seen from a place.
local function play(
	blocks: { Block },
	ground: { any },
	frames: number,
	delta: number,
	x: number,
	client: boolean,
	prepare: (at: At) -> (),
	each: (frame: number, at: At) -> (),
	size: number?
)
	local placed: { any } = { { block = "core-shard", x = 45, y = 45, team = "sharded" } }
	for _, one in blocks do
		table.insert(placed, { block = one[1], x = one[2], y = one[3], team = "sharded", rotation = one[4] })
	end
	keep({ Core, Vars, Idle, Horizon }, {
		play = function()
			-- all live, those far away too: what is live there takes these turns
			Horizon.on = false
			local world = Api.createWorld({
				map = { width = size or 50, height = size or 50, blocks = placed, ground = ground } :: any,
				mode = "survival",
				seed = 3,
			})
			local net = Vars.net
			local clientOf, camera, was, internal =
				rawget(net, "client"), Core.camera, Time.delta, Time.getInternalTime()
			local function at(a: number, b: number): any
				return assert.truthy(Vars.world:build(a, b), `nothing stands at {a}, {b}`) or Vars.world:build(a, b)
			end
			local ok, why = pcall(function()
				prepare(at)
				if client then
					function net.client(): boolean
						return true
					end
				end
				Core.camera = Camera.new()
				Core.camera:resize(200, 200)
				Core.camera.position:set(x, 160)
				Time.delta = delta
				for frame = 1, frames do
					each(frame, at)
					Time.update()
					Vars.state.updateId += 1
					PowerGraphs.update()
					assert.equal(Time.delta, delta)
					Turrets.update(frame % 2 == 0)
					assert.equal(Time.delta, delta)
				end
			end)
			net.client, Time.delta, Core.camera = clientOf, was, camera
			Time.setInternalTime(internal)
			world:close()
			if not ok then
				error(why, 0)
			end
		end,
	}).play()
end

-- Each row ends in a void, at x = 20.
local ROWS = {
	["an unloader beside a conveyor"] = 5,
	["an unloader behind a gate"] = 10,
	["a boosted drill"] = 15,
	["a boosted crafter"] = 21,
	["a drill"] = 29,
}

-- What came into the void of each row, how many updates what gives to it had, and the longest time between two items.
local function flows(x: number, delta: number): ({ [string]: number }, { [string]: number }, { [string]: number })
	local blocks: { Block } = {
		{ "container", 5, 5 },
		{ "unloader", 7, 5 },
		{ "container", 5, 10 },
		{ "unloader", 7, 10 },
		{ "underflow-gate", 8, 10 },
		{ "blast-drill", 6, 15 },
		{ "power-source", 6, 18 },
		{ "blast-drill", 6, 29 },
		{ "power-source", 6, 32 },
		{ "silicon-smelter", 7, 21 },
		{ "item-source", 6, 21 },
		{ "item-source", 7, 23 },
		{ "power-source", 7, 25 },
		-- an unloader behind a gate that leads to a container
		{ "container", 30, 5 },
		{ "unloader", 32, 5 },
		{ "underflow-gate", 33, 5 },
		{ "container", 34, 5 },
	}
	for row, from in { [5] = 8, [10] = 9, [15] = 9, [21] = 9, [29] = 9 } do
		for cx = from, 19 do
			table.insert(blocks, { "titanium-conveyor", cx, row, 0 })
		end
		table.insert(blocks, { "item-void", 20, row })
	end
	local got: { [string]: number }, updates: { [string]: number }, gaps: { [string]: number } = {}, {}, {}
	local frames = 2400 // delta
	local now = 0
	play(
		blocks,
		{
			{ x = 4, y = 13, x2 = 9, y2 = 17, floor = "stone", overlay = "ore-copper" },
			{ x = 4, y = 27, x2 = 9, y2 = 31, floor = "stone", overlay = "ore-copper" },
		},
		frames,
		delta,
		x,
		true,
		function(at)
			local content = Vars.content
			local givers = {
				["an unloader beside a conveyor"] = at(7, 5),
				["an unloader behind a gate"] = at(7, 10),
				["a boosted drill"] = at(6, 15),
				["a boosted crafter"] = at(7, 21),
				["a drill"] = at(6, 29),
			}
			for name, row in ROWS do
				got[name], updates[name], gaps[name] = 0, 0, 0
				local last = 600
				local void = at(20, row)
				function void.acceptItem(): boolean
					return true
				end
				function void.handleItem()
					if now > 600 then
						got[name] += 1
						gaps[name] = math.max(gaps[name], now - last)
						last = now
					end
				end
				local giver = givers[name]
				local update = giver.update
				function giver.update(self: any)
					updates[name] += 1
					update(self)
				end
			end
			local giver = at(32, 5)
			local update = giver.update
			updates.stored = 0
			function giver.update(self: any)
				updates.stored += 1
				update(self)
			end
			at(30, 5).items:add(content:item("copper"), 1e6)
			at(34, 5).acceptItem = function(): boolean
				return true
			end
			for _, y in { 5, 10 } do
				at(5, y).items:add(content:item("copper"), 1e6)
			end
			at(6, 18):configured(nil, at(6, 15):pos())
			at(6, 32):configured(nil, at(6, 29):pos())
			at(7, 25):configured(nil, at(7, 21):pos())
			at(6, 21):configured(nil, content:item("coal"))
			at(7, 23):configured(nil, content:item("sand"))
		end,
		function(frame, at)
			now = frame * delta
			if frame % 20 == 1 then
				at(6, 15):applyBoost(5, 1000)
				at(7, 21):applyBoost(2.5, 1000)
			end
		end
	)
	return got, updates, gaps
end

return keep({ Core, Vars, Time }, {
	["what goes on a conveyor far away is what it is in view"] = function()
		local lastId = EntityGroup.lastId
		for _, delta in { 1, 4 } do
			local near, _, even = flows(NEAR, delta)
			-- When its turn comes goes by its id, so the ids begin at several.
			for phase = 0, 28, 7 do
				EntityGroup.lastId = 100000 + phase
				local far, some, gaps = flows(FAR, delta)
				for name in ROWS do
					assert.truthy(near[name] > 50, `{name}: {near[name]} came in view`)
					assert.near(far[name] / near[name], 1, 0.03, `{name}, {delta} ticks a frame`)
					assert.truthy(
						gaps[name] <= even[name] * 1.5 + 4,
						`{name}, {delta} ticks a frame: {gaps[name]} ticks without one, and {even[name]} in view`
					)
				end
				assert.equal(some["an unloader beside a conveyor"], 2400 // delta, "it never waits")
				assert.equal(some["an unloader behind a gate"], 2400 // delta)
				local stored = 2400 / FarBuildings.WORK
				assert.truthy(math.abs(some.stored - stored) <= stored * 0.1, `{some.stored} of one between containers`)
				if delta == 1 then
					assert.truthy(some["a boosted crafter"] < 400, `{some["a boosted crafter"]} of the crafter`)
				end
			end
		end
		EntityGroup.lastId = lastId
	end,

	["every block there is can stand far away"] = function()
		local blocks: { Block } = {}
		local x, y, row = 2, 2, 0
		local kinds = 0
		-- in a world of its own, for the list of what there is
		play({}, {}, 1, 1, FAR, true, function()
			for _, block in Vars.content:blocks() do
				if block.update and block.hasBuilding ~= nil and block:hasBuilding() and not block:isStatic() then
					kinds += 1
					local size = block.size
					if x + size + 1 > 170 then
						x, y, row = 2, y + row + 1, 0
					end
					table.insert(blocks, { block.name, x + (size - 1) // 2, y + (size - 1) // 2, 0 })
					x += size + 1
					row = math.max(row, size)
				end
			end
		end, function() end)
		assert.truthy(kinds > 150, `{kinds} kinds`)
		local stood = 0
		play(blocks, {}, 70, 1, FAR, true, function()
			stood = Groups.build:size()
		end, function() end, 175)
		assert.truthy(stood > kinds * 0.95, `{stood} of {kinds} stood`)
	end,

	["a turret that reaches nothing in view has its turn all the same, and misses no time"] = function()
		for _, delta in { 1, 2, 4 } do
			local seen: { [any]: { number } } = {}
			local blocks: { Block } = {}
			for i = 0, 15 do
				table.insert(blocks, { "duo", 5 + i * 2, 5 })
			end
			play(blocks, {}, 400 // delta, delta, FAR, true, function(at)
				for i = 0, 15 do
					local turret = at(5 + i * 2, 5)
					local mine = { 0, 0, 0 }
					seen[i] = mine
					turret.idleFor = nil
					function turret.update()
						mine[1] += 1
						mine[2] += Time.delta
						mine[3] = math.max(mine[3], Time.delta)
					end
				end
			end, function() end)
			for i, mine in seen do
				assert.truthy(mine[2] > 400 - FarBuildings.HANDS, `duo {i}: {mine[2]} ticks at {delta}`)
				assert.truthy(mine[3] < FarBuildings.HANDS + delta, `duo {i}: one of {mine[3]} at {delta}`)
				assert.truthy(math.abs(mine[1] - 400 / FarBuildings.HANDS) <= 1, `duo {i}: {mine[1]} at {delta}`)
			end
		end
	end,

	["a client's power graphs take turns, and a battery holds what it would"] = function()
		local charge: { number } = {}
		for turn, client in { false, true } do
			local updates, ticks, most = 0, 0, 0
			play(
				{
					{ "solar-panel", 5, 5 },
					{ "battery", 6, 5 },
					{ "power-node", 8, 5 },
					{ "mender", 10, 5 },
				},
				{},
				200,
				3,
				NEAR,
				client,
				function(at)
					at(8, 5):configured(nil, at(6, 5):pos())
					at(8, 5):configured(nil, at(10, 5):pos())
					at(5, 5):configured(nil, nil)
					local node = at(8, 5)
					if node.power.graph ~= at(5, 5).power.graph then
						node:configured(nil, at(5, 5):pos())
					end
					local graph = node.power.graph
					assert.equal(graph.all.size, 4)
					at(6, 5).power.status = 0.5
					local update = graph.update
					graph.update = function(self: any)
						updates += 1
						ticks += Time.delta
						most = math.max(most, Time.delta)
						update(self)
					end
				end,
				function(frame, at)
					if frame == 200 then
						charge[turn] = at(6, 5).power.status
					end
				end
			)
			if client then
				assert.truthy(updates <= 600 / PowerGraphs.SPAN + 2, `{updates} updates`)
				assert.truthy(ticks > 600 - PowerGraphs.SPAN - 3 and ticks <= 600, `{ticks} ticks`)
				assert.truthy(most < PowerGraphs.SPAN + 3, `one of {most}`)
			else
				assert.equal(updates, 200, "in a world of one's own each has every update")
			end
		end
		assert.truthy(charge[1] ~= 0.5, "it charges or drains")
		assert.near(charge[2] - 0.5, charge[1] - 0.5, math.abs(charge[1] - 0.5) * 0.03)
	end,
})
