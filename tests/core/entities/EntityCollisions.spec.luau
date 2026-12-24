--!strict
-- Rodustry: original file (GPL-3.0).
-- EntityCollisions (src/core/entities/EntityCollisions.luau) against Java's (data/upstream/vectors/
-- entity-collisions.json): two moving boxes, entities moving over a random solid grid, rectangles against it, and
-- groups of entities that hit each other, in order. Then the solidity checks against a world.

local assert = require("../../assert")
local keep = require("../../keep")
local entities = require("../../entities")
local Blocks = require("../../../src/core/content/Blocks")
local BulletComp: any = require("../../../src/core/entities/comp/BulletComp")
local EntityCollisions = require("../../../src/core/entities/EntityCollisions")
local EntityGroup = require("../../../src/core/entities/EntityGroup")
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local HitboxComp = require("../../../src/core/entities/comp/HitboxComp")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local vectors = entities.vectors("collisions")
local f32 = require("../../../src/core/java/Num").f32

local Box = EntityProcess.define({ name = "Box", value = { HitboxComp }, excludeGroups = { "all" } })

return keep({ EntityCollisions, Vars, Vars.state }, {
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

	["a move that nothing is in the way of ends where Java's steps would have it, to the bit, and the others too"] = function()
		local rand = Rand.new(7)
		local collisions = EntityCollisions.new()
		local function walls(x: number, y: number): boolean
			return (x * 7 + y * 13) % 11 == 0
		end
		local stepped = 0
		local moveDelta = collisions.moveDelta;
		(collisions :: any).moveDelta = function(...: any)
			stepped += 1
			(moveDelta :: any)(...)
		end
		-- The loop that move has in Java.
		local function steps(box: any, deltax: number, deltay: number)
			for axis, delta in { deltax, deltay } do
				repeat
					local by = math.min(math.abs(delta), 1) * (if delta < 0 then -1 else 1)
					moveDelta(
						collisions,
						box,
						if axis == 1 then by else 0,
						if axis == 1 then 0 else by,
						1,
						axis == 1,
						walls
					)
					delta = if math.abs(delta) >= 1 then f32(delta - by) else 0
				until delta == 0
			end
		end
		local passed, count = 0, 6000
		for i = 1, count do
			local a, b = Box.create(), Box.create()
			local size = ({ 4, 8, 10, 11.8, 30 })[1 + rand:randomInt(4)]
			local x, y = f32(rand:random(300) - 100), f32(rand:random(300) - 100)
			if i % 5 == 0 then
				-- on the edges of tiles
				size, x, y = 4 / 0.66, math.round(x / 4) * 4 - 2, math.round(y / 4) * 4 - 2
			elseif i % 5 == 1 then
				-- places that aren't floats
				x, y = x + 1e-7, y + 1e-7
			elseif i % 50 == 2 then
				x, y = -0, -0
			end
			a.hitSize, a.x, a.y = f32(size), x, y
			b.hitSize, b.x, b.y = f32(size), x, y
			local dx, dy = f32(rand:range(4)), f32(rand:range(4))
			if i % 3 == 0 then
				dx, dy = math.round(dx), f32(dy / 8)
			elseif i % 7 == 0 then
				dx, dy = 0, f32(dy * 5)
			end
			if math.abs(dx) < 1e-3 and math.abs(dy) < 1e-3 then
				continue
			end
			stepped = 0
			collisions:move(a, dx, dy, walls)
			passed += if stepped == 0 then 1 else 0
			steps(b, dx, dy)
			-- 1 / 0 and 1 / -0 differ
			assert.equal({ a.x, a.y, 1 / a.x, 1 / a.y }, { b.x, b.y, 1 / b.x, 1 / b.y }, `{i}: {x}, {y} by {dx}, {dy}`)
		end
		-- both ways are taken
		assert.truthy(passed > count / 4 and passed < count * 3 / 4, `{passed} of {count} went at once`)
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

	-- Bullets ask no tree where no unit is near (nobodyNear). Each round is played with that and without it.
	["bullets hit whom they would if they asked every team's tree, also when a hit moves units"] = function()
		local asksTeams = EntityCollisions.asksTeams
		assert.truthy(asksTeams == BulletComp.getCollisions)

		local function play(round: number): string
			local rand = Rand.new(round)
			local collisions, log = EntityCollisions.new(), {}
			local present, units = Seq.new(), {}
			for id = 1, 3 do
				local data: any = { team = { id = id }, units = Seq.new() }
				data.unitTree = QuadTree.new(Rect.new(-1000, -1000, 4000, 4000))
				present:add(data)
			end
			local function boxed(size: number, x: number, y: number, team: number): any
				local one = Box.create()
				one.hitSize, one.x, one.y, one.lastX, one.lastY = f32(size), f32(x), f32(y), f32(x), f32(y)
				one.team = present:get(team - 1).team
				one.collides = function(): boolean
					return true
				end
				return one
			end
			for i = 1, 30 do
				local team = rand:randomInt(2) + 1
				-- some so large that they are in several squares, some on the line between two, some west of 0
				local size = if i % 6 == 0 then rand:random(100, 300) else rand:random(4, 30)
				local x, y = rand:random(-300, 900), rand:random(-300, 900)
				if i % 5 == 0 then
					x = math.floor(x / 64) * 64 + size / 2 * (i % 2 * 2 - 1)
				end
				local unit = boxed(size, x, y, team)
				unit.collision = function(_self: any, other: any)
					table.insert(log, `{other.name}>{i}`)
					-- a hit throws the next one somewhere else
					local next = units[i % 30 + 1]
					next.x, next.y = f32(rand:random(-300, 900)), f32(rand:random(-300, 900))
				end
				units[i] = unit
				present:get(team - 1).units:add(unit)
				present:get(team - 1).unitTree:insert(unit)
			end
			Vars.state.teams = { present = present } :: any
			local bullets: any = {}
			for i = 1, 250 do
				-- every eighth in the same place as a unit, the others anywhere
				local at = units[i % 30 + 1]
				local x = if i % 8 == 0 then at.x else rand:random(-400, 1000)
				local y = if i % 8 == 0 then at.y else rand:random(-400, 1000)
				local bullet = boxed(rand:random(2, 20), x, y, rand:randomInt(2) + 1)
				-- one that came from far, and one from farther than is looked up
				bullet.lastX = f32(x + rand:random(-1, 1) * (if i % 9 == 0 then 400 else 20))
				bullet.name = `{i}`
				bullet.getCollisions = BulletComp.getCollisions
				bullet.collision = function() end
				bullets[i] = bullet
			end
			collisions:collideEntityGroup({
				each = function(_self: any, cons: (any) -> ())
					for _, bullet in bullets do
						cons(bullet)
					end
				end,
			})
			return table.concat(log, " ")
		end

		local wrong, hits = {}, 0
		for round = 1, 30 do
			local got = play(round)
			EntityCollisions.asksTeams = nil :: any
			local want = play(round)
			EntityCollisions.asksTeams = asksTeams
			if got ~= want then
				table.insert(wrong, `round {round}`)
			end
			hits += #string.split(want, " ")
		end
		assert.none(wrong, "rounds with other hits")
		assert.truthy(hits > 200, `{hits} hits`)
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
