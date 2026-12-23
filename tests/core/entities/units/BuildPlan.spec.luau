--!strict
-- Rodustry: original file (GPL-3.0).
-- BuildPlan (src/core/entities/units/BuildPlan.luau): plans of a fifth of the game's blocks, their places, bounds, text
-- and transformed copies held to Java's (tools/extract/VectorsUnits.java), and by hand what reads the world.

local assert = require("../../../assert")
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local Blocks = require("../../../../src/core/content/Blocks")
local BuildPlan = require("../../../../src/core/entities/units/BuildPlan")
local JavaArray = require("../../../../src/core/java/JavaArray")
local Point2 = require("../../../../src/core/arc/math/geom/Point2")
local Rect = require("../../../../src/core/arc/math/geom/Rect")
local Team = require("../../../../src/core/game/Team")
local Vars = require("../../../../src/core/Vars")

local scratch = buffer.create(4)

local function bits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

local function float(b: number): number
	buffer.writei32(scratch, 0, b)
	return buffer.readf32(scratch, 0)
end

local function rect(r: any): { number }
	return { bits(r.x), bits(r.y), bits(r.width), bits(r.height) }
end

local function hitbox(plan: any): { number }
	local out = Rect.new()
	plan:hitbox(out)
	return rect(out)
end

-- A tile as BuildPlan reads one.
local function tileOf(block: any, team: any, rotation: number?): any
	return {
		build = if rotation ~= nil then { rotation = rotation } else nil,
		block = function()
			return block
		end,
		floor = function()
			return Blocks.stone
		end,
		team = function()
			return team
		end,
	}
end

-- Runs the body with the content loaded and a world that has the given tile at (3, 4) and nothing else.
local function withWorld(tile: any, body: () -> ())
	local content, world, state = Vars.content, Vars.world, Vars.state
	local ok, err = pcall(function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.world = {
			tile = function(_self: any, x: number, y: number): any
				return if x == 3 and y == 4 then tile() else nil
			end,
			build = function(_self: any, x: number, y: number): any
				return if x == 3 and y == 4 then tile().build else nil
			end,
		} :: any
		body()
	end)
	Vars.content, Vars.world, Vars.state = content, world, state
	if not ok then
		error(err, 0)
	end
end

