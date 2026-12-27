--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client asks its server about what comes to its view (src/view/Asks), and when (src/view/Horizon).
local Api = require("../../src/api")
local Asks = require("../../src/view/Asks")
local Camera: any = require("../../src/core/arc/graphics/Camera")
local Core: any = require("../../src/core/arc/Core")
local Horizon = require("../../src/view/Horizon")
local Items: any = require("../../src/core/content/Items")
local Idle: any = require("../../src/core/entities/Idle")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

-- A building as far as Asks looks at one.
local function stub(x: number, y: number): any
	local build: any = {}
	build.tile = { x = x, y = y, build = build }
	return build
end

local function always(): boolean
	return true
end

local function pos(x: number, y: number): number
	return y * Asks.ROW + x
end

-- A client that looks at 20 by 20 tiles around a place in a row at y = 30, which `move` changes, and what it asks for in each frame.
local function client(
	blocks: { any },
	frames: number,
	move: (frame: number, build: (x: number, y: number) -> any) -> number,
	asked: (frame: number, places: { [number]: boolean }, count: number) -> (),
	own: boolean?
)
	keep({ Core, Vars, Idle, Horizon }, {
		play = function()
			local placed: { any } = { { block = "core-shard", x = 200, y = 50, team = "sharded" } }
			for _, one in blocks do
				table.insert(placed, { block = one[1], x = one[2], y = one[3], rotation = one[4], team = "sharded" })
			end
			local world = Api.createWorld({
				map = { width = 220, height = 60, blocks = placed } :: any,
				mode = "survival",
				seed = 3,
			})
			local net = Vars.net
			local clientOf, was, internal = rawget(net, "client"), Time.delta, Time.getInternalTime()
			local ok, why = pcall(function()
				function net.client(): boolean
					return not own
				end
				local now = 0
				Horizon.ask = function(places: { number })
					local set = {}
					for _, place in places do
						assert.equal(set[place], nil, "asked twice at once")
						set[place] = true
					end
					asked(now, set, #places)
				end
				Core.camera = Camera.new()
				Core.camera:resize(160, 160)
				Time.delta = 1
				for frame = 1, frames do
					now = frame
					local x = move(frame, function(column: number, row: number): any
						return Vars.world:build(column, row)
					end)
					Core.camera.position:set(x * 8, 30 * 8)
					Time.update()
					Vars.state.updateId += 1
					Turrets.update(frame % 2 == 0)
				end
			end)
			net.client, Time.delta = clientOf, was
			Time.setInternalTime(internal)
			world:close()
			if not ok then
				error(why, 0)
			end
		end,
	}).play()
end

return {
	["those near go first, so many at once, and then it is quiet for as long as they take"] = function()
		local asks = Asks.new()
		assert.equal(Asks.next(asks, 0, always), nil)
		for x = 1, 300 do
			Asks.add(asks, stub(x, 1), false)
		end
		for x = 1, 10 do
			Asks.add(asks, stub(x, 2), true)
		end
		local first = Asks.next(asks, 0, always) :: { number }
		assert.equal(#first, Asks.MOST)
		assert.equal(first[1], pos(1, 2))
		assert.equal(first[10], pos(10, 2))
		assert.equal(first[11], pos(1, 1))
		local quiet = Asks.MOST / Asks.STEP * Asks.EVERY
		assert.equal(Asks.next(asks, quiet - 1, always), nil)
		local rest = Asks.next(asks, quiet, always) :: { number }
		assert.equal(#rest, 310 - Asks.MOST)
		assert.equal(rest[#rest], pos(300, 1))
		assert.equal(Asks.next(asks, 1000, always), nil)
		-- a few make it wait for one round only
		Asks.add(asks, stub(5, 5), true)
		assert.equal(Asks.next(asks, 1000, always), { pos(5, 5) })
		Asks.add(asks, stub(6, 5), true)
		assert.equal(Asks.next(asks, 1000 + Asks.EVERY - 1, always), nil)
		assert.equal(Asks.next(asks, 1000 + Asks.EVERY, always), { pos(6, 5) })
	end,

	["one in the fog is asked for once the fog is off it, and holds up nobody else"] = function()
		local asks = Asks.new()
		local builds, fog, alive = {}, {}, {}
		for x = 1, 100 do
			builds[x] = stub(x, 0)
			fog[builds[x]], alive[builds[x]] = x <= 98, true
			Asks.add(asks, builds[x], true)
		end
		local function ask(clock: number): { number }?
			return Asks.next(asks, clock, function(build: any): boolean
				return alive[build]
			end, function(build: any): boolean
				return fog[build]
			end)
		end
		assert.equal(ask(0), { pos(99, 0), pos(100, 0) })
		assert.equal(ask(1000), nil)
		-- It waits already, and one that stands still by then isn't asked for.
		Asks.add(asks, builds[1], true)
		fog[builds[1]], fog[builds[2]], fog[builds[90]] = false, false, false
		alive[builds[2]] = false
		local got: { number } = {}
		for clock = 1001, 1100 do
			for _, place in ask(clock) or {} do
				table.insert(got, place)
			end
		end
		table.sort(got)
		assert.equal(got, { pos(1, 0), pos(90, 0) })
		-- All that is left goes with what stands still.
		table.clear(alive)
		for clock = 1101, 1200 do
			assert.equal(ask(clock), nil)
		end
		assert.equal({ next(asks.waits), #asks.hidden }, { nil, 0 } :: { any })
	end,

	["one waits once, and what is gone or stands still again isn't asked for"] = function()
		local asks = Asks.new()
		local builds = {}
		for x = 1, 4 do
			builds[x] = stub(x, 0)
			Asks.add(asks, builds[x], x % 2 == 0)
			Asks.add(asks, builds[x], x % 2 == 1)
		end
		builds[1].tile.build = stub(1, 0)
		local places = Asks.next(asks, 0, function(build: any): boolean
			return build ~= builds[4]
		end)
		assert.equal(places, { pos(2, 0), pos(3, 0) })
		assert.equal(next(asks.waits), nil)
		-- none of them is left: that is no round, and nothing waits for the next one
		Asks.add(asks, builds[1], true)
		assert.equal(Asks.next(asks, 100, always), nil)
		Asks.add(asks, builds[4], true)
		assert.equal(Asks.next(asks, 100, always), { pos(4, 0) })
	end,

	["what comes to the view is asked for as it becomes live, with what leads to it, and no more"] = function()
		local blocks: { any } = {}
		-- a belt that comes into the view of 120, 30 from afar, one that doesn't, and what a server sends by itself
		for x = 60, 122 do
			table.insert(blocks, { "conveyor", x, 30, 0 })
		end
		for x = 60, 80 do
			table.insert(blocks, { "conveyor", x, 5, 0 })
		end
		table.insert(blocks, { "conduit", 121, 26, 0 })
		table.insert(blocks, { "duo", 118, 26 })
		table.insert(blocks, { "copper-wall", 119, 26 })
		table.insert(blocks, { "mechanical-drill", 114, 26 })
		-- which holds nothing
		table.insert(blocks, { "sorter", 59, 30 })
		local asked: { [number]: number } = {}
		local before, first = 0, nil :: number?
		client(blocks, 400, function(frame): number
			return if frame <= 100 or frame > 300 then 20 else 120
		end, function(frame, places)
			if frame <= 100 then
				before += 1
			end
			first = first or frame
			for place in places do
				asked[place] = (asked[place] or 0) + 1
			end
		end)
		assert.equal(before, 0, "nothing near but bare ground")
		assert.equal(first, 101, "in the frame in which it comes")
		for x = 60, 122 do
			assert.equal(asked[pos(x, 30)], 1, `the belt at {x}`)
			asked[pos(x, 30)] = nil :: any
		end
		assert.equal(asked, { [pos(121, 26)] = 1 })
	end,

	["a force projector that comes to the view is asked for, whose shield may have broken or be back"] = function()
		local asked: { [number]: number } = {}
		client({ { "force-projector", 120, 30 }, { "mender", 118, 26 } }, 200, function(frame): number
			return if frame <= 100 then 20 else 120
		end, function(frame, places)
			assert.equal(frame, 101)
			for place in places do
				asked[place] = (asked[place] or 0) + 1
			end
		end)
		assert.equal(asked, { [pos(120, 30)] = 1 })
	end,

	["what drinks from a pipe is asked for with it, and a drill on no pipe isn't"] = function()
		local asked: { [number]: number } = {}
		client(
			{
				{ "conduit", 118, 26, 0 },
				{ "conduit", 119, 26, 0 },
				-- 2 by 2, at the end of the pipe, beside it and on its own
				{ "mechanical-drill", 120, 26 },
				{ "mechanical-drill", 118, 24 },
				{ "mechanical-drill", 114, 30 },
				-- which the server sends by itself
				{ "wave", 118, 27 },
			},
			200,
			function(frame): number
				return if frame <= 100 then 20 else 120
			end,
			function(_, places)
				for place in places do
					asked[place] = (asked[place] or 0) + 1
				end
			end
		)
		assert.equal(asked, {
			[pos(118, 26)] = 1,
			[pos(119, 26)] = 1,
			[pos(120, 26)] = 1,
			[pos(118, 24)] = 1,
		})
	end,

	["a drill at a belt is asked for with it: what it stood still with would go onto the belt"] = function()
		local asked: { [number]: number } = {}
		client(
			{
				{ "conveyor", 118, 26, 0 },
				{ "conveyor", 119, 26, 0 },
				-- 2 by 2, at the start of the belt, and on its own
				{ "mechanical-drill", 116, 26 },
				{ "mechanical-drill", 114, 30 },
				-- which the server sends by itself, and one that holds nothing
				{ "graphite-press", 118, 27 },
				{ "copper-wall", 119, 25 },
			},
			200,
			function(frame): number
				return if frame <= 100 then 20 else 120
			end,
			function(_, places)
				for place in places do
					asked[place] = (asked[place] or 0) + 1
				end
			end
		)
		assert.equal(asked, {
			[pos(118, 26)] = 1,
			[pos(119, 26)] = 1,
			[pos(116, 26)] = 1,
		})
	end,

	["a belt that is live already isn't asked for again as the view goes along it"] = function()
		local blocks: { any } = {}
		-- one that flows, as an empty one sleeps, and is asked for again: whatever comes on it can't be seen to jump
		table.insert(blocks, { "item-source", 119, 30 })
		table.insert(blocks, { "item-void", 160, 30 })
		for x = 120, 159 do
			table.insert(blocks, { "titanium-conveyor", x, 30, 0 })
		end
		local asked: { [number]: number } = {}
		client(blocks, 900, function(frame, build): number
			if frame == 1 then
				build(119, 30):configured(nil, Items.copper)
			elseif frame == 800 then
				-- the last of it is full by now
				assert.truthy(build(159, 30).len > 0)
				table.clear(asked)
			end
			return if frame <= 800 then 150 else math.max(125, 150 - (frame - 800) * 0.5)
		end, function(_, places)
			for place in places do
				asked[place] = (asked[place] or 0) + 1
			end
		end)
		assert.equal(asked, {})
	end,

	["what was near long ago is asked for as the view comes to the other end of its belt"] = function()
		local blocks: { any } = {}
		for x = 40, 120 do
			table.insert(blocks, { "conveyor", x, 30, 0 })
		end
		local asked = 0
		client(blocks, 500, function(frame): number
			return if frame <= 100 then 40 elseif frame <= 300 then 195 else 125
		end, function(frame, places)
			asked += if frame > 300 and places[pos(40, 30)] then 1 else 0
		end)
		assert.equal(asked, 1)
	end,

	["the view goes and comes back, and it is asked for again"] = function()
		local times: { number } = {}
		client({ { "conveyor", 120, 30, 0 }, { "conveyor", 121, 30, 0 } }, 300, function(frame): number
			return if frame // 50 % 2 == 0 then 20 else 120
		end, function(frame, places, count)
			assert.equal(count, 2)
			assert.truthy(places[pos(120, 30)] and places[pos(121, 30)])
			table.insert(times, frame)
		end)
		assert.equal(times, { 50, 150, 250 })
	end,

	["in a world of one's own nobody is asked"] = function()
		client({ { "conveyor", 120, 30, 0 } }, 30, function(): number
			return 120
		end, function()
			error("asked")
		end, true)
	end,

	["a flight past more than a round holds asks for each while it is live"] = function()
		local blocks: { any } = {}
		for x = 40, 180 do
			for y = 22, 38, 2 do
				table.insert(blocks, { "router", x, y })
			end
		end
		local asked, rounds = 0, {}
		client(blocks, 200, function(frame): number
			return 20 + frame * 0.8
		end, function(frame, _, count)
			assert.truthy(count <= Asks.MOST)
			asked += count
			table.insert(rounds, frame)
		end)
		assert.truthy(asked > 1000, `{asked}`)
		for i = 2, #rounds do
			assert.truthy(rounds[i] - rounds[i - 1] >= Asks.EVERY)
		end
	end,
}
