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
local IntFloatMap = require("../../../src/core/arc/struct/IntFloatMap")
local Intersector = require("../../../src/core/arc/math/geom/Intersector")
local IntIntMap = require("../../../src/core/arc/struct/IntIntMap")
local IntSeq = require("../../../src/core/arc/struct/IntSeq")
local LongSeq = require("../../../src/core/arc/struct/LongSeq")
local Num = require("../../../src/core/java/Num")
local PathClock = require("../../../src/core/ai/PathClock")
local Pathfinder = require("../../../src/core/ai/Pathfinder")
local PathfindQueue = require("../../../src/core/ai/PathfindQueue")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Position = require("../../../src/core/arc/math/geom/Position")
local Rand = require("../../../src/core/arc/math/Rand")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local worlds: any = json.decode(fs.readFile("data/upstream/vectors/pathcontrol.json"))
local costs: any = json.decode(fs.readFile("data/upstream/vectors/pathcosts.json"))

local Trigger = EventType.Trigger
local FieldIndex, IntraEdge = ControlPathfinder.FieldIndex, ControlPathfinder.IntraEdge
local NodeIndex = ControlPathfinder.NodeIndex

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
	PathClock.maxSteps, PathClock.maxSearch = -1, -1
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
			local delta, maxSteps, maxSearch = Time.delta, PathClock.maxSteps, PathClock.maxSearch
			local ok, err = pcall(test)
			Time.delta, PathClock.maxSteps, PathClock.maxSearch = delta, maxSteps, maxSearch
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

-- prepare(path) comes before anything asks the pathfinder for a cluster.
local function walk(w: any, prepare: ((path: any) -> ())?)
	local path = load(w)
	if prepare ~= nil then
		prepare(path)
	end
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

-- Upstream's clusterAstar (Mindustry's ControlPathfinder.java at v160.8, GPL-3.0, Anuke and contributors) line by line,
-- on its maps and its queue. The port's own, on buffers, is held to it. Returns the way, and the costs and cameFrom of
-- every node it reached.
local function upstreamSearch(path: any, team: number, cost: number, first: number, last: number): (any, any, any)
	local sides = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
	local costTo, cameFrom, frontier = IntFloatMap.new(), IntIntMap.new(), PathfindQueue.new()
	if first == last then
		return IntSeq.with(first), costTo, cameFrom
	end
	cameFrom:put(first, first)
	costTo:put(first, 0)
	frontier:add(first, 0)

	local function place(node: number): (number, number)
		local cluster, dir, portal = NodeIndex.cluster(node), NodeIndex.dir(node), NodeIndex.portal(node)
		local at = Vec2.new()
		local cx, cy = cluster % path.cwidth, cluster // path.cwidth
		path:portalToVec(path:getCreateClusterAt(team, cost, cluster), cx, cy, dir, portal, at)
		return at.x / 8, at.y / 8
	end
	local function checkEdges(current: number, cx: number, cy: number, connections: any)
		for i = 0, connections.size - 1 do
			local hi, lo = connections:get(i)
			local next_ = path:makeNodeIndex(cx, cy, IntraEdge.dir(hi, lo), IntraEdge.portal(hi, lo))
			local newCost = Num.f32(costTo:get(current) + IntraEdge.cost(hi, lo))
			if newCost < costTo:get(next_, math.huge) then
				costTo:put(next_, newCost)
				local x1, y1 = place(next_)
				local x2, y2 = place(last)
				frontier:add(next_, Num.f32(newCost + Num.f32(math.abs(x1 - x2) + math.abs(y1 - y2))))
				cameFrom:put(next_, current)
			end
		end
	end

	while frontier.size > 0 do
		local current = frontier:poll()
		if current == last then
			local result = IntSeq.new()
			while current ~= first do
				result:add(current)
				current = cameFrom:get(current)
			end
			result:reverse()
			return result, costTo, cameFrom
		end
		local cluster, dir, portal = NodeIndex.cluster(current), NodeIndex.dir(current), NodeIndex.portal(current)
		local cx, cy = cluster % path.cwidth, cluster // path.cwidth
		if cy >= path.cheight then
			continue
		end
		local inner = path:getCreateClusterAt(team, cost, cluster).portalConnections[dir + 1]
		if inner ~= nil and inner[portal + 1] ~= nil then
			checkEdges(current, cx, cy, inner[portal + 1])
		end
		cx += sides[dir + 1][1]
		cy += sides[dir + 1][2]
		if cx >= 0 and cy >= 0 and cx < path.cwidth and cy < path.cheight then
			local outer = path:getCreateCluster(team, cost, cx, cy).portalConnections[(dir + 2) % 4 + 1]
			if outer ~= nil and outer[portal + 1] ~= nil then
				checkEdges(current, cx, cy, outer[portal + 1])
			end
		end
	end
	return nil, costTo, cameFrom
end