return {
	["plans of the game's blocks are Java's"] = function()
		withWorld(nil, function()
			local data = json.decode(fs.readFile("data/upstream/vectors/units-plans.json")) :: any
			assert.truthy(#data.plans > 80)
			for _, case in data.plans do
				local x, y, rotation, hasConfig, progress = table.unpack(case["in"])
				local block = Vars.content:block(case.block)
				local plan = BuildPlan.new(x, y, rotation, block, if hasConfig then Point2.new(x, -y) else nil)
				plan.progress = float(progress)
				plan.stuck = true
				assert.equal(plan.rotation, case.rotation, case.block)
				assert.equal({ bits(plan:drawx()), bits(plan:drawy()), bits(plan:dst(3, 4)) }, case.draw, case.block)
				assert.equal(rect(plan:bounds(Rect.new())), case.bounds, case.block)
				assert.equal(hitbox(plan), case.hitbox, case.block)
				assert.equal(plan:toString(), case.text)

				local copy = plan:copy()
				copy:pointConfig(function(p: any)
					p:set(-p.y, p.x)
				end)
				assert.equal(copy:toString(), case.copy)
				assert.equal(copy.stuck, case.stuck)
				assert.equal(plan:toString(), case.text, "the plan it was copied from keeps its config")
			end

			local empty = BuildPlan.new()
			empty.x = 11
			empty.y = -2
			assert.equal({ bits(empty:drawx()), bits(empty:drawy()) }, data.empty.draw)
			assert.equal(hitbox(empty), data.empty.hitbox)
			assert.equal(empty:toString(), data.empty.text)
		end)
	end,

	["a remove plan takes the block in the world, and has no bounds"] = function()
		withWorld(function()
			return tileOf(Blocks.duo, Team.sharded, 0)
		end, function()
			local plan = BuildPlan.new(3, 4)
			assert.equal(plan.breaking, true)
			assert.equal(plan.rotation, -1)
			assert.equal(plan.block, Blocks.duo)
			assert.equal(rect(plan:bounds(Rect.new())), rect(Rect.new(-100, -100, 0, 0)))
			assert.equal(plan:isRotation(Team.sharded), false)
			assert.equal(plan:isDerelictRepair(), false)
			assert.equal(plan:isDone(), false)
		end)
		withWorld(function()
			return tileOf(Blocks.air, Team.derelict)
		end, function()
			assert.equal(BuildPlan.new(3, 4):isDone(), true)
		end)
		withWorld(function()
			return tileOf(Blocks.stone, Team.derelict)
		end, function()
			assert.equal(BuildPlan.new(3, 4):isDone(), true, "a floor as the block is nothing built")
		end)
	end,

	["a place plan reads the building in its place"] = function()
		local tile = nil :: any
		withWorld(function()
			return tile
		end, function()
			local plan = BuildPlan.new(3, 4, 1, Blocks.conveyor)
			tile = tileOf(Blocks.conveyor, Team.sharded, 1)
			assert.equal(plan:tile(), tile)
			assert.equal(plan:build(), tile.build)
			assert.equal(plan:isDone(), true)
			assert.equal(plan:isRotation(Team.sharded), false)

			tile = tileOf(Blocks.conveyor, Team.sharded, 2)
			assert.equal(plan:isDone(), false)
			assert.equal(plan:isRotation(Team.sharded), true)
			assert.equal(plan:isRotation(Team.crux), false)
			assert.equal(plan:isDerelictRepair(), false)

			tile = tileOf(Blocks.conveyor, Team.derelict, 2)
			assert.equal(plan:isDerelictRepair(), true)
			Vars.state.rules.derelictRepair = false
			assert.equal(plan:isDerelictRepair(), false)

			tile = tileOf(Blocks.duo, Team.sharded, 2)
			assert.equal(plan:isRotation(Team.sharded), false, "another block, turned otherwise")

			tile = tileOf(Blocks.duo, Team.sharded, 1)
			assert.equal(plan:isDone(), false)
			assert.equal(plan:isRotation(Team.sharded), false)

			tile = tileOf(Blocks.conveyor, Team.sharded)
			assert.equal(plan:isDone(), true, "the same block without a building is done")
			assert.equal(plan:isRotation(Team.sharded), false)

			local outside = BuildPlan.new(9, 9, 0, Blocks.duo)
			assert.equal(outside:isDone(), true, "outside the world there is nothing to do")
			assert.equal(outside:isRotation(Team.sharded), false)
			assert.equal(outside:samePos(BuildPlan.new(9, 9, 2, Blocks.conveyor)), true)
			assert.equal(outside:samePos(plan), false)
		end)
	end,

	["pointConfig transforms copies of a point and of an array of points"] = function()
		withWorld(nil, function()
			local function double(p: any)
				p:set(p.x * 2, p.y * 2)
			end
			local point = Point2.new(1, 2)
			assert.equal(tostring(BuildPlan.pointConfig(nil, point, double)), tostring(Point2.new(2, 4)))
			assert.equal(point.x, 1)

			local points = { Point2.new(1, 1), Point2.new(-3, 0) }
			local result = BuildPlan.pointConfig(nil, points, double)
			assert.equal(#result, 2)
			assert.equal(result[2].x, -6)
			assert.equal(points[2].x, -3)
			-- One that says its type, as a save's does, and an empty one: what comes back says it too.
			result = BuildPlan.pointConfig(nil, JavaArray.of("Point2", points), double)
			assert.equal(result[2].x, -6)
			assert.equal(JavaArray.kind(result), "Point2")
			assert.equal(JavaArray.kind(BuildPlan.pointConfig(nil, {}, double)), "Point2")

			local block = {
				pointConfig = function(_self: any, config: any, cons: any): any
					assert.equal(cons, double)
					return config .. "!"
				end,
			}
			assert.equal(BuildPlan.pointConfig(block, "text", double), "text!")
			assert.equal(BuildPlan.pointConfig(nil, "text", double), "text")
		end)
	end,
}
