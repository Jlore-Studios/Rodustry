--!strict
-- Rodustry: original file (GPL-3.0).
-- The one loop over all bullets (src/core/entities/Flight), the squares that say where units are (UnitSquares) and a shield's look at the
-- bullets (LateTree.shield): the same worlds with each of them and without, to the bit and in the same order. That what they leave
-- Java's methods to do is Java's is Bullet.spec's.

local assert = require("../../assert")
local bullets = require("../../bullets")
local keep = require("../../keep")
local Bullet: any = require("../../../src/core/entities/Bullet")
local BulletType: any = require("../../../src/core/entities/bullet/BulletType")
local EntityCollisions: any = require("../../../src/core/entities/EntityCollisions")
local EntityGroup: any = require("../../../src/core/entities/EntityGroup")
local Flight: any = require("../../../src/core/entities/Flight")
local ForceFieldAbility: any = require("../../../src/core/entities/abilities/ForceFieldAbility")
local Groups: any = require("../../../src/core/gen/Groups")
local Intersector: any = require("../../../src/core/arc/math/geom/Intersector")
local LateTree: any = require("../../../src/core/entities/LateTree")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MissileBulletType: any = require("../../../src/core/entities/bullet/MissileBulletType")
local Num = require("../../../src/core/java/Num")
local Pools = require("../../../src/core/arc/util/pooling/Pools")
local Rand = require("../../../src/core/arc/math/Rand")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local UnitSquares: any = require("../../../src/core/entities/UnitSquares")
local Vars = require("../../../src/core/Vars")

local f32 = Num.f32
local TEAMS = { Team.sharded, Team.crux, Team.derelict, Team.malis }
local SIZE = 24

-- What a type may have that a tick's flight depends on. Each case takes some of them.
local KINDS: { (any, any) -> () } = {
	function(type_, rand)
		type_.drag = f32(rand:random(0.1))
	end,
	function(type_, rand)
		type_.accel = f32(rand:random(0.2))
	end,
	function(type_)
		type_.sticky = true
	end,
	function(type_)
		type_.collideFloor = true
	end,
	function(type_)
		type_.collideTerrain = true
	end,
	function(type_)
		type_.collidesTeam = true
		type_.healPercent = 5
	end,
	function(type_)
		type_.collidesTiles = false
	end,
	function(type_)
		type_.collidesGround = false
	end,
	function(type_)
		type_.collides = false
	end,
	function(type_, rand)
		type_.pierce, type_.pierceBuilding = true, true
		type_.pierceCap = rand:randomInt(1, 3)
		type_.removeAfterPierce = rand:randomInt(0, 1) == 1
	end,
	function(type_)
		type_.homingPower = f32(0.1)
	end,
	function(type_)
		type_.weaveMag, type_.weaveScale = 2, 3
	end,
	function(type_)
		type_.rotateSpeed = 2
	end,
	function(type_)
		type_.trailChance, type_.trailEffect = f32(0.3), bullets.loggedEffect("trail")
	end,
	function(type_)
		type_.trailInterval, type_.trailEffect = 3, bullets.loggedEffect("interval")
	end,
	function(type_)
		local small = BulletType.new(2, 1)
		small.lifetime = 9
		small:init()
		type_.intervalBullet, type_.bulletInterval = small, 4
	end,
	function(type_)
		type_.followAimSpeed = 3
	end,
	function(type_)
		type_.circleShooter = true
	end,
	function(type_)
		type_.hitSize = 40
	end,
}

local function mover(b: any)
	b:moveRelative(0.25, 0.5)
end

-- bullets.updateTeams, and each team's list of its units, which the squares are filled from
local function updateTeams()
	bullets.updateTeams()
	for _, team in Team.all do
		team:data().units:clear()
	end
	for _, unit in Groups.unit do
		unit.team:data().units:add(unit)
	end
end

-- The ids start over, and nothing is in the pool of bullets.
local function startOver(seed: number)
	Groups.updatePooling()
	Bullet.create()
	Pools.get(Bullet, Bullet.create):clear()
	EntityGroup.lastId = 100000
	Mathf.rand:setSeed(seed)
end

local function look(): any
	local out: { any } = {}
	for _, b in Groups.bullet do
		table.insert(out, {
			b.id,
			b.team.id,
			b.x,
			b.y,
			b.lastX,
			b.lastY,
			b.vel.x,
			b.vel.y,
			b.time,
			b.hit,
			b.keepAlive,
			b.justSpawned,
			b.collided.size,
			bullets.indexOf(b.stickyTarget),
		})
	end
	local rand: any = Mathf.rand
	return { out, bullets.state(), bullets.takeLog(), { rand.seed0lo, rand.seed0hi, rand.seed1lo, rand.seed1hi } }
end

