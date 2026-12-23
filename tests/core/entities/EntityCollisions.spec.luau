--!strict
-- Rodustry: original file (GPL-3.0).
-- EntityCollisions (src/core/entities/EntityCollisions.luau) against Java's (data/upstream/vectors/
-- entity-collisions.json): two moving boxes, entities moving over a random solid grid, rectangles against it, and
-- groups of entities that hit each other, in order. Then the solidity checks against a world.

local assert = require("../../assert")
local keep = require("../../keep")
local entities = require("../../entities")
local Blocks = require("../../../src/core/content/Blocks")
local EntityCollisions = require("../../../src/core/entities/EntityCollisions")
local EntityGroup = require("../../../src/core/entities/EntityGroup")
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local HitboxComp = require("../../../src/core/entities/comp/HitboxComp")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local vectors = entities.vectors("collisions")

local Box = EntityProcess.define({ name = "Box", value = { HitboxComp }, excludeGroups = { "all" } })

return keep({}, {
	["collide(boxes) is Java's"] = function()
		for i, row in vectors.collide do
			local a = { entities.floats({ table.unpack(row, 1, 12) }) }
			local at = Vec2.new(-1, -2)
			local hit =
				EntityCollisions.collide(a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], at)
			entities.same({ hit, at.x, at.y }, { table.unpack(row, 13) }, `collide {i}`)
		end
	end,

	["move, moveCheck and overlapsTile are Java's on a random grid"] = function()
		local size = 24
		local function solid(x: number, y: number): boolean
			return x < 0
				or y < 0
				or x >= size
				or y >= size
				or string.byte(vectors.grid, x + y * size + 1) == string.byte("1")
		end
		local collisions = EntityCollisions.new()
		for i, steps in vectors.moves do
			local box = Box.create()
			box.hitSize, box.x, box.y = entities.floats(steps[1])
			for j = 2, #steps do
				local step = steps[j]
				local dx, dy = entities.float(step[1]), entities.float(step[2])
				if step[3] == 1 then
					collisions:moveCheck(box, dx, dy, solid)
				else
					collisions:move(box, dx, dy, solid)
				end
				local rect = Rect.new(entities.floats({ table.unpack(step, 6, 9) }))
				entities.same(
					{ box.x, box.y, collisions:overlapsTile(rect, solid) },
					{ step[4], step[5], step[10] },
					`entity {i}, step {j - 1}`
				)
			end
		end
		assert.equal(collisions:overlapsTile(Rect.new(0, 0, 8, 8), nil), false)
	end,

	["move without a check gives the same on a world whose walls, floors and buildings are that grid"] = function()
		entities.content()
		local size = 24
		local others, builds = {}, {}
		local solidFloor: any = setmetatable({ solid = true }, { __index = Blocks.stone })
		for y = 0, size - 1 do
			for x = 0, size - 1 do
				local kind = (x + y * 5) % 3
				if string.byte(vectors.grid, x + y * size + 1) == string.byte("1") then
					if kind == 0 then
						table.insert(others, { x, y, Blocks.stone, Blocks.stoneWall })
					elseif kind == 1 then
						table.insert(others, { x, y, solidFloor, Blocks.air })
					else
						table.insert(builds, { x, y, true })
					end
				elseif kind == 1 then
					-- an open door
					table.insert(builds, { x, y, false })
				end
			end
		end
		entities.withWorld(size, size, others, function(world: any)
			for _, build in builds do
				world:rawTile(build[1], build[2]).build = {
					checkSolid = function(): boolean
						return build[3]
					end,
				}
			end
			local collisions = EntityCollisions.new()
			for i, steps in vectors.moves do
				local box = Box.create()
				box.hitSize, box.x, box.y = entities.floats(steps[1])
				for j = 2, #steps do
					local step = steps[j]
					local dx, dy = entities.float(step[1]), entities.float(step[2])
					if step[3] ~= 1 or not EntityCollisions.solid(box:tileX(), box:tileY()) then
						collisions:move(box, dx, dy)
					end
					entities.same({ box.x, box.y }, { step[4], step[5] }, `entity {i}, step {j - 1}`)
				end
			end
		end)
	end,

	["a group's collisions are Java's, in order"] = function()
		for round, case in vectors.hits do
			local group = EntityGroup.new(true, false)
			group:resize(-50, -50, 300, 300)
			local log = {}
			for i, made in case.made do
				local name = i - 1
				local box = Box.create()
				box.hitSize, box.lastX, box.lastY, box.x, box.y = entities.floats({ table.unpack(made, 2) })
				box.name = name
				box.alive = true
				function box.getCollisions(_self: any, consumer: (any) -> ())
					consumer(group:tree())
				end
				function box.collides(_self: any, other: any): boolean
					return other.name % 7 ~= name % 7
				end
				function box.isAdded(self: any): boolean
					return self.alive
				end
				function box.collision(self: any, other: any, x: number, y: number)
					table.insert(log, { name, other.name, x, y })
					if made[1] == 1 then
						self.alive = false
					end
				end
				group:add(box)
			end
			group:tree():fill(group:rawSeq())
			group:collide()
			assert.equal(#log, #case.log, `round {round}: hits`)
			for i, hit in case.log do
				assert.equal({ log[i][1], log[i][2] }, { hit[1], hit[2] }, `round {round}, hit {i}`)
				entities.same({ log[i][3], log[i][4] }, { hit[3], hit[4] }, `round {round}, hit {i}`)
			end
			group:updatePhysics()
			for i, after in case.after do
				local box = group:index(i - 1)
				entities.same(
					{ box.deltaX, box.deltaY, box.lastX, box.lastY, box:deltaLen(), box:deltaAngle() },
					after,
					`round {round}, entity {i} after`
				)
			end
		end
	end,

	["solid, waterSolid and legsSolid read the world"] = function()
		entities.content()
		local others = { { 1, 0, Blocks.stone, Blocks.stoneWall }, { 2, 0, Blocks.deepwater, Blocks.air } }
		entities.withWorld(3, 1, others, function(world: any)
			local function each(check: (number, number) -> boolean): { boolean }
				return { check(0, 0), check(1, 0), check(2, 0), check(3, 0) }
			end
			-- a stone floor, a wall, deep water, and outside the world
			assert.equal(each(EntityCollisions.solid), { false, true, false, true })
			assert.equal(each(EntityCollisions.waterSolid), { true, true, false, true })
			assert.equal(each(EntityCollisions.legsSolid), { false, world:rawTile(1, 0):legSolid(), false, true })

			-- move without a check uses solid: the wall at x = 8 stops an 8-unit box (5.28 against tiles) near 0
			local box = Box.create()
			box.hitSize = 8
			Vars.collisions:move(box, 8, 0)
			assert.near(box.x, 4 - 8 * 0.66 / 2, 1e-5)
		end)
	end,
})
