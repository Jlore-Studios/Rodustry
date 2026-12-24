--!strict
-- Rodustry: original file (GPL-3.0).
-- The grid that a layer's bodies are in (src/core/async/BodyGrid.luau) against the quad tree that Java makes of them in each tick: every
-- question that a step asks is asked of both, and they have to name the same bodies in the same order.

local assert = require("../../assert")
local keep = require("../../keep")
local Num = require("../../../src/core/java/Num")
local PhysicsProcess = require("../../../src/core/async/PhysicsProcess")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars: any = require("../../../src/core/Vars")

local f32 = Num.f32

type Seen = { asked: number, several: number, missed: number }

-- Holds what a world's grid answers to a tree that is filled when it is.
local function hold(world: any, bounds: any, seen: Seen)
	local grid = world.tree
	local tree, found = QuadTree.new(bounds), Seq.new()
	local fill, intersect = grid.fill, grid.intersect
	function grid.fill(self: any, list: any)
		fill(self, list)
		tree:fill(list)
	end
	function grid.intersect(self: any, body: any, out: any)
		found:clear()
		tree:intersect(f32(body.x - body.radius), f32(body.y - body.radius), body.hitSize, body.hitSize, found)
		local want, touched = {}, false
		for i = 1, found.size do
			local other = found.items[i]
			if other ~= body and not other.collided then
				table.insert(want, other)
				local dx, dy = f32(body.x - other.x), f32(body.y - other.y)
				local together = f32(body.radius + other.radius)
				touched = touched or f32(f32(dx * dx) + f32(dy * dy)) < f32(together * together)
			end
		end
		-- Those that the tree's nodes hide, whose boxes overlap all the same.
		for i = 1, world.bodies.size do
			local other = world.bodies.items[i]
			local apart = f32(body.radius + other.radius) - 0.01
			if
				other ~= body
				and not other.collided
				and math.abs(other.x - body.x) < apart
				and math.abs(other.y - body.y) < apart
				and table.find(want, other) == nil
			then
				seen.missed += 1
			end
		end
		intersect(self, body, out)
		local got = {}
		for i = 1, out.size do
			local other = out.items[i]
			-- The tree itself answers with everybody.
			if not self.tree or other ~= body and not other.collided then
				table.insert(got, other)
			end
		end
		if touched or self.tree then
			seen.asked += 1
			seen.several += if #want > 1 then 1 else 0
			assert.equal(#got, #want)
			for i, other in want do
				assert.truthy(got[i] == other, `the {i}th of {#want}`)
			end
		else
			assert.equal(#got, 0)
		end
	end
end

type Crowd = {
	bounds: { number },
	count: number,
	-- where they are, and how far they go in a step
	left: number,
	bottom: number,
	width: number,
	height: number,
	speed: number,
	-- from how small to how large they are
	sizes: { number },
	-- whether they are on whole numbers of this only
	snap: number?,
}

local function run(crowd: Crowd, seed: number, steps: number): (Seen, any)
	local seen = { asked = 0, several = 0, missed = 0 }
	local rand = Rand.new(seed)
	local bounds = Rect.new(table.unpack(crowd.bounds))
	local world: any = PhysicsProcess.PhysicsWorld.new(bounds, seed)
	hold(world, bounds, seen)
	local bodies: { any } = {}
	-- They stay in their world, which is small.
	local function snapped(value: number, from: number, size: number): number
		local snap = crowd.snap
		return if snap == nil then value else math.clamp(math.round(value / snap) * snap, from + 12, from + size - 12)
	end
	local function join()
		local body = PhysicsProcess.PhysicsBody.new()
		body.x = f32(crowd.left + rand:random(crowd.width))
		body.y = f32(crowd.bottom + rand:random(crowd.height))
		-- Some on a whole number, where the tree's lines are.
		if rand:randomInt(3) == 0 then
			body.x, body.y = math.round(body.x), math.round(body.y)
		end
		body.x, body.y = snapped(body.x, bounds.x, bounds.width), snapped(body.y, bounds.y, bounds.height)
		body.mass = 1 + rand:random(200)
		body:setRadius(f32(crowd.sizes[1 + rand:randomInt(#crowd.sizes - 1)] / 2))
		body.local_ = rand:randomInt(9) > 0
		table.insert(bodies, body)
		world:add(body)
	end
	for _ = 1, crowd.count do
		join()
	end
	for step = 1, steps do
		for i, body in bodies do
			-- A third of them stand.
			if i % 3 > 0 then
				body.x = f32(body.x + rand:range(crowd.speed))
				body.y = f32(body.y + rand:range(crowd.speed))
			end
			body.x, body.y = snapped(body.x, bounds.x, bounds.width), snapped(body.y, bounds.y, bounds.height)
		end
		if step % 5 == 0 then
			for _ = 1, 3 do
				world:remove(table.remove(bodies, 1 + rand:randomInt(#bodies - 1)))
				join()
			end
			-- Two on the same spot.
			bodies[1].x, bodies[1].y = bodies[2].x, bodies[2].y
		end
		world:update()
	end
	return seen, world
end

-- As World.getQuadBounds has them.
local function around(width: number, height: number): { number }
	return { -250, -250, width * 8 + 500, height * 8 + 500 }
end

return keep({ Vars }, {
	["it names whom the tree names, in the tree's order"] = function()
		local seen = { asked = 0, several = 0, missed = 0 }
		for seed, crowd in
			{
				-- a crowd, one that is spread out, one on a spot, one that is thrown about, large ones among small ones, and few
				{ around(130, 70), 90, 300, 100, 160, 160, 1, { 5, 8, 10, 13 } },
				{ around(500, 500), 200, 0, 0, 4000, 4000, 3, { 8, 10, 30, 46 } },
				{ around(50, 50), 60, 200, 200, 4, 4, 0.5, { 8, 10 } },
				{ around(77, 131), 80, 100, 100, 300, 300, 30, { 8, 13, 22 } },
				{ around(64, 64), 70, 120, 120, 200, 200, 2, { 4, 5, 60, 8 } },
				-- large ones on a spot, which throw each other far
				{ around(300, 300), 60, 1200, 1150, 60, 60, 5, { 40, 60, 90, 8 } },
				-- with their edges on the tree's lines
				{ { 0, 0, 512, 256 }, 90, 100, 60, 200, 120, 6, { 8, 16 }, 4 },
				{ { 0, 0, 512, 256 }, 12, 200, 100, 60, 40, 1, { 8, 16 } },
				{ { -100, -50, 333, 777 }, 60, 0, 60, 160, 300, 4, { 8, 16, 20 } },
			} :: { any }
		do
			local bounds, count, left, bottom, width, height, speed, sizes, snap = table.unpack(crowd)
			local some, world = run({
				bounds = bounds,
				count = count,
				left = left,
				bottom = bottom,
				width = width,
				height = height,
				speed = speed,
				sizes = sizes,
				snap = snap,
			}, seed, 100)
			assert.equal({ world.tree.exact, world.tree.tree }, { true, false })
			seen.asked += some.asked
			seen.several += some.several
			seen.missed += some.missed
		end
		-- All that can go wrong has come up.
		assert.truthy(seen.asked > 5000, `{seen.asked} questions`)
		assert.truthy(seen.several > 2000, `{seen.several} with an order`)
		assert.truthy(seen.missed >= 10, `{seen.missed} that the tree misses`)
	end,

	["a step with somebody outside of the world, or none of whose lines are floats, asks the tree itself"] = function()
		local out = { bounds = around(20, 20), count = 40, left = -260, bottom = -260, width = 80, height = 80 }
		local seen, world = run({
			bounds = out.bounds,
			count = out.count,
			left = out.left,
			bottom = out.bottom,
			width = out.width,
			height = out.height,
			speed = 6,
			sizes = { 8, 20 },
		}, 3, 80)
		assert.truthy(world.tree.exact and seen.asked > 500, `{seen.asked} questions`)
		seen, world = run({
			bounds = { 0.1, 0, 300.7, 300 },
			count = 40,
			left = 50,
			bottom = 50,
			width = 80,
			height = 80,
			speed = 6,
			sizes = { 8, 20 },
		}, 4, 20)
		assert.truthy(not world.tree.exact and seen.asked > 200, `{seen.asked} questions`)
	end,

	["nothing stays in it of those that left"] = function()
		local seen, world = run({
			bounds = around(60, 60),
			count = 50,
			left = 100,
			bottom = 100,
			width = 120,
			height = 120,
			speed = 2,
			sizes = { 8, 20 },
		}, 5, 30)
		assert.truthy(seen.several > 100)
		assert.truthy(next(world.tree.squares) ~= nil and next(world.tree.counts) ~= nil)
		for i = world.bodies.size, 1, -1 do
			world:remove(world.bodies.items[i])
		end
		world:update()
		assert.equal({ next(world.tree.squares), next(world.tree.counts) } :: { any }, {})
		assert.equal({ world.tree.largest, world.tree.whole.totalObjects }, { 0, 0 })
	end,
})
