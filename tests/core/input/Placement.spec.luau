--!strict
-- Rodustry: original file (GPL-3.0).
-- Placement against data/upstream/vectors/placement.json (VectorsUi.java's placement(), in a headless game): lines and
-- areas for random corners, then path finding, node spacing and bridges in worlds rebuilt from the vectors.

local fs = require("@lune/fs")
local assert = require("../../assert")
local keep = require("../../keep")
local json = require("../../../tools/json")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local ChainedBuilding = require("../../../src/core/world/blocks/distribution/ChainedBuilding")
local Conduit = require("../../../src/core/world/blocks/liquid/Conduit")
local Conveyor = require("../../../src/core/world/blocks/distribution/Conveyor")
local Core = require("../../../src/core/arc/Core")
local Duct = require("../../../src/core/world/blocks/distribution/Duct")
local LightBlock = require("../../../src/core/world/blocks/power/LightBlock")
local Num = require("../../../src/core/java/Num")
local Placement = require("../../../src/core/input/Placement")
local Planets = require("../../../src/core/content/Planets")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Seq = require("../../../src/core/arc/struct/Seq")
local StackConveyor = require("../../../src/core/world/blocks/distribution/StackConveyor")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local Build: any = require("../../../src/core/world/Build")
local vectors = json.decode(fs.readFile("data/upstream/vectors/placement.json"))

local function flat(points: any): string
	local out = {}
	for _, p in points do
		table.insert(out, `{p.x},{p.y}`)
	end
	return table.concat(out, ",")
end

local built: any = nil
local function withContent()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		Vars.content:init()
		built = Vars.content
	else
		Vars.content = built
	end
end

local function block(name: string?): any
	return if name == nil then nil else Vars.content:block(name)
end

local nextId = 0
local function stubBuild(tile: any, team: any, rotation: number, chained: boolean): any
	nextId += 1
	local build: any = {
		id = nextId,
		team = team,
		rotation = rotation,
		tile = tile,
		block = tile.blockField,
		canBeReplaced = function(self: any, other: any): boolean
			return other:canReplace(self.block)
		end,
		next = function(self: any): any
			return self.nextBuild
		end,
	}
	if chained then
		build[ChainedBuilding] = true
	end
	return build
end

-- Runs fn in a case's world, as the local player's client: no units, so nothing overlaps a solid block's place.
local function runWorld(case: any, fn: (settings: any) -> ())
	withContent()
	local vars: any = Vars
	local rules: any = Vars.state.rules
	rules.planet = (Planets :: any)[case.planet]
	local world: any = World.new()
	local settings = { conveyorpathfinding = true }
	local anyCore: any = Core
	local overlap = Build.checkNoUnitOverlap
	vars.world = world
	vars.control = { input = { block = nil } }
	vars.player = {
		team = function()
			return Team.sharded
		end,
	}
	anyCore.settings = {
		getBool = function(_self: any, name: string): boolean
			return (settings :: any)[name] == true
		end,
	}
	Build.checkNoUnitOverlap = function()
		return true
	end
	local ok, err = pcall(function()
		world:resize(case.w, case.h)
		world.tiles:fill()
		local stone = block("stone")
		for _, tile in world.tiles do
			tile.floorField = stone
		end
		for _, t in case.tiles do
			local tile = world:tile(t[1], t[2])
			tile.floorField = block(t[3])
			tile.blockField = block(t[4])
			if tile.blockField:hasBuilding() then
				tile.build = stubBuild(tile, Team.all[t[5] + 1], t[6], t[7])
			end
		end
		for _, t in case.tiles do
			if t[8] ~= nil then
				world:tile(t[1], t[2]).build.nextBuild = world:tile(t[8], t[9]).build
			end
		end
		fn(settings)
	end)
	vars.world, vars.control, vars.player = nil, nil, nil
	anyCore.settings = nil
	Build.checkNoUnitOverlap = overlap
	if not ok then
		error(err, 0)
	end
end

local function pointSeq(flatPoints: { number }): any
	local out = Seq.new()
	for i = 1, #flatPoints, 2 do
		out:add(Point2.new(flatPoints[i], flatPoints[i + 1]))
	end
	return out
end

-- Each block's overlapper, as its changePlacementPath gives calculateNodes.
local function overlapper(b: any): (any, any) -> boolean
	if LightBlock.instanceOf(b) then
		local radius = Num.f32(Num.f32(Num.f32(b.radius * Num.f32(0.7)) / 8) ^ 2)
		return function(p, other)
			return p:dst2(other) <= Num.f32(radius * 3)
		end
	end
	return function(p, other)
		return math.max(math.abs(p.x - other.x), math.abs(p.y - other.y)) <= b.range
	end
end

-- What each belt's handlePlacementLine calls calculateBridges with.
local function placeLine(b: any, plans: any)
	if Conveyor.instanceOf(b) then
		Placement.calculateBridges(plans, b.bridgeReplacement, b.junctionReplacement ~= nil, function(o)
			return Conveyor.instanceOf(o)
		end)
	elseif Duct.instanceOf(b) then
		local junction = b.junctionReplacement
		local hasJunction = junction ~= nil and junction:unlockedNow() and not junction:isHidden()
		Placement.calculateBridges(plans, b.bridgeReplacement, hasJunction, function(o)
			return Duct.instanceOf(o) or StackConveyor.instanceOf(o) or Conveyor.instanceOf(o)
		end)
	else
		assert.truthy(Conduit.instanceOf(b))
		Placement.calculateBridges(plans, b.bridgeReplacement, true, function(o)
			return Conduit.instanceOf(o)
		end)
	end
end

local function planText(plans: any): string
	local out = {}
	for _, p in plans do
		local config = if p.config == nil then "" else `,{p.config.x},{p.config.y}`
		table.insert(out, `[{p.x},{p.y},{p.rotation},{p.block.name}{config}]`)
	end
	return table.concat(out, ",")
end

local function wantedPlans(rows: any): string
	local out = {}
	for _, row in rows do
		table.insert(out, `[{table.concat(row, ",")}]`)
	end
	return table.concat(out, ",")
end

return keep({}, {
	["lines, rectangles and areas match Java's for random corners"] = function()
		withContent()
		assert.equal(#vectors.lines, 60)
		for i, case in vectors.lines do
			local x, y, x2, y2, size, rotation, max, snap, scaling, name = table.unpack(case["in"])
			assert.equal(flat(Placement.normalizeLine(x, y, x2, y2)), table.concat(case.line, ","), `line {i}`)
			assert.equal(flat(Placement.pathfindLine(false, x, y, x2, y2)), table.concat(case.steps, ","), `steps {i}`)
			assert.equal(
				flat(Placement.normalizeRectangle(x, y, x2, y2, size)),
				table.concat(case.rectangle, ","),
				`rectangle {i}`
			)
			local a = Placement.normalizeArea(x, y, x2, y2, rotation, snap, max)
			local area = table.concat({ a.x, a.y, a.x2, a.y2, a.rotation }, ",")
			assert.equal(area, table.concat(case.area, ","), `area {i}`)
			local d = Placement.normalizeDrawArea(block(name), x, y, x2, y2, snap, max, Num.intBitsToFloat(scaling))
			for k, got in { d.x, d.y, d.x2, d.y2 } do
				assert.equal(got, Num.intBitsToFloat(case.draw[k]), `draw {i}.{k}`)
			end
		end
	end,

	["paths, upgrades, nodes and bridges match Java's in every world"] = function()
		assert.equal(#vectors.worlds, 16)
		for n, case in vectors.worlds do
			runWorld(case, function(settings: any)
				local input = Vars.control.input
				for i, row in case.paths do
					settings.conveyorpathfinding = row[5]
					input.block = if type(row[6]) == "string" then block(row[6]) else nil
					local got = Placement.pathfindLine(true, row[1], row[2], row[3], row[4])
					assert.equal(flat(got), table.concat(row[7], ","), `world {n} path {i}`)
				end

				settings.conveyorpathfinding = true
				input.block = block("titanium-conveyor")
				for i, row in case.upgrades do
					local got = Placement.upgradeLine(row[1], row[2], row[3], row[4])
					assert.equal(flat(got), table.concat(row[5], ","), `world {n} upgrade {i}`)
				end

				for i, row in case.nodes do
					local points = pointSeq(row[3])
					local b = block(row[1])
					Placement.calculateNodes(points, b, row[2], overlapper(b))
					assert.equal(flat(points), table.concat(row[4], ","), `world {n} nodes {i} {row[1]}`)
				end

				for i, row in case.bridges do
					local b = block(row[1])
					local plans = Seq.new()
					for _, p in Placement.pathfindLine(false, row[2], row[3], row[4], row[5]) do
						plans:add(BuildPlan.new(p.x, p.y, row[6], b))
					end
					placeLine(b, plans)
					assert.equal(planText(plans), wantedPlans(row[7]), `world {n} bridges {i} {row[1]}`)
				end
			end)
		end
	end,

	["the vectors reach both kinds of bridge, junctions and fallbacks"] = function()
		local seen: { [string]: number } = {}
		for _, case in vectors.worlds do
			for _, row in case.bridges do
				for _, plan in row[7] do
					seen[plan[4]] = (seen[plan[4]] or 0) + 1
				end
			end
		end
		for _, name in { "bridge-conveyor", "duct-bridge", "bridge-conduit" } do
			assert.truthy((seen[name] or 0) > 20, name)
		end
	end,

	["a line is placed sideways when its blocks face across it, and then gets no bridges"] = function()
		runWorld({ w = 10, h = 10, planet = "sun", tiles = {} }, function()
			local belt = block("conveyor")
			local steps = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
			for direction, step in steps do
				for rotation = 0, 3 do
					local plans = Seq.new()
					plans:add(BuildPlan.new(5, 5, rotation, belt))
					assert.equal(Placement.isSidePlace(plans), false)
					plans:add(BuildPlan.new(5 + step[1], 5 + step[2], rotation, belt))
					local across = (direction - 1 - rotation) % 2 == 1
					assert.equal(Placement.isSidePlace(plans), across, `{direction} {rotation}`)
				end
			end
			assert.equal(Placement.isSidePlace(Seq.new()), false)
			-- Over a wall: along the line it takes a bridge, across it none.
			Vars.world:tile(3, 3).blockField = block("stone-wall")
			for rotation = 0, 1 do
				local plans = Seq.new()
				for x = 0, 5 do
					plans:add(BuildPlan.new(x, 3, rotation, belt))
				end
				local before = planText(plans)
				Placement.calculateBridges(plans, block("duct-bridge"))
				assert.equal(planText(plans) == before, rotation == 1)
			end
		end)
	end,

	["a line bridges a crossing belt only when told to avoid it, and an area of one tile keeps its rotation"] = function()
		runWorld({ w = 10, h = 10, planet = "sun", tiles = {} }, function()
			local belt = block("conveyor")
			local tile = Vars.world:tile(3, 3)
			tile.blockField = belt
			tile.build = stubBuild(tile, Team.sharded, 1, false)
			for _, avoided in { false, true } do
				local plans = Seq.new()
				for x = 0, 5 do
					plans:add(BuildPlan.new(x, 3, 0, belt))
				end
				local before = planText(plans)
				if avoided then
					Placement.calculateBridges(plans, block("duct-bridge"), false, Conveyor.instanceOf)
				else
					Placement.calculateBridges(plans, block("duct-bridge"))
				end
				assert.equal(planText(plans) == before, not avoided)
			end
			for rotation = 0, 3 do
				assert.equal(Placement.normalizeArea(4, 4, 4, 4, rotation, true, 10).rotation, rotation)
			end
		end)
	end,

	["a bridge that isn't unlocked, an empty line and a diagonal one change nothing"] = function()
		runWorld({ w = 10, h = 10, planet = "sun", tiles = {} }, function()
			local belt = block("conveyor")
			local bridge: any = setmetatable({
				unlockedNow = function()
					return false
				end,
			}, { __index = block("duct-bridge") })
			local plans = Seq.new()
			Placement.calculateBridges(plans, bridge)
			assert.equal(plans.size, 0)
			for x = 0, 5 do
				plans:add(BuildPlan.new(x, 3, 0, belt))
			end
			Vars.world:tile(3, 3).blockField = block("stone-wall")
			local before = planText(plans)
			Placement.calculateBridges(plans, bridge)
			assert.equal(planText(plans), before)
			-- Unlocked, the same line crosses the wall.
			Placement.calculateBridges(plans, block("duct-bridge"))
			assert.equal(planText(plans) == before, false)
			local diagonal = Seq.new()
			diagonal:add(BuildPlan.new(0, 0, 0, belt))
			diagonal:add(BuildPlan.new(1, 0, 0, belt))
			diagonal:add(BuildPlan.new(1, 1, 0, belt))
			before = planText(diagonal)
			Placement.calculateBridges(diagonal, block("duct-bridge"), true, function()
				return true
			end)
			assert.equal(planText(diagonal), before)
		end)
	end,
})
