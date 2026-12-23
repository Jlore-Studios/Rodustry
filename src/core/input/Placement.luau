--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/Placement.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: calculateBridges' overloads are one function, told apart by the bridge's class.

-- Where a dragged line or rectangle puts its blocks: straight and path-found lines, node spacing, and the bridges and
-- junctions a conveyor line needs to cross what is in its way.
--
-- The translation:
--   - The points a function returns are pooled and shared, as Java's are: the next call that makes points frees them.
--     So are normalizeArea's and normalizeDrawArea's results.
--   - calculateBridges(plans, bridge, hasJunction?, avoid?) takes an ItemBridge or a DirectionBridge. The package-private
--     BridgePlacer and its two classes are local here.
--   - upgradeLine follows a building whose class is marked with ChainedBuilding (docs/ENTITY_COMPONENTS.md).
--   - Tile.relativeTo of four ints is Tile.relativeToInt.
local BuildPlan = require("../entities/units/BuildPlan")
local Bresenham2 = require("../arc/math/geom/Bresenham2")
local ChainedBuilding = require("../world/blocks/distribution/ChainedBuilding")
local Core = require("../arc/Core")
local Geometry = require("../arc/math/geom/Geometry")
local IntFloatMap = require("../arc/struct/IntFloatMap")
local IntIntMap = require("../arc/struct/IntIntMap")
local IntSeq = require("../arc/struct/IntSeq")
local IntSet = require("../arc/struct/IntSet")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local PQueue = require("../arc/struct/PQueue")
local Point2 = require("../arc/math/geom/Point2")
local Pools = require("../arc/util/pooling/Pools")
local Seq = require("../arc/struct/Seq")
local Tile = require("../world/Tile")
local Vars = require("../Vars")

local f32 = Num.f32

local Placement = {}

type BuildPlan = BuildPlan.BuildPlan
type Points = Seq.Seq

export type NormalizeDrawResult = { x: number, y: number, x2: number, y2: number }
export type NormalizeResult = { x: number, y: number, x2: number, y2: number, rotation: number }

type BridgePlacer = {
	unlockedNow: () -> boolean,
	positionsValid: (x1: number, y1: number, x2: number, y2: number) -> boolean,
	applyToPlans: (cur: BuildPlan, other: BuildPlan) -> (),
}

-- What uses Placement loads while the blocks do, so the block classes are required on first use.
local function itemBridgePlacer(bridge: any): BridgePlacer
	return {
		unlockedNow = function()
			return bridge:unlockedNow()
		end,
		positionsValid = function(x1: number, y1: number, x2: number, y2: number)
			return bridge:positionsValid(x1, y1, x2, y2)
		end,
		applyToPlans = function(cur: BuildPlan, other: BuildPlan)
			cur.block = bridge
			other.block = bridge
			other.config = Point2.new(cur.x - other.x, cur.y - other.y)
		end,
	}
end

local function directionBridgePlacer(bridge: any): BridgePlacer
	return {
		unlockedNow = function()
			return bridge:unlockedNow()
		end,
		positionsValid = function(x1: number, y1: number, x2: number, y2: number)
			return bridge:positionsValid(x1, y1, x2, y2)
		end,
		applyToPlans = function(cur: BuildPlan, other: BuildPlan)
			cur.block = bridge
			other.block = bridge
		end,
	}
end

local plans1: Seq.Seq = Seq.new()
local tmpPoints: Points, tmpPoints2: Points = Seq.new(), Seq.new()
local result: NormalizeResult = { x = 0, y = 0, x2 = 0, y2 = 0, rotation = 0 }
local drawResult: NormalizeDrawResult = { x = 0, y = 0, x2 = 0, y2 = 0 }
local bres = Bresenham2.new()
local points: Points = Seq.new()
local tmpInts: IntSeq.IntSeq, tmpInts2: IntSeq.IntSeq = IntSeq.new(), IntSeq.new()

--for pathfinding
local costs = IntFloatMap.new()
local parents = IntIntMap.new()
local closed = IntSet.new()

local function newPoint(): any
	return Point2.new()
end

local function addPoint(x: number, y: number)
	points:add(Pools.obtain(Point2, newPoint):set(x, y))
end

local function clearPoints()
	Pools.freeAll(points)
	points:clear()
end

