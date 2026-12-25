--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/ai/Pathfinder.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the thread's loop runs in the game update, on PathClock's ticks and steps; a preloaded field is searched cheapest tile first.

-- The flow fields that wave units follow: for a team, a way of moving (a cost type) and a kind of target, the cost of
-- getting from each tile to the nearest target.
--
-- The translation:
-- - The thread (run, start, stop, the synchronized blocks) is a pass of its loop at the end of each game update; PathClock
--   says how time and the time limit work. start() and stop() turn those passes on and off, and run() is one pass.
--   Upstream's pass can stop at its time limit just as a frontier empties, and then the field's weights are never
--   copied over as complete until the next change. Its odds depend on the clock there, but here the same map would
--   always hit it, so a pass checks the limit only while there is something left to do.
-- - int[] tiles, weights and completeWeights are buffers of i32, 4 bytes a tile from tile 0. tileCount and
--   Flowfield.length are the arrays' lengths.
-- - short[] searches is `reached`, a table with a row before the first and one after the last: a tile's weight less SEARCH for each search until the one that gave it. So
--   what an earlier search left is more than any weight of this one, and one comparison answers both of upstream's
--   questions: whether this search has been at a tile, and whether it came there at a higher cost.
-- - PathTile, the class upstream generates from PathTileStruct, is Pathfinder.PathTile: a tile's fields packed in an
--   int, the first in the lowest bits.
-- - cache is a table by team id, then cost type, then field type, made as it fills; clearCache empties it.
-- - The getNextTile overloads are getNextTile(from, diagonals) and getNextTileInt(from, unitAvoidanceId).
-- - A Prov<Flowfield> in fieldTypes and a PathCost are functions.
-- - refreshRate stays in milliseconds; lastUpdateTime and lastRefreshTime are PathClock ticks.
-- - AvoidanceProcess.getAvoidance()'s int[] is a buffer of i32 too, or nil.
-- - EnemyCoreField.hashCode(), which seeds what a game without waves attacks at random, is an identity hash, as Java's:
--   any number. It is given its team's id for one, since Obj's own count what the games before this one did.
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Geometry = require("../arc/math/geom/Geometry")
local IntQueue = require("../arc/struct/IntQueue")
local IntSeq = require("../arc/struct/IntSeq")
local Log = require("../arc/util/Log")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local PathClock = require("./PathClock")
local Rand = require("../arc/math/Rand")
local Seq = require("../arc/struct/Seq")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")

local readi32, writei32 = buffer.readi32, buffer.writei32
local band, bor, bnot, lshift, extract = bit32.band, bit32.bor, bit32.bnot, bit32.lshift, bit32.extract
local idiv, int32 = Num.idiv, Num.int32

local neverRefresh = 2147483647
local SHORT_MAX = 32767
-- More than any weight, for Flowfield.reached.
local SEARCH = 4294967296
-- Minimum interval between flowfield refreshes in milliseconds.
local refreshIntervalMs = 100

local Pathfinder = {}
Pathfinder.__index = Pathfinder

-- cached world size
Pathfinder.wwidth = 0
Pathfinder.wheight = 0

Pathfinder.impassable = -1
local impassable = -1

Pathfinder.fieldCore = 0
Pathfinder.maxFields = 10

Pathfinder.costGround = 0
Pathfinder.costLegs = 1
Pathfinder.costNaval = 2
Pathfinder.costNeoplasm = 3
Pathfinder.costNone = 4
Pathfinder.costHover = 5

Pathfinder.maxCosts = 8

-- (team, tile) -> the cost of a tile, packed as PathTile packs it, or impassable.
export type PathCost = (team: number, tile: number) -> number

-- Vars, on first use: requiring it at load would run before the game state exists.
local Vars_: any = nil
local function vars(): any
	if Vars_ == nil then
		Vars_ = (require :: any)("../Vars")
	end
	return Vars_
end

local function isClient(): boolean
	return vars().net:client()
end

-- PathTile: a copy of the tile data pathfinding reads, in one int.

local PathTile = {}
Pathfinder.PathTile = PathTile

PathTile.bitMaskSolid = lshift(1, 16)
PathTile.bitMaskLiquid = lshift(1, 17)
PathTile.bitMaskLegSolid = lshift(1, 18)
PathTile.bitMaskNearLiquid = lshift(1, 19)
PathTile.bitMaskNearGround = lshift(1, 20)
PathTile.bitMaskNearSolid = lshift(1, 21)
PathTile.bitMaskNearLegSolid = lshift(1, 22)
PathTile.bitMaskDeep = lshift(1, 23)
PathTile.bitMaskDamages = lshift(1, 24)
PathTile.bitMaskAllDeep = lshift(1, 25)
PathTile.bitMaskNearDeep = lshift(1, 26)
PathTile.bitMaskTeamPassable = lshift(1, 27)

function PathTile.get(
	health: number,
	team: number,
	solid: boolean,
	liquid: boolean,
	legSolid: boolean,
	nearLiquid: boolean,
	nearGround: boolean,
	nearSolid: boolean,
	nearLegSolid: boolean,
	deep: boolean,
	damages: boolean,
	allDeep: boolean,
	nearDeep: boolean,
	teamPassable: boolean
): number
	return bor(
		band(health, 0xFF),
		lshift(band(team, 0xFF), 8),
		if solid then PathTile.bitMaskSolid else 0,
		if liquid then PathTile.bitMaskLiquid else 0,
		if legSolid then PathTile.bitMaskLegSolid else 0,
		if nearLiquid then PathTile.bitMaskNearLiquid else 0,
		if nearGround then PathTile.bitMaskNearGround else 0,
		if nearSolid then PathTile.bitMaskNearSolid else 0,
		if nearLegSolid then PathTile.bitMaskNearLegSolid else 0,
		if deep then PathTile.bitMaskDeep else 0,
		if damages then PathTile.bitMaskDamages else 0,
		if allDeep then PathTile.bitMaskAllDeep else 0,
		if nearDeep then PathTile.bitMaskNearDeep else 0,
		if teamPassable then PathTile.bitMaskTeamPassable else 0
	)
end

-- scaled block health
function PathTile.health(tile: number): number
	return band(tile, 0xFF)