-- Upstream's innerAstar the same way.
local function upstreamInner(
	cost: any,
	box: { number },
	first: number,
	goal: number,
	rect: { number },
	team: number?
): number
	local wwidth = Pathfinder.wwidth
	local tiles = Vars.pathfinder.tiles
	local costTo, frontier = IntFloatMap.new(), PathfindQueue.new()
	costTo:put(first, 0)
	frontier:add(first, 0)
	local x1, x2 = math.min(rect[1], rect[3]), math.max(rect[1], rect[3])
	local y1, y2 = math.min(rect[2], rect[4]), math.max(rect[2], rect[4])

	while frontier.size > 0 do
		local current = frontier:poll()
		local cx, cy = Num.imod(current, wwidth), Num.idiv(current, wwidth)
		if (cx >= x1 and cy >= y1 and cx <= x2 and cy <= y2) or current == goal then
			return costTo:get(current)
		end
		for _, step in { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } do
			local x, y = cx + step[1], cy + step[2]
			local next_ = x + wwidth * y
			if x > box[3] or y > box[4] or x < box[1] or y < box[2] then
				continue
			end
			local add = cost(team or 1, buffer.readi32(tiles, next_ * 4))
			if add < 0 then
				continue
			end
			local newCost = Num.f32(costTo:get(current) + add)
			if newCost < costTo:get(next_, math.huge) then
				costTo:put(next_, newCost)
				local left = math.abs(x - goal % wwidth) + math.abs(y - goal // wwidth)
				frontier:add(next_, Num.f32(newCost + left))
			end
		end
	end
	return -1
end

-- Where a cluster's portals lie, as upstream's updateInnerEdges and findClosestNode have them: for each, by direction, the two ends
-- and the middle.
type Portal = { dir: number, index: number, rect: { number }, x: number, y: number }
local function portalsIn(cluster: any, minX: number, minY: number): { Portal }
	local out = {}
	for dir = 0, 3 do
		local portals = cluster.portals[dir + 1]
		for i = 0, if portals == nil then -1 else portals.size - 1 do
			local a, b = Point2.x(portals:get(i)), Point2.y(portals:get(i))
			local mid = (a + b) // 2
			local function at(k: number): (number, number)
				if dir == 0 then
					return minX + 11, minY + k
				elseif dir == 1 then
					return minX + k, minY + 11
				elseif dir == 2 then
					return minX, minY + k
				end
				return minX + k, minY
			end
			local x, y = at(mid)
			local x1, y1 = at(a)
			local x2, y2 = at(b)
			table.insert(out, { dir = dir, index = i, rect = { x1, y1, x2, y2 }, x = x, y = y })
		end
	end
	return out
end

-- The edges of a cluster worked out by upstream's loop, as text by portal, and the same of those that it has.
local function sameEdges(cluster: any, cost: any, team: number, box: { number }, at: string): number
	local w = Pathfinder.wwidth
	local list, want, edges = portalsIn(cluster, box[1], box[2]), {}, 0
	local function add(from: Portal, to: Portal, amount: number)
		local key = `{from.dir} {from.index}`
		want[key] = (want[key] or "") .. `{to.dir} {to.index} {amount}, `
		edges += 1
	end
	for i, from in list do
		for k = i + 1, #list do
			local to = list[k]
			if from.x ~= to.x or from.y ~= to.y then
				local amount = upstreamInner(cost, box, from.x + from.y * w, to.x + to.y * w, to.rect, team)
				if amount ~= -1 then
					add(from, to, amount)
					add(to, from, amount)
				end
			end
		end
	end
	local got = {}
	for dir, portals in cluster.portalConnections do
		for portal, seq in portals do
			local text = ""
			for i = 0, seq.size - 1 do
				local hi, lo = seq:get(i)
				text ..= `{IntraEdge.dir(hi, lo)} {IntraEdge.portal(hi, lo)} {IntraEdge.cost(hi, lo)}, `
			end
			got[`{dir - 1} {portal - 1}`] = text
		end
	end
	assert.equal(got, want, at)
	return edges
end

-- What clusterAstar knows of the nodes its last search reached, by node: { cost, the node it came from }.
local function reached(path: any): { [number]: { number } }
	local out = {}
	local portals = 8
	local function node(slot: number): number
		return NodeIndex.get(slot // (4 * portals), slot // portals % 4, slot % portals)
	end
	for slot = 0, path.cwidth * path.cheight * 4 * portals - 1 do
		if buffer.readf32(path.nodeCosts, slot * 4) < 1e38 then
			out[node(slot)] =
				{ buffer.readf32(path.nodeCosts, slot * 4), node(buffer.readi32(path.nodeFrom, slot * 4)) }
		end
	end
	return out
end

-- One search by both, on clusters of their own or the same ones. Returns upstream's way.
local function sameSearch(path: any, upstream: any, cost: number, first: number, last: number, at: string): any
	local want, costTo, cameFrom = upstreamSearch(upstream, 1, cost, first, last)
	local got = path:clusterAstar({ resultPath = IntSeq.new(), team = 1 }, cost, first, last)
	assert.equal(ints(got), ints(want), at)
	if first ~= last then
		local nodes = 0
		for node, knows in reached(path) do
			nodes += 1
			if knows[1] ~= costTo:get(node, -1) or knows[2] ~= cameFrom:get(node, -1) then
				assert.equal(knows, { costTo:get(node, -1), cameFrom:get(node, -1) }, `{at}, node {node}`)
			end
		end
		assert.equal(nodes, costTo.size, `{at}, the nodes it reached`)
	end
	return want
end

-- A 96x96 world with a wall down its middle, which has a gap at its end, so that a unit must ask for a way across.
local function walledWorld(): any
	local world: any = {
		w = 96,
		h = 96,
		floors = { "stone" },
		floor = table.create(96 * 96, 0),
		wall = {},
		wallBlock = "stone-wall",
		spawns = {},
		builds = {},
	}
	for i = 1, 96 * 96 do
		world.wall[i] = if (i - 1) % 96 == 60 and i <= 92 * 96 then 1 else 0
	end
	return world
end

-- Six units on the left of it, and where each goes: two of them the same way, and one of another team.
local ORDER = {
	{ 2, 2, 90, 88 },
	{ 40, 2, 90, 40 },
	{ 2, 2, 90, 88 },
	{ 20, 60, 80, 10 },
	{ 2, 80, 90, 88, 2 },
	{ 50, 50, 70, 70 },
}

local function orderUnits(): { any }
	local units = {}
	for i, at in ORDER do
		local unit = newUnit(worlds[1].units[1])
		unit.x, unit.y, unit.team = at[1] * 8, at[2] * 8, Team.get(at[5] or 1)
		unit.dest:set(at[3] * 8, at[4] * 8)
		units[i] = unit
	end
	return units
end

-- Sends them all in one update and goes on until each has its way or none, at most 400 updates. Returns for each unit
-- the update its way came in, the way, and in what order the fields came.
local function order(path: any, units: { any }, during: ((n: number) -> ())?): ({ number }, { any }, { number })
	local came, ways = table.create(#units, 0), {}
	for n = 1, 400 do
		tick(function()
			for _, unit in units do
				path:getPathPosition(unit, unit.dest)
			end
		end)
		local waiting = false
		for i, unit in units do
			local request = path.unitRequests:get(unit)
			if came[i] == 0 and (request.resultPath.size > 0 or request.notFound) then
				came[i], ways[i] = n, ints(request.resultPath)
			end
			waiting = waiting or came[i] == 0
		end
		if during ~= nil then
			during(n)
		end
		if not waiting then
			break
		end
	end
	local fields = {}
	for _, field in path.fieldList do
		table.insert(fields, field.goalPos)
	end
	return came, ways, fields
end

return tests({
	["a big order takes several updates under a limit, and every way comes out the same, in the units' order"] = function()
		local path = load(walledWorld())
		local came, ways, fields = order(path, orderUnits())
		assert.equal(came, { came[1], came[1], came[1], came[1], came[1], came[1] }, "all in one update without one")
		assert.equal(#fields, 5)

		local again: { any } = {}
		for run = 1, 2 do
			path = load(walledWorld())
			PathClock.maxSearch = 700
			local rests, most = 0, 0
			local later, same, order_ = order(path, orderUnits(), function()
				if path.resting then
					rests += 1
					most = math.max(most, path.steps)
					assert.truthy(path.steps >= 700, "it rests once its update is used up")
				end
			end)
			assert.equal(same, ways, "the ways")
			assert.equal(order_, fields, "the fields, in order")
			for i = 2, #later do
				assert.truthy(later[i] >= later[i - 1], "the units are served in their order")
			end
			assert.truthy(later[6] - later[1] > 5 and rests > 10, `{rests} rests, updates {table.concat(later, " ")}`)
			-- Between two looks at the limit: a node, whose ways can lead into three clusters not made yet, or a request.
			assert.truthy(most < 700 + 400 + 5 * 200, `{most} steps in an update`)
			again[run] = { later, rests, most }
		end
		assert.equal(again[1], again[2], "it rests at the same places each time")
		-- Counted, never timed: so on every machine.
		assert.equal(again[1], { { 10, 14, 14, 17, 22, 23 }, 22, 1025 } :: { any })
	end,

	["what changes while a pass rests waits for it"] = function()
		local path = load(walledWorld())
		PathClock.maxSearch = 700
		local units = orderUnits()
		local updated: { number } = {}
		local updateCluster = path.updateCluster
		path.updateCluster = function(self: any, team: number, cost: number, cx: number, cy: number): any
			if self:getCluster(team, cost, cx, cy) ~= nil then
				table.insert(updated, cx + cy * self.cwidth)
			end
			return updateCluster(self, team, cost, cx, cy)
		end
		local request: any = nil
		local rested, passed = false, false
		local came = order(path, units, function(n)
			if n == 4 then
				assert.equal(path.resting, true, "it rests by now")
				rested = true
				-- A wall on the edge of the first cluster, and the last unit but one stops asking.
				Vars.world:tile(11, 5):setBlock(Vars.content:block("stone-wall"))
				request = path.unitRequests:get(units[5])
				request.invalidated = true
			elseif rested and path.resting and not passed then
				assert.equal(updated, {}, `update {n}: no cluster is calculated again inside the pass`)
			elseif rested then
				passed = true
			end
			if request ~= nil then
				assert.equal(request.resultPath.size, 0, "a request that was dropped gets no way")
			end
		end)
		assert.truthy(came[1] > 4 or came[6] > 4)
		assert.equal(came[5], 0)
		PathClock.maxSearch = -1
		tick()
		tick()
		tick()
		assert.truthy(table.find(updated, 0) ~= nil, "then it is")
	end,

	["a new world leaves a resting pass behind, and an error ends one"] = function()
		local path = load(walledWorld())
		PathClock.maxSearch = 700
		local units = orderUnits()
		local function ask()
			for _, unit in units do
				Vars.controlPath:getPathPosition(unit, unit.dest)
			end
		end
		tick(ask)
		tick(ask)
		tick(ask)
		assert.equal(path.resting, true)
		Events.fire(EventType.WorldLoadEvent.new())
		local steps = path.steps
		assert.equal(Vars.controlPath ~= path, true)
		tick(ask)
		tick(ask)
		tick(ask)
		assert.equal(path.steps, steps, "nothing goes on in the old one")
		local new = Vars.controlPath
		assert.equal(new.resting, true)

		new.clusterAstar = function()
			error("broken")
		end
		local errors, passes = 0, 0
		new.run = function(self: any)
			passes += 1
			return ControlPathfinder.run(self)
		end
		for _ = 1, 30 do
			local ok, err = pcall(tick)
			if not ok then
				errors += 1
				assert.truthy(string.find(err :: any, "broken", 1, true) ~= nil, tostring(err))
				assert.equal(new.resting, false)
				passes = 0
				tick()
				assert.equal(passes, 0, "the thread sleeps after an error too")
				tick()
				assert.equal(passes, 1)
			end
		end
		assert.equal(errors, 1, "the pass is over, and the next ones run")
		assert.equal(new.resting, false)
	end,

	["a request that is dropped before its turn gets no way, nor a field"] = function()
		local path = load(walledWorld())
		PathClock.maxSearch = 1
		local unit = orderUnits()[1]
		tick(function()
			path:getPathPosition(unit, unit.dest)
		end)
		assert.equal(path.resting, true, "before it has looked at anything")
		path.unitRequests:get(unit).invalidated = true
		tick()
		assert.equal({ path.resting, path.fields.size } :: { any }, { false, 0 } :: { any })
	end,

	["clusters calculated again count too"] = function()
		local path = load(walledWorld())
		for i = 0, path.cwidth * path.cheight - 1 do
			path:getCreateClusterAt(1, 0, i)
		end
		for cx = 0, 5 do
			Vars.world:tile(cx * 12 + 6, 6):setBlock(Vars.content:block("stone-wall"))
		end
		-- Two clusters an update.
		PathClock.maxSearch = 400
		local counts = {}
		repeat
			local before = path.clusterCount
			tick()
			table.insert(counts, path.clusterCount - before)
		until not path.resting
		assert.equal(counts, { 2, 2, 2 })
	end,

	["a pass that is run by hand never rests"] = function()
		local path = load(walledWorld())
		tick()
		assert.truthy(path.thread ~= nil, "the thread has begun")
		PathClock.maxSearch = 1
		local units = orderUnits()
		for _, unit in units do
			path:getPathPosition(unit, unit.dest)
		end
		local byHand = coroutine.create(function()
			path:run()
		end)
		assert.equal(coroutine.resume(byHand), true)
		assert.equal(coroutine.status(byHand), "dead", "it came to its end")
		for i, unit in units do
			assert.truthy(path.unitRequests:get(unit).resultPath.size > 0, `unit {i}`)
		end
	end,

	["a search takes upstream's own steps, over large random worlds that change unseen"] = function()
		local found, lost = 0, 0
		for seed = 1, 6 do
			local rand = Rand.new(seed)
			-- The last two are small, where a search comes back to a node after it made a cluster beside it.
			local small = seed > 4
			local w, h = if small then 40 else 70 + seed * 3, if small then 36 else 59 + seed
			local world: any = {
				w = w,
				h = h,
				floors = { "stone", "deep-water", "shallow-water" },
				floor = {},
				wall = {},
				wallBlock = "stone-wall",
				spawns = {},
				builds = {},
			}
			local density = if small then 0.3 else 0.12 + seed * 0.07
			for i = 1, w * h do
				world.floor[i] = if rand:nextFloat() < 0.9 then 0 else rand:randomInt(1, 2)
				world.wall[i] = if rand:nextFloat() < density then 1 else 0
			end
			-- Each makes its own clusters, as its searches reach them.
			local path, upstream = load(world), ControlPathfinder.new()
			for n = 1, if small then 300 else 30 do
				if n % 2 == 0 or small then
					path, upstream = ControlPathfinder.new(), ControlPathfinder.new()
				end
				local cost = if n % 5 == 0 then 1 else 0
				local ends = {}
				while #ends < 2 do
					local cx, cy = rand:randomInt(0, path.cwidth - 1), rand:randomInt(0, path.cheight - 1)
					local dir = rand:randomInt(0, 1)
					local portals = path:getCreateCluster(1, cost, cx, cy).portals[dir + 1]
					upstream:getCreateCluster(1, cost, cx, cy)
					if portals ~= nil and portals.size > 0 then
						table.insert(ends, path:makeNodeIndex(cx, cy, dir, rand:randomInt(0, portals.size - 1)))
					end
				end
				for _ = 1, if small then 5 else 0 do
					local i = rand:randomInt(0, path.cwidth * path.cheight - 1)
					path:getCreateClusterAt(1, cost, i)
					upstream:getCreateClusterAt(1, cost, i)
				end
				-- No pass comes, so what the search makes sees other tiles than the ends' clusters did.
				for _ = 1, if small then 500 else 1500 do
					local tile = Vars.world:tile(rand:randomInt(0, w - 1), rand:randomInt(0, h - 1))
					tile:setBlock(Vars.content:block(if rand:nextFloat() < density then "stone-wall" else "air"))
				end
				local want = sameSearch(path, upstream, cost, ends[1], ends[2], `world {seed}, search {n}`)
				for i = 0, path.cwidth * path.cheight - 1 do
					local made = path:getClusterAt(1, cost, i) ~= nil
					if made ~= (upstream:getClusterAt(1, cost, i) ~= nil) then
						error(`world {seed}, search {n}: cluster {i} made by one search only`)
					end
				end
				if want == nil then
					lost += 1
				else
					found += 1
				end
			end
		end
		assert.truthy(found > 60 and lost > 5, `{found} found, {lost} not`)
	end,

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

	["a search inside a cluster takes upstream's own steps, from any tile in it or beside it"] = function()
		local found, lost, outside = 0, 0, 0
		for seed = 1, 5 do
			local rand = Rand.new(seed)
			local w, h = 24 + seed * 5, 45 - seed * 3
			local world: any = {
				w = w,
				h = h,
				floors = { "stone", "deep-water", "shallow-water", "tar", "slag" },
				floor = {},
				wall = {},
				wallBlock = "stone-wall",
				spawns = {},
				builds = {},
			}
			for i = 1, w * h do
				world.floor[i] = if rand:nextFloat() < 0.7 then 0 else rand:randomInt(1, 4)
				world.wall[i] = if rand:nextFloat() < 0.08 * seed - 0.05 then 1 else 0
			end
			local path = load(world)
			-- Room for one tile: the queue has to grow.
			path.innerQueue = buffer.create(8)
			-- A crux wall costs a million. The first world is full of them: a sum of 17 isn't exact as a float.
			for _ = 1, if seed == 1 then 3000 else 40 do
				Vars.world
					:tile(rand:randomInt(0, w - 1), rand:randomInt(0, h - 1))
					:setBlock(Vars.content:block("copper-wall"), Team.crux)
			end
			for n = 1, 160 do
				local cost = ControlPathfinder.costTypes:get(n % 4)
				local minX = rand:randomInt(0, path.cwidth - 1) * 12
				local minY = rand:randomInt(0, path.cheight - 1) * 12
				local box = { minX, minY, math.min(minX + 11, w - 1), math.min(minY + 11, h - 1) }
				path:loadCluster(1, cost, box[1], box[2], box[3], box[4])
				for _ = 1, 4 do
					local out = if rand:nextFloat() < 0.25 then 2 else 0
					local x, y = rand:randomInt(minX - out, box[3] + out), rand:randomInt(minY - out, box[4] + out)
					local first = x + y * w
					-- A portal on one of the four sides.
					local side = rand:randomInt(0, 3)
					local across = side % 2 == 1
					local from = if across then minX else minY
					local to = if across then box[3] else box[4]
					local a = rand:randomInt(from, to)
					local b = rand:randomInt(a, to)
					local at = ({ box[3], box[4], minX, minY })[side + 1]
					local rect = if across then { b, at, a, at } else { at, b, at, a }
					local goal = if across then (a + b) // 2 + at * w else at + (a + b) // 2 * w

					local want = upstreamInner(cost, box, first, goal, rect)
					local got = path:innerAstar(minX, minY, first, goal, rect[1], rect[2], rect[3], rect[4])
					assert.equal(got, want, `world {seed}, search {n}, from {x}, {y}`)
					-- And without a search, where one flood gives the answer.
					got = path:innerCost(minX, minY, first, goal, rect[1], rect[2], rect[3], rect[4])
					assert.equal(got, want, `world {seed}, search {n}, from {x}, {y}, as kept`)
					if x < minX or y < minY or x > box[3] or y > box[4] then
						outside += 1
					end
					if want == -1 then
						lost += 1
					else
						found += 1
					end
				end
			end
			assert.truthy(buffer.len(path.innerQueue) >= 128, "the queue grew")
		end
		assert.truthy(found > 1000 and lost > 100 and outside > 100, `{found} found, {lost} not, {outside} outside`)
	end,

	["what a search inside a cluster answered is kept only for the same costs"] = function()
		local rand = Rand.new(11)
		local w, h = 40, 31
		local world: any = {
			w = w,
			h = h,
			floors = { "stone", "shallow-water", "slag" },
			floor = {},
			wall = {},
			wallBlock = "stone-wall",
			spawns = {},
			builds = {},
		}
		for i = 1, w * h do
			world.floor[i] = if rand:nextFloat() < 0.7 then 0 else rand:randomInt(1, 2)
			world.wall[i] = if rand:nextFloat() < 0.1 then 1 else 0
		end
		local path = load(world)
		local searched, search = 0, path.innerAstar
		path.innerAstar = function(...): number
			searched += 1
			return search(...)
		end
		local cost = ControlPathfinder.costTypes:get(0)
		local asked, most = 0, 0
		for round = 1, 1000 do
			-- A tile of the cluster changes, for good or until the next round, and so do its costs for the two teams.
			local minX, minY = rand:randomInt(0, path.cwidth - 1) * 12, rand:randomInt(0, path.cheight - 1) * 12
			local maxX, maxY = math.min(minX + 11, w - 1), math.min(minY + 11, h - 1)
			local block = if rand:nextFloat() < 0.6 then "copper-wall" else "air"
			local team = if rand:nextFloat() < 0.5 then Team.crux else Team.sharded
			Vars.world
				:tile(rand:randomInt(minX, maxX), rand:randomInt(minY, maxY))
				:setBlock(Vars.content:block(block), if block == "air" then Team.derelict else team)
			for side = 1, 2 do
				path:loadCluster(side, cost, minX, minY, maxX, maxY)
				for _ = 1, 3 do
					-- Few places, so that the same are asked for again.
					local x, y = minX + rand:randomInt(-1, 2), minY + rand:randomInt(-1, 2)
					local from, to = rand:randomInt(0, 2), rand:randomInt(3, maxY - minY)
					local goal = maxX + (minY + (from + to) // 2) * w
					local first = x + y * w
					local got = path:innerCost(minX, minY, first, goal, maxX, minY + from, maxX, minY + to)
					local want = search(path, minX, minY, first, goal, maxX, minY + from, maxX, minY + to)
					assert.equal(got, want, `round {round}, team {side}, from {x}, {y}`)
					asked += 1
				end
			end
			most = math.max(most, path.knownCount)
		end
		assert.truthy(searched < asked, `{searched} searches for {asked}`)
		assert.equal(most, 512, "no more clusters are kept")
		local count = 0
		for _ in path.known do
			count += 1
		end
		assert.equal(count, path.knownCount)
	end,

	["what is kept of clusters that are alike is what upstream works out for each, for every team and cost"] = function()
		local edges, none, far = 0, 0, 0
		for seed = 1, 3 do
			local rand = Rand.new(seed)
			local w, h = 40 + seed, 52 - seed
			local world: any = {
				w = w,
				h = h,
				floors = { "stone", "deep-water", "shallow-water", "slag" },
				floor = {},
				wall = {},
				wallBlock = "stone-wall",
				spawns = {},
				builds = {},
			}
			-- Half of the world is open, so that some of its clusters are alike.
			for i = 1, w * h do
				local open = (i - 1) // w < h // 2
				world.floor[i] = if open or rand:nextFloat() < 0.8 then 0 else rand:randomInt(1, 3)
				world.wall[i] = if not open and rand:nextFloat() < 0.25 then 1 else 0
			end
			local path = load(world)
			for round = 1, 90 do
				-- Something is built or broken, by two of the three teams.
				local kind = rand:randomInt(0, 4)
				Vars.world:tile(rand:randomInt(0, w - 1), rand:randomInt(0, h - 1)):setBlock(
					Vars.content:block(({ "air", "copper-wall", "thorium-wall", "stone-wall", "door" })[kind + 1]),
					if kind == 0 or kind == 3 then Team.derelict else Team.get(rand:randomInt(1, 2))
				)
				local team, costId = rand:randomInt(1, 3), rand:randomInt(0, 3)
				local cost = ControlPathfinder.costTypes:get(costId)
				local cx, cy = rand:randomInt(0, path.cwidth - 1), rand:randomInt(0, path.cheight - 1)
				local minX, minY = cx * 12, cy * 12
				local box = { minX, minY, math.min(minX + 11, w - 1), math.min(minY + 11, h - 1) }
				local at = `world {seed}, round {round}, team {team}, cost {costId}, cluster {cx}, {cy}`

				-- As a change on the edge of the cluster has it made again, or one inside, which finds no portals.
				local cluster = path:getCluster(team, costId, cx, cy)
				if cluster == nil or round % 2 == 0 then
					cluster = path:updateCluster(team, costId, cx, cy)
					for dir, step in { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } do
						local ox, oy = cx + step[1], cy + step[2]
						if ox < 0 or oy < 0 or ox >= path.cwidth or oy >= path.cheight then
							continue
						end
						local function free(x: number, y: number): boolean
							if x >= w or y >= h then
								return false
							end
							local amount = cost(team, buffer.readi32(Vars.pathfinder.tiles, (x + y * w) * 4))
							return amount ~= -1 and amount < 7000
						end
						local want, start = {}, nil :: number?
						for k = 0, 12 do
							local x = if step[1] == 0 then minX + k else minX + (if step[1] > 0 then 11 else 0)
							local y = if step[2] == 0 then minY + k else minY + (if step[2] > 0 then 11 else 0)
							if k < 12 and free(x, y) and free(x + step[1], y + step[2]) then
								start = start or k
							elseif start ~= nil then
								table.insert(want, Point2.pack(k - 1, start))
								start = nil
							end
						end
						assert.equal(cluster.portals[dir]:toArray(), want, `{at}, side {dir}`)
					end
				else
					path:updateInnerEdges(team, costId, cx, cy, cluster)
				end
				edges += sameEdges(cluster, cost, team, box, at)

				-- The closest node to a tile, asked again after a neighbor has found the portals between them anew.
				local x, y = rand:randomInt(box[1], box[3]), rand:randomInt(box[2], box[4])
				for again = 1, 2 do
					local best, least = 2147483647, math.huge
					for _, portal in portalsIn(cluster, minX, minY) do
						local amount = upstreamInner(cost, box, x + y * w, portal.x + portal.y * w, portal.rect, team)
						if amount ~= -1 and amount < least then
							best, least = path:makeNodeIndex(cx, cy, portal.dir, portal.index), amount
						end
					end
					assert.equal(path:findClosestNode(team, costId, x, y), best, `{at}, closest to {x}, {y}, {again}`)
					none += if least == math.huge then 1 else 0
					far += if least > 70 and least < math.huge then 1 else 0
					if cx > 0 then
						path:updateCluster(team, costId, cx - 1, cy)
					end
				end
			end
		end
		assert.truthy(edges > 4000 and none > 3 and far > 50, `{edges} edges, {none} with no node, {far} through walls`)
	end,

	["a cluster that the edge of the world cuts off is not taken for a whole one"] = function()
		-- Two clusters whose first six columns are the same, a wall across them. One goes on behind it, the other ends there.
		local w, h = 18, 12
		local world: any = {
			w = w,
			h = h,
			floors = { "stone" },
			floor = table.create(w * h, 0),
			wall = table.create(w * h, 0),
			wallBlock = "stone-wall",
			spawns = {},
			builds = {},
		}
		for x = 0, w - 1 do
			world.wall[5 * w + x + 1] = if x % 12 < 6 then 1 else 0
		end
		local path = load(world)
		local cost = ControlPathfinder.costTypes:get(0)
		local edges = {}
		for cx = 0, 1 do
			local box = { cx * 12, 0, math.min(cx * 12 + 11, w - 1), h - 1 }
			edges[cx + 1] = sameEdges(path:updateCluster(1, 0, cx, 0), cost, 1, box, `cluster {cx}`)
		end
		assert.equal(edges, { 2, 0 })
		-- The portals between them are the whole one's too, once it is made again.
		assert.equal(sameEdges(path:updateCluster(1, 0, 0, 0), cost, 1, { 0, 0, 11, h - 1 }, "cluster 0"), 2)
		assert.equal(sameEdges(path:updateCluster(1, 0, 1, 0), cost, 1, { 12, 0, w - 1, h - 1 }, "cluster 1"), 0)
	end,

	["a search breaks ties as upstream does, over clusters where many ways cost the same"] = function()
		local world: any = {
			w = 96,
			h = 96,
			floors = { "stone" },
			floor = table.create(96 * 96, 0),
			wall = {},
			wallBlock = "stone-wall",
			spawns = {},
			builds = {},
		}
		local path = load(world)
		local rand = Rand.new(1)
		local side = path.cwidth
		for n = 1, 150 do
			-- Two portals on every side between two clusters, and an edge both ways between any two portals of a cluster. The
			-- portals are 6 tiles apart and an edge costs 12, a cluster's width, or 18: ways often tie.
			local made: { any } = {}
			for i = 0, side * side - 1 do
				local cx, cy = i % side, i // side
				local portals = {}
				for dir, inside in { cx < side - 1, cy < side - 1, cx > 0, cy > 0 } do
					if inside then
						portals[dir] = IntSeq.with(Point2.pack(6, 0), Point2.pack(11, 7))
					end
				end
				local connections: { any } = {}
				for dir in portals do
					connections[dir] = { LongSeq.new(), LongSeq.new() }
				end
				for a = 0, 7 do
					for b = a + 1, 7 do
						local from, to = connections[a // 2 + 1], connections[b // 2 + 1]
						if from ~= nil and to ~= nil then
							-- Past 2^24 a sum of costs is rounded, and can come out as one that is there already.
							local cost = if n > 120 then 5000000 + rand:randomInt(0, 2) else rand:randomInt(2, 3) * 6
							from[a % 2 + 1]:add(IntraEdge.get(b // 2, b % 2, cost))
							to[b % 2 + 1]:add(IntraEdge.get(a // 2, a % 2, cost))
						end
					end
				end
				made[i + 1] = { portals = portals, portalConnections = connections }
			end
			path.clusters = { [2] = { made } }
			local ends = {}
			for k = 1, 2 do
				local cx, cy = rand:randomInt(0, side - 2), rand:randomInt(0, side - 2)
				ends[k] = path:makeNodeIndex(cx, cy, rand:randomInt(0, 1), rand:randomInt(0, 1))
			end
			sameSearch(path, path, 0, ends[1], ends[2], `search {n}`)
		end
	end,

	["a search whose frontier outgrows its buffers finds the same way"] = function()
		local pathfinder: any
		walk(worlds[1], function(path)
			pathfinder = path
			path.heap = buffer.create(8)
		end)
		assert.truthy(buffer.len(pathfinder.heap) >= 32, "it grew")
	end,

	["units a pass sends the same way share a search, until a cluster is calculated"] = function()
		local world: any = {
			w = 96,
			h = 96,
			floors = { "stone" },
			floor = table.create(96 * 96, 0),
			wall = {},
			wallBlock = "stone-wall",
			spawns = {},
			builds = {},
		}
		-- A wall between the units and where they go, with a gap at its end: a unit with nothing in between asks for no way.
		for i = 1, 96 * 96 do
			world.wall[i] = if (i - 1) % 96 == 60 and i <= 92 * 96 then 1 else 0
		end
		local path = load(world)
		local searches = 0
		path.clusterAstar = function(...)
			searches += 1
			return ControlPathfinder.clusterAstar(...)
		end
		-- Units at tiles 2, 2 and so on, to a tile each; how many searches their pass made.
		local function send(
			units: { { x: number, y: number, tx: number, ty: number, cost: number?, team: number? } }
		): any
			searches = 0
			local requests = {}
			for i, u in units do
				local unit = newUnit(worlds[1].units[1])
				unit.x, unit.y, unit.team = u.x * 8, u.y * 8, Team.get(u.team or 1)
				unit.type.pathCostId = u.cost or 0
				unit.type.pathCost = ControlPathfinder.costTypes:get(u.cost or 0)
				path:getPathPosition(unit, Vec2.new(u.tx * 8, u.ty * 8))
				requests[i] = path.unitRequests:get(unit)
			end
			path:run()
			return requests
		end
		for i = 0, path.cwidth * path.cheight - 1 do
			for cost = 0, 1 do
				for team = 1, 2 do
					path:getCreateClusterAt(team, cost, i)
				end
			end
		end

		local here = { x = 2, y = 2, tx = 90, ty = 88 }
		local requests = send({ here, here, { x = 3, y = 2, tx = 90, ty = 88 } })
		assert.equal(searches, 1)
		assert.truthy(requests[1].resultPath.size > 5, "a way of several nodes")
		for i = 2, 3 do
			assert.equal(ints(requests[i].resultPath), ints(requests[1].resultPath))
			assert.truthy(requests[i].resultPath ~= requests[1].resultPath, "each has a list of its own")
		end

		-- The next pass searches again. Another start, goal, cost or team is another search.
		send({
			here,
			{ x = 40, y = 2, tx = 90, ty = 88 },
			{ x = 2, y = 2, tx = 90, ty = 40 },
			{ x = 2, y = 2, tx = 90, ty = 88, cost = 1 },
			{ x = 2, y = 2, tx = 90, ty = 88, team = 2 },
			here,
		})
		assert.equal(searches, 5)

		-- A third team's unit has clusters made, so what was found before it is asked again.
		send({ here, { x = 2, y = 2, tx = 90, ty = 88, team = 3 }, here, here })
		assert.equal(searches, 3)

		-- No way there is an answer too.
		for i = 50, 82 do
			for _, at in { { i, 50 }, { i, 82 }, { 50, i }, { 82, i } } do
				Vars.world:tile(at[1], at[2]):setBlock(Vars.content:block("stone-wall"))
			end
		end
		path:run()
		local shut = { x = 2, y = 2, tx = 66, ty = 66 }
		requests = send({ shut, shut, shut })
		assert.equal(searches, 1)
		for i = 1, 3 do
			assert.equal(requests[i].notFound, true, `unit {i}`)
		end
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

	["a broken path is calculated again for every unit on its way to the same place"] = function()
		local path = load(worlds[1])
		local first, second = newUnit(worlds[1].units[1]), newUnit(worlds[1].units[1])
		second.x += 16
		path:getPathPosition(first, first.dest)
		path:getPathPosition(second, first.dest)
		path:run()
		local one, two = path.unitRequests:get(first), path.unitRequests:get(second)
		assert.equal(one.destination, two.destination)
		local searched: { any } = {}
		path.clusterAstar = function(self: any, request: any, ...: any): any
			table.insert(searched, request)
			return ControlPathfinder.clusterAstar(self, request, ...)
		end
		path.invalidRequests:add(one)
		path.lastInvalidCheck = -math.huge
		path:run()
		assert.equal(#searched, 0)
		one.resultPath:clear()
		two.resultPath:clear()
		path:run()
		assert.truthy(#searched > 0)
		assert.truthy(one.resultPath.size > 0 and two.resultPath.size > 0, "a way for each")
	end,

	["the ids of the costs"] = function()
		assert.equal({
			ControlPathfinder.costIdGround,
			ControlPathfinder.costIdHover,
			ControlPathfinder.costIdLegs,
			ControlPathfinder.costIdNaval,
		}, { 0, 1, 2, 3 })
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

	["rays ask what upstream's ask, over tiles of every kind of cost"] = function()
		local path = load(walledWorld())
		local tiles, w, h = Vars.pathfinder.tiles, 96, 96
		-- What a tile holds is what it costs here: the edges of every limit there is.
		local kinds = { -1, 0, 2, 3, 49, 50, 51, 52, 60, 61, 6999, 7000, 7001 }
		local function cost(_team: number, tile: number): number
			return tile
		end
		local rand = Rand.new(16)
		for i = 0, w * h - 1 do
			local kind = if rand:chance(0.85) then 1 else kinds[rand:randomInt(1, #kinds)]
			buffer.writei32(tiles, i * 4, kind)
		end
		local function at(x: number, y: number): number
			return buffer.readi32(tiles, (x + y * w) * 4)
		end

		-- Upstream's loop: blocked(x, y) of each tile on the way.
		local function cast(
			x1: number,
			y1: number,
			x2: number,
			y2: number,
			blocked: (number, number) -> boolean
		): boolean
			local x, dx, sx = x1, math.abs(x2 - x1), if x1 < x2 then 1 else -1
			local y, dy, sy = y1, math.abs(y2 - y1), if y1 < y2 then 1 else -1
			local err = dx - dy
			while x >= 0 and y >= 0 and x < w and y < h do
				if blocked(x, y) then
					return true
				end
				if x == x2 and y == y2 then
					return false
				end
				local e2 = 2 * err
				if e2 > -dy then
					err -= dy
					x += sx
				end
				if e2 < dx then
					err += dx
					y += sy
				end
			end
			return true
		end

		local thin: any = { team = Team.get(1), type = { pathCost = cost } }
		local seen = { 0, 0, 0, 0 }
		for i = 1, 4000 do
			local x1, y1 = rand:randomInt(0, w - 1), rand:randomInt(0, h - 1)
			local x2, y2 = x1 + rand:randomInt(-12, 12), y1 + rand:randomInt(-12, 12)
			local want = cast(x1, y1, x2, y2, function(x, y)
				return at(x, y) == -1 or at(x, y) >= 2
			end)
			assert.equal(ControlPathfinder.isNearObstacle(thin, x1, y1, x2, y2), want, `ray {i}`)
			seen[if want then 1 else 2] += 1
		end

		-- The wide one, which a unit asks close to where it goes.
		local costTypes = ControlPathfinder.costTypes
		local ground = costTypes:get(0)
		costTypes:set(0, cost)
		local ok, err = pcall(function()
			local unit = orderUnits()[1]
			for i = 1, 6000 do
				unit.x, unit.y = rand:random(0, (w - 1) * 8), rand:random(0, (h - 1) * 8)
				if i % 4 == 0 then
					-- Along the edges of the map.
					unit.x = if rand:chance(0.5) then 0 else (w - 1) * 8
				elseif i % 4 == 1 then
					unit.y = if rand:chance(0.5) then 0 else (h - 1) * 8
				end
				unit.dest:set(
					math.clamp(unit.x + rand:random(-13, 13), 0, (w - 1) * 8),
					math.clamp(unit.y + rand:random(-13, 13), 0, (h - 1) * 8)
				)
				local tx, ty = unit:tileX(), unit:tileY()
				local size = Num.f32(8 + unit.box)
				local limit = math.min(math.max(50, at(tx, ty) + 1), 7000)
				local function near(x: number, y: number): boolean
					return at(x, y) ~= -1 and at(x, y) < limit
				end
				local function overlap(x: number, y: number): boolean
					if x < 0 or y < 0 or x >= w or y >= h or near(x, y) then
						return false
					end
					local half = Num.f32(size / 2)
					local left, bottom = Num.f32(x * 8 - half), Num.f32(y * 8 - half)
					return Intersector.intersectSegmentRectangleFast(
						unit.x,
						unit.y,
						unit.dest.x,
						unit.dest.y,
						left,
						bottom,
						size,
						size
					)
				end
				local toTile = Vars.world.toTile
				local want = cast(tx, ty, toTile(unit.dest.x), toTile(unit.dest.y), function(x, y)
					return not near(x, y)
						or overlap(x + 1, y)
						or overlap(x - 1, y)
						or overlap(x, y + 1)
						or overlap(x, y - 1)
				end)
				path.unitRequests:remove(unit)
				local result = path:getPathPosition(unit, unit.dest)
				assert.equal(result.move and result.dest:equals(unit.dest), not want, `wide ray {i}`)
				seen[if want then 3 else 4] += 1
			end
		end)
		costTypes:set(0, ground)
		if not ok then
			error(err, 0)
		end
		for i, times in seen do
			assert.truthy(times > 500, `{i}: {times} times`)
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

	["a way asked for again within a second is kept if it ends at most 4 tiles off, and answers don't mix"] = function()
		local w = worlds[1]
		local path = load(w)
		local unit = newUnit(w.units[1])
		path:getPathPosition(unit, unit.dest)
		path:run()
		assert.equal(path:getPathPosition(unit, unit.dest).move, true)
		-- The answer is one table for all: a unit that has no way yet doesn't take the last one's.
		local result = path:getPathPosition(newUnit(w.units[1]), unit.dest)
		assert.equal({ result.move, result.unreachable }, { false, false })
		assert.equal({ result.dest.x, result.dest.y }, { 0, 0 })

		local x, y = Vars.world.toTile(unit.dest.x), Vars.world.toTile(unit.dest.y)
		local function destination(): number
			return path.unitRequests:get(unit).destination
		end
		local first = destination()
		assert.equal(first, x + y * w.w)
		local side = if x >= 5 then -1 else 1
		path:getPathPosition(unit, Vec2.new((x + 4 * side) * 8, y * 8))
		assert.equal(destination(), first, "4 tiles off")
		path:getPathPosition(unit, Vec2.new((x + 5 * side) * 8, y * 8))
		assert.equal(destination(), first + 5 * side, "5 tiles off")

		-- A cluster by its place is the one by its index.
		path:run()
		local found = 0
		for cy = 0, path.cheight - 1 do
			for cx = 0, path.cwidth - 1 do
				local cluster = path:getCluster(unit.team.id, unit.type.pathCostId, cx, cy)
				local index = cx + cy * path.cwidth
				assert.truthy(rawequal(cluster, path:getClusterAt(unit.team.id, unit.type.pathCostId, index)))
				found += if cluster ~= nil and cy > 0 then 1 else 0
			end
		end
		assert.truthy(found > 0)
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
