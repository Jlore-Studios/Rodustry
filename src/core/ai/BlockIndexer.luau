--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/ai/BlockIndexer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by class or arity are one method; arrays start at 1; a host may rest at each row.

-- Class used for indexing special target blocks for AI: each team's buildings by flag, block and place, the ores of the
-- map by quadrant, and the damaged buildings.
--
-- The translation:
-- - The overloads that differ in arity or in an object's class are one method each: eachBlock(team, x, y, range, pred,
--   cons), eachBlock(teamc, range, pred, cons) and eachBlock(team, rect, pred, cons); findEnemyTile(team, x, y, range,
--   priority, pred, source) and findEnemyTile(team, x, y, range, pred); findTile's usePriority and source are optional;
--   findClosestOre(x, y, item) and findClosestOre(unit, item), and findClosestWallOre the same. getFlagged(team)
--   without a flag is upstream's private one: the team's list for every flag, by ordinal from 1.
-- - Teamc's team() is a read of the team field, as in every entity (docs/ENTITY_COMPONENTS.md).
-- - Java's arrays by item, team, block or flag are Luau arrays, from 1. ores and wallOres hold an item's quadrants in one
--   table, at qx * quadHeight + qy, in place of an array by qx of arrays by qy.
-- - eachBlock with mendable, a mend projector's own predicate, asks first whether any damaged building is in range.
-- - eachBlock with boostable, an overdrive projector's, keeps what it found until the team's tree changes.
-- - Each team's tree of buildings has its reach: the edges of all that was put in it. findTile and allBuildings, which
--   ask every team, pass over a tree that they are out of reach of. Upstream walks it, and finds nothing. (bench/)
local BlockFlag = require("../world/meta/BlockFlag")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Geometry = require("../arc/math/geom/Geometry")
local Idle = require("../entities/Idle")
local IntSeq = require("../arc/struct/IntSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local QuadTree = require("../arc/math/geom/QuadTree")
local Ranged = require("../logic/Ranged")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Squares = require("../entities/Squares")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")
local UnitSorts = require("../entities/UnitSorts")
local Vars = require("../Vars")
local Zones = require("../entities/Zones")

local idiv = Num.idiv

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

-- Size of one quadrant.
local quadrantSize = 20
local rect = Rect.new()
local returnBool = false

local BlockIndexer = {}
BlockIndexer.__index = BlockIndexer

-- An item's quadrants, each a list of tile positions.
type Quadrants = { [number]: IntSeq.IntSeq? }

-- A team's buildings that are damaged, as eachMendable has them: no particular order, and each one's place in the list.
type Hurt = { list: { any }, at: { [any]: number }, asked: number }

type Fields = {
	quadWidth: number,
	quadHeight: number,
	-- Stores all ore quadrants on the map. Maps ID to qX to qY to a list of tiles with that ore.
	ores: { [number]: Quadrants }?,
	wallOres: { [number]: Quadrants }?,
	-- How many items ores and wallOres were made for (the length of Java's arrays).
	oreCount: number,
	-- Stores all damaged tile entities by team.
	damagedTiles: { [number]: Seq.Seq? },
	hurt: { [number]: Hurt? },
	-- By team: how often its tree of buildings changed.
	changes: { [number]: number },
	-- All ores present on the map - can be wall or floor.
	allPresentOres: Seq.Seq,
	-- All ores available on this map.
	allOres: ObjectIntMap.ObjectIntMap,
	allWallOres: ObjectIntMap.ObjectIntMap,
	-- Stores teams that are present here as tiles.
	activeTeams: Seq.Seq,
	-- Maps teams to a map of flagged tiles by flag.
	flagMap: { { Seq.Seq } },
	-- Counts whether a certain floor is present in the world upon load.
	blocksPresent: { boolean }?,
	-- Array used for returning and reusing.
	breturnArray: Seq.Seq,
	-- Maps block flag to a list of floor tiles that have it.
	floorMap: { [number]: Seq.Seq? }?,
	-- The reach of each team's tree, by the team's id + 1. Not upstream's.
	reaches: { [number]: Reach? },
	-- Which teams have buildings where, and by building what it found last (findEnemyTile). Not upstream's.
	squares: Squares.Squares,
	kept: { [any]: Kept },
}

-- What a building that looks for enemies' buildings found last, by all that its answer goes by. `puts` is the count of its squares then.
-- Of two that are as near, the tree has one first, and any change may turn that around: then `tied` is true.
type Kept = {
	puts: number,
	tied: boolean,
	team: any,
	x: number,
	y: number,
	range: number,
	pred: any,
	source: any,
	capture: boolean,
	-- the building, and its id, its priority and how far it is
	found: any,
	id: number?,
	rank: number,
	distance: number,
}
-- Whether findTile's last search met another building that was as near as the one that it found.
local tied = false

-- The edges of the hitboxes that were put in a tree since it was empty.
type Reach = { tree: any, left: number, bottom: number, right: number, top: number }

export type BlockIndexer = typeof(setmetatable({} :: Fields, BlockIndexer))

-- The tree of turrets by the square around their range.
local TurretQuadtree = setmetatable({}, QuadTree) :: any
TurretQuadtree.__index = TurretQuadtree
BlockIndexer.TurretQuadtree = TurretQuadtree

function TurretQuadtree.new(bounds: Rect.Rect): any
	return setmetatable(QuadTree.new(bounds) :: any, TurretQuadtree)
end

function TurretQuadtree.hitbox(_self: any, build: any)
	QuadTree.tmp:setCentered(build.x, build.y, f32(build:range() * 2))
end

function TurretQuadtree.newChild(_self: any, bounds: Rect.Rect): any
	return TurretQuadtree.new(bounds)
end

-- The list of an item's quadrant, made if it isn't there.
local function quadrant(self: BlockIndexer, ores: { [number]: Quadrants }, item: any, qx: number, qy: number): any
	local quads = ores[item.id + 1]
	if quads == nil then
		quads = {}
		ores[item.id + 1] = quads
	end
	local at = qx * self.quadHeight + qy
	local list = quads[at]
	if list == nil then
		local made = IntSeq.new(false, 16)
		quads[at] = made
		return made
	end
	return list
end

-- The list of an item's quadrant, or nil.
local function quadrantOrNil(self: BlockIndexer, ores: { [number]: Quadrants }?, item: any, qx: number, qy: number): any
	local quads = if ores == nil then nil else ores[item.id + 1]
	return if quads == nil then nil else quads[qx * self.quadHeight + qy]
end

function BlockIndexer.new(): BlockIndexer
	local self = setmetatable(
		{
			quadWidth = 0,
			quadHeight = 0,
			ores = nil,
			wallOres = nil,
			oreCount = 0,
			damagedTiles = {},
			hurt = {},
			changes = {},
			allPresentOres = Seq.new(),
			allOres = ObjectIntMap.new(),
			allWallOres = ObjectIntMap.new(),
			activeTeams = Seq.new(),
			flagMap = {},
			blocksPresent = nil,
			breturnArray = Seq.new(),
			floorMap = nil,
			reaches = {},
			squares = Squares.new(),
			kept = {},
		} :: Fields,
		BlockIndexer
	)
	self:clearFlags()

	Events.on(EventType.TilePreChangeEvent, function(event: any)
		self:removeIndex(event.tile)
	end)

	Events.on(EventType.TileChangeEvent, function(event: any)
		self:addIndex(event.tile)
	end)

	Events.on(EventType.TileFloorChangeEvent, function(event: any)
		self:removeFloorIndex(event.tile, event.previous)
		self:addFloorIndex(event.tile, event.floor)
	end)

	Events.on(EventType.WorldLoadEvent, function()
		local world, state, content = Vars.world, Vars.state, Vars.content

		self.damagedTiles = {}
		self.hurt = {}
		Zones.cleared()
		self.squares:clear()
		self.kept = {}
		self.floorMap = {}
		self.activeTeams = Seq.new()
		self.reaches = {}

		self:clearFlags()

		self.allOres:clear()
		self.allWallOres:clear()
		local ores: { [number]: Quadrants }, wallOres: { [number]: Quadrants } = {}, {}
		self.ores, self.wallOres = ores, wallOres
		self.oreCount = content:items().size
		self.quadWidth = Mathf.ceil(f32(world:width() / quadrantSize))
		self.quadHeight = Mathf.ceil(f32(world:height() / quadrantSize))
		self.blocksPresent = table.create(content:blocks().size, false)

		-- so WorldLoadEvent gets called twice sometimes... ugh
		-- Upstream makes the data of those that have none here. Teams.updateTeamStats would go over it in each tick.
		for _, team in Team.all do
			local data = state.teams:getOrNull(team)
			if data ~= nil then
				if data.buildingTree ~= nil then
					data.buildingTree:clear()
					self:notifyChanged(team)
				end
				if data.turretTree ~= nil then
					data.turretTree:clear()
				end
			end
		end

		local air = content:block("air")
		-- What a tile drops, by its floor, overlay and block, which is all it depends on; false for nothing.
		local drops: { [number]: any } = {}
		for _, tile in world.tiles do
			if tile.x == 0 then
				Threads.rest()
			end

			local floor, block = tile:floor(), tile:block()
			if floor.flags.size > 0 then
				self:addFloorIndex(tile, floor)
			end

			local kind = floor.id + tile:overlay().id * 65536 + block.id * 4294967296
			local drop = drops[kind]
			-- Of a tile without a building, and of a building's further ones, process() only notes which blocks there are.
			if drop == nil or (tile.build ~= nil and tile.build.tile == tile) then
				self:process(tile)
			end
			if drop == nil then
				drop = (if block == air then tile:drop() else tile:wallDrop()) or false
				drops[kind] = drop
			end
			if not drop then
				continue
			end

			if block == air then
				if drop ~= nil and self.oreCount > drop.id then
					-- add position of quadrant to list
					local qx, qy = idiv(tile.x, quadrantSize), idiv(tile.y, quadrantSize)
					quadrant(self, ores, drop, qx, qy):add(tile:pos())
					self.allOres:increment(drop)
				end
			else
				if drop ~= nil and self.oreCount > drop.id then
					-- add position of quadrant to list
					local qx, qy = idiv(tile.x, quadrantSize), idiv(tile.y, quadrantSize)
					quadrant(self, wallOres, drop, qx, qy):add(tile:pos())
					self.allWallOres:increment(drop)
				end
			end
		end

		self:updatePresentOres()

		for _, team in Team.all do
			local data = state.teams:getOrNull(team)

			-- Each team is asked for its rules, data or not: that makes them, and a save and a world that is sent have what is made.
			if team:rules().prebuildAi and data ~= nil and data:hasCore() then
				(require :: any)("./types/PrebuildAI").sortPlans(data.plans)
			end
		end
	end)

	return self
end

function BlockIndexer.getAllPresentOres(self: BlockIndexer): Seq.Seq
	return self.allPresentOres
end

function BlockIndexer.updatePresentOres(self: BlockIndexer)
	self.allPresentOres:clear()
	for _, item in Vars.content:items() do
		if self:hasOre(item) or self:hasWallOre(item) then
			self.allPresentOres:add(item)
		end
	end
end

function BlockIndexer.removeFloorIndex(self: BlockIndexer, tile: any, floor: any)
	if floor.flags.size == 0 or self.floorMap == nil then
		return
	end

	for _, flag in floor.flags.array do
		self:getFlaggedFloors(flag):remove(tile)
	end
end

function BlockIndexer.addFloorIndex(self: BlockIndexer, tile: any, floor: any)
	if floor.flags.size == 0 or not floor:shouldIndex(tile) or self.floorMap == nil then
		return
	end

	for _, flag in floor.flags.array do
		self:getFlaggedFloors(flag):add(tile)
	end
end

function BlockIndexer.getFlaggedFloors(self: BlockIndexer, flag: any): Seq.Seq
	local floorMap = self.floorMap :: { [number]: Seq.Seq? }
	local floors = floorMap[flag.ordinal + 1]
	if floors == nil then
		local made = Seq.new(false)
		floorMap[flag.ordinal + 1] = made
		return made
	end
	return floors
end

-- Removes build from an unordered list, using the index the building remembers for it if that is right. field is where
-- the building remembers it: indexerBuildIndex or indexerBuildTypeIndex.
local function removeIndexed(list: Seq.Seq, build: any, field: string)
	local index = build[field]
	if not (index < list.size and list:get(index) == build) then
		index = list:indexOf(build)
		if index == -1 then
			return
		end
	end
	list:removeInt(index)
	-- update index of the building placed in the new position
	if index < list.size then
		list:get(index)[field] = index
	end
end

local function forget(hurt: Hurt, build: any)
	local at = hurt.at
	local place = at[build]
	if place ~= nil then
		local list = hurt.list
		local last = list[#list]
		list[place], at[last] = last, place
		list[#list], at[build] = nil, nil
	end
end

-- A building came to a team's tree, or left it.
function BlockIndexer.notifyChanged(self: BlockIndexer, team: any)
	self.changes[team.id + 1] = (self.changes[team.id + 1] or 0) + 1
end

-- Whoever takes health from a building tells of it here, or by healthChanged, which does: eachBlock finds mend projectors no others.
function BlockIndexer.notifyHurt(self: BlockIndexer, build: any)
	-- a turret's unit has its health
	Idle.wake(build)
	if not build:damaged() then
		return
	end
	local hurt = self.hurt[build.team.id + 1]
	if hurt == nil then
		hurt = { list = {}, at = {}, asked = 0 }
		self.hurt[build.team.id + 1] = hurt
	end
	local list, at = (hurt :: Hurt).list, (hurt :: Hurt).at
	if at[build] == nil then
		table.insert(list, build)
		at[build] = #list
	end
end

function BlockIndexer.removeIndex(self: BlockIndexer, tile: any)
	local team = tile:team()
	if tile.build ~= nil and tile:isCenter() then
		local build = tile.build
		local flags = tile:block().flags
		local data = team:data()
		self.kept[build] = nil

		if flags.size > 0 then
			for _, flag in flags.array do
				self:getFlagged(team)[flag.ordinal + 1]:remove(build)
			end
		end

		removeIndexed(data.buildings, build, "indexerBuildIndex")
		removeIndexed(data:getBuildings(build.block), build, "indexerBuildTypeIndex")

		data.unitCap -= tile:block().unitCapModifier

		if data.buildingTree ~= nil and data.buildingTree:remove(build) then
			Zones.built(build, team.id, -1)
			build:hitbox(rect)
			self.squares:put(team.id, rect.x, rect.y, rect.x + rect.width, rect.y + rect.height, -1)
			self.squares:changed(-1, team.id, build.x, build.y, rect.width / 2, build.block.priority, build.id)
			self:notifyChanged(team)
		end
		local hurt = self.hurt[team.id + 1]
		if hurt ~= nil then
			forget(hurt, build)
		end

		if data.turretTree ~= nil and build.block.attacks then
			data.turretTree:remove(build)
		end

		-- unregister damaged buildings if applicable
		local damaged = self.damagedTiles[team.id + 1]
		if build.wasDamaged and damaged ~= nil then
			damaged:remove(build)
		end

		build.wasDamaged = false
	end
end

function BlockIndexer.addIndex(self: BlockIndexer, base: any)
	self:process(base)

	local air = Vars.content:block("air")
	base:getLinkedTiles(function(tile: any)
		local drop, wallDrop = tile:drop(), tile:wallDrop()
		if drop == nil and wallDrop == nil then
			return
		end
		local qx, qy = idiv(tile.x, quadrantSize), idiv(tile.y, quadrantSize)
		local pos = tile:pos()

		if tile:block() == air then
			if drop ~= nil and self.oreCount > drop.id then -- floor
				if quadrant(self, self.ores :: any, drop, qx, qy):addUnique(pos) then
					local old = self.allOres:increment(drop) -- increment ore count only if not already counted
					if old == 0 then
						self:updatePresentOres()
					end
				end
			end
			if wallDrop ~= nil then -- wall
				local list = quadrantOrNil(self, self.wallOres, wallDrop, qx, qy)
				if list ~= nil and list:removeValue(pos) then
					local old = self.allWallOres:increment(wallDrop, -1)
					if old == 1 then
						self:updatePresentOres()
					end
				end
			end
		else
			if wallDrop ~= nil and self.oreCount > wallDrop.id then -- wall
				if quadrant(self, self.wallOres :: any, wallDrop, qx, qy):addUnique(pos) then
					local old = self.allWallOres:increment(wallDrop) -- increment ore count only if not already counted
					if old == 0 then
						self:updatePresentOres()
					end
				end
			end

			if drop ~= nil then -- floor
				local list = quadrantOrNil(self, self.ores, drop, qx, qy)
				if list ~= nil and list:removeValue(pos) then
					local old = self.allOres:increment(drop, -1)
					if old == 1 then
						self:updatePresentOres()
					end
				end
			end
		end
	end)
end

-- Returns whether a certain block is anywhere on this map.
function BlockIndexer.isBlockPresent(self: BlockIndexer, block: any): boolean
	local present = self.blocksPresent
	return present ~= nil and block.id < #present and present[block.id + 1]
end

function BlockIndexer.clearFlags(self: BlockIndexer)
	for i = 1, #Team.all do
		local flags = table.create(#BlockFlag.all)
		for j = 1, #BlockFlag.all do
			flags[j] = Seq.new()
		end
		self.flagMap[i] = flags
	end
end

-- Returns whether this item is present on this map.
function BlockIndexer.hasOre(self: BlockIndexer, item: any): boolean
	return self.allOres:get(item) > 0
end

-- Returns whether this item is present on this map as a wall ore.
function BlockIndexer.hasWallOre(self: BlockIndexer, item: any): boolean
	return self.allWallOres:get(item) > 0
end

-- Returns all damaged tiles by team.
function BlockIndexer.getDamaged(self: BlockIndexer, team: any): Seq.Seq
	local tiles = self.damagedTiles[team.id + 1]
	if tiles == nil then
		local made = Seq.new(false)
		self.damagedTiles[team.id + 1] = made
		return made
	end

	tiles:removeAll(function(b: any): boolean
		return not b:damaged()
	end)

	return tiles
end

-- Get all allied blocks with a flag.
function BlockIndexer.getFlagged(self: BlockIndexer, team: any, type: any?): any
	local flags = self.flagMap[team.id + 1]
	return if type == nil then flags else flags[type.ordinal + 1]
end

function BlockIndexer.findClosestFlag(self: BlockIndexer, x: number, y: number, team: any, flag: any): any?
	return Geometry.findClosest(x, y, self:getFlagged(team, flag))
end

-- Calls cons with what the search put in breturnArray, and empties it. Returns whether there was anything.
local function drain(self: BlockIndexer, cons: (any) -> ()): boolean
	local size = self.breturnArray.size
	local items = self.breturnArray.items
	for i = 1, size do
		cons(items[i])
		items[i] = nil
	end
	self.breturnArray.size = 0

	return size > 0
end

-- More than this isn't worth asking one after another.
local MANY = 100

-- Whether any of a team's damaged buildings is in range, or there are too many to tell. Forgets those that have healed.
local function anyHurt(hurt: Hurt, wx: number, wy: number, range: number): boolean
	local list = hurt.list
	if #list > MANY then
		-- Some of them may have healed. A few at a time get asked, here and in each search.
		for _ = 1, 8 do
			hurt.asked = hurt.asked % #list + 1
			local build = list[hurt.asked]
			if not build:damaged() then
				forget(hurt, build)
			end
		end
		return true
	end
	for i = #list, 1, -1 do
		local build = list[i]
		if not build:damaged() then
			forget(hurt, build)
		elseif build:within(wx, wy, f32(range + f32(build:hitSize() / 2))) then
			return true
		end
	end
	return false
end

-- What a mend projector heals.
function BlockIndexer.mendable(build: any): boolean
	return build:damaged() and not build:isHealSuppressed()
end

-- Which buildings an overdrive projector boosts.
function BlockIndexer.boostable(build: any): boolean
	return build.block.canOverdrive
end

-- eachBlock for an overdrive projector, which asks for the same thousand buildings with every charge. What it found is kept until
-- the team's tree of buildings changes.
local function eachBoostable(self: BlockIndexer, from: any, range: number, cons: (any) -> ()): boolean
	local team = from.team
	local wx: number, wy: number, buildings = from:getX(), from:getY(), team:data().buildingTree
	if buildings == nil then
		return false
	end
	local changes = self.changes[team.id + 1]
	-- a field of the projector, since a table by projector would hold it for ever: what it found leads back to it
	local held = rawget(from, "boostedOnes")
	if
		held == nil
		or held.tree ~= buildings
		or held.changes ~= changes
		or held.range ~= range
		or held.x ~= wx
		or held.y ~= wy
	then
		local found: { any } = {}
		local size = f32(range * 2)
		buildings:intersect(f32(wx - range), f32(wy - range), size, size, function(build: any)
			if
				build:within(wx, wy, f32(range + f32(build:hitSize() / 2)))
				and BlockIndexer.boostable(build)
				and not build.block.privileged
			then
				table.insert(found, build)
			end
		end)
		held = { tree = buildings, changes = changes, range = range, x = wx, y = wy, found = found }
		from.boostedOnes = held
	end
	for _, build in held.found do
		cons(build)
	end
	return #held.found > 0
end

-- eachBlock(from, range, BlockIndexer.mendable, cons). Few
-- are, and mostly none in reach: then it is done. Else health is what it asks for first, and the tree fills a list, which it
-- does faster than it calls.
local function eachMendable(self: BlockIndexer, from: any, range: number, cons: (any) -> ()): boolean
	local breturnArray = self.breturnArray
	breturnArray:clear()

	local wx: number, wy: number, buildings = from:getX(), from:getY(), from.team:data().buildingTree
	if buildings == nil then
		return false
	end
	local hurt = self.hurt[from.team.id + 1]
	if hurt == nil or not anyHurt(hurt, wx, wy, range) then
		return false
	end
	local size = f32(range * 2)
	buildings:intersect(f32(wx - range), f32(wy - range), size, size, breturnArray)
	local items, count = breturnArray.items, 0
	for i = 1, breturnArray.size do
		local build = items[i]
		items[i] = nil
		if
			build.health < build.maxHealth
			and build:within(wx, wy, f32(range + f32(build:hitSize() / 2)))
			and BlockIndexer.mendable(build)
			and not build.block.privileged
		then
			count += 1
			items[count] = build
		end
	end
	breturnArray.size = count
	return drain(self, cons)
end

-- eachBlock(team, wx, wy, range, pred, cons), where a nil team is any team; eachBlock(teamc, range, pred, cons); and
-- eachBlock(team, rect, pred, cons), which does not work with null teams.
function BlockIndexer.eachBlock(self: BlockIndexer, a: any, b: any, c: any, d: any, e: any?, f: any?): boolean
	local breturnArray = self.breturnArray

	if type(c) ~= "number" then
		local pred: (any) -> boolean, cons: (any) -> () = c, d
		if type(b) == "number" then
			if pred == BlockIndexer.mendable then
				return eachMendable(self, a, b, cons)
			elseif pred == BlockIndexer.boostable then
				return eachBoostable(self, a, b, cons)
			end
			return self:eachBlock(a.team, a:getX(), a:getY(), b, pred, cons)
		end

		if a == nil then
			return false
		end

		breturnArray:clear()

		local buildings = a:data().buildingTree
		if buildings == nil then
			return false
		end
		buildings:intersect(b, function(build: any)
			if pred(build) and not build.block.privileged then
				breturnArray:add(build)
			end
		end)
		return drain(self, cons)
	end

	local team, wx: number, wy: number, range: number = a, b, c, d
	local pred, cons = e :: (any) -> boolean, f :: (any) -> ()
	if team == nil then
		returnBool = false

		self:allBuildings(wx, wy, range, function(build: any)
			if pred(build) and not build.block.privileged then
				returnBool = true
				cons(build)
			end
		end)
		return returnBool
	end

	breturnArray:clear()

	local buildings = team:data().buildingTree
	if buildings == nil then
		return false
	end
	local size = f32(range * 2)
	buildings:intersect(f32(wx - range), f32(wy - range), size, size, function(build: any)
		if
			build:within(wx, wy, f32(range + f32(build:hitSize() / 2)))
			and pred(build)
			and not build.block.privileged
		then
			breturnArray:add(build)
		end
	end)
	return drain(self, cons)
end

-- Whether team's AI counts other as an enemy: a derelict building only is one while cores can be captured.
local function skipped(team: any, other: any): boolean
	return other == team or (other == Team.derelict and not Vars.state.rules.coreCapture)
end

-- Get all enemy blocks with a flag.
function BlockIndexer.getEnemy(self: BlockIndexer, team: any, type: any): Seq.Seq
	local breturnArray = self.breturnArray
	breturnArray:clear()
	local data = Vars.state.teams.present
	-- when team data is not initialized, scan through every team. this is terrible
	if data:isEmpty() then
		for _, enemy in Team.all do
			if not skipped(team, enemy) then
				breturnArray:addAll(self:getFlagged(enemy, type))
			end
		end
	else
		for i = 1, data.size do
			local enemy = data.items[i].team
			if not skipped(team, enemy) then
				breturnArray:addAll(self:getFlagged(enemy, type))
			end
		end
	end

	return breturnArray
end

function BlockIndexer.notifyHealthChanged(self: BlockIndexer, build: any)
	local damaged = build:damaged()
	self:notifyHurt(build)

	if build.wasDamaged ~= damaged then
		local tiles = (self.damagedTiles[build.team.id + 1] or Seq.new(false)) :: Seq.Seq
		self.damagedTiles[build.team.id + 1] = tiles

		if damaged then
			-- is now damaged, add to array
			tiles:add(build)
		else
			-- no longer damaged, remove
			tiles:remove(build)
		end

		build.wasDamaged = damaged
	end
end

-- Whether nothing in a team's tree touches the rectangle with these edges, going by the tree's reach. A tree that has no
-- reach, since something else filled it, isn't out of it.
local function outOfReach(
	self: BlockIndexer,
	team: any,
	tree: any,
	left: number,
	bottom: number,
	right: number,
	top: number
): boolean
	local reach = self.reaches[team.id + 1]
	return reach ~= nil
		and reach.tree == tree
		and (reach.left >= right or reach.right <= left or reach.bottom >= top or reach.top <= bottom)
end

-- Puts a building in its team's tree, and widens the tree's reach.
local function insert(self: BlockIndexer, team: any, tree: any, build: any)
	local reach = self.reaches[team.id + 1]
	if tree.totalObjects == 0 then
		reach = { tree = tree, left = math.huge, bottom = math.huge, right = -math.huge, top = -math.huge }
		self.reaches[team.id + 1] = reach
	end
	build:hitbox(rect)
	self.squares:put(team.id, rect.x, rect.y, rect.x + rect.width, rect.y + rect.height, 1)
	self.squares:changed(1, team.id, build.x, build.y, rect.width / 2, build.block.priority, build.id)
	if reach ~= nil and reach.tree == tree then
		reach.left = math.min(reach.left, rect.x)
		reach.bottom = math.min(reach.bottom, rect.y)
		reach.right = math.max(reach.right, f32(rect.x + rect.width))
		reach.top = math.max(reach.top, f32(rect.y + rect.height))
	end
	tree:insert(build)
	self:notifyChanged(team)
	self:notifyHurt(build)
	Zones.built(build, team.id, 1)
end

function BlockIndexer.allBuildings(self: BlockIndexer, x: number, y: number, range: number, cons: (any) -> ())
	local breturnArray = self.breturnArray
	breturnArray:clear()
	local width = f32(range * 2)
	local left, bottom = f32(x - range), f32(y - range)
	local right, top = f32(left + width), f32(bottom + width)
	for i = 1, self.activeTeams.size do
		local team = self.activeTeams.items[i]
		local buildings = team:data().buildingTree
		if buildings ~= nil and not outOfReach(self, team, buildings, left, bottom, right, top) then
			buildings:intersect(left, bottom, width, width, breturnArray)
		end
	end

	local items = breturnArray.items
	for i = 1, breturnArray.size do
		local b = items[i]
		if b ~= nil and b:within(x, y, f32(range + f32(b:hitSize() / 2))) then
			cons(b)
		end
		items[i] = nil
	end
	breturnArray.size = 0
end

-- Whether what a turret found last (Kept) is what it would find now.
local function stillKept(
	self: BlockIndexer,
	kept: Kept,
	team: any,
	x: number,
	y: number,
	range: number,
	pred: any,
	source: any
): boolean
	local squares = self.squares
	return kept.team == team
		and kept.x == x
		and kept.y == y
		and kept.range == range
		and kept.pred == pred
		and kept.source == source
		and kept.capture == Vars.state.rules.coreCapture
		and (
			if kept.tied
				then kept.puts == squares.puts
				else squares:holds(kept.puts, team.id, x, y, range, kept.id, kept.rank, kept.distance)
		)
end

-- findEnemyTile(team, x, y, range, priority, pred, source?) and findEnemyTile(team, x, y, range, pred).
-- A keeper, which isn't upstream's, is a building that looks from the same place again and again. It keeps what it found until a building
-- comes or goes near it. Its pred has to go by a building's block alone.
function BlockIndexer.findEnemyTile(
	self: BlockIndexer,
	team: any,
	x: number,
	y: number,
	range: number,
	a: any,
	b: ((any) -> boolean)?,
	source: any?,
	keeper: any?
): any?
	local priority: (any) -> number, pred: (any) -> boolean
	if b == nil then
		priority, pred = UnitSorts.buildingDefault, a
	else
		priority, pred = a, b
	end
	local target: any = nil
	local targetDist = 0

	if pred == UnitSorts.noBuilding then
		return nil
	end

	local kept: Kept? = nil
	-- one that stands on its tile is forgotten by removeIndex
	if
		keeper ~= nil
		and priority == UnitSorts.buildingDefault
		and keeper.tile ~= nil
		and keeper.tile.build == keeper
	then
		local rules = Vars.state.rules
		-- where the map ends and what fog hides aren't kept
		if not rules.limitMapArea and not rules.fog then
			kept = self.kept[keeper]
			if kept == nil then
				kept = {} :: any
				self.kept[keeper] = kept :: any
			elseif stillKept(self, kept :: Kept, team, x, y, range, pred, source) then
				return (kept :: Kept).found
			end
		end
	end
	local targetTied = false

	local function discovered(build: any): boolean
		return pred(build) and build:isDiscovered(team)
	end

	-- findTile's rectangle: most teams have nothing in it, and aren't asked
	rect:setCentered(x, y, f32(range * 2))
	local left, bottom = rect.x, rect.y
	local right, top = f32(left + rect.width), f32(bottom + rect.height)

	local others, look = self.squares:look(if team == nil then -1 else team.id, left, bottom, right, top)
	local seen, reaches = self.squares.seen, self.reaches
	local teams = Vars.state.teams
	for i = 1, self.activeTeams.size do
		local enemy = self.activeTeams.items[i]
		-- A tree without a reach was filled by something else, and is asked.
		if enemy == team or ((not others or (seen[enemy.id] or 0) < look) and reaches[enemy.id + 1] ~= nil) then
			continue
		end
		local buildings = teams:get(enemy).buildingTree
		if buildings == nil or outOfReach(self, enemy, buildings, left, bottom, right, top) or skipped(team, enemy) then
			continue
		end

		local candidate = self:findTile(enemy, x, y, range, discovered, true, source)
		if candidate == nil then
			continue
		end

		-- if a block has the same priority, the closer one should be targeted
		local dist = f32(candidate:dst(x, y) - f32(candidate:hitSize() / 2))
		if
			target == nil
			-- if it is closer and is at least equal priority
			or (dist < targetDist and priority(candidate) >= priority(target))
			-- block has higher priority (so range doesn't matter)
			or priority(candidate) > priority(target)
		then
			target = candidate
			targetDist = dist
			targetTied = tied
		end
	end

	if kept ~= nil then
		kept.puts, kept.tied = self.squares.puts, targetTied
		kept.team, kept.x, kept.y, kept.range, kept.pred = team, x, y, range, pred
		kept.source, kept.capture, kept.found = source, Vars.state.rules.coreCapture, target
		if target == nil then
			kept.id, kept.rank, kept.distance = nil, 0, 0
		else
			kept.id, kept.rank, kept.distance = target.id, target.block.priority, targetDist
		end
	end
	return target
end

function BlockIndexer.findTile(
	self: BlockIndexer,
	team: any,
	x: number,
	y: number,
	range: number,
	pred: (any) -> boolean,
	usePriority: boolean?,
	source: any?
): any?
	local closest: any = nil
	local dst = 0
	local buildings = team:data().buildingTree
	if buildings == nil then
		return nil
	end

	local breturnArray = self.breturnArray
	breturnArray:clear()
	rect:setCentered(x, y, f32(range * 2))
	local left, bottom = rect.x, rect.y
	if outOfReach(self, team, buildings, left, bottom, f32(left + rect.width), f32(bottom + rect.height)) then
		return nil
	end
	buildings:intersect(rect, breturnArray)

	local i = 0
	while i < breturnArray.size do
		i += 1
		local next = breturnArray.items[i]

		-- next.dst(x, y), in place
		local dx, dy = f32(next.x - x), f32(next.y - y)
		local bdst = f32(f32(math.sqrt(f32(f32(dx * dx) + f32(dy * dy)))) - f32(next:hitSize() / 2))
		if
			bdst < range
			and (
				closest == nil
				-- this one is closer, and it is at least of equal priority
				or (bdst < dst and (not usePriority or closest.block.priority <= next.block.priority))
				-- priority is used, and new block has higher priority regardless of range
				or (usePriority and closest.block.priority < next.block.priority)
			)
			-- Upstream asks this first, but half of what is in the square is out of the range, and what the others ask changes nothing.
			and pred(next)
			and (next.team == source or next.block.targetable)
		then
			dst = bdst
			closest = next
			tied = false
		elseif bdst == dst and closest ~= nil and closest.block.priority == next.block.priority then
			-- Which of two comes first goes by the whole tree.
			tied = true
		end
	end

	return closest
end

-- The tile nearest to (xp, yp) of those that come first in their quadrant's list for the item. A tile counts while
-- its block being air is as wanted.
local function findClosest(
	self: BlockIndexer,
	ores: { [number]: Quadrants }?,
	xp: number,
	yp: number,
	item: any,
	wantAir: boolean
): any?
	local quads = (ores :: { [number]: Quadrants })[item.id + 1]
	if quads == nil then
		return nil
	end
	local world, air = Vars.world, Vars.content:block("air")
	local minDst = 0
	local closest: any = nil
	for at = 0, self.quadWidth * self.quadHeight - 1 do
		local arr = quads[at]
		if arr ~= nil and arr.size > 0 then
			local tile = world:tile(arr:first())
			if (tile:block() == air) == wantAir then
				local dst = Mathf.dst2(xp, yp, tile:worldx(), tile:worldy())
				if closest == nil or dst < minDst then
					closest = tile
					minDst = dst
				end
			end
		end
	end
	return closest
end

-- Find the closest ore block relative to a position: findClosestOre(x, y, item) or findClosestOre(unit, item).
function BlockIndexer.findClosestOre(self: BlockIndexer, a: any, b: any, item: any?): any?
	if item == nil then
		return self:findClosestOre(a.x, a.y, b)
	end
	return findClosest(self, self.ores, a, b, item, true)
end

-- Find the closest ore wall relative to a position: findClosestWallOre(x, y, item) or findClosestWallOre(unit, item).
function BlockIndexer.findClosestWallOre(self: BlockIndexer, a: any, b: any, item: any?): any?
	if item == nil then
		return self:findClosestWallOre(a.x, a.y, b)
	end
	-- (stolen from foo's client :))))
	return findClosest(self, self.wallOres, a, b, item, false)
end

function BlockIndexer.process(self: BlockIndexer, tile: any)
	-- only process entity changes with centered tiles
	if tile.build ~= nil and tile:isCenter() then
		local team = tile:team()
		local build, block = tile.build, tile:block()
		local data = team:data()

		if block.flags.size > 0 then
			local map = self:getFlagged(team)

			for _, flag in block.flags.array do
				map[flag.ordinal + 1]:add(build)
			end
		end

		local targetTypes = data:getBuildings(block)

		-- record in list of buildings
		data.buildings:add(build)
		targetTypes:add(build)

		-- save indices for fast lookup
		build.indexerBuildIndex = data.buildings.size - 1
		build.indexerBuildTypeIndex = targetTypes.size - 1

		-- update the unit cap when new tile is registered
		data.unitCap += block.unitCapModifier

		if not self.activeTeams:contains(team) then
			self.activeTeams:add(team)
		end

		-- insert the new tile into the quadtree for targeting
		if data.buildingTree == nil then
			data.buildingTree = QuadTree.new(Rect.new(0, 0, Vars.world:unitWidth(), Vars.world:unitHeight()))
			data.buildingTree.tileSize = Vars.tilesize
		end
		insert(self, team, data.buildingTree, build)

		if block.attacks and Ranged.instanceOf(build) then
			if data.turretTree == nil then
				data.turretTree = TurretQuadtree.new(Rect.new(0, 0, Vars.world:unitWidth(), Vars.world:unitHeight()))
			end

			data.turretTree:insert(build)
		end

		self:notifyHealthChanged(build)
	end

	local present = self.blocksPresent
	if present ~= nil then
		if not tile:block():isStatic() then
			present[tile:floorID() + 1] = true
			present[tile:overlayID() + 1] = true
		end
		-- bounds checks only needed in very specific scenarios
		if tile:blockID() < #present then
			present[tile:blockID() + 1] = true
		end
	end
end

return BlockIndexer
