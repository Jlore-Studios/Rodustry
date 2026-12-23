--!strict
-- Rodustry: original file (GPL-3.0).
-- ControlPathfinder (src/core/ai/ControlPathfinder.luau) against Java's: pathcontrol.json has every cluster's portals and
-- edges, what random rays hit, and units that ask for a way each tick and take it, on three worlds that change as they
-- go. Its four cost functions are held to pathcosts.json.

local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")
local ControlPathfinder = require("../../../src/core/ai/ControlPathfinder")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local GameState = require("../../../src/core/core/GameState")
local Num = require("../../../src/core/java/Num")
local PathClock = require("../../../src/core/ai/PathClock")
local Pathfinder = require("../../../src/core/ai/Pathfinder")
local Position = require("../../../src/core/arc/math/geom/Position")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local worlds: any = json.decode(fs.readFile("data/upstream/vectors/pathcontrol.json"))
local costs: any = json.decode(fs.readFile("data/upstream/vectors/pathcosts.json"))

local Trigger = EventType.Trigger
local FieldIndex, IntraEdge = ControlPathfinder.FieldIndex, ControlPathfinder.IntraEdge

local function float(bits: number): number
	return Num.intBitsToFloat(Num.int32(bits))
end

local function bits(x: number): number
	return bit32.band(Num.floatToRawIntBits(x), 0xffffffff)
end

-- A unit as far as the pathfinder reads one.
local Unit = {} :: any
Unit.__index = Unit
Unit.within = Position.within

function Unit.getX(self: any): number
	return self.x
end

function Unit.getY(self: any): number
	return self.y
end

function Unit.tileX(self: any): number
	return Vars.world.toTile(self.x)
end

function Unit.tileY(self: any): number
	return Vars.world.toTile(self.y)
end

function Unit.tileOn(self: any): any
	return Vars.world:tile(self:tileX(), self:tileY())
end

function Unit.isAdded(self: any): boolean
	return self.added
end

function Unit.hitboxTile(self: any, rect: any)
	rect:setCentered(self.x, self.y, self.box, self.box)
end

local function newUnit(u: any): any
	return setmetatable({
		x = float(u.x),
		y = float(u.y),
		team = Team.get(u.team),
		box = float(u.box),
		added = true,
		speed = float(u.speed),
		dest = Vec2.new(float(u.dest[1]), float(u.dest[2])),
		main = Vec2.new(float(u.dest[3]), float(u.dest[4])),
		type = {
			pathCostId = u.cost,
			pathCost = ControlPathfinder.costTypes:get(u.cost),
			canDrown = u.canDrown,
		},
	}, Unit)
end

-- Loads a world with both pathfinders running, a tick an update, and the control one's clock check off.
local function load(w: any): any
	Time.clear()
	Time.delta = 1
	PathClock.maxSteps = -1
	pathworlds.load(w)
	Vars.pathfinder = Pathfinder.new()
	Vars.controlPath = ControlPathfinder.new()
	pathworlds.loaded()
	Vars.state.state = GameState.State.playing
	local rules = Vars.state.rules
	if w.limited then
		rules.limitMapArea = true
		rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 3, 2, 30, 31
	end
	Vars.controlPath.lastInvalidCheck = math.huge
	return Vars.controlPath
end

-- The spec's tests, leaving the clock as it was.
local function tests(list: { [string]: () -> () }): { [string]: () -> () }
	for name, test in table.clone(list) do
		list[name] = function()
			local delta, maxSteps = Time.delta, PathClock.maxSteps
			local ok, err = pcall(test)
			Time.delta, PathClock.maxSteps = delta, maxSteps
			Time.clear()
			ControlPathfinder.initialized = false
			if not ok then
				error(err, 0)
			end
		end
	end
	return pathworlds.tests(list)
end

local function ints(seq: any): any
	return if seq == nil then -1 else seq:toArray()
end

local function clusters(path: any): { any }
	local out: { any } = {}
	for team = 0, 255 do
		for cost = 0, 3 do
			for i = 0, path.cwidth * path.cheight - 1 do
				local cluster = path:getClusterAt(team, cost, i)
				if cluster == nil then
					continue
				end
				local sides, edges = {}, {}
				for d = 0, 3 do
					local portals = cluster.portals[d + 1]
					sides[d + 1] = ints(portals)
					local connections = cluster.portalConnections[d + 1]
					if connections == nil then
						continue
					end
					for j = 0, portals.size - 1 do
						local list = connections[j + 1]
						if list ~= nil then
							local to = {}
							for k = 0, list.size - 1 do
								local hi, lo = list:get(k)
								table.insert(to, IntraEdge.dir(hi, lo))
								table.insert(to, IntraEdge.portal(hi, lo))
								table.insert(to, IntraEdge.cost(hi, lo))
							end
							table.insert(edges, { d, j, to } :: { any })
						end
					end
				end
				table.insert(out, { team, cost, i, sides, edges } :: { any })
			end
		end
	end
	return out