end

-- team of block, if applicable (0 by default)
function PathTile.team(tile: number): number
	return extract(tile, 8, 8)
end

-- general solid state
function PathTile.solid(tile: number): boolean
	return extract(tile, 16) ~= 0
end

-- whether this block is a liquid that boats can move on
function PathTile.liquid(tile: number): boolean
	return extract(tile, 17) ~= 0
end

-- whether this block is solid for leg units that can move over some solid blocks
function PathTile.legSolid(tile: number): boolean
	return extract(tile, 18) ~= 0
end

-- whether this block is near liquids
function PathTile.nearLiquid(tile: number): boolean
	return extract(tile, 19) ~= 0
end

-- whether this block is near a solid floor tile
function PathTile.nearGround(tile: number): boolean
	return extract(tile, 20) ~= 0
end

-- whether this block is near a solid object
function PathTile.nearSolid(tile: number): boolean
	return extract(tile, 21) ~= 0
end

-- whether this block is near a block that is solid for legged units
function PathTile.nearLegSolid(tile: number): boolean
	return extract(tile, 22) ~= 0
end

-- whether this block is deep / drownable
function PathTile.deep(tile: number): boolean
	return extract(tile, 23) ~= 0
end

-- whether the floor damages
function PathTile.damages(tile: number): boolean
	return extract(tile, 24) ~= 0
end

-- whether all tiles nearby are deep
function PathTile.allDeep(tile: number): boolean
	return extract(tile, 25) ~= 0
end

-- whether it is near deep water
function PathTile.nearDeep(tile: number): boolean
	return extract(tile, 26) ~= 0
end

-- block teamPassable is true
function PathTile.teamPassable(tile: number): boolean
	return extract(tile, 27) ~= 0
end

local health, teamOf, solid, liquid = PathTile.health, PathTile.team, PathTile.solid, PathTile.liquid
local nearLiquid, nearGround, nearSolid = PathTile.nearLiquid, PathTile.nearGround, PathTile.nearSolid
local deep, damages, teamPassable = PathTile.deep, PathTile.damages, PathTile.teamPassable

Pathfinder.costTypes = Seq.with(
	-- ground
	function(team: number, tile: number): number
		if
			PathTile.allDeep(tile)
			or ((teamOf(tile) == team and not teamPassable(tile)) or teamOf(tile) == 0) and solid(tile)
		then
			return impassable
		end
		return 1
			+ health(tile) * 5
			+ (if nearSolid(tile) then 2 else 0)
			+ (if nearLiquid(tile) then 6 else 0)
			+ (if deep(tile) then 6000 else 0)
			+ (if damages(tile) then 30 else 0)
	end,

	-- legs
	function(_team: number, tile: number): number
		if PathTile.legSolid(tile) then
			return impassable
		end
		return 1
			+ (if deep(tile) then 6000 else 0) -- leg units can now drown
			+ (if solid(tile) then 5 else 0)
	end,

	-- water
	function(team: number, tile: number): number
		local base = if not liquid(tile) or (solid(tile) and (teamOf(tile) == team or teamOf(tile) == 0))
			then 7000
			else 1 + health(tile) * 5
		return base
			+ (if nearGround(tile) or nearSolid(tile) then 14 else 0)
			+ (if deep(tile) then 0 else 1)
			+ (if damages(tile) then 35 else 0)
	end,

	-- neoplasm veins
	function(_team: number, tile: number): number
		if deep(tile) or (teamOf(tile) == 0 and solid(tile)) then
			return impassable
		end
		return 1 + health(tile) * 3 + (if nearSolid(tile) then 2 else 0) + (if nearLiquid(tile) then 2 else 0)
	end,

	-- none (flat cost)
	function(_team: number, _tile: number): number
		return 1
	end,

	-- hover
	function(team: number, tile: number): number
		if ((teamOf(tile) == team and not teamPassable(tile)) or teamOf(tile) == 0) and solid(tile) then
			return impassable
		end
		return 1 + health(tile) * 5 + (if nearSolid(tile) then 2 else 0)
	end
)

-- What a tile costs at the least, by the function that says so: 1 for each of upstream's. Of another nothing is known.
local leastCosts: { [PathCost]: number } = {}
for _, cost: PathCost in Pathfinder.costTypes do
	leastCosts[cost] = 1
end

local costGroundType: PathCost = Pathfinder.costTypes:get(Pathfinder.costGround)
local costNavalType: PathCost = Pathfinder.costTypes:get(Pathfinder.costNaval)

-- Data for a flow field to some set of destinations. Concrete subclasses must specify a way to fetch costs and
-- destinations.
local Flowfield = {}
Flowfield.__index = Flowfield
Pathfinder.Flowfield = Flowfield

export type Flowfield = {
	-- Refresh rate in milliseconds. <= 0 to disable.
	refreshRate: number,
	-- Team this path is for. Set before using.
	team: any,
	-- Function for calculating path cost. Set before using.
	cost: PathCost,
	-- Whether there are valid weights in the complete array.
	hasComplete: boolean,
	-- If true, this flow field needs updating. This flag is only set to false once the flow field finishes and the
	-- weights are copied over.
	dirty: boolean,
	-- costs of getting to a specific tile
	weights: buffer,
	-- the weight of each position and the search that gave it - the most recent search is prioritized and overwritten
	reached: { [number]: number },
	-- the last "complete" weights of this tilemap.
	completeWeights: buffer,
	-- How many tiles the arrays hold; 0 until setup.
	length: number,
	-- Scaling factor. For example, resolution = 2 means tiles are twice as large.
	resolution: number,
	width: number,
	height: number,
	-- search frontier, these are Pos objects
	frontier: IntQueue.IntQueue,
	-- all target positions; these positions have a cost of 0
	targets: IntSeq.IntSeq,
	-- current search ID
	search: number,
	-- last updated time
	lastUpdateTime: number,
	-- whether this flow field is ready to be used
	initialized: boolean,
	-- How often the complete weights have changed.
	completed: number,
	-- The port's: by tile, the next one on the way, or -1 if there is none, as long as neither the weights nor the tiles change
	-- (getTargetTile), and how often each had when the first was put down.
	nexts: { [number]: number },
	nextsCompleted: number,
	nextsChanged: number,
}