local function tileHeuristic(tile: any, other: any): number
	local block = Vars.control.input.block

	if
		(not other:block().alwaysReplace and not (block ~= nil and block:canReplace(other:block())))
		or other:floor():isDeep()
	then
		return 20
	elseif parents:containsKey(tile:pos()) then
		local prev = Vars.world:tile(parents:get(tile:pos(), 0))
		if tile:relativeTo(prev) ~= other:relativeTo(tile) then
			return 8
		end
	end
	return 1
end

local function distanceHeuristic(x1: number, y1: number, x2: number, y2: number): number
	return math.abs(x1 - x2) + math.abs(y1 - y2)
end

local function validNode(_tile: any, other: any): boolean
	local block = Vars.control.input.block
	if block ~= nil and block:canReplace(other:block()) then
		return true
	else
		return other:block().alwaysReplace
	end
end

local function astar(startX: number, startY: number, endX: number, endY: number): boolean
	local world: any = Vars.world
	local start = world:tile(startX, startY)
	local end_ = world:tile(endX, endY)
	if start == end_ or start == nil or end_ == nil then
		return false
	end

	costs:clear()
	closed:clear()
	parents:clear()

	local nodeLimit = 1000
	local totalNodes = 0

	local queue = PQueue.new(10, function(a: any, b: any): number
		local costA = f32(costs:get(a:pos(), 0) + distanceHeuristic(a.x, a.y, end_.x, end_.y))
		local costB = f32(costs:get(b:pos(), 0) + distanceHeuristic(b.x, b.y, end_.x, end_.y))
		return if costA < costB then -1 elseif costA > costB then 1 else 0
	end)
	queue:add(start)
	local found = false
	while not queue:empty() and totalNodes < nodeLimit do
		totalNodes += 1
		local next_ = queue:poll()
		local baseCost = costs:get(next_:pos(), 0)
		if next_ == end_ then
			found = true
			break
		end
		closed:add(Point2.pack(next_.x, next_.y))
		for _, point in Geometry.d4Field do
			local child = world:tile(next_.x + point.x, next_.y + point.y)
			if child ~= nil and validNode(next_, child) then
				if closed:add(child:pos()) then
					parents:put(child:pos(), next_:pos())
					costs:put(child:pos(), f32(tileHeuristic(next_, child) + baseCost))
					queue:add(child)
				end
			end
		end
	end

	if not found then
		return false
	end
	local total = 0

	addPoint(endX, endY)

	local current = end_
	while current ~= start and total < nodeLimit do
		total += 1
		if current == nil then
			return false
		end
		local newPos = parents:get(current:pos(), -1)

		if newPos == -1 then
			return false
		end

		addPoint(Point2.x(newPos), Point2.y(newPos))
		current = world:tile(newPos)
	end

	points:reverse()

	return true
end

-- Normalize a diagonal line into points.
function Placement.pathfindLine(conveyors: boolean, startX: number, startY: number, endX: number, endY: number): Points
	clearPoints()
	if conveyors and Core.settings:getBool("conveyorpathfinding") then
		if astar(startX, startY, endX, endY) then
			return points
		else
			return Placement.normalizeLine(startX, startY, endX, endY)
		end
	else
		return bres:lineNoDiagonal(startX, startY, endX, endY, Pools.get(Point2, newPoint), points)
	end
end

-- Normalize two points into one straight line, no diagonals.
function Placement.normalizeLine(startX: number, startY: number, endX: number, endY: number): Points
	clearPoints()
	if math.abs(startX - endX) > math.abs(startY - endY) then
		--go width
		for i = 0, math.abs(startX - endX) do
			addPoint(startX + i * Mathf.sign(endX - startX), startY)
		end
	else
		--go height
		for i = 0, math.abs(startY - endY) do
			addPoint(startX, startY + i * Mathf.sign(endY - startY))
		end
	end
	return points
end

-- Normalize two points into a rectangle.
function Placement.normalizeRectangle(
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	blockSize: number
): Points
	clearPoints()

	local minX, minY = math.min(startX, endX), math.min(startY, endY)
	local maxX, maxY = math.max(startX, endX), math.max(startY, endY)

	for y = 0, maxY - minY, blockSize do
		for x = 0, maxX - minX, blockSize do
			addPoint(startX + x * Mathf.sign(endX - startX), startY + y * Mathf.sign(endY - startY))
		end
	end

	return points
end

