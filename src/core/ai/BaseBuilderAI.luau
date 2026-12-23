--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/BaseBuilderAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: placing a turned part waits for Schematics.

-- Builds a team's base: keeps its cores full, makes their units, finds the way its enemies' ground units take, and plans
-- random base parts off that way, on the ores they need.
--
-- Partial (port/status.json): tryPlace errors "not yet ported" until the port has game/Schematics, whose rotate() turns
-- a part. BaseRegistry.schematics can stand in for it.
local BaseRegistry = require("./BaseRegistry")
local Build = require("../world/Build")
local CoreBlock = require("../world/blocks/storage/CoreBlock")
local Drill = require("../world/blocks/production/Drill")
local Edges = require("../world/Edges")
local Fx = require("../content/Fx")
local Geometry = require("../arc/math/geom/Geometry")
local IntSet = require("../arc/struct/IntSet")
local Interval = require("../arc/util/Interval")
local Item = require("../type/Item")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pathfinder = require("./Pathfinder")
local PayloadBlock = require("../world/blocks/payloads/PayloadBlock")
local PayloadConveyor = require("../world/blocks/payloads/PayloadConveyor")
local Point2 = require("../arc/math/geom/Point2")
local Seq = require("../arc/struct/Seq")
local Teams = require("../game/Teams")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local World = require("../core/World")

local f32, toInt = Num.f32, Num.toInt

local INT_MAX = 2147483647

local tilesize = Vars.tilesize

local axis, rotator = Vec2.new(), Vec2.new()
local attempts, coreUnitMultiplier = 6, 2
local emptyChance = f32(0.01)
local timerStep, timerSpawn, timerRefreshPath = 0, 1, 2
local placeIntervalMin, placeIntervalMax = 12, 2
local pathStep = 50
local tmpTiles = Seq.new()

local correct, incorrect = 0, 0

local BaseBuilderAI = {}
BaseBuilderAI.__index = BaseBuilderAI

type Fields = {
	foundPath: boolean,
	data: any,
	timer: Interval.Interval,
	path: IntSet.IntSet,
	calcPath: IntSet.IntSet,
	calcTile: any,
	calculating: boolean,
	startedCalculating: boolean,
	calcCount: number,
	totalCalcs: number,
}

export type BaseBuilderAI = typeof(setmetatable({} :: Fields, BaseBuilderAI))

function BaseBuilderAI.new(data: any): BaseBuilderAI
	return setmetatable(
		{
			foundPath = false,
			data = data,
			timer = Interval.new(4),
			path = IntSet.new(),
			calcPath = IntSet.new(),
			calcTile = nil,
			calculating = false,
			startedCalculating = false,
			calcCount = 0,
			totalCalcs = 0,
		} :: Fields,
		BaseBuilderAI
	)
end

-- @return a random position from which to seed building.
local function randomPosition(self: BaseBuilderAI): any
	local data = self.data
	if data:hasCore() then
		return data.cores:random()
	elseif data.team == Vars.state.rules.waveTeam then
		return Vars.spawner:getSpawns():random()
	end
	return nil
end

-- Private in upstream.
function BaseBuilderAI.tryPlace(self: BaseBuilderAI, part: any, x: number, y: number): boolean
	local world, data = Vars.world, self.data
	local Schematics = BaseRegistry.schematics or error("BaseBuilderAI: not yet ported (Schematics)", 2)

	local rotation = Mathf.rangeInt(2)
	axis:set(toInt(part.schematic.width / 2), toInt(part.schematic.height / 2))
	local result = Schematics.rotate(part.schematic, rotation)
	local rotdeg = rotation * 90
	rotator:set(part.centerX, part.centerY):rotateAround(axis, rotdeg)
	-- bottom left schematic corner
	local cx = x - toInt(rotator.x)
	local cy = y - toInt(rotator.y)

	-- check valid placeability
	for _, tile in result.tiles do
		local block = tile.block
		local realX, realY = tile.x + cx, tile.y + cy
		if not Build.validPlace(block, data.team, realX, realY, tile.rotation) then
			return false
		end
		local wtile = world:tile(realX, realY)

		if PayloadConveyor.instanceOf(block) or PayloadBlock.instanceOf(block) then
			-- near a building
			for _, point in Edges.getEdges(block.size) do
				-- Upstream asks at the schematic's own coordinates, not at the world's.
				if world:build(tile.x + point.x, tile.y + point.y) ~= nil then
					return false
				end
			end
		end

		-- may intersect AI path
		tmpTiles:clear()
		if
			block.solid
			and wtile ~= nil
			and wtile:getLinkedTilesAs(block, tmpTiles):containsBoolf(function(t: any): boolean
				return self.path:contains(t:pos())
			end)
		then
			return false
		end
	end

	-- make sure at least X% of resource requirements are met
	correct, incorrect = 0, 0
	local anyDrills = false

	if Item.instanceOf(part.required) then
		for _, tile in result.tiles do
			if Drill.instanceOf(tile.block) then
				anyDrills = true

				tile.block:iterateTaken(tile.x + cx, tile.y + cy, function(ex: number, ey: number)
					local res = world:rawTile(ex, ey)
					if res:drop() == part.required then
						correct += 1
					elseif res:drop() ~= nil then
						incorrect += 1
					end
				end)
			end
		end
	end

	-- fail if not enough fit requirements
	if anyDrills and (incorrect ~= 0 or correct == 0) then
		return false
	end

	-- queue it
	for _, tile in result.tiles do
		data.plans:add(Teams.BlockPlan.new(cx + tile.x, cy + tile.y, tile.rotation, tile.block, tile.config))
	end

	return true