end

local function sameClusters(got: { any }, want: { any }, at: string)
	assert.equal(#got, #want, `{at}: clusters`)
	for i, cluster in want do
		assert.equal(got[i], cluster, `{at}: team {cluster[1]}, cost {cluster[2]}, cluster {cluster[3]}`)
	end
end

local function checkPaths(path: any, units: { any }, want: any, at: string)
	for i, unit in units do
		local request = path.unitRequests:get(unit)
		local got: any = if request == nil
			then -1
			else { request.destination, request.notFound, request.oldCache ~= nil, ints(request.resultPath) } :: { any }
		assert.equal(got, want.requests[i], `{at}: request of {i}`)
	end
	assert.equal(path.fields.size, #want.fields, `{at}: fields`)
	for _, field in want.fields do
		local pos, cost, team = field[1], field[2], field[3]
		local name = `{at}: field to {pos}, cost {cost}, team {team}`
		local got = path.fields:get(FieldIndex.get(pos, cost, team))
		assert.truthy(got ~= nil, name)
		assert.equal(got.fields.size, #field[4], `{name}: clusters`)
		for _, part in field[4] do
			local weights = got.fields:get(part[1])
			assert.truthy(weights ~= nil, `{name}: cluster {part[1]}`)
			for i, value in part[2] do
				local found = buffer.readi32(weights, (i - 1) * 4)
				if found ~= value then
					error(`{name}: cluster {part[1]}, tile {i - 1} is {found}, not {value}`, 2)
				end
			end
		end
	end
	assert.equal(path.fieldList.size, want.list, `{at}: field list`)
	assert.equal(path.threadPathRequests.size, want.threadRequests, `{at}: requests of the loop`)
end

-- A game update around update(), which asks for paths.
local function tick(update: (() -> ())?)
	Vars.state.updateId += 1
	Events.fire(Trigger.update)
	Time.update()
	if update ~= nil then
		update()
	end
	Events.fire(Trigger.afterGameUpdate)
end

local function walk(w: any)
	local path = load(w)
	for cost = 0, 3 do
		for team = 1, 2 do
			for i = 0, path.cwidth * path.cheight - 1 do
				path:getCreateClusterAt(team, cost, i)
			end
		end
	end
	sameClusters(clusters(path), w.clusters, w.name)

	local units, active = {}, {}
	for i, u in w.units do
		units[i] = newUnit(u)
		active[i] = true
	end
	local snaps = 0
	local function snapshot(at: string)
		snaps += 1
		checkPaths(path, units, w.snapshots[snaps], `{w.name}, {at}`)
	end

	Vars.state.updateId = 100
	for t, results in w.ticks do
		local n = t - 1
		for _, event in w.events do
			if event[1] ~= n then
				continue
			end
			local kind = event[2]
			if kind == "block" then
				pathworlds.apply({ table.unpack(event, 2) })
			elseif kind == "dest" then
				units[event[3] + 1].dest:set(float(event[4]), float(event[5]))
				units[event[3] + 1].main:set(float(event[6]), float(event[7]))
			elseif kind == "stop" then
				active[event[3] + 1] = false
			elseif kind == "die" then
				active[event[3] + 1] = false
				units[event[3] + 1].added = false
			elseif kind == "check" or kind == "look" then
				path:run()
				path.lastInvalidCheck = -math.huge
				path:run()
				path.lastInvalidCheck = math.huge
				-- After a look, what it found is still to be calculated again.
				if kind == "check" then
					path:run()
				end
				snapshot(`the check at {n}`)
			else
				error(kind)
			end
		end
		tick(function()
			local at = 0
			for i, unit in units do
				if not active[i] then
					continue
				end
				local r = if unit.dest:equals(unit.main)
					then path:getPathPosition(unit, unit.dest)
					else path:getPathPosition(unit, unit.dest, unit.main)
				local got = {
					if r.move then 1 elseif r.unreachable then 2 else 0,
					bits(r.dest.x),
					bits(r.dest.y),
					if r.next == nil then -1 else r.next:array(),
				}
				for k = 1, 4 do
					if got[k] ~= results[at + k] then
						local want = { table.unpack(results, at + 1, at + 4) }
						assert.equal(got, want, `{w.name}, tick {n}, unit {i} at {unit.x}, {unit.y}`)
					end
				end
				at += 4
				if r.move then
					local step = Vec2.new(r.dest.x, r.dest.y):sub(unit.x, unit.y):limit(unit.speed)
					unit.x = Num.f32(unit.x + step.x)
					unit.y = Num.f32(unit.y + step.y)
				end
			end
			assert.equal(#results, at)
		end)
		local parts = 0
		path.fields:eachValue(function(field: any)
			parts += field.fields.size
		end)
		assert.equal({
			path.unitRequests.size,
			path.threadPathRequests.size,
			path.fieldList.size,
			path.fields.size,
			parts,
			path.invalidRequests.size,
		}, w.counts[t], `{w.name}, the requests, fields and clusters after tick {n}`)
		if n == 10 or n == 58 or t == #w.ticks then
			snapshot(`tick {n}`)
		end
	end
	assert.equal(snaps, #w.snapshots)
	sameClusters(clusters(path), w.clustersAfter, `{w.name}, after`)
end

return tests({
	["the costs match Java's"] = function()
		for i, tile in costs do
			for _, case in tile.costs do
				for id, want in case.control do
					local got = ControlPathfinder.costTypes:get(id - 1)(case.team, tile.tile)
					assert.equal(got, want, `tile {i}, team {case.team}, cost {id - 1}`)
				end
			end
		end
	end,

	["units find and follow Java's paths over the ground world"] = function()
		walk(worlds[1])
	end,

	["units find and follow Java's paths over the water world"] = function()
		walk(worlds[2])
	end,

	["units find and follow Java's paths over the limited world"] = function()
		walk(worlds[3])
	end,

	["units find and follow Java's paths over the river world"] = function()
		walk(worlds[4])
	end,

	["a unit whose way ends beside a wall stays on the tile, and one can start at tile 0"] = function()
		local path = load(worlds[4])
		-- The fortress, on its destination's tile, which walls it touches stand beside.
		local info = worlds[4].units[4]
		assert.equal(info.type, "fortress")
		local unit = newUnit(info)
		unit.x, unit.y = 43 * 8, 12 * 8
		path:getPathPosition(unit, unit.dest)
		path:run()
		for _ = 1, 3 do
			local result = path:getPathPosition(unit, unit.dest)
			assert.equal({ result.move, result.dest.x, result.dest.y } :: { any }, { true, 43 * 8, 12 * 8 } :: { any })
		end

		-- lastTile starts as tile 0's position.
		local corner = newUnit(info)
		corner.x, corner.y = 0, 0
		path:getPathPosition(corner, unit.dest)
		path:run()
		assert.equal(path:getPathPosition(corner, unit.dest).move, true)
	end,

	["a broken path waits for its field to finish before it is calculated again"] = function()
		local path = load(worlds[1])
		PathClock.maxSteps = 20
		local unit = newUnit(worlds[1].units[1])
		path:getPathPosition(unit, unit.dest)
		path:run()
		local request = path.unitRequests:get(unit)
		local field = path.fieldList:get(0)
		assert.equal(field.frontier:isEmpty(), false)
		local function look()
			path.invalidRequests:add(request)
			path.lastInvalidCheck = -math.huge
			path:run()
			path.lastInvalidCheck = math.huge
		end
		look()
		assert.equal({ path.invalidRequests.size, path.fields.size, path.fieldList.size }, { 1, 1, 1 })
		assert.equal(request.oldCache, nil)
		PathClock.maxSteps = -1
		path:run()
		assert.equal(field.frontier:isEmpty(), true)
		look()
		assert.equal({ path.invalidRequests.size, path.fields.size, path.fieldList.size }, { 0, 0, 0 })
		assert.equal(request.oldCache == field, true)
		path:run()
		assert.equal(path.fields.size, 1)
	end,

	["rays hit what Java's hit"] = function()
		for _, w in worlds do
			load(w)
			for i, ray in w.rays do
				local team, cost, x1, y1, x2, y2, near, hit = table.unpack(ray)
				local pathCost = ControlPathfinder.costTypes:get(cost)
				local unit = { team = Team.get(team), type = { pathCost = pathCost } }
				assert.equal(ControlPathfinder.isNearObstacle(unit, x1, y1, x2, y2), near, `{w.name}, ray {i}`)
				assert.equal(
					ControlPathfinder.raycastFastAvoid(team, pathCost, x1, y1, x2, y2),
					hit,
					`{w.name}, fast ray {i}`
				)
			end
		end
	end,

	["a pass comes every 33 ms, and the first look for invalid paths 2 s after the start"] = function()
		local path = load(worlds[1])
		local passes, start = 0, PathClock.ticks
		local run = path.run
		path.run = function(self: any)
			passes += 1
			run(self)
		end
		for _ = 1, 9 do
			tick()
		end
		assert.equal(passes, 5, "at a tick each")
		Time.delta = 2
		for _ = 1, 4 do
			tick()
		end
		assert.equal(passes, 9, "at two")
		Time.delta = 1

		path = load(worlds[1])
		start = PathClock.ticks
		-- load() turned the check off.
		path.lastInvalidCheck = start + 60
		local request = { invalidated = true }
		path.invalidRequests:add(request)
		while path.invalidRequests.size > 0 do
			tick()
			assert.truthy(PathClock.ticks - start < 200)
		end
		-- More than 1000 ms after 1000 ms: 121 ticks.
		assert.equal(PathClock.ticks - start, 121)
	end,

	["a new world starts a new pathfinder, whose checks begin a second late"] = function()
		local old = load(worlds[1])
		local before = PathClock.ticks
		Events.fire(EventType.WorldLoadEvent.new())
		local path = Vars.controlPath
		assert.truthy(path ~= old)
		assert.equal({ old.running, old.invalidated, path.running, path.invalidated }, { false, true, true, false })
		assert.equal(path.lastInvalidCheck, before + 60)
		path.queue:post(error)
		Events.fire(EventType.ResetEvent.new())
		assert.equal({ path.running, path.invalidated, path.queue:size() } :: { any }, { false, true, 0 } :: { any })
		tick()
		path:run()
	end,

	["a client has no paths"] = function()
		load(worlds[1])
		local net = Vars.net
		Vars.net = {
			client = function(): boolean
				return true
			end,
		} :: any
		Events.fire(EventType.WorldLoadEvent.new())
		local path = Vars.controlPath
		assert.equal(path.running, false)
		path.queue:post(error)
		path:run()
		Vars.net = net
		assert.equal(path.queue:size(), 1)
	end,

	["a paused game's paths wait"] = function()
		local path = load(worlds[1])
		Vars.state.state = GameState.State.paused
		path:getPathPosition(newUnit(worlds[1].units[1]), Vec2.new(440, 350))
		path:run()
		assert.equal(path.fields.size, 0)
		Vars.state.state = GameState.State.playing
		path:run()
		assert.equal(path.fields.size, 1)
	end,

	["a field takes several passes under a step limit, and comes out the same"] = function()
		local w = worlds[1]
		local path = load(w)
		local unit = newUnit(w.units[1])
		path:getPathPosition(unit, unit.dest)
		path:run()
		local whole = path.fields:get(FieldIndex.get(path.unitRequests:get(unit).destination, 0, 1))

		path = load(w)
		PathClock.maxSteps = 100
		path:getPathPosition(unit, unit.dest)
		path:run()
		local field = path.fields:get(FieldIndex.get(path.unitRequests:get(unit).destination, 0, 1))
		local passes = 1
		while not field.frontier:isEmpty() do
			path:run()
			passes += 1
		end
		assert.truthy(passes > 5, `{passes} passes`)
		assert.equal(field.fields.size, whole.fields.size)
		for _, entry in whole.fields do
			assert.equal(
				buffer.tostring(field.fields:get(entry.key)),
				buffer.tostring(entry.value),
				`cluster {entry.key}`
			)
		end
	end,

	["getPathPositionOut fills a vector and says whether there is a way"] = function()
		local w = worlds[1]
		local path = load(w)
		local unit = newUnit(w.units[1])
		local out, none = Vec2.new(), { true }
		assert.equal(path:getPathPositionOut(unit, unit.dest, nil, out, none), false)
		assert.equal(none, { false })
		path:run()
		assert.equal(path:getPathPositionOut(unit, unit.dest, unit.main, out, none), true)
		local dest = path:getPathPosition(unit, unit.dest).dest
		assert.equal({ out.x, out.y }, { dest.x, dest.y })
		assert.truthy(out.x ~= 0)
		assert.equal(path:getPathPositionOut(unit, Vec2.new(-50, 9), nil, out), false)
		assert.equal(path:getPathPositionOut(unit, Vec2.new(-50, 9), nil, out, none), false)
		assert.equal(none, { true })
		assert.equal({ out.x, out.y }, { 0, 0 })
	end,

	["a portal's place is the middle of the edge it is in"] = function()
		local path = load(worlds[1])
		local cluster = { portals = { nil, nil, nil, nil } } :: any
		local IntSeq = require("../../../src/core/arc/struct/IntSeq")
		local Point2 = require("../../../src/core/arc/math/geom/Point2")
		for d = 1, 4 do
			cluster.portals[d] = IntSeq.with(Point2.pack(9, 9), Point2.pack(6, 3))
		end
		local out = Vec2.new()
		local got = {}
		for d = 0, 3 do
			path:portalToVec(cluster, 1, 2, d, 1, out)
			got[d + 1] = { out.x / 8, out.y / 8 }
		end
		-- The cluster is tiles 12 to 23 by 24 to 35.
		assert.equal(got, { { 23.5, 28.5 }, { 16.5, 35.5 }, { 11.5, 28.5 }, { 16.5, 23.5 } })
	end,
})