-- A world, units and buildings of four teams, and bullets of a few kinds from everywhere, by this seed. What is after each tick.
local function fight(seed: number, ticks: number, each: ((tick: number, types: { any }) -> ())?): { any }
	local rand: any = Rand.new(seed)
	bullets.emptyWorld(SIZE, SIZE)
	local function place(): number
		return f32(rand:random(-20, SIZE * 8 + 20))
	end
	for _ = 1, 40 do
		local wall = rand:randomInt(0, 1) == 1
		local x, y = rand:randomInt(0, SIZE - 1), rand:randomInt(0, SIZE - 1)
		bullets.setTile(x, y, if wall then "stone" else "space", if wall then "stone-wall" else "air")
	end
	for _ = 1, 50 do
		local x, y = rand:randomInt(0, SIZE - 1), rand:randomInt(0, SIZE - 1)
		if Vars.world:tile(x, y).build == nil then
			local build = bullets.addBuild(Vars.content:block("copper-wall"), TEAMS[rand:randomInt(1, 4)], x, y, 200)
			-- to be healed
			build.maxHealth = 400
		end
	end
	for _ = 1, 24 do
		local air = rand:randomInt(0, 1)
		local size = if rand:randomInt(0, 9) == 0 then 70 else 6 + rand:randomInt(0, 20)
		local unit =
			bullets.addUnit(Vars.content:unit("dagger"), TEAMS[rand:randomInt(1, 4)], place(), place(), air, size, 300)
		unit.vel:set(f32(rand:random(-2, 2)), f32(rand:random(-2, 2)))
		unit.aimX, unit.aimY = place(), place()
	end
	local types = {}
	for i = 1, 5 do
		local type_ = if rand:randomInt(0, 3) == 0 then MissileBulletType.new(4, 9) else BulletType.new(5, 9)
		type_.lifetime, type_.knockback = 30, 1
		-- the first has nothing of its own, and the second only what it is a kind for
		for _ = 3, math.min(i, 4) do
			KINDS[rand:randomInt(1, #KINDS)](type_, rand)
		end
		type_:init()
		types[i] = type_
	end

	Vars.indexer = bullets.plainIndexer
	startOver(seed)

	local seen = {}
	for tick = 1, ticks do
		Time.delta = if tick % 5 == 0 then f32(1.7) else 1
		for _ = 1, 4 do
			local type_ = types[rand:randomInt(1, #types)]
			local owner = bullets.units[rand:randomInt(1, 30)]
			local b = type_:create(
				owner,
				if owner ~= nil then owner.team else TEAMS[rand:randomInt(1, 4)],
				place(),
				place(),
				f32(rand:random(360)),
				f32(0.5 + rand:random(1)),
				1
			)
			if b ~= nil then
				if rand:randomInt(0, 4) == 0 then
					b.mover = mover
				end
			end
		end
		for i = 0, Groups.bullet:size() - 1, 7 do
			Groups.bullet:index(i).keepAlive = true
		end
		for _, unit in bullets.units do
			unit:set(f32(unit.x + f32(unit.vel.x * Time.delta)), f32(unit.y + f32(unit.vel.y * Time.delta)))
		end
		if each ~= nil then
			each(tick, types)
		end
		Groups.updatePooling()
		Groups.bullet:updatePhysics()
		Groups.unit:updatePhysics()
		updateTeams()
		Groups.bullet:update()
		Groups.bullet:collide()
		Time.update()
		seen[tick] = look()
	end
	return seen
end

local function same(now: { any }, java: { any }, where: string)
	for tick, state in java do
		for part, name in { "the bullets", "the units and buildings", "what happened", "the random source" } do
			assert.equal(now[tick][part], state[part], `{where}, tick {tick}: {name}`)
		end
	end
end

-- With the loop that each entity has a turn of its own in.
local function without(run: () -> any): any
	local fly = Groups.bullet.fly
	Groups.bullet.fly = nil
	local ok, result = pcall(run)
	Groups.bullet.fly = fly
	return if ok then result else error(result, 0)
end

local function counted(of: any, name: string, run: () -> any): (any, number)
	local method, calls = of[name], 0
	of[name] = function(...)
		calls += 1
		return method(...)
	end
	local ok, result = pcall(run)
	of[name] = method
	if not ok then
		error(result, 0)
	end
	return result, calls
end

return keep(
	{ Vars, Vars.state, BulletType, EntityCollisions, UnitSquares, Bullet },
	{
		["bullets of every kind fly as one by one"] = bullets.headless(function()
			assert.truthy(Groups.bullet.fly == Flight.update)
			for seed = 1, 30 do
				local java = without(function()
					return fight(seed, 24)
				end)
				same(fight(seed, 24), java, `seed {seed}`)
			end
		end),

		["a type that is changed is seen in the next tick"] = bullets.headless(function()
			-- a type that did nothing seeks, weaves, brakes and passes over buildings from tick 8, and no more from 16
			local function change(tick: number, types: { any })
				local type_ = types[1]
				if tick == 8 then
					type_.homingPower, type_.weaveMag, type_.drag, type_.collidesTiles = f32(0.2), 3, f32(0.05), false
				elseif tick == 16 then
					type_.homingPower, type_.weaveMag, type_.drag, type_.collidesTiles = 0, 0, 0, true
				end
			end
			for seed = 1, 8 do
				local java = without(function()
					return fight(seed, 24, change)
				end)
				same(fight(seed, 24, change), java, `seed {seed}`)
			end
			assert.equal(next(Flight.idles), nil, "nothing of a type is kept after a pass")
		end),

		["an entity with an update of its own has that"] = bullets.headless(function()
			bullets.emptyWorld(SIZE, SIZE)
			local type_ = BulletType.new(1, 1)
			type_:init()
			local b = type_:create(nil, Team.crux, 40, 40, 0)
			local updates = 0
			b.update = function()
				updates += 1
			end
			Groups.bullet:update()
			assert.equal({ updates, b.time }, { 1, 0 })
		end),

		["over open ground no type's update and no ray is run"] = bullets.headless(function()
			bullets.emptyWorld(SIZE, SIZE)
			local type_ = BulletType.new(3, 1)
			type_.lifetime = 60
			type_:init()
			for i = 1, 10 do
				type_:create(nil, Team.crux, 40, 20 * i, 0)
			end
			local _, rays = counted(Bullet, "tileRaycast", function()
				local _, updates = counted(BulletType, "update", function()
					Groups.bullet:update()
					Groups.bullet:update()
				end)
				-- counted, it is another update than the one that the loop knows
				assert.truthy(updates <= 20)
			end)
			assert.equal(rays, 0)
			assert.equal(Groups.bullet:index(0).x, 43)
		end),

		["whom a bullet meets is found as without the squares"] = bullets.headless(function()
			local empty, answers = UnitSquares.empty, { [true] = 0, [false] = 0 }
			for seed = 101, 120 do
				UnitSquares.empty = function(): boolean
					return false
				end
				local java = fight(seed, 24)
				UnitSquares.empty = function(...): boolean
					local answer = empty(...)
					answers[answer] += 1
					return answer
				end
				same(fight(seed, 24), java, `seed {seed}`)
			end
			assert.truthy(
				answers[true] > 500 and answers[false] > 500,
				`{answers[true]} near nobody, {answers[false]} not`
			)
		end),

		["a hit that moves a unit is noticed, however many there are"] = bullets.headless(function()
			-- each hit throws the next unit into the way of the next bullet, which is where nobody was
			bullets.emptyWorld(SIZE, SIZE)
			local type_ = BulletType.new(1, 5)
			type_.pierce = true
			type_:init()
			for i = 1, 8 do
				local unit = bullets.addUnit(Vars.content:unit("dagger"), Team.crux, 200, 10 + 30 * (i - 1), 0, 8, 100)
				unit.controller.hit = function()
					bullets.log("heard", i)
					local after = bullets.units[i + 1]
					if after ~= nil then
						after.x, after.lastX = 20, 20
					end
				end
				local b = type_:create(nil, Team.sharded, 20, 10 + 30 * (i - 1), 0)
				b.lastX, b.lastY = b.x, b.y
			end
			bullets.units[1].x, bullets.units[1].lastX = 20, 20
			Groups.bullet:updatePhysics()
			Groups.unit:updatePhysics()
			-- the trees have them where they are thrown to, so that they are found there
			for _, unit in bullets.units do
				unit.x = 20
			end
			updateTeams()
			for i = 2, 8 do
				bullets.units[i].x = 200
			end
			Groups.bullet:collide()
			local heard = {}
			for _, line in bullets.takeLog() do
				if line[1] == "heard" then
					table.insert(heard, line[2])
				end
			end
			assert.equal(heard, { 1, 2, 3, 4, 5, 6, 7, 8 })
		end),

		["squares: boxes, sizes and teams, and nothing is known outside of a pass"] = bullets.headless(function()
			bullets.emptyWorld(SIZE, SIZE)
			local present = Vars.state.teams.present
			local unit = bullets.addUnit(Vars.content:unit("dagger"), Team.crux, 100, 100, 0, 80, 100)
			updateTeams()
			assert.equal(UnitSquares.empty(0, 0, 1, 1, 0), false, "before a pass")
			UnitSquares.begin(present)
			assert.equal(UnitSquares.empty(0, 0, 10, 10, Team.sharded.id), true, "far away")
			assert.equal(UnitSquares.empty(50, 50, 11, 11, Team.sharded.id), false, "at the corner of its box")
			assert.equal(UnitSquares.empty(50, 50, 11, 11, Team.crux.id), true, "its own team")
			assert.equal(UnitSquares.empty(0, 0, 1000, 1000, Team.crux.id), false, "too large to look up")
			unit.hitSize = 8
			UnitSquares.touched()
			assert.equal(UnitSquares.empty(50, 50, 11, 11, Team.sharded.id), true, "a hit made it smaller")
			UnitSquares.finish()
			assert.equal(UnitSquares.empty(0, 0, 1, 1, 0), false, "after a pass")

			unit:remove()
			updateTeams()
			UnitSquares.begin(present)
			assert.equal(UnitSquares.empty(90, 90, 20, 20, Team.sharded.id), true, "of the next pass it is no part")
			UnitSquares.finish()
		end),

		["a shield takes the bullets that the tree would give it, in its order"] = bullets.headless(function()
			-- the same bullets and shields, some made anew, moved or gone since the tree was noted
			local function play(seed: number): (any, number)
				local rand: any = Rand.new(seed)
				bullets.emptyWorld(SIZE, SIZE)
				startOver(seed)
				local type_, tough = BulletType.new(2, 6), BulletType.new(2, 6)
				tough.absorbable = false
				type_:init()
				tough:init()
				local function shot(i: number): any
					local b = (if i % 5 == 0 then tough else type_):create(
						nil,
						TEAMS[rand:randomInt(1, 2)],
						f32(rand:random(256)),
						f32(rand:random(256)),
						f32(rand:random(360))
					)
					b.index = i
					return b
				end
				local all = {}
				for i = 1, rand:randomInt(1, 40) do
					all[i] = shot(i)
				end
				local shields = {}
				for i = 1, 12 do
					local unit = bullets.addUnit(
						Vars.content:unit("dagger"),
						TEAMS[rand:randomInt(1, 2)],
						f32(rand:random(256)),
						f32(rand:random(256)),
						0,
						8,
						100
					)
					local sides = rand:randomInt(3, 8)
					local field =
						ForceFieldAbility.new(20 + rand:randomInt(0, 60), 1, 15, 60, sides, rand:randomInt(0, 90))
					field.radiusScale, field.wasBroken, unit.shield = 1, false, 15
					shields[i] = { unit = unit, field = field }
				end
				Groups.bullet:updatePhysics()
				if seed % 3 == 0 then
					Groups.bullet:tree()
				end
				for i = 1, #all, 6 do
					if i % 4 == 1 then
						all[i]:remove()
					elseif i % 4 == 3 then
						all[i].x = f32(rand:random(256))
					end
				end
				if seed % 2 == 0 then
					Groups.updatePooling()
					for i = 1, 4 do
						shot(100 + i)
					end
				end
				local order = {}
				local absorb = Bullet.absorb
				Bullet.absorb = function(b: any)
					table.insert(order, b.index)
					absorb(b)
				end
				for _, shield in shields do
					shield.field:update(shield.unit)
					table.insert(order, shield.unit.shield)
				end
				Bullet.absorb = absorb
				return { order, look() }, #order - #shields
			end
			local shield, taken = LateTree.shield, 0
			for seed = 1, 100 do
				LateTree.shield = function(_, group, _, _, x, y, radius, _, consumer)
					local size = f32(radius * 2)
					group:intersect(f32(x - radius), f32(y - radius), size, size, consumer)
				end
				local ok, java = pcall(play, seed)
				LateTree.shield = shield
				assert.truthy(ok, tostring(java))
				local now, count = play(seed)
				assert.equal(now, java, `seed {seed}`)
				taken += count
			end
			assert.truthy(taken > 100, `only {taken} were taken`)
		end),

		["a regular polygon's circles say what its corners do"] = function()
			local rand: any = Rand.new(3)
			local floats: any = require("../../../src/core/arc/struct/FloatSeq").new()
			local Vec2: any = require("../../../src/core/arc/math/geom/Vec2")
			local s, inside = Vec2.new(), 0
			for i = 1, 3000 do
				local sides, radius = rand:randomInt(3, 9), f32(rand:random(if i % 2 == 0 then 3 else 200))
				local cx, cy, rotation = f32(rand:random(4000)), f32(rand:random(4000)), f32(rand:random(360))
				local x, y = f32(cx + rand:random(-1.1, 1.1) * radius), f32(cy + rand:random(-1.1, 1.1) * radius)
				floats:clear()
				for side = 0, sides - 1 do
					s:trns(f32(f32(f32(side * 360) / sides) + rotation), radius)
					floats:add(f32(cx + s.x), f32(cy + s.y))
				end
				local java = Intersector.isInPolygon(floats.items, 0, floats.size, x, y)
				assert.equal(Intersector.isInRegularPolygon(sides, cx, cy, radius, rotation, x, y), java, `{i}`)
				inside += if java then 1 else 0
			end
			assert.truthy(inside > 500 and inside < 2500)
		end,
	} :: any
)