end

-- Follows the enemy's flow field from a ground spawn, at most pathStep tiles, taking down the tiles it passes.
local function calculatePath(self: BaseBuilderAI)
	local world, team = Vars.world, self.data.team

	if self.calcTile == nil then
		Vars.spawner:eachGroundSpawn(function(x: number, y: number)
			self.calcTile = world:tile(x, y)
		end)
		if self.calcTile == nil then
			self.calculating = false
		end
		return
	end

	local field = Vars.pathfinder:getField(team, Pathfinder.costGround, Pathfinder.fieldCore)
	if not field:hasCompleteWeights() then
		return
	end

	local weights: buffer = field.completeWeights
	for _ = 1, pathStep do
		local minCost = INT_MAX
		local cx, cy = self.calcTile.x, self.calcTile.y
		local foundAny = false
		for _, p in Geometry.d4Field do
			local nx, ny = cx + p.x, cy + p.y

			local other = world:tile(nx, ny)
			if other ~= nil then
				local weight = buffer.readi32(weights, world:packArray(nx, ny) * 4)
				if weight < minCost and weight ~= -1 then
					minCost = weight
					self.calcTile = other
					foundAny = true
				end
			end
		end

		-- didn't find anything, break out of loop, this will trigger a clear later
		if not foundAny then
			self.calcCount = INT_MAX
			break
		end

		local calcTile = self.calcTile
		self.calcPath:add(calcTile:pos())
		for _, p in Geometry.d8Field do
			self.calcPath:add(Point2.pack(p.x + calcTile.x, p.y + calcTile.y))
		end

		-- found the end.
		local build = calcTile.build
		if build ~= nil and CoreBlock.instanceOf(build.block) and build.team ~= team then
			-- clean up calculations and flush results
			self.calculating = false
			self.calcCount = 0
			self.path:clear()
			self.path:addAll(self.calcPath)
			self.calcPath:clear()
			self.calcTile = nil
			self.totalCalcs += 1
			self.foundPath = true

			break
		end

		self.calcCount += 1
	end
end

function BaseBuilderAI.update(self: BaseBuilderAI)
	local data, timer = self.data, self.timer
	local state, world = Vars.state, Vars.world
	local spawner, bases = Vars.spawner, Vars.bases
	local rules = data.team:rules()

	-- fill cores.
	if data.team:cores().size > 0 then
		local core = data.team:cores():first()
		for _, item in Vars.content:items() do
			core.items:set(item, core:getMaximumAccepted(item))
		end
	end

	if rules.aiCoreSpawn and timer:get(timerSpawn, 60 * 6) and data:hasCore() then
		local block = data:core().block
		local coreUnits = data:countType(block.unitType)

		-- create AI core unit(s)
		if not state:isEditor() and coreUnits < data.cores.size * coreUnitMultiplier then
			local unit = block.unitType:create(data.team)
			unit:set(data.cores:random())
			unit:add()
			Fx.spawn:at(unit)
		end
	end

	-- refresh path
	if
		not self.calculating
		and (timer:get(timerRefreshPath, 3 * Time.toMinutes) or not self.startedCalculating)
		and data:hasCore()
	then
		self.calculating = true
		self.startedCalculating = true
		self.calcPath:clear()
	end

	-- didn't find tile in time
	if self.calculating and self.calcCount >= world:width() * world:height() then
		self.calculating = false
		self.calcCount = 0
		self.calcPath:clear()
		self.totalCalcs += 1
	end

	-- calculate path for units so schematics are not placed on it
	if self.calculating then
		calculatePath(self)
	end

	-- only schedule when there's something to build.
	if
		(self.foundPath or not self.calculating)
		and data.plans:isEmpty()
		and timer:get(timerStep, Mathf.lerp(placeIntervalMin, placeIntervalMax, rules.buildAiTier))
	then
		for _ = 1, attempts do
			local range = 150

			local pos = randomPosition(self)

			-- when there are no random positions, do nothing.
			if pos == nil then
				return
			end

			Tmp.v1:rnd(Mathf.randomInt(range))
			local wx = toInt(f32(World.toTile(pos:getX()) + Tmp.v1.x))
			local wy = toInt(f32(World.toTile(pos:getY()) + Tmp.v1.y))
			local tile = world.tiles:getc(wx, wy)

			-- try not to block the spawn point
			if
				spawner:getSpawns():containsBoolf(function(t: any): boolean
					return t:within(tile, tilesize * 40)
				end)
			then
				continue
			end

			local parts: any = nil

			-- pick a completely random base part, and place it a random location
			-- ((yes, very intelligent))
			local drop = tile:drop()
			if drop ~= nil and bases:forResource(drop):any() then
				parts = bases:forResource(drop)
			elseif Mathf.chance(emptyChance) then
				parts = bases.parts
			end

			if parts ~= nil then
				if self:tryPlace(parts:random(), tile.x, tile.y) then
					break
				end
			end
		end
	end
end

return BaseBuilderAI