function Placement.upgradeLine(startX: number, startY: number, endX: number, endY: number): Points
	closed:clear()
	clearPoints()
	local build: any = Vars.world:build(startX, startY)
	addPoint(startX, startY)
	while
		build ~= nil
		and build[ChainedBuilding] == true
		and (build.tile.x ~= endX or build.tile.y ~= endY)
		and closed:add(build.id)
	do
		local next_ = build:next()
		if next_ == nil then
			return Placement.pathfindLine(true, startX, startY, endX, endY)
		end
		build = next_
		addPoint(build.tile.x, build.tile.y)
	end
	return points
end

-- Calculates optimal node placement for nodes with spacing. Used for bridges and power nodes.
function Placement.calculateNodes(points_: Points, block: any, rotation: number, overlapper: (any, any) -> boolean)
	local Build = (require :: any)("../world/Build")
	local base = tmpPoints2
	local out = tmpPoints
	out:clear()

	base:selectFrom(points_, function(p: any): boolean
		return p == points_:first()
			or p == points_:peek()
			or Build.validPlace(block, Vars.player:team(), p.x, p.y, rotation)
	end)
	local addedLast = false

	local i = 0
	while i < base.size do
		local point = base:get(i)
		out:add(point)
		if i == base.size - 1 then
			addedLast = true
		end

		--if nothing overlaps this one, try to proceed to the next node anyway
		local nextIndex = i + 1
		--find the furthest node that overlaps this one
		for j = base.size - 1, i + 1, -1 do
			if overlapper(point, base:get(j)) then
				--add node to list and start searching for node that overlaps the next one
				nextIndex = j
				break
			end
		end
		i = nextIndex
	end

	if not addedLast and not base:isEmpty() then
		out:add(base:peek())
	end

	points_:clear()
	points_:addAll(out)
end

function Placement.isSidePlace(plans: Seq.Seq): boolean
	if plans.size <= 1 then
		return false
	end
	local first, second = plans:first(), plans:get(1)
	return Mathf.modInt(Tile.relativeToInt(first.x, first.y, second.x, second.y) - first.rotation, 2) == 1
end

local function smartCalculateBridges(
	plans: Seq.Seq,
	bridge: BridgePlacer,
	hasJunction: boolean,
	avoid: (any) -> boolean
)
	local function placeable(plan: BuildPlan): boolean
		--don't count the same block as inaccessible
		return (plan:placeable(Vars.player:team()) or (plan:tile() ~= nil and plan:tile():block() == plan.block))
			and not (
				plan ~= plans:first()
				and plan:build() ~= nil
				and plan:build().rotation ~= plan.rotation
				and avoid(plan:tile():block())
			)
	end

	local out = plans1
	out:clear()

	-- Use DP for smarter bridge placement
	local conveyorCost = 3
	local junctionCost = 30
	local bridgeCost = 200
	local bridgeOverEmptyPenalty = 5
	local infCost = 1073741823 -- Avoid overflow when adding

	-- dp and parent are indexed from 0 as Java's are, and their arrays from 1. The second half is the cost with a
	-- bridge's end at that plan.
	local N = plans.size
	local dp = tmpInts:setSize(2 * N)
	local parent = tmpInts2:setSize(2 * N)
	for i = 1, 2 * N do
		dp[i] = infCost
		parent[i] = -1
	end
	dp[1] = 0
	dp[N + 1] = bridgeCost

	for i = 1, N - 1 do
		local cur = plans:get(i)
		local canPlace = placeable(cur)
		local needJunction = hasJunction and (cur:tile() == nil or avoid(cur:tile():block()))

		if not canPlace and not needJunction then
			continue
		end

		if canPlace then
			dp[i + 1] = dp[i] + conveyorCost
		else
			dp[i + 1] = dp[i] + junctionCost
		end
		parent[i + 1] = i - 1

		if dp[i + 1] < infCost and canPlace then
			dp[N + i + 1] = dp[i + 1] + bridgeCost
			parent[N + i + 1] = i - 1
		end

		-- Consider bridges from all previous positions
		if i >= 2 and canPlace then
			local emptyPenalty = 0
			if placeable(plans:get(i - 1)) then
				emptyPenalty += bridgeOverEmptyPenalty
			end

			for j = i - 2, 0, -1 do
				local other = plans:get(j)
				if not bridge.positionsValid(cur.x, cur.y, other.x, other.y) then
					break -- No need to check further back if this one is out of range
				end

				if placeable(other) then
					local cost = dp[N + j + 1] + bridgeCost + emptyPenalty
					if dp[N + i + 1] > cost then
						dp[N + i + 1] = cost
						parent[N + i + 1] = j
					end
					emptyPenalty += bridgeOverEmptyPenalty
				end
			end
		end

		if dp[N + i + 1] < dp[i + 1] then
			dp[i + 1] = dp[N + i + 1]
			parent[i + 1] = parent[N + i + 1]
		end

		if canPlace and dp[i + 1] >= infCost then
			-- Unable to connect, restart a new segment
			dp[i + 1] = 0
			dp[N + i + 1] = bridgeCost
		end
	end

	-- Backtrack to assign bridges
	local bridgeMode = 0
	local i = N - 1
	while i >= 0 do
		local cur = plans:get(i)
		local p = parent[bridgeMode + i + 1]

		if p == -1 or p == i - 1 then
			-- No connection, connected by conveyor, or junction, no bridge needed
			out:add(cur)
			bridgeMode = 0
			i -= 1
		else
			-- Connected by bridge, assign it
			local other = plans:get(p)
			bridge.applyToPlans(cur, other)
			out:add(cur)
			i = p
			bridgeMode = N
		end
	end

	out:reverse()
	plans:set(out)
