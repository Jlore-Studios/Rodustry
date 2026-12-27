--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/ai/ControlPathfinder.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the thread's loop runs in the game update, on PathClock.

-- The paths of units that are told where to go: an A* over the portals between 12x12 clusters of the map, then a flow
-- field over the clusters that path crosses, which units with the same destination share.
-- https://webdocs.cs.ualberta.ca/~mmueller/ps/hpastar.pdf
-- https://www.gameaipro.com/GameAIPro/GameAIPro_Chapter23_Crowd_Pathfinding_and_Steering_Using_Flow_Field_Tiles.pdf
--
-- The translation:
-- - The thread is a pass of its loop at the end of a game update, once updateInterval has gone by since the last;
--   PathClock says how time and the time limits work. start() and stop() turn the passes on and off, and run() is one
--   pass. The passes run in a coroutine, which rests when its searches have used up an update (rest), as upstream's
--   thread would still be at work then: the game goes on, and nothing behind it in the loop comes before it. What the loop posts to the main thread runs at once. An error in a pass is raised, not logged.
-- - An int[] of a field's weights is a buffer of i32, 4 bytes a tile. innerCosts is a buffer of f32, a tile of the
--   cluster each, in place of an IntFloatMap by tile: innerAstar never leaves its cluster. It takes no team or cost:
--   loadCluster reads what the cluster's tiles cost before the first of its searches. Its heap is PathfindQueue's too.
--   Its answers are kept (innerCost), by what those tiles cost: the clusters of several teams are often alike, and
--   most of what is built or broken leaves a cluster's costs as they were. So is what comes of them and of where the
--   portals are: a cluster's edges and which node is the closest (Wiring). Most answers come of one flood over the cluster
--   for all searches from a tile (floodCost), and innerAstar is asked where that leaves more than one. And so is, by what the tiles hold, what they
--   cost whom (Held). All of these are kept by everything that they depend on, so none can be out of date.
-- - clusterAstar numbers a node by its place, in a slot (NODE_SLOTS), and keeps what it knows of each in buffers of the
--   pathfinder's: upstream's maps and queue of a request, costs, cameFrom and frontier. Its heap takes PathfindQueue's
--   steps, so ties go the same way.
-- - clusters, portals and portalConnections are tables by index + 1, filled as they are needed.
-- - FieldIndex, IntraEdge and NodeIndex, the classes upstream generates from its @Structs, are tables here. A long is
--   hi, lo.
-- - The overloads by argument type: getClusterAt and getCreateClusterAt take a cluster index in place of cx, cy.
--   updateInnerEdges takes a cost id. The two deprecated getPathPosition with an out vector are getPathPositionOut(unit,
--   destination, mainDestination, out, noResultFound), and noResultFound is a table whose first entry it sets.
-- - checkEvents' static `initialized` is a field, for a test that takes the listeners off again.
local Color = require("../arc/graphics/Color")
local Core: any = require("../arc/Core")
local Draw: any = require("../arc/graphics/g2d/Draw")
local Drawf: any = require("../graphics/Drawf")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Fill = require("../arc/graphics/g2d/Fill")
local Fx = require("../content/Fx")
local IntMap = require("../arc/struct/IntMap")
local IntQueue = require("../arc/struct/IntQueue")
local IntSeq = require("../arc/struct/IntSeq")
local IntSet = require("../arc/struct/IntSet")
local Intersector = require("../arc/math/geom/Intersector")
local Layer = require("../graphics/Layer")
local Lines: any = require("../arc/graphics/g2d/Lines")
local LongMap = require("../arc/struct/LongMap")
local LongSeq = require("../arc/struct/LongSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local PathClock = require("./PathClock")
local Pathfinder = require("./Pathfinder")
local Point2 = require("../arc/math/geom/Point2")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local TaskQueue = require("../arc/util/TaskQueue")
local Team = require("../game/Team")
local Time = require("../arc/util/Time")
local Tmp: any = require("../arc/util/Tmp")
local Vec2 = require("../arc/math/geom/Vec2")

local readi32, writei32 = buffer.readi32, buffer.writei32
local readf32, writef32 = buffer.readf32, buffer.writef32
local readf64, writef64 = buffer.readf64, buffer.writef64
local readu8, writeu8 = buffer.readu8, buffer.writeu8
local band, bor, lshift, rshift = bit32.band, bit32.bor, bit32.lshift, bit32.rshift
local f32, idiv, imod, int32 = Num.f32, Num.idiv, Num.imod, Num.int32
local pack, unpackX, unpackY = Point2.pack, Point2.x, Point2.y

-- For rounding to a float in place: a call of Num.f32 costs more than the rest of a step.
local scratch = buffer.create(4)

local tilesize = 8
local wallImpassableCap = 1000000
local solidCap = 7000
local impassable = Pathfinder.impassable
local INT_MAX = 2147483647
local FLOAT_MAX = 3.4028234663852886e38

local ControlPathfinder = {}
ControlPathfinder.__index = ControlPathfinder

ControlPathfinder.initialized = false
ControlPathfinder.showDebug = false

type PathCost = Pathfinder.PathCost

-- Vars, on first use: requiring it at load would run before the game state exists.
local Vars_: any = nil
local function vars(): any
	if Vars_ == nil then
		Vars_ = (require :: any)("../Vars")
	end
	return Vars_
end

local PathTile = Pathfinder.PathTile
local allDeep, solidTile, teamOf, teamPassable = PathTile.allDeep, PathTile.solid, PathTile.team, PathTile.teamPassable
local nearSolid, nearLiquid, nearGround = PathTile.nearSolid, PathTile.nearLiquid, PathTile.nearGround
local deep, damages, liquid = PathTile.deep, PathTile.damages, PathTile.liquid
local legSolid, nearLegSolid, nearDeep = PathTile.legSolid, PathTile.nearLegSolid, PathTile.nearDeep

-- impassable same-team or neutral block
local function ownSolid(team: number, tile: number): boolean
	return solidTile(tile) and ((teamOf(tile) == team and not teamPassable(tile)) or teamOf(tile) == 0)
end

-- impassable synthetic enemy block
local function enemySolid(team: number, tile: number): number
	return if teamOf(tile) ~= team and teamOf(tile) ~= 0 and solidTile(tile) then wallImpassableCap else 0
end

function ControlPathfinder.costGround(team: number, tile: number): number
	-- deep is impassable
	if allDeep(tile) or ownSolid(team, tile) then
		return impassable
	end
	return enemySolid(team, tile)
		+ 1
		+ (if nearSolid(tile) then 6 else 0)
		+ (if nearLiquid(tile) then 8 else 0)
		+ (if deep(tile) then 6000 else 0)
		+ (if damages(tile) then 50 else 0)
end

-- same as ground but ignores liquids/deep stuff
function ControlPathfinder.costHover(team: number, tile: number): number
	if ownSolid(team, tile) then
		return impassable
	end
	return enemySolid(team, tile) + 1 + (if nearSolid(tile) then 6 else 0)
end

function ControlPathfinder.costLegs(_team: number, tile: number): number
	if legSolid(tile) then
		return impassable
	end
	return 1
		+ (if nearDeep(tile) then 8 else 0)
		+ (if deep(tile) then 6000 else 0)
		+ (if nearLegSolid(tile) then 3 else 0)
end

function ControlPathfinder.costNaval(team: number, tile: number): number
	-- impassable same-team neutral block, or non-liquid
	if ownSolid(team, tile) then
		return impassable
	end
	return (if not liquid(tile) then 6000 else 1)
		+ enemySolid(team, tile)
		+ (if nearGround(tile) or nearSolid(tile) then 6 else 0)
end

ControlPathfinder.costIdGround = 0
ControlPathfinder.costIdHover = 1
ControlPathfinder.costIdLegs = 2
ControlPathfinder.costIdNaval = 3

-- Whole numbers, 1 at the least. What a team's units pay for a tile goes by whether the tile's team is theirs, another or none, not by which it is: a
-- cluster costs all teams the same that have nothing in it (loadCluster).
ControlPathfinder.costTypes = Seq.with(
	ControlPathfinder.costGround,
	ControlPathfinder.costHover,
	ControlPathfinder.costLegs,
	ControlPathfinder.costNaval
)

-- What PathClock.maxSearch counts: a node looked at is 1. Making a cluster takes about as long as 200 of them, and a
-- request without its search as 400.
local CLUSTER_STEPS = 200
local REQUEST_STEPS = 400

-- milliseconds
local updateFPS = 30
local updateInterval = idiv(1000, updateFPS)
local invalidateCheckInterval = 1000

local clusterSize = 12
ControlPathfinder.clusterSize = clusterSize

local offsets = {
	1,
	0, -- right: bottom to top
	0,
	1, -- top: left to right
	0,
	0, -- left: bottom to top
	0,
	0, -- bottom: left to right
}

local moveDirs = {
	0,
	1,
	1,
	0,
	0,
	1,
	1,
	0,
}

local nextOffsets = {
	1,
	0,
	0,
	1,
	-1,
	0,
	0,
	-1,
}

-- The @Structs.

-- Bits of the long: pos [0..32], costId [32..40], team [40..48].
local FieldIndex = {}
ControlPathfinder.FieldIndex = FieldIndex

function FieldIndex.get(pos: number, costId: number, team: number): (number, number)
	return bor(band(costId, 0xFF), lshift(band(team, 0xFF), 8)), band(pos, 0xFFFFFFFF)
end

-- Bits of the long: dir [0..8], portal [8..16], cost [16..48].
local IntraEdge = {}
ControlPathfinder.IntraEdge = IntraEdge

function IntraEdge.get(dir: number, portal: number, cost: number): (number, number)
	local bits = band(Num.floatToIntBits(cost), 0xFFFFFFFF)
	return rshift(bits, 16), bor(band(dir, 0xFF), lshift(band(portal, 0xFF), 8), lshift(bits, 16))
end

function IntraEdge.dir(_hi: number, lo: number): number
	return band(lo, 0xFF)
end

function IntraEdge.portal(_hi: number, lo: number): number
	return band(rshift(lo, 8), 0xFF)
end

function IntraEdge.cost(hi: number, lo: number): number
	return Num.intBitsToFloat(int32(bor(lshift(hi, 16), rshift(lo, 16))))
end

-- Bits of the int: cluster [0..22], dir [22..24], portal [24..32].
local NodeIndex = {}
ControlPathfinder.NodeIndex = NodeIndex

function NodeIndex.get(cluster: number, dir: number, portal: number): number
	return int32(bor(band(cluster, 0x3FFFFF), lshift(band(dir, 3), 22), lshift(band(portal, 0xFF), 24)))
end

function NodeIndex.cluster(node: number): number
	return band(node, 0x3FFFFF)
end

function NodeIndex.dir(node: number): number
	return band(rshift(node, 22), 3)
end

function NodeIndex.portal(node: number): number
	return band(rshift(node, 24), 0xFF)
end

-- A node as clusterAstar numbers it: cluster * NODE_SLOTS + dir * NODE_PORTALS + portal. A side of 12 tiles has at most 6
-- portals.
local NODE_PORTALS = 8
local NODE_SLOTS = 4 * NODE_PORTALS
-- clusterAstar's heap has a node and its weight in one number: weight * HEAP_UNIT + slot. A weight is a multiple of a half and a
-- slot less than HEAP_SLOTS, so one weight is more than another if its number is at least HEAP_SLOTS more.
local HEAP_SLOTS = 1048576
local HEAP_UNIT = HEAP_SLOTS * 4
-- innerAstar's has tiles of the grid, and weights that are whole numbers: weight * INNER_UNIT + tile.
local INNER_TILES = 256
local INNER_UNIT = INNER_TILES * 2
-- No way costs as much as this. Up to it these numbers are exact, and past it all weights would count as one.
local MOST_WEIGHT = 1073741824
-- Up to here multiples of a half are floats, and their sums needn't be rounded.
local HALVES_EXACT = 8388608
-- Every byte of a cost that is more than any way's: 3.4e38.
local NO_COST_BYTE = 0x7F

local function slotOf(node: number): number
	return NodeIndex.cluster(node) * NODE_SLOTS + NodeIndex.dir(node) * NODE_PORTALS + NodeIndex.portal(node)
end

-- A cluster's tiles as innerAstar numbers them: row by row, with impassable ones round them, so that a step off the
-- cluster needs no check. Two rows more on either side, for a search that starts on the edge round it.
local GRID_WIDTH = clusterSize + 2
local GRID_FIRST = GRID_WIDTH * 2 + 1
-- Bytes of a row of it.
local GRID_ROW = GRID_WIDTH * 4
local GRID_SIZE = GRID_WIDTH * (clusterSize + 4)
local CLUSTER_TILES = clusterSize * clusterSize
-- Bytes of a row of a cluster's weights.
local CLUSTER_ROW = clusterSize * 4
-- An int that no tile's cost brings past the largest one.
local FAR_FROM_INT_MAX = 1073741824
-- How many clusters' answers are kept: some 2 KB each. One more, and all are let go.
local MOST_KNOWN = 512
-- And how many clusters' tiles, by which their costs are found: some 1 KB each.
local MOST_HELD = 2048
-- From here on a sum of costs is rounded, as upstream's are floats.
local EXACT = 16777216
-- For the teams that have nothing in a cluster.
local NOBODY = -1

-- One unit's request for a path.
local PathRequest = {}
PathRequest.__index = PathRequest

export type PathRequest = typeof(setmetatable(
	{} :: {
		unit: any,
		destination: number,
		team: number,
		costId: number,
		-- its place among all that its pathfinder was asked for
		id: number,
		-- resulting path of nodes
		resultPath: IntSeq.IntSeq,
		lastUpdateId: number,
		-- in PathClock's ticks
		lastRecomputeTime: number,
		notFound: boolean,
		invalidated: boolean,
		-- old field assigned before everything was recomputed
		oldCache: any,
		lastRaycastResult: boolean,
		lastRaycastTile: number,
		lastWorldUpdate: number,
		lastTile: number,
		lastTargetTile: any,
		-- whether it is one of invalidRequests
		isInvalid: boolean,
	},
	PathRequest
))

function PathRequest.new(unit: any, team: number, costId: number, destination: number, id: number): PathRequest
	return setmetatable({
		id = id,
		unit = unit,
		destination = destination,
		team = team,
		costId = costId,
		resultPath = IntSeq.new(),
		lastUpdateId = vars().state.updateId,
		lastRecomputeTime = 0,
		notFound = false,
		invalidated = false,
		oldCache = nil,
		lastRaycastResult = false,
		lastRaycastTile = 0,
		lastWorldUpdate = 0,
		lastTile = 0,
		lastTargetTile = nil,
		isInvalid = false,
	}, PathRequest)
end

-- The order of a set of requests. Java's is by identity hash, so any, and Obj's would count what the games before did.
function PathRequest.hashCode(self: PathRequest): number
	return self.id
end

-- A flow field to one destination, over the clusters that some path to it crosses.
local FieldCache = {}
FieldCache.__index = FieldCache

export type FieldCache = typeof(setmetatable(
	{} :: {
		cost: PathCost,
		costId: number,
		team: number,
		goalPos: number,
		-- frontier for flow fields
		frontier: IntQueue.IntQueue,
		-- maps cluster index to field weights; 0 means uninitialized
		fields: IntMap.IntMap,
		-- packed (goalPos | costId | team) long key to use in the global fields map
		mapKeyHi: number,
		mapKeyLo: number,
		lastUpdateId: number,
	},
	FieldCache
))

function FieldCache.new(cost: PathCost, costId: number, team: number, goalPos: number): FieldCache
	local hi, lo = FieldIndex.get(goalPos, costId, team)
	return setmetatable({
		cost = cost,
		costId = costId,
		team = team,
		goalPos = goalPos,
		frontier = IntQueue.new(),
		fields = IntMap.new(),
		mapKeyHi = hi,
		mapKeyLo = lo,
		lastUpdateId = vars().state.updateId,
	}, FieldCache)
end

-- What a cluster's costs and its portals give, for all clusters that have the same. Nobody changes it.
export type Wiring = {
	-- as Cluster's, once updateInnerEdges has asked
	portalConnections: { [number]: { [number]: LongSeq.LongSeq? } }?,
	-- compileEdges' answer, by the cluster's index
	edges: { [number]: buffer },
	-- findClosestNode's answer, a portal's pack(direction, index) or INT_MAX, by tile of the cluster
	closest: { [number]: number },
}

-- What is known of all the clusters whose tiles cost the same.
type Known = {
	-- innerAstar's answers, by its search (innerCost)
	answers: { [number]: number },
	-- by where the portals are (portalsOf)
	wirings: { [string]: Wiring },
	-- what the tiles cost, as innerTiles has it
	costs: string,
}

-- What is known of all the clusters whose tiles hold the same.
type Held = {
	-- the teams of these tiles
	teams: { [number]: boolean },
	-- by cost, then by team, one of those or NOBODY
	known: { [PathCost]: { [number]: Known } },
}

export type Cluster = {
	-- by direction + 1
	portals: { [number]: IntSeq.IntSeq? },
	-- maps rotation + 1, then index of portal + 1, to a list of IntraEdges
	portalConnections: { [number]: { [number]: LongSeq.LongSeq? } },
	-- The same edges as clusterAstar takes them (compileEdges), once it has.
	edges: buffer?,
	-- where these edges are from
	wiring: Wiring?,
}

export type PathfindResult = {
	-- If true, the request cannot be satisfied.
	unreachable: boolean,
	-- If true, the request is ready to execute.
	move: boolean,
	-- If move is true, this is the next tile to move on. Don't use this unless you know what you are doing.
	next: any,
	-- Destination vector. Only valid if move is true.
	dest: Vec2.Vec2,
}

local pathResult: PathfindResult = { unreachable = false, move = false, next = nil, dest = Vec2.new() }

type Fields = {
	-- maps team -> pathCost -> flattened array of clusters in 2D
	-- (what about teams? different path costs?)
	clusters: { [number]: { [number]: { [number]: Cluster } } },
	cwidth: number,
	cheight: number,
	-- temporarily used for resolving connections for intra-edges
	usedEdges: IntSet.IntSet,
	-- tasks to run on the next pass
	queue: TaskQueue.TaskQueue,
	-- individual requests based on unit
	unitRequests: ObjectMap.ObjectMap,
	-- The port's: by unit without a request, from which tile to which it last saw nothing in its way (getPathPosition), and how often the
	-- tiles had changed by then.
	rays: { [any]: number },
	raysChanged: number,
	-- how many there have been
	requestCount: number,
	threadPathRequests: Seq.Seq,
	-- maps position in world in (x + y * width format) | path type | team (bitpacked to long with FieldIndex.get) to a
	-- cache of flow fields
	fields: LongMap.LongMap,
	fieldList: Seq.Seq,
	-- these are for inner edge A* (temporary!)
	-- innerAstar's, by tile of a grid (GRID_WIDTH): what entering it costs, and what the way to it has.
	innerTiles: buffer,
	innerCosts: buffer,
	-- What is known of clusters by their costs (all of innerTiles, as a string), how many those are, and what is known of the
	-- cluster in innerTiles. The same by what their tiles hold, and a buffer for that, a row of the cluster after the other.
	known: { [string]: Known },
	knownCount: number,
	current: Known,
	held: { [string]: Held },
	heldCount: number,
	heldTiles: buffer,
	-- For portalsOf.
	portalBytes: buffer,
	-- floodCost's: the cost of the cheapest way to each tile of the grid from floodStart, one of them, in the cluster floodOf,
	-- and its queue.
	floodCosts: buffer,
	floodStart: number,
	floodOf: Known?,
	floodQueue: { number },
	-- innerAstar's frontier, a heap of f64 (INNER_UNIT).
	innerQueue: buffer,
	-- clusterAstar's, by slot: the cost of the way to a node, more than any way's if none was found, the slot it came from, and 1 if
	-- its edges were followed at that cost.
	nodeCosts: buffer,
	nodeFrom: buffer,
	nodeDone: buffer,
	-- The heuristic from a node to the goal, more than any way's until it is asked for.
	nodeLeft: buffer,
	-- The searches of this pass, by where they go (repeatedSearch), and how many clusters were calculated until then.
	passSearches: { [number]: { number } | false },
	passClusters: number,
	clusterCount: number,
	-- Its frontier, a heap of f64 (HEAP_UNIT).
	heap: buffer,
	clustersToUpdate: IntSet.IntSet,
	clustersToInnerUpdate: IntSet.IntSet,
	-- requests that should be recomputed
	invalidRequests: ObjectSet.ObjectSet,
	-- requests to recompute after checking for invalid ones. a set, as invalid requests with the same destination all
	-- add each other
	requestsToRecalculate: ObjectSet.ObjectSet,
	-- Whether the loop is running.
	running: boolean,
	-- If true, this pathfinder is no longer relevant (stopped).
	invalidated: boolean,
	-- When the last pass was, and when a pass last looked for invalid paths, in PathClock's ticks.
	lastPass: number,
	-- The coroutine that runs the passes, nil until the first and after an error; whether it rests inside a pass; and what
	-- its searches have used of this update (PathClock.maxSearch).
	thread: thread?,
	resting: boolean,
	steps: number,
	lastInvalidCheck: number,
}

export type ControlPathfinder = typeof(setmetatable({} :: Fields, ControlPathfinder))

-- Stops the thread here until the next update if its searches have used up this one. A pass that isn't the thread's,
-- run() called by hand, never rests.
local function rest(self: ControlPathfinder)
	local limit = PathClock.maxSearch
	if limit >= 0 and self.steps >= limit and self.thread ~= nil and coroutine.running() == self.thread then
		coroutine.yield()
	end
end

local function idToCost(costId: number): PathCost
	return ControlPathfinder.costTypes:get(costId)
end

local function packedTile(tilePos: number): number
	return readi32(vars().pathfinder.tiles, tilePos * 4)
end

-- cost(team, cost, tilePos): what a tile costs a team, impassable outside a limited map.
local function costOf(team: number, cost: PathCost, tilePos: number): number
	local rules = vars().state.rules
	if rules.limitMapArea then
		local x, y = imod(tilePos, Pathfinder.wwidth), idiv(tilePos, Pathfinder.wwidth)
		if
			(
				x < rules.limitX
				or y < rules.limitY
				or x > rules.limitX + rules.limitWidth
				or y > rules.limitY + rules.limitHeight
			) and not Team.get(team):isAI()
		then
			return impassable
		end
	end
	return cost(team, packedTile(tilePos))
end

local function avoid(team: number, type_: PathCost, tilePos: number): boolean
	local cost = costOf(team, type_, tilePos)
	return cost == impassable or cost >= 2
end

local function passable(team: number, cost: PathCost, pos: number): boolean
	local amount = cost(team, packedTile(pos))
	return amount ~= impassable and amount < solidCap
end

local function solid(team: number, type_: PathCost, x: number, y: number): boolean
	if x < 0 or y < 0 or x >= Pathfinder.wwidth or y >= Pathfinder.wheight then
		return true
	end
	local cost = costOf(team, type_, x + y * Pathfinder.wwidth)
	return cost == impassable or cost >= solidCap
end

-- Whether avoid() holds for a tile on the way, which it asks in place: a unit does this for each tile it crosses, over
-- all of its way, and most tiles on it hold the same as the one before.
local function raycast(team: number, type_: PathCost, x1: number, y1: number, x2: number, y2: number): boolean
	local Vars = vars()
	local tiles, limited = Vars.pathfinder.tiles, Vars.state.rules.limitMapArea
	local clear: number? = nil
	local ww, wh = Pathfinder.wwidth, Pathfinder.wheight
	local x, dx, sx = x1, math.abs(x2 - x1), if x1 < x2 then 1 else -1
	local y, dy, sy = y1, math.abs(y2 - y1), if y1 < y2 then 1 else -1
	local err = dx - dy

	while x >= 0 and y >= 0 and x < ww and y < wh do
		local pos = x + y * ww
		if limited then
			if avoid(team, type_, pos) then
				return true
			end
		else
			local tile = readi32(tiles, pos * 4)
			if tile ~= clear then
				local cost = type_(team, tile)
				if cost == impassable or cost >= 2 then
					return true
				end
				clear = tile
			end
		end
		if x == x2 and y == y2 then
			return false
		end

		-- diagonal ver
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

-- Returns 0 if nothing was hit, otherwise the packed coordinates. This is an internal function and will likely be
-- moved - do not use!
function ControlPathfinder.raycastFastAvoid(
	team: number,
	type_: PathCost,
	x1: number,
	y1: number,
	x2: number,
	y2: number
): number
	local world = vars().world
	local ww, wh = world:width(), world:height()
	local x, dx, sx = x1, math.abs(x2 - x1), if x1 < x2 then 1 else -1
	local y, dy, sy = y1, math.abs(y2 - y1), if y1 < y2 then 1 else -1
	local err = dx - dy

	while x >= 0 and y >= 0 and x < ww and y < wh do
		if avoid(team, type_, x + y * Pathfinder.wwidth) then
			return pack(x, y)
		end
		if x == x2 and y == y2 then
			return 0
		end

		-- no diagonals
		if 2 * err + dy > dx - 2 * err then
			err -= dy
			x += sx
		else
			err += dx
			y += sy
		end
	end

	return 0
end

-- Whether the way of a square of rectSize from one point to another touches it when it stands on a tile.
local function overlap(
	x: number,
	y: number,
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	rectSize: number
): boolean
	local half = f32(rectSize / 2)
	return Intersector.intersectSegmentRectangleFast(
		startX,
		startY,
		endX,
		endY,
		f32(x * tilesize - half),
		f32(y * tilesize - half),
		rectSize,
		rectSize
	)
end

-- Upstream asks nearPassable of each tile on the way and, in overlap, of the four around it. This asks it in place, and
-- not again of a tile that holds the same as the last one it passed: a unit does this up to 30 times when it looks for
-- its next target.
local function raycastRect(
	initialCost: number,
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	team: number,
	type_: PathCost,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	rectSize: number
): boolean
	local ww, wh = Pathfinder.wwidth, Pathfinder.wheight
	local x, dx, sx = x1, math.abs(x2 - x1), if x1 < x2 then 1 else -1
	local y, dy, sy = y1, math.abs(y2 - y1), if y1 < y2 then 1 else -1
	local err = dx - dy
	local tiles = vars().pathfinder.tiles
	-- nearPassable's: a tile is passable if it costs less.
	local limit = math.min(math.max(50, initialCost + 1), solidCap)
	local clear: number? = nil

	while x >= 0 and y >= 0 and x < ww and y < wh do
		local pos = x + y * ww
		local tile = readi32(tiles, pos * 4)
		if tile ~= clear then
			local amount = type_(team, tile)
			if amount == impassable or amount >= limit then
				return true
			end
			clear = tile
		end
		for d = 1, 7, 2 do
			local ox, oy = nextOffsets[d], nextOffsets[d + 1]
			local nx, ny = x + ox, y + oy
			if nx < 0 or ny < 0 or nx >= ww or ny >= wh then
				continue
			end
			local near = readi32(tiles, (nx + ny * ww) * 4)
			if near ~= clear then
				local amount = type_(team, near)
				if amount ~= impassable and amount < limit then
					clear = near
				elseif overlap(nx, ny, startX, startY, endX, endY, rectSize) then
					return true
				end
			end
		end

		if x == x2 and y == y2 then
			return false
		end

		-- diagonal ver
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

local function start(self: ControlPathfinder)
	if vars().net:client() or self.running then
		return
	end

	self.running = true
	self.lastPass = -math.huge
	-- Upstream's first check is a whole interval later than its others.
	self.lastInvalidCheck = PathClock.ticks + invalidateCheckInterval / 1000 * Time.toSeconds
end

-- Stops the loop.
local function stop(self: ControlPathfinder)
	self.running = false
	self.invalidated = true
	self.queue:clear()
end

-- What showDebug draws: the clusters, their portals and what connects those.
local function drawClusters(controlPath: any, team: number, cost: number)
	Lines.stroke(1)

	local clusters = controlPath.clusters[team + 1]
	if clusters == nil or clusters[cost + 1] == nil then
		return
	end
	for cx = 0, controlPath.cwidth - 1 do
		for cy = 0, controlPath.cheight - 1 do
			local cluster: Cluster? = clusters[cost + 1][cy * controlPath.cwidth + cx + 1]
			if cluster ~= nil then
				Lines.stroke(0.5)
				Draw.color(Color.gray)
				Lines.stroke(1)

				local size = clusterSize * tilesize
				Lines.rect(cx * size - tilesize / 2, cy * size - tilesize / 2, size, size)

				for d = 0, 3 do
					local portals = cluster.portals[d + 1]
					if portals ~= nil then
						for i = 0, portals.size - 1 do
							local pos = portals.items[i + 1]
							local from, to = unpackX(pos), unpackY(pos)
							local width, height = tilesize * (math.abs(from - to) + 1), tilesize

							controlPath:portalToVec(cluster, cx, cy, d, i, Tmp.v1)

							Draw.color(Color.brown)
							Lines.ellipseInt(30, Tmp.v1.x, Tmp.v1.y, width / 2, height / 2, d * 90 - 90)

							local own = cluster.portalConnections[d + 1]
							local connections = if own == nil then nil else own[i + 1]

							if connections ~= nil then
								Draw.color(Color.forest)
								for coni = 0, connections.size - 1 do
									local hi, lo = connections:get(coni)

									controlPath:portalToVec(
										cluster,
										cx,
										cy,
										IntraEdge.dir(hi, lo),
										IntraEdge.portal(hi, lo),
										Tmp.v2
									)

									local x1, y1 = Tmp.v1.x, Tmp.v1.y
									local x2, y2 = Tmp.v2.x, Tmp.v2.y
									Lines.line(x1, y1, x2, y2)
								end
							end
						end
					end
				end
			end
		end
	end
end

-- And a flow field, its weights as colors, with the one under the mouse in numbers.
local function drawField(controlPath: any, fields: FieldCache)
	local input = Core.input
	-- On first use: World needs the pathfinders.
	local toTile = (require :: any)("../core/World").toTile
	local mx, my = toTile(input:mouseWorldX()), toTile(input:mouseWorldY())
	local hoverValue = -100
	for _, entry in fields.fields do
		local cx, cy = imod(entry.key, controlPath.cwidth), idiv(entry.key, controlPath.cwidth)
		for y = 0, clusterSize - 1 do
			for x = 0, clusterSize - 1 do
				local value = readi32(entry.value, (x + y * clusterSize) * 4)
				Tmp.c1.a = 1
				Lines.stroke(f32(0.8), Tmp.c1:fromHsv(value * 3, 1, 1))
				Draw.alpha(0.5)
				Fill.square((x + cx * clusterSize) * tilesize, (y + cy * clusterSize) * tilesize, tilesize / 2)
				if mx == x + cx * clusterSize and my == y + cy * clusterSize then
					hoverValue = value
				end
			end
		end
	end
	if hoverValue > -100 then
		Drawf.text(
			`{hoverValue} / {fields.cost(Team.sharded.id, vars().pathfinder:get(mx, my))}`,
			input:mouseWorldX(),
			input:mouseWorldY(),
			Color.white
		)
	end
end

-- this method is not run as the module loads because it must only happen after Pathfinder registers its events, which
-- means it should happen in the ControlPathfinder constructor
-- The thread's loop.
local function loop(self: ControlPathfinder)
	while true do
		(self :: any):run()
		-- Upstream sleeps after a pass.
		self.lastPass = PathClock.ticks
		self.resting = false
		coroutine.yield()
	end
end

-- An update's share of the thread's work.
local function resume(self: ControlPathfinder)
	local thread = self.thread or coroutine.create(loop)
	self.thread = thread
	self.resting = true
	self.steps = 0
	local ok, err = coroutine.resume(thread, self)
	if not ok then
		-- Upstream logs what goes wrong and starts its next pass.
		self.thread = nil
		self.resting = false
		self.lastPass = PathClock.ticks
		error(err, 0)
	end
end

local function checkEvents()
	if ControlPathfinder.initialized then
		return
	end
	ControlPathfinder.initialized = true

	Events.on(EventType.ResetEvent, function()
		stop(vars().controlPath)
	end)

	Events.on(EventType.WorldLoadEvent, function()
		local Vars = vars()
		stop(Vars.controlPath)
		-- create a new pathfinder to avoid contaminating the new pathfinding state with the old one's
		Vars.controlPath = ControlPathfinder.new()
		start(Vars.controlPath)
	end)

	Events.on(EventType.TileChangeEvent, function(e: any)
		vars().controlPath:updateTile(e.tile)
	end)

	-- invalidate paths
	Events.run(EventType.Trigger.update, function()
		local Vars = vars()
		local controlPath, state = Vars.controlPath, Vars.state
		for _, req in controlPath.unitRequests:values() do
			-- skipped N update -> drop it
			if req.lastUpdateId <= state.updateId - 10 or not req.unit:isAdded() then
				req.invalidated = true
				-- concurrent modification!
				controlPath.queue:post(function()
					vars().controlPath.threadPathRequests:remove(req)
				end)
				Time.run(0, function()
					vars().controlPath.unitRequests:remove(req.unit)
				end)
			end
		end

		for _, field in controlPath.fieldList do
			-- skipped N update -> drop it
			if field.lastUpdateId <= state.updateId - 30 then
				controlPath.queue:post(function()
					vars().controlPath.fields:remove(field.mapKeyHi, field.mapKeyLo)
				end)
				Time.run(0, function()
					vars().controlPath.fieldList:remove(field)
				end)
			end
		end
	end)

	if ControlPathfinder.showDebug then
		Events.run(EventType.Trigger.draw, function()
			local team = vars().player.team.id
			local cost = 0

			Draw.draw(Layer.overlayUI, function()
				drawClusters(vars().controlPath, team, cost)

				for _, fields in vars().controlPath.fieldList do
					-- Upstream ignores what goes wrong here: asking for a tile that is off the map does.
					pcall(drawField, vars().controlPath, fields)
				end
			end)

			Draw.reset()
		end)
	end

	-- The thread: a pass once each updateInterval, after Pathfinder has counted the update. One that rests goes on in the
	-- next update: the last pass that ended is as long ago as it was.
	Events.run(EventType.Trigger.afterGameUpdate, function()
		local controlPath = vars().controlPath
		if controlPath.running and PathClock.millisSince(controlPath.lastPass) >= updateInterval then
			resume(controlPath)
		end
	end)
end

function ControlPathfinder.new(): ControlPathfinder
	local world = vars().world
	local cwidth, cheight = Mathf.ceil(f32(world:width() / clusterSize)), Mathf.ceil(f32(world:height() / clusterSize))
	local slots = cwidth * cheight * NODE_SLOTS
	local self = setmetatable(
		{
			clusters = {},
			cwidth = cwidth,
			cheight = cheight,
			usedEdges = IntSet.new(),
			queue = TaskQueue.new(),
			unitRequests = ObjectMap.new(),
			rays = setmetatable({}, { __mode = "k" }) :: any,
			raysChanged = -1,
			requestCount = 0,
			threadPathRequests = Seq.new(false),
			fields = LongMap.new(),
			fieldList = Seq.new(false),
			innerTiles = buffer.create(GRID_SIZE * 4),
			innerCosts = buffer.create(GRID_SIZE * 4),
			known = {},
			knownCount = 0,
			current = { answers = {}, wirings = {}, costs = "" },
			held = {},
			heldCount = 0,
			heldTiles = buffer.create(CLUSTER_TILES * 4),
			floodCosts = buffer.create(GRID_SIZE * 4),
			floodStart = -1,
			floodOf = nil,
			floodQueue = {},
			portalBytes = buffer.create(4 * (1 + 2 * NODE_PORTALS)),
			innerQueue = buffer.create(256 * 8),
			nodeCosts = buffer.create(slots * 4),
			nodeFrom = buffer.create(slots * 4),
			nodeDone = buffer.create(slots),
			nodeLeft = buffer.create(slots * 4),
			passSearches = {},
			passClusters = 0,
			clusterCount = 0,
			heap = buffer.create(1024 * 8),
			clustersToUpdate = IntSet.new(),
			clustersToInnerUpdate = IntSet.new(),
			invalidRequests = ObjectSet.new(),
			requestsToRecalculate = ObjectSet.new(),
			running = false,
			invalidated = false,
			lastPass = -math.huge,
			thread = nil,
			resting = false,
			steps = 0,
			lastInvalidCheck = 0,
		} :: Fields,
		ControlPathfinder
	)
	checkEvents()
	return self
end

function ControlPathfinder.updateTile(self: ControlPathfinder, tile: any)
	tile:getLinkedTiles(function(t: any)
		self:updateSingleTile(t)
	end)
end

function ControlPathfinder.updateSingleTile(self: ControlPathfinder, t: any)
	local x, y = t.x, t.y
	local mx, my, cx, cy = x % clusterSize, y % clusterSize, x // clusterSize, y // clusterSize
	local cluster = cx + cy * self.cwidth

	-- is at the edge of a cluster; this means the portals may have changed.
	if mx == 0 or my == 0 or mx == clusterSize - 1 or my == clusterSize - 1 then
		if mx == 0 then
			self:queueClusterUpdate(cx - 1, cy) -- left
		end
		if my == 0 then
			self:queueClusterUpdate(cx, cy - 1) -- bottom
		end
		if mx == clusterSize - 1 then
			self:queueClusterUpdate(cx + 1, cy) -- right
		end
		if my == clusterSize - 1 then
			self:queueClusterUpdate(cx, cy + 1) -- top
		end

		self:queueClusterUpdate(cx, cy)
		-- TODO: recompute edge clusters too.
	else
		-- there is no need to recompute portals for block updates that are not on the edge.
		self.queue:post(function()
			self.clustersToInnerUpdate:add(cluster)
		end)
	end
end

function ControlPathfinder.queueClusterUpdate(self: ControlPathfinder, cx: number, cy: number)
	if cx >= 0 and cy >= 0 and cx < self.cwidth and cy < self.cheight then
		self.queue:post(function()
			self.clustersToUpdate:add(cx + cy * self.cwidth)
		end)
	end
end

-- debugging only!
function ControlPathfinder.portalToVec(
	_self: ControlPathfinder,
	cluster: Cluster,
	cx: number,
	cy: number,
	direction: number,
	portalIndex: number,
	out: Vec2.Vec2
)
	local pos = (cluster.portals[direction + 1] :: IntSeq.IntSeq).items[portalIndex + 1]
	local from, to = unpackX(pos), unpackY(pos)
	local d = direction * 2
	local average = f32((from + to) / 2)

	out:set(
		f32(
			(moveDirs[d + 1] * average + cx * clusterSize + offsets[d + 1] * (clusterSize - 1) + nextOffsets[d + 1] / 2)
				* tilesize
		),
		f32(
			(moveDirs[d + 2] * average + cy * clusterSize + offsets[d + 2] * (clusterSize - 1) + nextOffsets[d + 2] / 2)
				* tilesize
		)
	)
end

-- The cluster at coordinates; nil if no cluster was created yet.
function ControlPathfinder.getCluster(
	self: ControlPathfinder,
	team: number,
	pathCost: number,
	cx: number,
	cy: number
): Cluster?
	return self:getClusterAt(team, pathCost, cx + cy * self.cwidth)
end

-- The cluster at an index; nil if no cluster was created yet.
function ControlPathfinder.getClusterAt(
	self: ControlPathfinder,
	team: number,
	pathCost: number,
	clusterIndex: number
): Cluster?
	local dim1 = self.clusters[team + 1]
	if dim1 == nil then
		return nil
	end
	local dim2 = dim1[pathCost + 1]
	if dim2 == nil then
		return nil
	end
	return dim2[clusterIndex + 1]
end

-- The cluster at specified coordinates; never nil.
function ControlPathfinder.getCreateCluster(
	self: ControlPathfinder,
	team: number,
	pathCost: number,
	cx: number,
	cy: number
): Cluster
	return self:getCreateClusterAt(team, pathCost, cx + cy * self.cwidth)
end

-- The cluster at an index; never nil.
function ControlPathfinder.getCreateClusterAt(
	self: ControlPathfinder,
	team: number,
	pathCost: number,
	clusterIndex: number
): Cluster
	local result = self:getClusterAt(team, pathCost, clusterIndex)
	if result == nil then
		return self:updateCluster(team, pathCost, clusterIndex % self.cwidth, clusterIndex // self.cwidth)
	end
	return result
end

-- Finds the portals of a cluster again, or for the first time, and what connects them.
function ControlPathfinder.updateCluster(
	self: ControlPathfinder,
	team: number,
	pathCost: number,
	cx: number,
	cy: number
): Cluster
	local cwidth, cheight = self.cwidth, self.cheight
	local dim1 = self.clusters[team + 1]
	if dim1 == nil then
		dim1 = {}
		self.clusters[team + 1] = dim1
	end

	local dim2 = dim1[pathCost + 1]
	if dim2 == nil then
		dim2 = {}
		dim1[pathCost + 1] = dim2
	end

	local cluster = dim2[cy * cwidth + cx + 1]
	if cluster == nil then
		cluster = { portals = {}, portalConnections = {} }
		dim2[cy * cwidth + cx + 1] = cluster
	else
		-- reset data
		for i = 1, 4 do
			local p = cluster.portals[i]
			if p ~= nil then
				p:clear()
			end
		end
	end

	local cost = idToCost(pathCost)
	local wwidth, wheight = Pathfinder.wwidth, Pathfinder.wheight
	local tiles = vars().pathfinder.tiles
	local limited = vars().state.rules.limitMapArea
	-- What the last tile looked at holds, and whether that is solid: the next one mostly holds the same.
	local lastTile: number?, lastSolid = nil, false

	for direction = 0, 3 do
		local stepX, stepY = nextOffsets[direction * 2 + 1], nextOffsets[direction * 2 + 2]
		local otherX, otherY = cx + stepX, cy + stepY
		-- out of bounds, no portals in this direction
		if otherX < 0 or otherY < 0 or otherX >= cwidth or otherY >= cheight then
			continue
		end

		local other = dim2[otherX + otherY * cwidth + 1]
		local portals: IntSeq.IntSeq

		if other == nil then
			-- create new portals at direction
			portals = IntSeq.new(4)
		else
			-- share portals with the other cluster
			local opposite = (direction + 2) % 4 + 1
			-- apparently it is somehow possible for there to be none...?
			portals = other.portals[opposite] or IntSeq.new()
			other.portals[opposite] = portals

			-- clear the portals, they're being recalculated now
			portals:clear()
		end
		cluster.portals[direction + 1] = portals

		local addX, addY = moveDirs[direction * 2 + 1], moveDirs[direction * 2 + 2]
		local baseX = cx * clusterSize + offsets[direction * 2 + 1] * (clusterSize - 1)
		local baseY = cy * clusterSize + offsets[direction * 2 + 2] * (clusterSize - 1)
		local nextBaseX, nextBaseY = baseX + stepX, baseY + stepY

		local lastPortal = -1
		local prevSolid = true

		for i = 0, clusterSize - 1 do
			local x, y = baseX + addX * i, baseY + addY * i

			-- solid() of this tile, and of the one beyond if it isn't
			local isSolid = limited and solid(team, cost, x, y) or x >= wwidth or y >= wheight
			if not isSolid then
				local tile = readi32(tiles, (x + y * wwidth) * 4)
				if tile ~= lastTile then
					local amount = cost(team, tile)
					lastTile, lastSolid = tile, amount == impassable or amount >= solidCap
				end
				isSolid = lastSolid
			end
			if not isSolid then
				local nextX, nextY = nextBaseX + addX * i, nextBaseY + addY * i
				isSolid = limited and solid(team, cost, nextX, nextY) or nextX >= wwidth or nextY >= wheight
				if not isSolid then
					local tile = readi32(tiles, (nextX + nextY * wwidth) * 4)
					if tile ~= lastTile then
						local amount = cost(team, tile)
						lastTile, lastSolid = tile, amount == impassable or amount >= solidCap
					end
					isSolid = lastSolid
				end
			end

			-- scan for portals
			if isSolid then
				local previous = i - 1
				-- hit a wall, create portals between the two points
				if not prevSolid and previous >= lastPortal then
					-- portals are an inclusive range
					portals:add(pack(previous, lastPortal))
				end
				prevSolid = true
			else
				-- empty area encountered, mark the location of portal start
				if prevSolid then
					lastPortal = i
				end
				prevSolid = false
			end
		end

		-- at the end of the loop, close any un-initialized portals; this is copy pasted code
		local previous = clusterSize - 1
		if not prevSolid and previous >= lastPortal then
			-- portals are an inclusive range
			portals:add(pack(previous, lastPortal))
		end
	end

	self:updateInnerEdges(team, pathCost, cx, cy, cluster)

	return cluster
end

-- Adds an edge to the portal of a cluster it leaves from.
local function connect(cluster: Cluster, direction: number, portal: number, hi: number, lo: number)
	local connections = cluster.portalConnections[direction + 1]
	if connections == nil then
		connections = {}
		cluster.portalConnections[direction + 1] = connections
	end
	if connections[portal + 1] == nil then
		connections[portal + 1] = LongSeq.new(8)
	end
	(connections[portal + 1] :: LongSeq.LongSeq):add(hi, lo)
end

-- Reads what a cluster's tiles cost, for innerAstar, and finds what is known of clusters like it.
function ControlPathfinder.loadCluster(
	self: ControlPathfinder,
	team: number,
	cost: PathCost,
	minX: number,
	minY: number,
	maxX: number,
	maxY: number
)
	local grid = self.innerTiles
	local wwidth = Pathfinder.wwidth
	local tiles = vars().pathfinder.tiles
	local limited = vars().state.rules.limitMapArea

	-- Units that stand together ask for the same cluster, and what is built has the clusters of all teams there asked for:
	-- what the tiles hold is copied faster than each is asked what it costs. In a limited map that goes by where they are.
	local ofCost: { [number]: Known }? = nil
	local side = team
	if not limited then
		local rows, width = self.heldTiles, (maxX - minX + 1) * 4
		if maxX - minX + 1 < clusterSize or maxY - minY + 1 < clusterSize then
			-- a tile never holds this
			buffer.fill(rows, 0, 255)
		end
		for y = minY, maxY do
			buffer.copy(rows, (y - minY) * clusterSize * 4, tiles, (minX + y * wwidth) * 4, width)
		end
		local holds = buffer.tostring(rows)
		local held = self.held[holds]
		if held == nil then
			if self.heldCount >= MOST_HELD then
				table.clear(self.held)
				self.heldCount = 0
			end
			local teams = {}
			for y = minY, maxY do
				for x = minX, maxX do
					teams[teamOf(readi32(tiles, (x + y * wwidth) * 4))] = true
				end
			end
			held = { teams = teams, known = {} }
			self.held[holds] = held
			self.heldCount += 1
		end
		if not held.teams[team] then
			side = NOBODY
		end
		local found = held.known[cost]
		if found == nil then
			found = {}
			held.known[cost] = found
		end
		local known = found[side]
		if known ~= nil then
			buffer.writestring(grid, 0, known.costs)
			self.current = known
			return
		end
		ofCost = found
	end

	for i = 0, GRID_SIZE - 1 do
		writef32(grid, i * 4, impassable)
	end
	for y = minY, maxY do
		local row = GRID_FIRST + (y - minY) * GRID_WIDTH
		for x = minX, maxX do
			local pos = x + y * wwidth
			writef32(
				grid,
				(row + x - minX) * 4,
				if limited then costOf(team, cost, pos) else cost(team, readi32(tiles, pos * 4))
			)
		end
	end

	local key = buffer.tostring(grid)
	local known = self.known[key]
	if known == nil then
		if self.knownCount >= MOST_KNOWN then
			table.clear(self.known)
			self.knownCount = 0
			-- These would keep them.
			table.clear(self.held)
			self.heldCount = 0
		end
		known = { answers = {}, wirings = {}, costs = key }
		self.known[key] = known
		self.knownCount += 1
	end
	if ofCost ~= nil then
		ofCost[side] = known
	end
	self.current = known
end

-- Where a cluster's portals are, as a string.
local function portalsOf(self: ControlPathfinder, cluster: Cluster): string
	local out, at = self.portalBytes, 0
	for direction = 1, 4 do
		local portals = cluster.portals[direction]
		local size = if portals == nil then 0 else portals.size
		writeu8(out, at, size)
		at += 1
		for i = 1, size do
			local portal = (portals :: IntSeq.IntSeq).items[i]
			-- both ends are tiles of the side, 0 to 11
			writeu8(out, at, unpackX(portal) * 16 + unpackY(portal))
			at += 1
		end
	end
	return buffer.readstring(out, 0, at)
end

-- What is known of clusters like this one, which loadCluster has just read.
local function wiringOf(self: ControlPathfinder, cluster: Cluster): Wiring
	local wirings, portals = self.current.wirings, portalsOf(self, cluster)
	local wiring = wirings[portals]
	if wiring == nil then
		wiring = { portalConnections = nil, edges = {}, closest = {} }
		wirings[portals] = wiring
	end
	return wiring
end

-- innerAstar's answer without its search, or nil if there may be more than one.
--
-- Upstream's estimate of what is left, the tiles to the middle of the portal, is never more than it costs to get there, and a step
-- never takes more off it than the step costs. So its search reaches each tile that it takes by the cheapest way, and takes them
-- by their cost and their estimate together, the least first: it ends at a tile of the portal for which that is the least. If all of these
-- cost the same to get to, that is the answer. If not, it goes by which of them its heap has first. The cheapest ways from
-- one tile to all others are the same for each portal, so they are found once.
local function floodCost(
	self: ControlPathfinder,
	startX: number,
	startY: number,
	goalX: number,
	goalY: number,
	goalX1: number,
	goalY1: number,
	goalX2: number,
	goalY2: number
): number?
	local costs = self.floodCosts
	local startAt = (GRID_FIRST + startX + startY * GRID_WIDTH) * 4
	if self.floodStart ~= startAt or self.floodOf ~= self.current then
		self.floodStart, self.floodOf = startAt, self.current
		local grid, queue = self.innerTiles, self.floodQueue
		buffer.fill(costs, 0, NO_COST_BYTE)
		writef32(costs, startAt, 0)
		queue[1] = startAt
		local first, last = 1, 1
		while first <= last do
			-- The offsets of the tiles, not their numbers.
			local tile = queue[first]
			first += 1
			local cost = readf32(costs, tile)
			-- No tile costs less than 1.
			local near = cost + 1
			local next_: number, old: number
			next_ = tile + 4
			old = readf32(costs, next_)
			if old > near then
				local add = readf32(grid, next_)
				if add >= 0 and old > cost + add then
					writef32(costs, next_, cost + add)
					last += 1
					queue[last] = next_
				end
			end
			next_ = tile + GRID_ROW
			old = readf32(costs, next_)
			if old > near then
				local add = readf32(grid, next_)
				if add >= 0 and old > cost + add then
					writef32(costs, next_, cost + add)
					last += 1
					queue[last] = next_
				end
			end
			next_ = tile - 4
			old = readf32(costs, next_)
			if old > near then
				local add = readf32(grid, next_)
				if add >= 0 and old > cost + add then
					writef32(costs, next_, cost + add)
					last += 1
					queue[last] = next_
				end
			end
			next_ = tile - GRID_ROW
			old = readf32(costs, next_)
			if old > near then
				local add = readf32(grid, next_)
				if add >= 0 and old > cost + add then
					writef32(costs, next_, cost + add)
					last += 1
					queue[last] = next_
				end
			end
		end
	end

	local least, answer, one = FLOAT_MAX, -1, true
	for y = math.min(goalY1, goalY2), math.max(goalY1, goalY2) do
		for x = math.min(goalX1, goalX2), math.max(goalX1, goalX2) do
			local cost = readf32(costs, (GRID_FIRST + x + y * GRID_WIDTH) * 4)
			if cost < 1e38 then
				local weight = cost + math.abs(x - goalX) + math.abs(y - goalY)
				if weight < least then
					least, answer, one = weight, cost, true
				elseif weight == least and cost ~= answer then
					one = false
				end
			end
		end
	end
	return if one and (answer == -1 or least < EXACT) then answer else nil
end

-- innerAstar's answer, which is kept: it comes of nothing but the costs of the cluster that loadCluster read, and where in
-- the cluster these are.
function ControlPathfinder.innerCost(
	self: ControlPathfinder,
	minX: number,
	minY: number,
	startPos: number,
	goalPos: number,
	goalX1: number,
	goalY1: number,
	goalX2: number,
	goalY2: number
): number
	local wwidth = Pathfinder.wwidth
	local startX, startY = imod(startPos, wwidth) - minX, idiv(startPos, wwidth) - minY
	if startX < -1 or startY < -1 or startX > clusterSize or startY > clusterSize then
		return -1
	end
	-- the start is in the cluster or beside it, and the rest are tiles of it
	local key = (startX + 1) + (startY + 1) * GRID_WIDTH
	key = key * CLUSTER_TILES + goalPos % wwidth - minX + (goalPos // wwidth - minY) * clusterSize
	key = key * CLUSTER_TILES + goalX1 - minX + (goalY1 - minY) * clusterSize
	key = key * CLUSTER_TILES + goalX2 - minX + (goalY2 - minY) * clusterSize

	local answers = self.current.answers
	local answer = answers[key]
	if answer == nil then
		answer = floodCost(
			self,
			startX,
			startY,
			goalPos % wwidth - minX,
			goalPos // wwidth - minY,
			goalX1 - minX,
			goalY1 - minY,
			goalX2 - minX,
			goalY2 - minY
		) or self:innerAstar(minX, minY, startPos, goalPos, goalX1, goalY1, goalX2, goalY2)
		answers[key] = answer
	end
	return answer
end

function ControlPathfinder.updateInnerEdges(
	self: ControlPathfinder,
	team: number,
	pathCost: number,
	cx: number,
	cy: number,
	cluster: Cluster
)
	local cost = idToCost(pathCost)
	local wwidth = Pathfinder.wwidth
	local minX, minY = cx * clusterSize, cy * clusterSize
	local maxX = math.min(minX + clusterSize - 1, wwidth - 1)
	local maxY = math.min(minY + clusterSize - 1, Pathfinder.wheight - 1)
	local usedEdges = self.usedEdges

	usedEdges:clear()

	-- clear all connections, since portals changed, they need to be recomputed.
	cluster.edges = nil
	self.clusterCount += 1
	self.steps += CLUSTER_STEPS

	self:loadCluster(team, cost, minX, minY, maxX, maxY)

	local wiring = wiringOf(self, cluster)
	cluster.wiring = wiring
	if wiring.portalConnections ~= nil then
		cluster.portalConnections = wiring.portalConnections
		return
	end
	cluster.portalConnections = {}
	wiring.portalConnections = cluster.portalConnections

	for direction = 0, 3 do
		local portals = cluster.portals[direction + 1]
		if portals == nil then
			continue
		end

		local addX, addY = moveDirs[direction * 2 + 1], moveDirs[direction * 2 + 2]

		for i = 0, portals.size - 1 do
			usedEdges:add(pack(direction, i))

			local portal = portals.items[i + 1]
			local average = (unpackX(portal) + unpackY(portal)) // 2
			local x = addX * average + minX + offsets[direction * 2 + 1] * (clusterSize - 1)
			local y = addY * average + minY + offsets[direction * 2 + 2] * (clusterSize - 1)

			for otherDir = 0, 3 do
				local otherPortals = cluster.portals[otherDir + 1]
				if otherPortals == nil then
					continue
				end

				local moveX, moveY = moveDirs[otherDir * 2 + 1], moveDirs[otherDir * 2 + 2]
				local ox = minX + offsets[otherDir * 2 + 1] * (clusterSize - 1)
				local oy = minY + offsets[otherDir * 2 + 2] * (clusterSize - 1)

				for j = 0, otherPortals.size - 1 do
					if usedEdges:contains(pack(otherDir, j)) then
						continue
					end

					local other = otherPortals.items[j + 1]
					local otherFrom, otherTo = unpackX(other), unpackY(other)
					local otherAverage = (otherFrom + otherTo) // 2
					local otherX, otherY = moveX * otherAverage + ox, moveY * otherAverage + oy

					-- duplicate portal; should never happen.
					if x == otherX and y == otherY then
						continue
					end

					local connectionCost = self:innerCost(
						minX,
						minY,
						x + y * wwidth,
						otherX + otherY * wwidth,
						moveX * otherFrom + ox,
						moveY * otherFrom + oy,
						moveX * otherTo + ox,
						moveY * otherTo + oy
					)

					if connectionCost ~= -1 then
						-- TODO: can there be duplicate edges??
						connect(cluster, direction, i, IntraEdge.get(otherDir, j, connectionCost))
						connect(cluster, otherDir, j, IntraEdge.get(direction, i, connectionCost))
					end
				end
			end
		end
	end
end

-- Returns -1 if no path was found. The cost of the way inside a cluster from one tile to a portal, whose rectangle is
-- the goal.
function ControlPathfinder.innerAstar(
	self: ControlPathfinder,
	minX: number,
	minY: number,
	startPos: number,
	goalPos: number,
	goalX1: number,
	goalY1: number,
	goalX2: number,
	goalY2: number
): number
	local wwidth = Pathfinder.wwidth
	local startX, startY = imod(startPos, wwidth) - minX, idiv(startPos, wwidth) - minY
	-- A unit off the map starts outside the cluster: beside it at the least, or no tile of it is a step away.
	if startX < -1 or startY < -1 or startX > clusterSize or startY > clusterSize then
		return -1
	end
	local goalX, goalY = imod(goalPos, wwidth) - minX, idiv(goalPos, wwidth) - minY

	if goalX2 < goalX1 then
		goalX1, goalX2 = goalX2, goalX1
	end

	if goalY2 < goalY1 then
		goalY1, goalY2 = goalY2, goalY1
	end
	goalX1 -= minX
	goalX2 -= minX
	goalY1 -= minY
	goalY2 -= minY

	local grid, costs = self.innerTiles, self.innerCosts
	-- By offsets, as clusterAstar's.
	local queue: buffer = self.innerQueue
	local capacity = buffer.len(queue)

	buffer.fill(costs, 0, NO_COST_BYTE)

	local first = GRID_FIRST + startX + startY * GRID_WIDTH
	writef32(costs, first * 4, 0)
	writef64(queue, 0, first)
	local size = 8

	while size > 0 do
		-- frontier.poll()
		local current = readf64(queue, 0) % INNER_TILES
		size -= 8
		if size ~= 0 then
			local x = readf64(queue, size)
			local k, child = 0, 8 -- assume left child is least
			while child < size do
				local childKey = readf64(queue, child)
				if child + 8 < size then
					local right = readf64(queue, child + 8)
					if childKey - right >= INNER_TILES then
						child += 8
						childKey = right
					end
				end
				if x - childKey < INNER_TILES then
					break
				end
				writef64(queue, k, childKey)
				k = child
				child = k * 2 + 8
			end
			writef64(queue, k, x)
		end

		local cx, cy = current % GRID_WIDTH - 1, current // GRID_WIDTH - 2
		local currentCost = readf32(costs, current * 4)

		-- found the goal (it's in the portal rectangle, and so is goalPos)
		if cx >= goalX1 and cy >= goalY1 and cx <= goalX2 and cy <= goalY2 then
			return currentCost
		end

		for d = 1, 7, 2 do
			local stepX, stepY = nextOffsets[d], nextOffsets[d + 1]
			local next_ = current + stepX + stepY * GRID_WIDTH

			-- currently flat cost
			local add = readf32(grid, next_ * 4)
			if add < 0 then
				continue
			end

			local newCost = currentCost + add
			if newCost > EXACT then
				writef32(scratch, 0, newCost)
				newCost = readf32(scratch, 0)
			end

			if newCost < readf32(costs, next_ * 4) then
				writef32(costs, next_ * 4, newCost)
				-- distance heuristic: manhattan
				local weight = newCost + (math.abs(cx + stepX - goalX) + math.abs(cy + stepY - goalY))
				if weight > EXACT then
					writef32(scratch, 0, weight)
					weight = readf32(scratch, 0)
				end

				-- frontier.add()
				if size >= capacity then
					capacity *= 2
					local more = buffer.create(capacity)
					buffer.copy(more, 0, queue)
					queue = more
					self.innerQueue = queue
				end
				local x = weight * INNER_UNIT + next_
				local k = size
				size += 8
				while k > 0 do
					local parent = (k - 8) // 16 * 8
					local parentKey = readf64(queue, parent)
					if parentKey - x < INNER_TILES then
						break
					end
					writef64(queue, k, parentKey)
					k = parent
				end
				writef64(queue, k, x)
			end
		end
	end

	return -1
end

function ControlPathfinder.makeNodeIndex(
	self: ControlPathfinder,
	cx: number,
	cy: number,
	dir: number,
	portal: number
): number
	-- to make sure there's only one way to refer to each node, the direction must be 0 or 1 (referring to portals on the
	-- top or right edge)

	-- direction can only be 2 if cluster X is 0 (left edge of map)
	if dir == 2 and cx ~= 0 then
		dir = 0
		cx -= 1
	end

	-- direction can only be 3 if cluster Y is 0 (bottom edge of map)
	if dir == 3 and cy ~= 0 then
		dir = 1
		cy -= 1
	end

	return NodeIndex.get(cx + cy * self.cwidth, dir, portal)
end

-- uses A* to find the closest node index to specified coordinates
-- this node is used in cluster A*
-- Returns the greatest int if no node is found.
function ControlPathfinder.findClosestNode(
	self: ControlPathfinder,
	team: number,
	pathCost: number,
	tileX: number,
	tileY: number
): number
	local cx, cy = idiv(tileX, clusterSize), idiv(tileY, clusterSize)

	if cx < 0 or cy < 0 or cx >= self.cwidth or cy >= self.cheight then
		return INT_MAX
	end

	local wwidth = Pathfinder.wwidth
	local cost = idToCost(pathCost)
	local cluster = self:getCreateCluster(team, pathCost, cx, cy)
	local minX, minY = cx * clusterSize, cy * clusterSize
	local maxX = math.min(minX + clusterSize - 1, wwidth - 1)
	local maxY = math.min(minY + clusterSize - 1, Pathfinder.wheight - 1)

	local bestPortalPair = INT_MAX
	local bestCost = FLOAT_MAX

	self:loadCluster(team, cost, minX, minY, maxX, maxY)

	-- The portals can be others than its edges were made for: a neighbor finds those it shares again.
	local closest, tileIn = wiringOf(self, cluster).closest, tileX - minX + (tileY - minY) * clusterSize
	local known = closest[tileIn]
	if known == INT_MAX then
		return INT_MAX
	elseif known ~= nil then
		return self:makeNodeIndex(cx, cy, unpackX(known), unpackY(known))
	end

	-- A* to every node, find the best one (I know there's a better algorithm for this, probably dijkstra)
	for dir = 0, 3 do
		local portals = cluster.portals[dir + 1]
		if portals == nil then
			continue
		end

		local moveX, moveY = moveDirs[dir * 2 + 1], moveDirs[dir * 2 + 2]
		local ox = minX + offsets[dir * 2 + 1] * (clusterSize - 1)
		local oy = minY + offsets[dir * 2 + 2] * (clusterSize - 1)

		for j = 0, portals.size - 1 do
			local other = portals.items[j + 1]
			local otherFrom, otherTo = unpackX(other), unpackY(other)
			local otherAverage = (otherFrom + otherTo) // 2
			local otherX, otherY = moveX * otherAverage + ox, moveY * otherAverage + oy

			local connectionCost = self:innerCost(
				minX,
				minY,
				tileX + tileY * wwidth,
				otherX + otherY * wwidth,
				moveX * otherFrom + ox,
				moveY * otherFrom + oy,
				moveX * otherTo + ox,
				moveY * otherTo + oy
			)

			-- better cost found, update and return
			if connectionCost ~= -1 and connectionCost < bestCost then
				bestPortalPair = pack(dir, j)
				bestCost = connectionCost
			end
		end
	end

	closest[tileIn] = bestPortalPair

	if bestPortalPair ~= INT_MAX then
		return self:makeNodeIndex(cx, cy, unpackX(bestPortalPair), unpackY(bestPortalPair))
	end

	return INT_MAX
end

-- Where a node is, in tiles.
local function nodePosition(
	self: ControlPathfinder,
	owner: Cluster,
	cluster: number,
	dir: number,
	portal: number
): (number, number)
	local portals = owner.portals[dir + 1] :: IntSeq.IntSeq
	local range = portals.items[portal + 1]
	-- Point2.unpack: x is the high half. Both are a tile's place on a side, so neither is negative.
	local average = (range // 65536 + range % 65536) / 2
	local d = dir * 2
	return moveDirs[d + 1] * average
		+ (cluster % self.cwidth) * clusterSize
		+ offsets[d + 1] * (clusterSize - 1)
		+ nextOffsets[d + 1] / 2,
		moveDirs[d + 2] * average
			+ (cluster // self.cwidth) * clusterSize
			+ offsets[d + 2] * (clusterSize - 1)
			+ nextOffsets[d + 2] / 2
end

-- A cluster's edges by the portal they leave from: for each (dir * NODE_PORTALS + portal) where its edges start, and at
-- the next one where they end, then the edges in portalConnections' order: the slot an edge leads to, and its cost.
local function compileEdges(cluster: Cluster, cx: number, cy: number, cwidth: number): buffer
	local wiring = cluster.wiring
	local compiled = if wiring == nil then nil else wiring.edges[cx + cy * cwidth]
	if compiled ~= nil then
		cluster.edges = compiled
		return compiled
	end

	local count = 0
	for dir = 1, 4 do
		local connections = cluster.portalConnections[dir]
		if connections ~= nil then
			for portal = 1, NODE_PORTALS do
				local edges = connections[portal]
				count += if edges == nil then 0 else edges.size
			end
		end
	end

	local at = (NODE_SLOTS + 1) * 4
	local out = buffer.create(at + count * 8)
	for dir = 0, 3 do
		local connections = cluster.portalConnections[dir + 1]
		for portal = 0, NODE_PORTALS - 1 do
			writei32(out, (dir * NODE_PORTALS + portal) * 4, at)
			local edges = if connections == nil then nil else connections[portal + 1]
			if edges == nil then
				continue
			end
			for i = 0, edges.size - 1 do
				local hi, lo = edges:get(i)
				-- makeNodeIndex(): a portal on the left or the bottom is the neighbor's on the right or the top.
				local nextDir, nextCx, nextCy = IntraEdge.dir(hi, lo), cx, cy
				if nextDir == 2 and cx ~= 0 then
					nextDir = 0
					nextCx -= 1
				elseif nextDir == 3 and cy ~= 0 then
					nextDir = 1
					nextCy -= 1
				end
				local slot = (nextCx + nextCy * cwidth) * NODE_SLOTS + nextDir * NODE_PORTALS + IntraEdge.portal(hi, lo)
				writei32(out, at, slot)
				writef32(out, at + 4, IntraEdge.cost(hi, lo))
				at += 8
			end
		end
	end
	writei32(out, NODE_SLOTS * 4, at)
	cluster.edges = out
	if wiring ~= nil then
		wiring.edges[cx + cy * cwidth] = out
	end
	return out
end

-- The nodes from one to another, in request.resultPath, or nil if there is no way.
function ControlPathfinder.clusterAstar(
	self: ControlPathfinder,
	request: PathRequest,
	pathCost: number,
	startNodeIndex: number,
	endNodeIndex: number
): IntSeq.IntSeq?
	local result = request.resultPath

	if startNodeIndex == endNodeIndex then
		result:clear()
		result:add(startNodeIndex)
		return result
	end

	local team = request.team
	local cwidth, cheight = self.cwidth, self.cheight

	local nodeCosts, nodeFrom, nodeDone, nodeLeft = self.nodeCosts, self.nodeFrom, self.nodeDone, self.nodeLeft
	-- The heap by offsets, of which the first is 0: that of a number's first child is twice its own and 8.
	local heap: buffer = self.heap
	local capacity = buffer.len(heap)
	local startCluster = NodeIndex.cluster(startNodeIndex)
	-- invalid cluster index: findClosestNode found no node, since nothing leads out of the cluster the unit is in
	if startCluster >= cwidth * cheight then
		return nil
	end
	local startSlot = slotOf(startNodeIndex)
	local goalCluster, goalDir = NodeIndex.cluster(endNodeIndex), NodeIndex.dir(endNodeIndex)
	local goalPortal = NodeIndex.portal(endNodeIndex)
	local goalSlot = slotOf(endNodeIndex)

	buffer.fill(nodeCosts, 0, NO_COST_BYTE)
	buffer.fill(nodeDone, 0, 0)
	buffer.fill(nodeLeft, 0, NO_COST_BYTE)

	-- The clusters by index. The start's is made if it is the first of this team and cost: its table comes with it.
	self:getCreateClusterAt(team, pathCost, startCluster)
	local clusters: { Cluster } = (self.clusters[team + 1] :: any)[pathCost + 1]

	-- Where the goal is, in tiles, once goalKnown. Making a cluster finds the portals it shares with its neighbors again,
	-- so then this and nodeLeft are asked anew.
	local goalKnown = false
	local goalX, goalY = 0, 0

	writei32(nodeFrom, startSlot * 4, startSlot)
	writef32(nodeCosts, startSlot * 4, 0)
	writef64(heap, 0, startSlot)
	local size = 8

	local foundEnd = false

	while size > 0 do
		-- frontier.poll()
		local current = readf64(heap, 0) % HEAP_SLOTS
		size -= 8
		if size ~= 0 then
			local x = readf64(heap, size)
			local k, child = 0, 8 -- assume left child is least
			while child < size do
				local childKey = readf64(heap, child)
				if child + 8 < size then
					local right = readf64(heap, child + 8)
					if childKey - right >= HEAP_SLOTS then
						child += 8
						childKey = right
					end
				end
				if x - childKey < HEAP_SLOTS then
					break
				end
				writef64(heap, k, childKey)
				k = child
				child = k * 2 + 8
			end
			writef64(heap, k, x)
		end

		if current == goalSlot then
			foundEnd = true
			break
		end

		-- A node is in the frontier once for each way to it that was the best so far. Following its edges again at the same
		-- cost finds nothing better.
		if readu8(nodeDone, current) == 1 then
			continue
		end
		writeu8(nodeDone, current, 1)

		self.steps += 1
		rest(self)

		local cluster = current // NODE_SLOTS
		local dir, portal = current // NODE_PORTALS % 4, current % NODE_PORTALS
		local cx, cy = cluster % cwidth, cluster // cwidth

		local currentCost = readf32(nodeCosts, current * 4)

		-- The edges for the cluster the node is 'in', then those that this node 'faces' from the other side.
		for side = 0, 1 do
			if side == 1 then
				cx += nextOffsets[dir * 2 + 1]
				cy += nextOffsets[dir * 2 + 2]
				if cx < 0 or cy < 0 or cx >= cwidth or cy >= cheight then
					break
				end
				cluster = cx + cy * cwidth
				dir = (dir + 2) % 4
			end

			local clust = clusters[cluster + 1]
			if clust == nil then
				clust = self:updateCluster(team, pathCost, cx, cy)
				goalKnown = false
				buffer.fill(nodeLeft, 0, NO_COST_BYTE)
			end
			local edges = clust.edges or compileEdges(clust, cx, cy, cwidth)

			-- checkEdges()
			local at = (dir * NODE_PORTALS + portal) * 4
			for edge = readi32(edges, at), readi32(edges, at + 4) - 8, 8 do
				local next_ = readi32(edges, edge)
				local newCost = currentCost + readf32(edges, edge + 4)
				local oldCost = readf32(nodeCosts, next_ * 4)
				-- Rounding a sum doesn't bring it below a float that it is no less than: most edges end here.
				if newCost >= oldCost then
					continue
				end
				if newCost > HALVES_EXACT then
					writef32(scratch, 0, newCost)
					newCost = readf32(scratch, 0)
					if newCost >= oldCost then
						continue
					end
				end
				writef32(nodeCosts, next_ * 4, newCost)
				writei32(nodeFrom, next_ * 4, current)
				writeu8(nodeDone, next_, 0)

				-- distance heuristic: manhattan. Every number here is a multiple of a half, so no float rounds.
				local left = readf32(nodeLeft, next_ * 4)
				if left > 1e38 then
					local nextCluster = next_ // NODE_SLOTS
					local owner = clusters[nextCluster + 1]
					if owner == nil then
						owner = self:updateCluster(team, pathCost, nextCluster % cwidth, nextCluster // cwidth)
						goalKnown = false
						buffer.fill(nodeLeft, 0, NO_COST_BYTE)
					end
					if not goalKnown then
						if clusters[goalCluster + 1] == nil then
							self:updateCluster(team, pathCost, goalCluster % cwidth, goalCluster // cwidth)
							buffer.fill(nodeLeft, 0, NO_COST_BYTE)
						end
						goalX, goalY = nodePosition(self, clusters[goalCluster + 1], goalCluster, goalDir, goalPortal)
						goalKnown = true
					end
					local nextDir, nextPortal = next_ // NODE_PORTALS % 4, next_ % NODE_PORTALS
					local nodeX, nodeY = nodePosition(self, owner, nextCluster, nextDir, nextPortal)
					left = math.abs(nodeX - goalX) + math.abs(nodeY - goalY)
					writef32(nodeLeft, next_ * 4, left)
				end
				local weight = newCost + left
				if weight > HALVES_EXACT then
					writef32(scratch, 0, weight)
					weight = math.min(readf32(scratch, 0), MOST_WEIGHT)
				end

				-- frontier.add()
				if size >= capacity then
					capacity *= 2
					local more = buffer.create(capacity)
					buffer.copy(more, 0, heap)
					heap = more
					self.heap = heap
				end
				local x = weight * HEAP_UNIT + next_
				local k = size
				size += 8
				while k > 0 do
					local parent = (k - 8) // 16 * 8
					local parentKey = readf64(heap, parent)
					if parentKey - x < HEAP_SLOTS then
						break
					end
					writef64(heap, k, parentKey)
					k = parent
				end
				writef64(heap, k, x)
			end
		end
	end

	if foundEnd then
		result:clear()

		local cur = goalSlot
		while cur ~= startSlot do
			result:add(NodeIndex.get(cur // NODE_SLOTS, cur // NODE_PORTALS % 4, cur % NODE_PORTALS))
			cur = readi32(nodeFrom, cur * 4)
		end

		result:reverse()

		return result
	end
	return nil
end

-- Takes at most stepsToRun tiles off a field's frontier (any number if it is negative).
local function updateFields(self: ControlPathfinder, cache: FieldCache, stepsToRun: number)
	local frontier, fields = cache.frontier, cache.fields
	if frontier.size == 0 then
		return
	end

	-- The frontier's own fields, with addFirst and removeLast in place: a tile takes one of each.
	local values, size, head, tail = frontier.values, frontier.size, frontier.head, frontier.tail
	local capacity = #values
	local goalPos, pcost, team = cache.goalPos, cache.cost, cache.team
	local wwidth, wheight, cwidth = Pathfinder.wwidth, Pathfinder.wheight, self.cwidth
	local tiles = vars().pathfinder.tiles

	local steps = 0
	-- What the last tile looked at holds, and its cost: the next one mostly holds the same.
	local lastTile: number? = nil
	local otherCost = 0
	-- The cluster of the last tile taken off the frontier, and its weights.
	local lastIndex = -1
	local curWeights: buffer? = nil

	-- actually do the flow field part
	while size > 0 do
		-- Upstream checks its clock every 200 tiles, after them.
		if stepsToRun >= 0 and steps >= stepsToRun then
			break
		end
		steps += 1

		tail = (if tail == 0 then capacity else tail) - 1
		local tile = values[tail + 1]
		values[tail + 1] = 0
		size -= 1
		local baseX, baseY = tile % wwidth, tile // wwidth
		local inX, inY = baseX % clusterSize, baseY % clusterSize
		local curWeightIndex = (baseX // clusterSize) + (baseY // clusterSize) * cwidth

		-- TODO: how can this be null??? serious problem!
		if curWeightIndex ~= lastIndex then
			curWeights = fields:get(curWeightIndex)
			lastIndex = curWeightIndex
		end
		if curWeights == nil then
			continue
		end

		local curAt = (inX + inY * clusterSize) * 4
		local cost = readi32(curWeights, curAt)

		if cost ~= impassable then
			-- No tile costs less than 1, so one that was reached at this cost or less isn't asked what it costs: that is most
			-- of them. Where a sum could be past an int, all are asked.
			local near = if cost < FAR_FROM_INT_MAX then cost + 1 else -INT_MAX
			for d = 0, 3 do
				-- nextOffsets' order: right, up, left, down
				local newPos: number, at: number
				local weights: buffer? = curWeights
				if d == 0 then
					newPos, at = tile + 1, curAt + 4
					if inX == clusterSize - 1 or baseX + 1 >= wwidth then
						if baseX + 1 >= wwidth then
							continue
						end
						weights = fields:get(curWeightIndex + 1)
						at -= CLUSTER_ROW
					end
				elseif d == 1 then
					newPos, at = tile + wwidth, curAt + CLUSTER_ROW
					if inY == clusterSize - 1 or baseY + 1 >= wheight then
						if baseY + 1 >= wheight then
							continue
						end
						weights = fields:get(curWeightIndex + cwidth)
						at -= CLUSTER_TILES * 4
					end
				elseif d == 2 then
					newPos, at = tile - 1, curAt - 4
					if inX == 0 then
						if baseX == 0 then
							continue
						end
						weights = fields:get(curWeightIndex - 1)
						at += CLUSTER_ROW
					end
				else
					newPos, at = tile - wwidth, curAt - CLUSTER_ROW
					if inY == 0 then
						if baseY == 0 then
							continue
						end
						weights = fields:get(curWeightIndex - cwidth)
						at += CLUSTER_TILES * 4
					end
				end

				-- out of bounds; not allowed to move this way because no weights were registered here
				if weights == nil then
					continue
				end

				local oldCost = readi32(weights, at)
				if oldCost ~= 0 and oldCost <= near then
					continue
				end

				-- can't move back to the goal
				if newPos == goalPos then
					continue
				end

				local other = readi32(tiles, newPos * 4)
				if other ~= lastTile then
					otherCost = pcost(team, other)
					lastTile = other
				end
				if otherCost == impassable then
					continue
				end

				local newCost = cost + otherCost
				if newCost > INT_MAX then
					newCost = int32(newCost)
				end

				-- a cost of 0 means uninitialized, OR it means we're at the goal position, but that's handled above
				if oldCost == 0 or oldCost > newCost then
					if size == capacity then
						frontier.size, frontier.head, frontier.tail = size, head, tail
						frontier:resize(capacity * 2)
						values, head, tail = frontier.values, frontier.head, frontier.tail
						capacity = #values
					end
					head = (if head == 0 then capacity else head) - 1
					values[head + 1] = newPos
					size += 1
					writei32(weights, at, newCost)
				end
			end
		end
	end
	frontier.size, frontier.head, frontier.tail = size, head, tail
end

-- Lets a field into one more cluster, if it isn't yet: addFlowCluster(cache, cx, cy, addingFrontier).
local function addFlowCluster(
	self: ControlPathfinder,
	cache: FieldCache,
	cx: number,
	cy: number,
	addingFrontier: boolean
)
	-- out of bounds
	if cx < 0 or cy < 0 or cx >= self.cwidth or cy >= self.cheight then
		return
	end

	local fields = cache.fields
	local key = cx + cy * self.cwidth

	if fields:containsKey(key) then
		return
	end
	fields:put(key, buffer.create(clusterSize * clusterSize * 4))

	if not addingFrontier then
		return
	end
	for dir = 0, 3 do
		local ox, oy = cx + nextOffsets[dir * 2 + 1], cy + nextOffsets[dir * 2 + 2]

		if ox < 0 or oy < 0 or ox >= self.cwidth or oy >= self.cheight then
			continue
		end

		local otherField = fields:get(ox + oy * self.cwidth)

		if otherField == nil then
			continue
		end

		local relOffset = (dir + 2) % 4
		local movex, movey = moveDirs[relOffset * 2 + 1], moveDirs[relOffset * 2 + 2]
		local otherx1 = offsets[relOffset * 2 + 1] * (clusterSize - 1)
		local othery1 = offsets[relOffset * 2 + 2] * (clusterSize - 1)

		-- scan the edge of the cluster
		for i = 0, clusterSize - 1 do
			local x, y = otherx1 + movex * i, othery1 + movey * i

			-- check to make sure it's not 0 (uninitialized flowfield data)
			if readi32(otherField, (x + y * clusterSize) * 4) > 0 then
				local worldX, worldY = x + ox * clusterSize, y + oy * clusterSize

				-- add the world-relative position to the frontier, so it recalculates
				cache.frontier:addFirst(worldX + worldY * Pathfinder.wwidth)

				if ControlPathfinder.showDebug then
					Fx.placeBlock:at(worldX * tilesize, worldY * tilesize, 1)
				end
			end
		end
	end
end

-- clusterAstar, once for all the units that a pass sends from one node to another: an order to a group asks for the same
-- way many times. What a search gave stands until a cluster is calculated.
local function repeatedSearch(
	self: ControlPathfinder,
	request: PathRequest,
	costId: number,
	node: number,
	dest: number
): IntSeq.IntSeq?
	local searches = self.passSearches
	if self.passClusters ~= self.clusterCount then
		table.clear(searches)
		self.passClusters = self.clusterCount
	end

	-- A slot is less than 2^20 on any map upstream takes, a cost id less than 4 and a team less than 2^8: under 2^50.
	-- No node at all (INT_MAX) is a slot past those, with no way to anywhere.
	local key = ((slotOf(node) * 1048576 + slotOf(dest)) * 4 + costId) * 256 + request.team
	local known = searches[key]
	if known == nil then
		local path = self:clusterAstar(request, costId, node, dest)
		-- If the search made a cluster, it could go another way now: the next request clears this.
		searches[key] = if path == nil then false else table.move(path.items, 1, path.size, 1, {})
		return path
	elseif known == false then
		return nil
	end

	local result = request.resultPath
	result:clear()
	for _, item in known :: { number } do
		result:add(item)
	end
	return result
end

local function initializePathRequest(
	self: ControlPathfinder,
	request: PathRequest,
	team: number,
	costId: number,
	unitX: number,
	unitY: number,
	goalX: number,
	goalY: number
)
	local pcost = idToCost(costId)

	local goalPos = goalX + goalY * Pathfinder.wwidth

	local node = self:findClosestNode(team, costId, unitX, unitY)
	local dest = self:findClosestNode(team, costId, goalX, goalY)

	if dest == INT_MAX then
		request.notFound = true
		request.oldCache = nil
		-- no node found (TODO: invalid state??)
		return
	end

	local nodePath = repeatedSearch(self, request, costId, node, dest)

	-- no result found, bail out.
	if nodePath == nil then
		request.notFound = true
		-- stop following the old path, it's not relevant now, it's just not possible to reach the destination anymore
		request.oldCache = nil
		return
	end

	local keyHi, keyLo = FieldIndex.get(goalPos, costId, team)
	local cache: FieldCache = self.fields:get(keyHi, keyLo) :: any
	-- if true, extra values are added on the sides of existing field cells that face new cells.
	local addingFrontier = true

	-- create the cache if it doesn't exist, and initialize it
	if (cache :: any) == nil then
		cache = FieldCache.new(pcost, costId, team, goalPos)
		self.fields:put(cache.mapKeyHi, cache.mapKeyLo, cache)
		-- register field in main thread for iteration
		self.fieldList:add(cache)
		cache.frontier:addFirst(goalPos)
		addingFrontier = false -- when it's a new field, there is no need to add to the frontier to merge the flowfield
	end

	addFlowCluster(self, cache, idiv(unitX, clusterSize), idiv(unitY, clusterSize), addingFrontier)

	for i = -1, nodePath.size - 1 do
		local current = if i == -1 then node else nodePath.items[i + 1]
		local cluster, dir = NodeIndex.cluster(current), NodeIndex.dir(current)
		local cx, cy = cluster % self.cwidth, cluster // self.cwidth

		addFlowCluster(self, cache, cx, cy, addingFrontier)

		-- store directional/flipped version of cluster (out of bounds adds none)
		addFlowCluster(self, cache, cx + nextOffsets[dir * 2 + 1], cy + nextOffsets[dir * 2 + 2], addingFrontier)
	end
end

local function recalculatePath(self: ControlPathfinder, request: PathRequest)
	-- the unit stopped using this request after it was queued
	if request.invalidated then
		return
	end

	self.steps += REQUEST_STEPS
	rest(self)
	-- while this rested
	if request.invalidated then
		return
	end

	local wwidth = Pathfinder.wwidth
	initializePathRequest(
		self,
		request,
		request.team,
		request.costId,
		request.unit:tileX(),
		request.unit:tileY(),
		imod(request.destination, wwidth),
		idiv(request.destination, wwidth)
	)
end

local function getCost(self: ControlPathfinder, cache: FieldCache, x: number, y: number, requeue: boolean): number
	local field = cache.fields:get(x // clusterSize + (y // clusterSize) * self.cwidth)
	if field == nil then
		if not requeue then
			return 0
		end
		-- request a new flow cluster if one wasn't found; this may be a spammed a bit, but the function will return early
		-- once it's created the first time
		self.queue:post(function()
			addFlowCluster(self, cache, x // clusterSize, y // clusterSize, true)
		end)
		return 0
	end
	return readi32(field, ((x % clusterSize) + (y % clusterSize) * clusterSize) * 4)
end

function ControlPathfinder.isNearObstacle(unit: any, x1: number, y1: number, x2: number, y2: number): boolean
	return raycast(unit.team.id, unit.type.pathCost, x1, y1, x2, y2)
end

-- The deprecated getPathPosition(unit, destination, [mainDestination,] out, noResultFound).
function ControlPathfinder.getPathPositionOut(
	self: ControlPathfinder,
	unit: any,
	destination: Vec2.Vec2,
	mainDestination: Vec2.Vec2?,
	out: Vec2.Vec2,
	noResultFound: { boolean }?
): boolean
	local result = (self :: any):getPathPosition(unit, destination, mainDestination)
	out:set(result.dest)
	if noResultFound ~= nil then
		noResultFound[1] = result.unreachable
	end
	return result.move
end

local hitboxRect = Rect.new()
local NEAR2 = (tilesize * 2.5) ^ 2

-- initialCost and tileRectSize, which only raycastRect asks. Upstream has them for each call, though a unit mostly keeps to what it
-- found last.
local function rayOf(unit: any, team: number, cost: PathCost, tileOn: any): (number, number)
	local initialCost = if tileOn == nil then 0 else cost(team, packedTile(tileOn:array()))
	unit:hitboxTile(hitboxRect)
	-- tile rect size has tile size factored in, since the ray cannot have thickness
	return initialCost, f32(tilesize + hitboxRect.height)
end

-- Where a unit should head for now to get to destination. mainDestination, by default the same, is what the path leads
-- to: units in a group share it, and their paths with it.
function ControlPathfinder.getPathPosition(
	self: ControlPathfinder,
	unit: any,
	destination: Vec2.Vec2,
	mainDestination_: Vec2.Vec2?
): PathfindResult
	local mainDestination = mainDestination_ or destination
	pathResult.unreachable = false
	pathResult.move = false
	pathResult.next = nil
	pathResult.dest:setZero()

	local Vars = vars()
	local world, state = Vars.world, Vars.state
	local wwidth = Pathfinder.wwidth

	local costId = unit.type.pathCostId
	local team = unit.team.id

	-- One that could go straight on, and is on the same tile with the same place to go: none of the below changes that. It has no request.
	local ray = self.rays[unit]
	if ray ~= nil and self.raysChanged == Vars.pathfinder.changed and not state.rules.limitMapArea then
		local x, y, toX, toY = unit.x, unit.y, destination.x, destination.y
		local toTile = world.toTile
		local from = toTile(x) + toTile(y) * world.tiles.width
		local dx, dy = f32(toX - x), f32(toY - y)
		if
			ray == (from + (toTile(toX) + toTile(toY) * wwidth) * 1048576) * 2048 + team * 8 + costId
			-- unit.within(destination, tilesize * 2.5f)
			and not (f32(f32(dx * dx) + f32(dy * dy)) < NEAR2)
		then
			pathResult.dest.x, pathResult.dest.y = toX, toY
			pathResult.move = true
			return pathResult
		end
	end

	local cost = idToCost(costId)
	local tileX, tileY = unit:tileX(), unit:tileY()
	-- unit.tileOn()
	local tileOn = world.tiles:get(tileX, tileY)

	local packedPos = world:packArray(tileX, tileY)
	local toTile = world.toTile
	local destX, destY = toTile(mainDestination.x), toTile(mainDestination.y)
	local actualDestX, actualDestY = toTile(destination.x), toTile(destination.y)
	local actualDestPos = actualDestX + actualDestY * wwidth
	local destPos = destX + destY * wwidth

	-- do not allow commanding into areas outside the map bounds
	if not world:isInMapArea(actualDestX, actualDestY) then
		pathResult.move = false
		pathResult.unreachable = true
		return pathResult
	end

	local request: PathRequest? = self.unitRequests:get(unit)

	local lastRaycastTile = if request == nil or world.tileChanges ~= request.lastWorldUpdate
		then -1
		else request.lastRaycastTile
	local raycastResult = request ~= nil and request.lastRaycastResult

	-- cache raycast results to run every time the world updates, and every tile the unit crosses
	if lastRaycastTile ~= packedPos then
		-- near the destination, standard raycasting tends to break down, so use the more permissive 'near' variant that
		-- doesn't take into account edges of walls
		if unit:within(destination, tilesize * 2.5) then
			local initialCost, tileRectSize = rayOf(unit, team, cost, tileOn)
			raycastResult = not raycastRect(
				initialCost,
				unit.x,
				unit.y,
				destination.x,
				destination.y,
				team,
				cost,
				tileX,
				tileY,
				actualDestX,
				actualDestY,
				tileRectSize
			)
		elseif request == nil and tileOn ~= nil and not state.rules.limitMapArea then
			-- One that can go straight on never has a request, and would ask in every tick. What was seen holds from this tile to that one
			-- as long as no tile changes. A tile's number takes 20 bits, a team's 8.
			local rays, changed = self.rays, Vars.pathfinder.changed
			if self.raysChanged ~= changed then
				table.clear(rays)
				self.raysChanged = changed
			end
			local asked = (packedPos + actualDestPos * 1048576) * 2048 + team * 8 + costId
			local known = rays[unit]
			if known == asked then
				raycastResult = true
			else
				raycastResult = not raycast(team, cost, tileX, tileY, actualDestX, actualDestY)
				rays[unit] = if raycastResult then asked else nil
			end
		else
			raycastResult = not raycast(team, cost, tileX, tileY, actualDestX, actualDestY)
		end

		if request ~= nil then
			request.lastRaycastTile = packedPos
			request.lastRaycastResult = raycastResult
			request.lastWorldUpdate = world.tileChanges
		end
	end

	-- if the destination can be trivially reached in a straight line, do that.
	if raycastResult then
		pathResult.dest:set(destination)
		pathResult.move = true
		return pathResult
	end

	local any_ = false

	-- use existing request if it exists.
	if
		request ~= nil
		and (
			request.destination == destPos
			-- can only recompute path only twice a second, unless it's far away
			or (
				PathClock.millisSince(request.lastRecomputeTime) < 1000
				and Mathf.dst(destX, destY, imod(request.destination, wwidth), idiv(request.destination, wwidth))
					<= 4
			)
		)
	then
		request.lastUpdateId = state.updateId

		local initialTileOn = tileOn
		local fieldCache: FieldCache? = self.fields:get(FieldIndex.get(request.destination, costId, team))
		if fieldCache == nil then
			fieldCache = request.oldCache
		end

		if fieldCache ~= nil and tileOn ~= nil then
			local old: FieldCache? = request.oldCache
			local targetCache: FieldCache = if old ~= nil then old else fieldCache
			local requeue = old == nil
			-- nullify the old field to be GCed, as it cannot be relevant anymore (this path is complete)
			if old ~= nil and fieldCache ~= old and fieldCache.frontier:isEmpty() then
				request.oldCache = nil
			end

			fieldCache.lastUpdateId = state.updateId
			local maxIterations = 30 -- TODO higher/lower number? is this still too slow?
			local recalc = false

			if packedPos == actualDestPos then
				request.lastTargetTile = tileOn
				-- TODO last pos can change if the flowfield changes.
			elseif initialTileOn:pos() ~= request.lastTile or request.lastTargetTile == nil then
				local anyNearSolid = false
				local initialCost, tileRectSize = rayOf(unit, team, cost, tileOn)

				-- find the next tile until one near a solid block is discovered
				for _ = 1, maxIterations do
					local value = getCost(self, targetCache, tileOn.x, tileOn.y, requeue)

					local current: any = nil
					local minCost = 0
					for dir = 0, 3 do
						local dx, dy = tileOn.x + nextOffsets[dir * 2 + 1], tileOn.y + nextOffsets[dir * 2 + 2]

						local other = world:tile(dx, dy)

						if other == nil then
							continue
						end

						local packed = world:packArray(dx, dy)
						local otherCost = getCost(self, targetCache, dx, dy, requeue)
						local relCost = otherCost - value

						if relCost > 2 or otherCost <= 0 then
							anyNearSolid = true
						end

						if
							(value == 0 or otherCost < value)
							and otherCost ~= impassable
							and ((otherCost ~= 0 and (current == nil or otherCost < minCost)) or packed == actualDestPos or packed == destPos)
							and passable(team, cost, packed)
						then
							current = other
							minCost = otherCost
							-- no need to keep searching.
							if packed == destPos or packed == actualDestPos then
								break
							end
						end
					end

					-- TODO raycast spam = extremely slow
					-- ...flowfield integration spam is also really slow.
					if current == nil or (unit.type.canDrown and current:dangerous() and not tileOn:dangerous()) then
						break
					end

					-- when anyNearSolid is false, no solid tiles have been encountered anywhere so far, so raycasting is
					-- a waste of time
					if
						anyNearSolid
						and not (tileOn:dangerous() and costId == ControlPathfinder.costIdGround)
						and raycastRect(
							initialCost,
							unit.x,
							unit.y,
							current.x * tilesize,
							current.y * tilesize,
							team,
							cost,
							initialTileOn.x,
							initialTileOn.y,
							current.x,
							current.y,
							tileRectSize
						)
					then
						-- TODO this may be a mistake
						if tileOn == initialTileOn then
							recalc = true
							any_ = true
						end
						pathResult.next = current

						break
					end

					tileOn = current
					any_ = true

					local a = current:array()

					if a == destPos or a == actualDestPos then
						break
					end
				end

				request.lastTargetTile = if any_ then tileOn else nil
				if ControlPathfinder.showDebug and tileOn ~= nil and Core.graphics:getFrameId() % 30 == 0 then
					Fx.placeBlock:at(tileOn:worldx(), tileOn:worldy(), 1)
				end
			end

			local target = request.lastTargetTile
			if target ~= nil then
				if ControlPathfinder.showDebug and Core.graphics:getFrameId() % 30 == 0 then
					Fx.breakBlock:at(target:worldx(), target:worldy(), 1)
				end
				pathResult.dest:set(target:worldx(), target:worldy())
				pathResult.move = true
				request.lastTile = if recalc then -1 else initialTileOn:pos()
				return pathResult
			end
		end
	else
		-- destroy the old one immediately, it's invalid now
		local previousField: FieldCache? = nil
		if request ~= nil then
			local old: PathRequest = request
			old.lastUpdateId = -1000
			-- it's replaced in unitRequests below, so the update check would never invalidate or remove it
			old.invalidated = true
			self.queue:post(function()
				self.threadPathRequests:remove(old)
			end)

			local current: FieldCache? = self.fields:get(FieldIndex.get(old.destination, costId, team))

			if old.oldCache ~= nil and not (current ~= nil and current.frontier:isEmpty()) then
				previousField = old.oldCache
			else
				previousField = current
			end
		end

		-- queue new request.
		self.requestCount += 1
		local f = PathRequest.new(unit, team, costId, destPos, self.requestCount)
		self.unitRequests:put(unit, f)
		self.rays[unit] = nil
		f.oldCache = previousField
		f.lastRecomputeTime = PathClock.now()

		-- on the next pass: initialize the request
		self.queue:post(function()
			self.threadPathRequests:add(f)
			recalculatePath(self, f)
		end)

		pathResult.move = false
		return pathResult
	end

	pathResult.move = false
	pathResult.unreachable = (request :: PathRequest).notFound
	return pathResult
end

local function clusterChanged(self: ControlPathfinder, team: number, pathCost: number, index: number)
	-- Whether the field to a destination has the cluster. A group's requests all have the same one.
	local crossed: { [number]: boolean } = {}
	local requests = self.threadPathRequests
	for i = 1, requests.size do
		local req: PathRequest = requests.items[i]
		if req.isInvalid then
			continue
		end
		local crosses = crossed[req.destination]
		if crosses == nil then
			local field = self.fields:get(FieldIndex.get(req.destination, pathCost, team))
			crosses = field ~= nil and field.fields:containsKey(index)
			crossed[req.destination] = crosses
		end
		if crosses or req.notFound then
			self.invalidRequests:add(req)
			req.isInvalid = true
		end
	end
end

-- Calls update(team, pathCost, cluster) for every cluster there is at an index, then marks the paths over it.
local function eachCluster(
	self: ControlPathfinder,
	clusterIndex: number,
	update: (team: number, pathCost: number, cluster: Cluster) -> ()
)
	for team = 0, 255 do
		local dim1 = self.clusters[team + 1]
		if dim1 == nil then
			continue
		end
		for pathCost = 0, ControlPathfinder.costTypes.size - 1 do
			local dim2 = dim1[pathCost + 1]
			local cluster = if dim2 == nil then nil else dim2[clusterIndex + 1]
			if cluster ~= nil then
				rest(self)
				update(team, pathCost, cluster)
				clusterChanged(self, team, pathCost, clusterIndex)
			end
		end
	end
end

local function updateClustersComplete(self: ControlPathfinder, clusterIndex: number)
	eachCluster(self, clusterIndex, function(team, pathCost, _cluster)
		self:updateCluster(team, pathCost, clusterIndex % self.cwidth, clusterIndex // self.cwidth)
	end)
end

local function updateClustersInner(self: ControlPathfinder, clusterIndex: number)
	eachCluster(self, clusterIndex, function(team, pathCost, cluster)
		self:updateInnerEdges(team, pathCost, clusterIndex % self.cwidth, clusterIndex // self.cwidth, cluster)
	end)
end

-- Finds the requests whose paths cross what changed, and queues them to be calculated again.
local function checkInvalid(self: ControlPathfinder)
	local it = self.invalidRequests:iterator()
	while it:hasNext() do
		local request: PathRequest = it:next()

		-- invalid request, ignore it
		if request.invalidated then
			it:remove()
			request.isInvalid = false
			continue
		end

		local field: FieldCache? = self.fields:get(FieldIndex.get(request.destination, request.costId, request.team))

		if field ~= nil then
			-- it's only worth recalculating a path when the current frontier has finished; otherwise the unit will be
			-- following something incomplete.
			if field.frontier:isEmpty() then
				-- remove the field, to be recalculated next update once recalculatePath is processed
				self.fields:remove(field.mapKeyHi, field.mapKeyLo)
				self.fieldList:remove(field)

				-- once the field is invalidated, make sure that all the requests that have it stored in their 'old'
				-- field, so units don't stutter during recalculations
				for _, otherRequest in self.threadPathRequests do
					if otherRequest.destination == request.destination then
						otherRequest.oldCache = field
						self.requestsToRecalculate:add(otherRequest)
					end
				end

				self.requestsToRecalculate:add(request)
				-- it has been processed.
				it:remove()
				request.isInvalid = false
			end
		else -- there's no field, presumably because a previous request already invalidated it.
			self.requestsToRecalculate:add(request)
			it:remove()
			request.isInvalid = false
		end
	end

	-- the recalculation is done next update, so multiple path requests in the same batch don't end up removing and
	-- recalculating the field multiple times.
	for _, request in self.requestsToRecalculate do
		self.queue:post(function()
			recalculatePath(self, request)
		end)
	end
	self.requestsToRecalculate:clear()
end

-- One pass of the thread's loop.
function ControlPathfinder.run(self: ControlPathfinder)
	local Vars = vars()
	if Vars.net:client() or self.invalidated then
		return
	end
	if not Vars.state:isPlaying() then
		return
	end

	self.queue:run()

	self.clustersToUpdate:each(function(cluster: number)
		updateClustersComplete(self, cluster)

		-- just in case: don't redundantly update inner clusters after you've recalculated it entirely
		self.clustersToInnerUpdate:remove(cluster)
	end)

	self.clustersToInnerUpdate:each(function(cluster: number)
		-- only recompute the inner links
		updateClustersInner(self, cluster)
	end)

	self.clustersToInnerUpdate:clear()
	self.clustersToUpdate:clear()

	-- periodically check for invalidated paths
	if PathClock.millisSince(self.lastInvalidCheck) > invalidateCheckInterval then
		self.lastInvalidCheck = PathClock.ticks
		checkInvalid(self)
	end

	table.clear(self.passSearches)

	-- each update time (not total!) no longer than maxSteps
	self.fields:eachValue(function(cache: FieldCache)
		updateFields(self, cache, PathClock.maxSteps)
	end)
end

return ControlPathfinder