function Flowfield.construct(self: any, resolution: number?)
	self.refreshRate = 0
	self.team = Team.derelict
	self.cost = costGroundType
	self.hasComplete = false
	self.dirty = false
	self.weights = nil
	self.reached = nil
	self.completeWeights = nil
	self.length = 0
	self.resolution = if resolution == nil then 1 else resolution
	self.width = Mathf.ceil(Num.f32(Pathfinder.wwidth / self.resolution))
	self.height = Mathf.ceil(Num.f32(Pathfinder.wheight / self.resolution))
	self.frontier = IntQueue.new()
	self.targets = IntSeq.new()
	self.search = 1
	self.lastUpdateTime = 0
	self.initialized = false
	self.completed = 0
	self.nexts, self.nextsCompleted, self.nextsChanged = {}, -1, -1
end

-- As no search has been anywhere. A tile is at its index and width + 1, and what is in the rows around the map is less than any weight.
local function noneReached(width: number, length: number): { [number]: number }
	local reached = table.create(length + 2 * width, 0)
	for i = 1, width do
		reached[i], reached[length + width + i] = -math.huge, -math.huge
	end
	return reached
end

function Flowfield.setup(self: any)
	local length = self.width * self.height

	self.length = length
	self.weights = buffer.create(length * 4)
	self.reached = noneReached(self.width, length)
	self.completeWeights = buffer.create(length * 4)
	self.frontier:ensureCapacity(length // 4)
	self.initialized = true
end

function Flowfield.getCost(self: any, tiles: buffer, pos: number): number
	return self.cost(self.team.id, readi32(tiles, pos * 4))
end

function Flowfield.hasTargets(self: any): boolean
	return self.targets.size > 0
end

-- The next tile to travel to for this flowfield.
function Flowfield.getNextTile(self: any, from: any, diagonals: boolean?): any
	return vars().pathfinder:getTargetTile(from, self, diagonals)
end

-- The next tile to travel to for this flowfield, given the unit's avoidance id.
function Flowfield.getNextTileInt(self: any, from: any, unitAvoidanceId: number): any
	return vars().pathfinder:getTargetTile(from, self, true, unitAvoidanceId)
end

function Flowfield.hasCompleteWeights(self: any): boolean
	return self.hasComplete and self.completeWeights ~= nil
end

function Flowfield.updateTargetPositions(self: any)
	self.targets:clear()
	self:getPositions(self.targets)
end

-- Whether this flow field should be refreshed after the current block update.
function Flowfield.needsRefresh(self: any): boolean
	return self.refreshRate == 0
end

function Flowfield.passable(self: any, pos: number): boolean
	local amount = self.cost(self.team.id, readi32(vars().pathfinder.tiles, pos * 4))
	-- edge case: naval reports costs of 6000+ for non-liquids, even though they are not technically passable
	return amount ~= impassable and not (self.cost == costNavalType and amount >= 6000)
end

-- Gets targets to pathfind towards: abstract.
function Flowfield.getPositions(_self: any, _out: IntSeq.IntSeq)
	error("Flowfield.getPositions is abstract", 2)
end

local EnemyCoreField = setmetatable({}, Flowfield)
EnemyCoreField.__index = EnemyCoreField
Pathfinder.EnemyCoreField = EnemyCoreField

-- BlockFlags, made on first use: BlockFlag is content's side of the require graph.
local randomTargets: { any }? = nil
local function getRandomTargets(): { any }
	local found = randomTargets
	if found == nil then
		local BlockFlag = (require :: any)("../world/meta/BlockFlag")
		found = {
			BlockFlag.storage,
			BlockFlag.generator,
			BlockFlag.launchPad,
			BlockFlag.factory,
			BlockFlag.repair,
			BlockFlag.battery,
			BlockFlag.reactor,
			BlockFlag.drill,
		}
		randomTargets = found
	end
	return found :: { any }
end

function EnemyCoreField.new(): any
	local self: any = setmetatable({}, EnemyCoreField)
	Flowfield.construct(self)
	self.rand = Rand.new()
	return self
end

function EnemyCoreField.hashCode(self: any): number
	return Obj.giveIdentityHashCode(self, self.team.id)
end

function EnemyCoreField.getPositions(self: any, out: IntSeq.IntSeq)
	local Vars = vars()
	local state = Vars.state
	local rules = state.rules
	if rules.randomWaveAI and self.team == rules.waveTeam then
		local rand = self.rand
		rand:setSeed(if rules.waves then state.wave else int32(Num.toInt(state.tick / 5400) + self:hashCode()))

		-- maximum amount of different target flag types they will attack
		local max = 1
		local flags = getRandomTargets()
		local BlockStatus = (require :: any)("../world/meta/BlockStatus")

		for _ = 1, 5 do
			if max <= 0 then
				break
			end
			local targets = Vars.indexer:getEnemy(self.team, flags[rand:randomInt(#flags - 1) + 1])
			if not targets:isEmpty() then
				local any = false
				for _, other in targets do
					if
						((other.items ~= nil and other.items:any()) or other:status() ~= BlockStatus.noInput)
						and other.block.targetable
					then
						out:add(other.tile:array())
						any = true
					end
				end
				if any then
					max -= 1
				end
			end
		end
	end

	local BlockFlag = (require :: any)("../world/meta/BlockFlag")
	for _, other in Vars.indexer:getEnemy(self.team, BlockFlag.core) do
		out:add(other.tile:array())
	end

	-- spawn points are also enemies.
	if rules.waves and self.team == rules.defaultTeam then
		for _, other in Vars.spawner:getSpawns() do
			out:add(other:array())
		end
	end
end

local PositionTarget = setmetatable({}, Flowfield)
PositionTarget.__index = PositionTarget
Pathfinder.PositionTarget = PositionTarget

function PositionTarget.new(position: any): any
	local self: any = setmetatable({}, PositionTarget)
	Flowfield.construct(self)
	self.position = position
	self.refreshRate = 900
	return self
end

function PositionTarget.getPositions(self: any, out: IntSeq.IntSeq)
	local world = vars().world
	local World = (require :: any)("../core/World")
	out:add(world:packArray(World.toTile(self.position:getX()), World.toTile(self.position:getY())))
end

Pathfinder.fieldTypes = Seq.with(EnemyCoreField.new)

type Fields = {
	-- tile data, see PathTile: a separate array, which only updateTile and its kin write
	tiles: buffer,
	-- On a client: which of them were asked for, and are there
	known: buffer?,
	tileCount: number,
	-- maps team, cost, type to flow field
	cache: { [number]: { [number]: { [number]: any } } },
	-- unordered array of path data for iteration only: the loop's, and the game update's.
	threadList: Seq.Seq,
	mainList: Seq.Seq,
	-- tasks for the loop's next pass, in order
	queue: { () -> () },
	-- whether the loop is running
	running: boolean,
	-- How often anything in tiles has changed.
	changed: number,
	tmpArray: IntSeq.IntSeq,
	needsRefresh: boolean,
	-- Last time flowfields were refreshed, for timestamp-based refresh interval.
	lastRefreshTime: number,
}

export type Pathfinder = typeof(setmetatable({} :: Fields, Pathfinder))

local function stop(self: Pathfinder)
	self.running = false
	table.clear(self.queue)
	self.needsRefresh = false
end

local function start(self: Pathfinder)
	stop(self)
	if isClient() then
		return
	end
	self.running = true
end

local function clearCache(self: Pathfinder)
	self.cache = {}
end

-- Increments the search and sets up flow sources. Does not change the frontier.
local function updateTargets(path: Flowfield)
	-- increment search, but do not clear the frontier
	path.search += 1

	-- search overflow; reset everything.
	if path.search >= SHORT_MAX then
		path.reached = noneReached(path.width, path.length)
		path.search = 1
	end

	-- add targets
	for i = 0, path.targets.size - 1 do
		local pos = path.targets:get(i)

		if pos >= path.length then
			continue
		end

		writei32(path.weights, pos * 4, 0)
		path.reached[pos + path.width + 1] = -path.search * SEARCH
		path.frontier:addFirst(pos)
	end
end

-- Update the frontier for a path, taking at most stepsToRun tiles off it (any number if it is negative).
-- How many tiles of a path found while a world loads go between two calls of Threads.rest.
local REST = 1024

local function updateFrontier(self: Pathfinder, path: Flowfield, stepsToRun: number)
	local frontier = path.frontier
	if frontier.size == 0 then
		return
	end

	-- The frontier's own fields, with addFirst and removeLast in place: a tile takes one of each.
	local values, size, head, tail = frontier.values, frontier.size, frontier.head, frontier.tail
	local capacity = #values

	-- After how many more tiles to stop, or else to rest.
	local left = if stepsToRun < 0 then REST else stepsToRun
	local w = path.width
	local count = w * path.height
	local tiles, weights, reached = self.tiles, path.weights, path.reached
	local cost, team, base = path.cost, path.team.id, path.search * SEARCH
	-- what this search gave is no more than this in `reached`
	local most = SEARCH / 2 - base
	-- A cost depends on nothing but the team and what the tile holds, and a map's tiles hold few different things. The
	-- last one asked for is mostly the next one too. What is impassable costs more than anything.
	local costs: { [number]: number } = {}
	local lastOther: number?, lastCost: number = nil, math.huge
	local least = leastCosts[cost] or 0

	while size > 0 do
		-- Upstream checks its clock every 200 tiles, after them.
		if left == 0 then
			if stepsToRun >= 0 then
				break
			end
			left = REST
			Threads.rest()
		end
		-- So many are there for sure, whatever comes to them.
		local sure = if size < left then size else left
		left -= sure
		for _ = 1, sure do
			tail = (if tail == 0 then capacity else tail) - 1
			local tile = values[tail + 1]
			size -= 1
			-- pathfinding overflowed for some reason, time to bail. the next block update will handle this, hopefully
			if size >= count then
				frontier:clear()
				return
			end

			-- Its weight as `reached` has it. One that an earlier search left here, and a new field's target, aren't there with it.
			local at = tile + w + 1
			local from = reached[at]
			if from > most then
				from = readi32(weights, tile * 4)
				if from == impassable then
					continue
				end
				from -= base
			end

			-- One that was reached for no more than this and the least that a tile costs isn't asked what
			-- it costs: that is most of them, the one this was reached from first of all.
			local near = from + least
			-- Geometry.d4's order: right, up, left, down. It is written out four times, as a loop takes a sixth longer where
			-- this is interpreted, and a search of a large map takes hundreds of thousands of tiles.
			-- What is beside the last tile of a row or the first one is in another row, and is told once it matters.
			local old: number = reached[at + 1]
			if old > near and (tile + 1) % w ~= 0 then
				local newPos = tile + 1
				local other = readi32(tiles, newPos * 4)
				if other ~= lastOther then
					local known = costs[other]
					if known == nil then
						known = cost(team, other)
						if known == impassable then
							known = math.huge
						end
						costs[other] = known
					end
					lastOther, lastCost = other, known
				end
				local new = from + lastCost
				if old > new then
					if size == capacity then
						frontier.size, frontier.head, frontier.tail = size, head, tail
						frontier:resize(capacity * 2)
						values, head, tail = frontier.values, frontier.head, frontier.tail
						capacity = #values
					end
					head = (if head == 0 then capacity else head) - 1
					values[head + 1] = newPos
					size += 1
					reached[at + 1] = new
					writei32(weights, newPos * 4, new + base)
				end
			end
			old = reached[at + w]
			if old > near then
				local newPos = tile + w
				local other = readi32(tiles, newPos * 4)
				if other ~= lastOther then
					local known = costs[other]
					if known == nil then
						known = cost(team, other)
						if known == impassable then
							known = math.huge
						end
						costs[other] = known
					end
					lastOther, lastCost = other, known
				end
				local new = from + lastCost
				if old > new then
					if size == capacity then
						frontier.size, frontier.head, frontier.tail = size, head, tail
						frontier:resize(capacity * 2)
						values, head, tail = frontier.values, frontier.head, frontier.tail
						capacity = #values
					end
					head = (if head == 0 then capacity else head) - 1
					values[head + 1] = newPos
					size += 1
					reached[at + w] = new
					writei32(weights, newPos * 4, new + base)
				end
			end
			old = reached[at - 1]
			if old > near and tile % w ~= 0 then
				local newPos = tile - 1
				local other = readi32(tiles, newPos * 4)
				if other ~= lastOther then
					local known = costs[other]
					if known == nil then
						known = cost(team, other)
						if known == impassable then
							known = math.huge
						end
						costs[other] = known
					end
					lastOther, lastCost = other, known
				end
				local new = from + lastCost
				if old > new then
					if size == capacity then
						frontier.size, frontier.head, frontier.tail = size, head, tail
						frontier:resize(capacity * 2)
						values, head, tail = frontier.values, frontier.head, frontier.tail
						capacity = #values
					end
					head = (if head == 0 then capacity else head) - 1
					values[head + 1] = newPos
					size += 1
					reached[at - 1] = new
					writei32(weights, newPos * 4, new + base)
				end
			end
			old = reached[at - w]
			if old > near then
				local newPos = tile - w
				local other = readi32(tiles, newPos * 4)
				if other ~= lastOther then
					local known = costs[other]
					if known == nil then
						known = cost(team, other)
						if known == impassable then
							known = math.huge
						end
						costs[other] = known
					end
					lastOther, lastCost = other, known
				end
				local new = from + lastCost
				if old > new then
					if size == capacity then
						frontier.size, frontier.head, frontier.tail = size, head, tail
						frontier:resize(capacity * 2)
						values, head, tail = frontier.values, frontier.head, frontier.tail
						capacity = #values
					end
					head = (if head == 0 then capacity else head) - 1
					values[head + 1] = newPos
					size += 1
					reached[at - w] = new
					writei32(weights, newPos * 4, new + base)
				end
			end
		end
	end

	frontier.size, frontier.head, frontier.tail = size, head, tail

	-- there WERE some things in the frontier, but now they are gone, so the path is done; copy over latest data
	if size == 0 then
		buffer.copy(path.completeWeights, 0, weights)
		path.completed += 1
		path.hasComplete = true
	end
end

-- Created a new flowfield that aims to get to a certain target for a certain team.
local function registerPath(self: Pathfinder, path: Flowfield)
	path.lastUpdateTime = PathClock.ticks;
	(path :: any):setup()

	self.threadList:add(path)

	-- add to main thread's list of paths
	self.mainList:add(path)

	-- fill with impassables by default (-1: every byte 255)
	buffer.fill(path.weights, 0, 255)

	-- add targets
	for i = 0, path.targets.size - 1 do
		local pos = path.targets:get(i)
		writei32(path.weights, pos * 4, 0)
		path.frontier:addFirst(pos)
	end
end

-- Runs a path's search to its end, for the same weights as updateFrontier's. That one takes the tiles in the order they
-- were found, and each again whenever a cheaper way to it turns up, which on a large map is many times for most. Once
-- nothing is left to take, a tile's weight is that of its cheapest way whatever the order was. So this takes the cheapest
-- first, and each tile once.
--
-- The targets come first, as upstream takes them: one is given a weight of its own when a neighbor reaches it, so what
-- a target passes on depends on whether another beside it was taken before.
local function finishSearch(self: Pathfinder, path: Flowfield)
	local frontier = path.frontier
	updateFrontier(self, path, frontier.size)

	local tiles, weights, reached = self.tiles, path.weights, path.reached
	local cost, team, base = path.cost, path.team.id, path.search * SEARCH
	local w = path.width
	local count = w * path.height
	local costs: { [number]: number } = {}

	-- The tiles to take, by their weight.
	local found: { [number]: { number } } = {}
	local left = 0
	local function add(tile: number, weight: number)
		local same = found[weight]
		if same == nil then
			found[weight] = { tile }
		else
			table.insert(same, tile)
		end
		left += 1
	end
	while frontier.size > 0 do
		local tile = frontier:removeLast()
		add(tile, readi32(weights, tile * 4))
	end

	local steps = 0
	local weight = 0
	while left > 0 do
		local same = found[weight]
		if same == nil then
			weight += 1
			continue
		end
		found[weight] = nil
		left -= #same
		for _, tile in same do
			steps += 1
			if steps % REST == 0 then
				Threads.rest()
			end
			-- A cheaper way was found since.
			if readi32(weights, tile * 4) ~= weight then
				continue
			end
			local x = tile % w
			for i = 0, 3 do
				local newPos: number
				if i == 0 then
					newPos = if x + 1 < w then tile + 1 else -1
				elseif i == 1 then
					newPos = if tile + w < count then tile + w else -1
				elseif i == 2 then
					newPos = if x > 0 then tile - 1 else -1
				else
					newPos = tile - w
				end
				if newPos < 0 then
					continue
				end

				local old = reached[newPos + w + 1] + base
				if old <= weight then
					continue
				end
				local other = readi32(tiles, newPos * 4)
				local otherCost = costs[other]
				if otherCost == nil then
					otherCost = cost(team, other)
					costs[other] = otherCost
				end
				if otherCost ~= impassable then
					local newCost = weight + otherCost
					if old > newCost then
						writei32(weights, newPos * 4, newCost)
						reached[newPos + w + 1] = newCost - base
						add(newPos, newCost)
					end
				end
			end
		end
	end

	buffer.copy(path.completeWeights, 0, weights)
	path.completed += 1
	path.hasComplete = true
end

local function preloadPath(self: Pathfinder, path: Flowfield)
	(path :: any):updateTargetPositions()
	registerPath(self, path)
	if path.frontier.size > 0 then
		finishSearch(self, path)
	end
end

function Pathfinder.new(): Pathfinder
	local self = setmetatable(
		{
			tiles = buffer.create(0),
			known = nil :: buffer?,
			tileCount = 0,
			cache = {},
			threadList = Seq.new(),
			mainList = Seq.new(),
			queue = {},
			running = false,
			changed = 0,
			tmpArray = IntSeq.new(),
			needsRefresh = false,
			-- Upstream's 0 is long before any time the clock gives.
			lastRefreshTime = -math.huge,
		} :: Fields,
		Pathfinder
	)

	Events.on(EventType.WorldLoadEvent, function()
		stop(self)

		local Vars = vars()
		local world, state = Vars.world, Vars.state

		-- reset and update internal tile array
		self.tileCount = world:width() * world:height()
		self.tiles = buffer.create(self.tileCount * 4)
		self.changed += 1
		Pathfinder.wwidth = world:width()
		Pathfinder.wheight = world:height()
		self.threadList = Seq.new()
		self.mainList = Seq.new()
		clearCache(self)

		self.known = nil
		if isClient() then
			-- It finds no ways, and updateTile does nothing there. get() is asked for a few tiles that units walk on.
			self.known = buffer.create(self.tileCount)
		else
			Threads.rest()
			self:packTiles(world.tiles)
			Threads.rest()
		end

		-- don't bother setting up paths unless necessary
		if state.rules.waveTeam:needsFlowField() and not isClient() then
			preloadPath(self, self:getField(state.rules.waveTeam, Pathfinder.costGround, Pathfinder.fieldCore))
			Log.debug("Preloading ground enemy flowfield.")

			-- preload water on naval maps
			if
				Vars.spawner:getSpawns():containsBoolf(function(t: any): boolean
					return t:floor().isLiquid
				end)
			then
				preloadPath(self, self:getField(state.rules.waveTeam, Pathfinder.costNaval, Pathfinder.fieldCore))
				Log.debug("Preloading naval enemy flowfield.")
			end
		end

		start(self)
	end)

	Events.on(EventType.ResetEvent, function()
		stop(self)
	end)

	Events.on(EventType.TileChangeEvent, function(event: any)
		if vars().state:isEditor() then
			return
		end

		self:updateTile(event.tile)
	end)

	-- remove nearSolid flag for tiles
	Events.on(EventType.TilePreChangeEvent, function(event: any)
		if vars().state:isEditor() then
			return
		end

		local tile = event.tile

		if tile:solid() then
			for i = 0, 3 do
				local other = tile:nearby(i)
				if other ~= nil then
					-- other tile needs to update its nearSolid to be false if it's not solid and this tile just got
					-- un-solidified
					if not other:solid() then
						local otherNearSolid = false
						for j = 0, 3 do
							local othernear = other:nearby(j)
							if othernear ~= nil and othernear:solid() then
								otherNearSolid = true
								break
							end
						end
						local arr = other:array()
						-- the other tile is no longer near solid, remove the solid bit
						if not otherNearSolid and self.tileCount > arr then
							self.changed += 1
							writei32(
								self.tiles,
								arr * 4,
								band(readi32(self.tiles, arr * 4), bnot(PathTile.bitMaskNearSolid))
							)
						end
					end
				end
			end
		end
	end)

	Events.run(EventType.Trigger.beforeGameUpdate, PathClock.begin)

	Events.run(EventType.Trigger.afterGameUpdate, function()
		-- Upstream's clock moves by itself.
		PathClock.advance()

		if not self.needsRefresh then
			return
		end

		if PathClock.millisSince(self.lastRefreshTime) < refreshIntervalMs then
			return
		end

		self.lastRefreshTime = PathClock.ticks
		self.needsRefresh = false

		for _, path in self.mainList do
			-- paths with a refresh rate should not be updated by tiles changing
			if path ~= nil and path:needsRefresh() then
				-- TODO: this is super slow and forces a refresh for every tile changed!
				path:updateTargetPositions()
			end
		end

		-- mark every flow field as dirty, so it updates when it's done
		table.insert(self.queue, function()
			for _, data in self.threadList do
				data.dirty = true
			end
		end)
	end)

	-- The thread: a pass each update, which is its updateInterval (1000 / 60 ms).
	Events.run(EventType.Trigger.afterGameUpdate, function()
		if self.running then
			self:run()
		end
	end)

	return self
end

-- Packs a tile into its internal representation.
local CoreBlock: any = nil

function Pathfinder.packTile(self: Pathfinder, tile: any): number
	local isNearLiquid, isNearSolid, isNearLegSolid, isNearGround = false, false, false, false
	local isSolid, allDeep = tile:solid(), tile:isDeep()
	local nearDeep = allDeep

	for i = 0, 3 do
		local other = tile:nearby(i)
		if other ~= nil then
			local floor = other:floor()
			local osolid = other:solid()
			local isDeep = other:isDeep()
			if floor.isLiquid and isDeep then
				isNearLiquid = true
			end
			-- TODO potentially strange behavior when teamPassable is false for other teams?
			if osolid and not other:block().teamPassable then
				isNearSolid = true
			end
			if not floor.isLiquid then
				isNearGround = true
			end
			if not isDeep then
				allDeep = false
			else
				nearDeep = true
			end
			if other:legSolid() then
				isNearLegSolid = true
			end

			-- other tile is now near solid
			if isSolid and not tile:block().teamPassable and other:array() < self.tileCount then
				local arr = other:array() * 4
				self.changed += 1
				writei32(self.tiles, arr, bor(readi32(self.tiles, arr), PathTile.bitMaskNearSolid))
			end
		end
	end

	-- check diagonals for allDeep
	if allDeep then
		for i = 1, 4 do
			local other = tile:nearby(Geometry.d8edgeField[i])
			if other ~= nil and not other:isDeep() then
				allDeep = false
				break
			end
		end
	end

	local tid = tile:getTeamID()
	-- Kept: this runs for each tile of a map, and under Lune each call of require reads the disk.
	CoreBlock = CoreBlock or (require :: any)("../world/blocks/storage/CoreBlock")

	return PathTile.get(
		if tile.build == nil
				or not isSolid
				or CoreBlock.instanceOf(tile:block())
			then 0
			else math.min(Num.toInt(Num.f32(tile.build.health / 40)), 80),
		-- use teamid = 255 when core capture is enabled to mark out derelict structures
		if tid == 0 and tile.build ~= nil and vars().state.rules.coreCapture then 255 else tid,
		isSolid,
		tile:floor().isLiquid and not tile:block().solid,
		tile:legSolid(),
		isNearLiquid,
		isNearGround,
		isNearSolid,
		isNearLegSolid,
		tile:isDeep(),
		tile:floor():damages(),
		allDeep,
		nearDeep,
		tile:block().teamPassable
	)
end

-- What packTile asks of a tile's neighbors, as bits.
local SOLID, DEEP, LEG_SOLID, LIQUID, PASSABLE = 1, 2, 4, 8, 16
-- And of the tile itself.
local OPEN_LIQUID, DAMAGES = 32, 64
-- For a neighbor outside of the map.
local NO_TILE = 128

-- Not upstream's: packTile of every tile, for the loop of WorldLoadEvent. packTile asks each tile the same questions for
-- each of its neighbors. This asks each tile once, which takes a third of the time: a big map's load was half that loop.
-- Marking the neighbors of a solid tile as near a solid one isn't needed here, since each of them finds that by itself.
function Pathfinder.packTiles(self: Pathfinder, tiles: any)
	local width, count = Pathfinder.wwidth, self.tileCount
	local height = Pathfinder.wheight
	local out = self.tiles
	local facts = buffer.create(count)
	-- The facts of a tile without a building, by its floor and its block, and by whether its data makes it solid for legs.
	local ofKind: { [number]: number } = {}
	for i = 0, count - 1 do
		if i % width == 0 then
			Threads.rest()
		end
		local tile = tiles:geti(i)
		local floor, block = tile:floor(), tile:block()
		local kind = -1
		if tile.build == nil then
			kind = (floor.id * 65536 + block.id) * 2 + (if tile.data >= 2 then 1 else 0)
			local known = ofKind[kind]
			if known ~= nil then
				buffer.writeu8(facts, i, known)
				continue
			end
		end
		local fact = (if tile:solid() then SOLID else 0)
			+ (if tile:isDeep() then DEEP else 0)
			+ (if tile:legSolid() then LEG_SOLID else 0)
			+ (if floor.isLiquid then LIQUID else 0)
			+ (if block.teamPassable then PASSABLE else 0)
			+ (if floor.isLiquid and not block.solid then OPEN_LIQUID else 0)
			+ (if floor:damages() then DAMAGES else 0)
		buffer.writeu8(facts, i, fact)
		if kind ~= -1 then
			ofKind[kind] = fact
		end
	end

	CoreBlock = CoreBlock or (require :: any)("../world/blocks/storage/CoreBlock")
	local coreCapture = vars().state.rules.coreCapture
	-- PathTile.get's answers for tiles without health, by its other parameters: a map has few different ones.
	local packed: { [number]: number } = {}
	-- And for tiles without a building, by its facts and its four neighbors'.
	local around: { [number]: number } = {}
	for i = 0, count - 1 do
		if i % width == 0 then
			Threads.rest()
		end
		local tile = tiles:geti(i)
		local x = i % width
		local y = i // width
		local fact = buffer.readu8(facts, i)

		-- A deep tile's answer can depend on the four beyond as well.
		local sides = -1
		if tile.build == nil and band(fact, DEEP) == 0 then
			sides = fact
				+ (if x + 1 < width then buffer.readu8(facts, i + 1) else NO_TILE) * 256
				+ (if y + 1 < height then buffer.readu8(facts, i + width) else NO_TILE) * 65536
				+ (if x > 0 then buffer.readu8(facts, i - 1) else NO_TILE) * 16777216
				+ (if y > 0 then buffer.readu8(facts, i - width) else NO_TILE) * 4294967296
			local known = around[sides]
			if known ~= nil then
				writei32(out, i * 4, known)
				continue
			end
		end
		local isSolid, isDeep = band(fact, SOLID) ~= 0, band(fact, DEEP) ~= 0
		local isNearLiquid, isNearSolid, isNearLegSolid, isNearGround = false, false, false, false
		local allDeep, nearDeep = isDeep, isDeep
		for side = 0, 3 do
			local at
			if side == 0 then
				at = if x + 1 < width then i + 1 else -1
			elseif side == 1 then
				at = if y + 1 < height then i + width else -1
			elseif side == 2 then
				at = if x > 0 then i - 1 else -1
			else
				at = if y > 0 then i - width else -1
			end
			if at ~= -1 then
				local other = buffer.readu8(facts, at)
				if band(other, LIQUID + DEEP) == LIQUID + DEEP then
					isNearLiquid = true
				end
				if band(other, SOLID + PASSABLE) == SOLID then
					isNearSolid = true
				end
				if band(other, LIQUID) == 0 then
					isNearGround = true
				end
				if band(other, DEEP) == 0 then
					allDeep = false
				else
					nearDeep = true
				end
				if band(other, LEG_SOLID) ~= 0 then
					isNearLegSolid = true
				end
			end
		end
		if allDeep then
			for dy = -1, 1, 2 do
				for dx = -1, 1, 2 do
					local ox, oy = x + dx, y + dy
					if
						ox >= 0
						and oy >= 0
						and ox < width
						and oy < height
						and band(buffer.readu8(facts, ox + oy * width), DEEP) == 0
					then
						allDeep = false
					end
				end
			end
		end

		local tid, build, block = tile:getTeamID(), tile.build, tile:block()
		local life = if build == nil
				or not isSolid
				or CoreBlock.instanceOf(block)
			then 0
			else math.min(Num.toInt(Num.f32(build.health / 40)), 80)
		if tid == 0 and build ~= nil and coreCapture then
			tid = 255
		end
		local isLiquid, hurts = band(fact, OPEN_LIQUID) ~= 0, band(fact, DAMAGES) ~= 0
		local key = tid * 128 + fact
		key = key * 2 + (if isNearLiquid then 1 else 0)
		key = key * 2 + (if isNearGround then 1 else 0)
		key = key * 2 + (if isNearSolid then 1 else 0)
		key = key * 2 + (if isNearLegSolid then 1 else 0)
		key = key * 2 + (if allDeep then 1 else 0)
		key = key * 2 + (if nearDeep then 1 else 0)
		local value: number? = if life == 0 then packed[key] else nil
		if value == nil then
			local made = PathTile.get(
				life,
				tid,
				isSolid,
				isLiquid,
				band(fact, LEG_SOLID) ~= 0,
				isNearLiquid,
				isNearGround,
				isNearSolid,
				isNearLegSolid,
				isDeep,
				hurts,
				allDeep,
				nearDeep,
				band(fact, PASSABLE) ~= 0
			)
			if life == 0 then
				packed[key] = made
			end
			value = made
		end
		if sides ~= -1 then
			around[sides] = value :: number
		end
		writei32(out, i * 4, value :: number)
	end
end

function Pathfinder.get(self: Pathfinder, x: number, y: number): number
	local at = x + y * Pathfinder.wwidth
	local known = self.known
	if known ~= nil and buffer.readu8(known, at) == 0 then
		buffer.writeu8(known, at, 1)
		writei32(self.tiles, at * 4, self:packTile(vars().world.tiles:geti(at)))
	end
	return readi32(self.tiles, at * 4)
end

-- Update a tile in the internal pathfinding grid. Causes a complete pathfinding recalculation.
function Pathfinder.updateTile(self: Pathfinder, tile: any)
	if isClient() then
		return
	end

	tile:getLinkedTiles(function(t: any)
		local pos = t:array()
		if pos < self.tileCount then
			writei32(self.tiles, pos * 4, self:packTile(t))
			self.changed += 1
		end
	end)

	vars().controlPath:updateTile(tile)

	-- queue a refresh sometime in the future
	self.needsRefresh = true
end

-- One pass of the thread's loop.
function Pathfinder.run(self: Pathfinder)
	if isClient() then
		return
	end
	if vars().state:isPlaying() then
		-- TaskQueue.run: what a task posts waits for the next pass.
		local tasks = self.queue
		self.queue = {}
		for _, task_ in tasks do
			task_()
		end

		-- each update time (not total!) no longer than maxSteps
		for _, data in self.threadList do
			-- if it's dirty and there is nothing to update, begin updating once more
			if data.dirty and data.frontier.size == 0 then
				updateTargets(data)
				data.dirty = false
			end

			updateFrontier(self, data, PathClock.maxSteps)
		end
	end
end

function Pathfinder.getField(self: Pathfinder, team: any, costType: number, fieldType: number): any
	local byCost = self.cache[team.id]
	if byCost == nil then
		byCost = {}
		self.cache[team.id] = byCost
	end
	local byField = byCost[costType]
	if byField == nil then
		byField = {}
		byCost[costType] = byField
	end
	local found = byField[fieldType]
	if found == nil then
		local field = Pathfinder.fieldTypes:get(fieldType)()
		field.team = team
		field.cost = Pathfinder.costTypes:get(costType)
		field.targets:clear()
		field:getPositions(field.targets)

		byField[fieldType] = field
		table.insert(self.queue, function()
			registerPath(self, field)
		end)
		return field
	end
	return found
end

local NOWHERE: { any } = {}

-- Gets next tile to travel to. diagonals is true unless given.
function Pathfinder.getTargetTile(
	self: Pathfinder,
	tile: any,
	path: any,
	diagonals: boolean?,
	avoidanceId: number?
): any
	if tile == nil then
		return nil
	end

	-- uninitialized flowfields are not applicable
	-- also ignore paths with no targets, there is no destination
	if not path.initialized or path.targets.size == 0 then
		return tile
	end

	-- if refresh rate is positive, queue a refresh
	if
		path.refreshRate > 0
		and path.refreshRate ~= neverRefresh
		and PathClock.millisSince(path.lastUpdateTime) > path.refreshRate
		and path.frontier.size == 0
	then
		path.lastUpdateTime = PathClock.now()

		self.tmpArray:clear()
		path:getPositions(self.tmpArray)

		path:updateTargetPositions()

		-- queue an update
		table.insert(self.queue, function()
			updateTargets(path)
		end)
	end

	local Vars = vars()
	local world = Vars.world

	-- use complete weights if possible; these contain a complete flow field that is not being updated
	local values = if path.hasComplete then path.completeWeights else path.weights
	local res = path.resolution
	local ww = path.width
	local apos = idiv(tile.x, res) + idiv(tile.y, res) * ww
	local value = readi32(values, apos * 4)

	local points: { any } = if diagonals == false then Geometry.d4Field else Geometry.d8Field
	local id = if avoidanceId == nil then 0 else avoidanceId
	local avoid: buffer? = if id <= 0 then nil else Vars.avoidance:getAvoidance()

	local current = nil
	local tl = 0
	-- A unit asks in every tick, and is on a tile for ten or more. So does the next one that comes by.
	local keeps = avoid == nil and diagonals ~= false and path.hasComplete and res == 1
	if keeps then
		if path.nextsCompleted ~= path.completed or path.nextsChanged ~= self.changed then
			path.nexts, path.nextsCompleted, path.nextsChanged = {}, path.completed, self.changed
		end
		local known = path.nexts[apos]
		if known ~= nil then
			if known < 0 then
				return tile
			end
			current = world.tiles.array[known + 1]
			points = NOWHERE
		end
	end
	for _, point in points do
		local dx, dy = tile.x + point.x * res, tile.y + point.y * res

		local other = world:tile(dx, dy)
		if other == nil then
			continue
		end

		local packed = idiv(dx, res) + idiv(dy, res) * ww
		local avoidance = if avoid == nil then 0 elseif readi32(avoid, packed * 4) > 2147483647 - id then 1 else 0
		local cost = readi32(values, packed * 4) + avoidance

		if
			cost < value
			and avoidance == 0
			and (current == nil or cost < tl)
			and path:passable(packed)
			and not (
				point.x ~= 0
				and point.y ~= 0
				and (
					not path:passable(idiv(tile.x + point.x, res) + idiv(tile.y, res) * ww)
					or not path:passable(idiv(tile.x, res) + idiv(tile.y + point.y, res) * ww)
				)
			)
		then -- diagonal corner trap
			current = other
			tl = cost
		end
	end
	if keeps and points ~= NOWHERE then
		path.nexts[apos] = if current == nil or tl == impassable then -1 else current.x + current.y * ww
	end

	if
		current == nil
		or tl == impassable
		or (path.cost == costGroundType and current:dangerous() and not tile:dangerous())
	then
		return tile
	end

	return current
end

return Pathfinder