end

local function never(): boolean
	return false
end

function Placement.calculateBridges(plans: Seq.Seq, bridge: any, hasJunction: boolean?, avoid: ((any) -> boolean)?)
	local ItemBridge = (require :: any)("../world/blocks/distribution/ItemBridge")
	local placer = if ItemBridge.instanceOf(bridge) then itemBridgePlacer(bridge) else directionBridgePlacer(bridge)

	--common checks
	if Placement.isSidePlace(plans) or plans.size == 0 then
		return
	end

	--check for orthogonal placement + unlocked state
	local first, last = plans:first(), plans:peek()
	if not (first.x == last.x or first.y == last.y) or not placer.unlockedNow() then
		return
	end

	smartCalculateBridges(plans, placer, hasJunction or false, avoid or never)
end

-- Normalizes a placement area and returns the result, ready to be used for drawing a rectangle. Returned x2 and y2 will
-- always be greater than x and y.
--   block: block that will be drawn
--   startx, starty: starting coordinates
--   endx, endy: ending coordinates
--   snap: whether to snap to a line
--   maxLength: maximum length of area
function Placement.normalizeDrawArea(
	block: any,
	startx: number,
	starty: number,
	endx: number,
	endy: number,
	snap: boolean,
	maxLength: number,
	scaling: number
): NormalizeDrawResult
	Placement.normalizeArea(startx, starty, endx, endy, 0, snap, maxLength)

	local tilesize = Vars.tilesize
	local offset = block.offset
	local half = f32(f32(f32(block.size * f32(scaling)) * tilesize) / 2)

	drawResult.x = f32(f32(result.x * tilesize - half) + offset)
	drawResult.y = f32(f32(result.y * tilesize - half) + offset)
	drawResult.x2 = f32(f32(result.x2 * tilesize + half) + offset)
	drawResult.y2 = f32(f32(result.y2 * tilesize + half) + offset)

	return drawResult
end

-- Normalizes a placement area and returns the result. Returned x2 and y2 will always be greater than x and y.
--   tilex, tiley: starting coordinates
--   endx, endy: ending coordinates
--   snap: whether to snap to a line
--   rotation: placement rotation
--   maxLength: maximum length of area
function Placement.normalizeArea(
	tilex: number,
	tiley: number,
	endx: number,
	endy: number,
	rotation: number,
	snap: boolean,
	maxLength: number
): NormalizeResult
	if snap then
		if math.abs(tilex - endx) > math.abs(tiley - endy) then
			endy = tiley
		else
			endx = tilex
		end
	end

	if maxLength > 0 then
		if math.abs(endx - tilex) > maxLength then
			endx = Mathf.sign(endx - tilex) * maxLength + tilex
		end

		if math.abs(endy - tiley) > maxLength then
			endy = Mathf.sign(endy - tiley) * maxLength + tiley
		end
	end

	local dx, dy = endx - tilex, endy - tiley

	if math.abs(dx) > math.abs(dy) then
		rotation = if dx >= 0 then 0 else 2
	elseif math.abs(dx) < math.abs(dy) then
		rotation = if dy >= 0 then 1 else 3
	end

	if endx < tilex then
		endx, tilex = tilex, endx
	end
	if endy < tiley then
		endy, tiley = tiley, endy
	end

	result.x2 = endx
	result.y2 = endy
	result.x = tilex
	result.y = tiley
	result.rotation = rotation

	return result
end

return Placement
