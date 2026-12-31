--!strict
-- Rodustry: original file (GPL-3.0).
-- PhysicsProcess (src/core/async/PhysicsProcess.luau) against Java's (data/upstream/vectors/entity-async.json): one
-- layer's bodies pushing each other, stacked ones too, and the whole process with units that walk, change layer,
-- leave and join. Java's random directions come from the same seeds the port uses.

local assert = require("../../assert")
local keep = require("../../keep")
local entities = require("../../entities")
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local LateTree: any = require("../../../src/core/entities/LateTree")
local Num = require("../../../src/core/java/Num")
local PhysicsComp = require("../../../src/core/entities/comp/PhysicsComp")
local PhysicsProcess = require("../../../src/core/async/PhysicsProcess")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Time: any = require("../../../src/core/arc/util/Time")
local UnitComp: any = require("../../../src/core/entities/comp/UnitComp")
local Vars: any = require("../../../src/core/Vars")

local vectors = entities.vectors("async")

local Walker = EntityProcess.define({ name = "Walker", value = { PhysicsComp }, excludeGroups = { "all" } })
function Walker.collisionLayer(self: any): number
	return self.layer
end

local function walker(hitSize: number, x: number, y: number, layer: number): any
	local w = Walker.create()
	w.hitSize, w.x, w.y, w.layer = hitSize, x, y, layer
	w.type = { physics = true }
	w.added = true
	return w
end

return keep({ Vars, Time }, {
	["a layer's bodies push apart as Java's do"] = function()
		for i, case in vectors.worlds do
			-- the bounds of a 30 by 20 world
			local world = PhysicsProcess.PhysicsWorld.new(Rect.new(-250, -250, 740, 660), i - 1)
			local bodies = {}
			for j, made in case.made do
				local body = PhysicsProcess.PhysicsBody.new()
				local x, y, radius, mass = entities.floats({ table.unpack(made, 1, 4) })
				body.x, body.y, body.mass = x, y, mass
				body:setRadius(radius)
				body.local_ = made[5] == 1
				bodies[j] = body
				world:add(body)
			end
			for step, want in case.steps do
				if step == 6 then
					world:remove(bodies[4])
				end
				world:update()
				local places = {}
				for _, body in bodies do
					table.insert(places, body.x)
					table.insert(places, body.y)
				end
				entities.same(places, want, `world {i}, step {step}`)
			end
		end
	end,

	["units move, change layer, leave and join as Java's do"] = function()
		entities.withWorld(30, 20, {}, function()
			local physics = PhysicsProcess.new()
			local walkers = {}
			for frame, row in vectors.frames do
				for _, did in row[1] do
					local op = did[1]
					if op == 0 then
						local hitSize, x, y = entities.floats({ table.unpack(did[2], 1, 3) })
						local w = walker(hitSize, x, y, did[2][4])
						table.insert(walkers, w)
						physics:add(w)
						physics:add(w)
						assert.truthy(w.hasPhysicsRef)
						continue
					end
					local w = walkers[did[2] + 1]
					if op == 1 then
						w.x, w.y = entities.floats(did[3])
					elseif op == 2 then
						w.layer = did[3]
					else
						w.added = false
					end
				end
				physics:begin()
				local places: { any } = {}
				for _, w in walkers do
					table.insert(places, w.x)
					table.insert(places, w.y)
					table.insert(places, w.hasPhysicsRef)
				end
				entities.same(places, row[2], `frame {frame}`)
			end
		end)
	end,

	["on a client, a layer without a body of its own does nothing, and the others push that body as ever"] = function()
		local function run(count: number, own: number?, fills: { number }): { number }
			local world = PhysicsProcess.PhysicsWorld.new(Rect.new(-250, -250, 740, 660), 1)
			local tree: any = world.tree
			local fill = tree.fill
			fills[1] = 0
			function tree.fill(self: any, list: any)
				fills[1] += 1
				fill(self, list)
			end
			local bodies = {}
			for i = 1, count do
				local body = PhysicsProcess.PhysicsBody.new()
				body.x, body.y, body.mass, body.local_ = i * 3, 20 + i % 2, 50, i == own
				body:setRadius(4)
				-- As it was left by a step in which it collided.
				body.collided = true
				bodies[i] = body
				world:add(body)
			end
			world:update()
			local out = {}
			for _, body in bodies do
				table.insert(out, body.x)
				table.insert(out, body.y)
			end
			return out
		end
		local fills = { 0 }
		-- A server looks at every layer, as Java's does.
		run(12, nil, fills)
		assert.equal(fills[1], 1)
		Vars.net = {
			client = function(): boolean
				return true
			end,
		}
		local none = run(12, nil, fills)
		assert.equal(fills[1], 0)
		for i = 1, 12 do
			assert.equal({ none[i * 2 - 1], none[i * 2] }, { i * 3, 20 + i % 2 })
		end
		local one = run(12, 1, fills)
		assert.equal(fills[1], 1)
		assert.truthy(one[1] < 3)
		for i = 3, 24 do
			assert.equal(one[i], none[i])
		end
	end,

	["on a client, a step that nobody is near for is passed over, and its own unit goes as with every step"] = function()
		-- Units that cross the way of a client's own, which goes to the right and starts to fly for a while. Where it was, and how often
		-- the worlds were looked at.
		local function run(whole: boolean): ({ number }, number, any)
			local out, looked, gone = {}, 0, nil
			entities.withWorld(60, 60, {}, function()
				Vars.net = {
					client = function(): boolean
						return true
					end,
				}
				local update = PhysicsProcess.PhysicsWorld.update
				local physics = PhysicsProcess.new()
				local walkers = {}
				for i = 0, 24 do
					walkers[i + 1] = walker(6 + i % 5 * 4, 10 + i * 16, 100 + i % 3 * 30, i % 4 // 3 * 2)
					physics:add(walkers[i + 1])
				end
				local own = walkers[1]
				function own.isLocal(): boolean
					return true
				end
				gone = walkers[20]
				function PhysicsProcess.PhysicsWorld.update(self: any)
					looked += 1
					update(self)
				end
				local ok, why = pcall(function()
					for frame = 1, 600 do
						own.x = Num.f32(own.x + 0.7)
						own.y = Num.f32(own.y + (100 - own.y) * 0.02)
						own.layer = if frame > 200 and frame < 260 then 2 else 0
						for i = 2, 25 do
							local w = walkers[i]
							w.y = Num.f32(w.y + (if frame // 100 % 2 == 0 then -0.4 else 0.4))
						end
						if frame == 300 then
							gone.added = false
						elseif frame == 380 then
							walkers[26] = walker(8, own.x, own.y, 0)
							physics:add(walkers[26])
						end
						-- One that pushes it and is far in the next frame.
						if frame % 50 == 10 then
							walkers[25].x, walkers[25].y = own.x, own.y - 5
						elseif frame % 50 == 11 then
							walkers[25].x, walkers[25].y = 450, 400
						end
						if whole then
							physics.idled = math.huge
						end
						physics:begin()
						table.insert(out, own.x)
						table.insert(out, own.y)
					end
				end)
				PhysicsProcess.PhysicsWorld.update = update
				assert.truthy(ok, tostring(why))
			end)
			return out, looked / 4, gone
		end
		local want, every = run(true)
		local got, some, gone = run(false)
		assert.equal(every, 600)
		assert.equal(got, want)
		assert.truthy(some > 50 and some < 400, `{some} of 600 steps`)
		-- It let go of the one that is gone.
		assert.equal(gone.hasPhysicsRef, false)
		local pushed = 0
		for frame = 2, 600 do
			if math.abs(want[frame * 2 - 1] - want[frame * 2 - 3] - 0.7) > 0.01 then
				pushed += 1
			end
		end
		assert.truthy(pushed > 30, `pushed in {pushed}`)
	end,

	["in a crowd only those near a client's own unit are asked whether they touch it, and it is pushed as if all were"] = function()
		local function run(live: boolean): ({ number }, number)
			local out, looked = {}, 0
			entities.withWorld(100, 100, {}, function()
				Vars.net = {
					client = function(): boolean
						return true
					end,
				}
				local physics, walkers, speeds = PhysicsProcess.new(), {}, {}
				LateTree.live, Time.delta = live, 1
				for i = 0, 199 do
					walkers[i + 1] = walker(6 + i % 5 * 4, 20 + i % 20 * 38, 20 + i // 20 * 76, i % 4 // 3 * 2)
					-- Up to as fast as the fastest type.
					speeds[i + 1] = { (i * 7 % 9 - 4) * 0.9, (i * 5 % 9 - 4) * 0.9 }
					physics:add(walkers[i + 1])
				end
				local own = walkers[90]
				function own.isLocal(): boolean
					return true
				end
				for frame = 1, 600 do
					own.x = Num.f32(own.x + math.cos(frame / 60) * 3)
					own.y = Num.f32(own.y + math.sin(frame / 60) * 3)
					own.layer = if frame > 200 and frame < 260 then 2 else 0
					for i, w in walkers do
						local speed = speeds[i]
						if w == own then
							continue
						end
						if w.x + speed[1] < 10 or w.x + speed[1] > 790 then
							speed[1] = -speed[1]
						end
						if w.y + speed[2] < 10 or w.y + speed[2] > 790 then
							speed[2] = -speed[2]
						end
						w.x, w.y = Num.f32(w.x + speed[1]), Num.f32(w.y + speed[2])
						if (frame + i) % 97 == 0 then
							w.layer = if w.layer == 0 then 2 else 0
						end
					end
					if frame % 100 == 50 then
						-- One goes and one comes.
						walkers[frame // 100 + 1].added = false
						local w = walker(8, own.x + 90, own.y, 0)
						table.insert(walkers, w)
						table.insert(speeds, { -2, 0 })
						physics:add(w)
					end
					physics:begin()
					table.insert(out, own.x)
					table.insert(out, own.y)
				end
				looked = physics.looked
			end)
			LateTree.live = false
			return out, looked / 600
		end
		local want, every = run(false)
		local got, some = run(true)
		assert.equal(got, want)
		assert.truthy(every > 150 and some < every / 2.5, `{some} for {every} in a step`)
		local pushed = 0
		for frame = 2, 600 do
			local x, y = want[frame * 2 - 1] - want[frame * 2 - 3], want[frame * 2] - want[frame * 2 - 2]
			if math.abs(x * x + y * y - 9) > 0.05 then
				pushed += 1
			end
		end
		assert.truthy(pushed > 30, `pushed in {pushed}`)
	end,

	["on a client, the unit that the player goes into is its own from the next step on"] = function()
		entities.withWorld(60, 60, {}, function()
			Vars.net = {
				client = function(): boolean
					return true
				end,
			}
			local physics, walkers, own = PhysicsProcess.new(), {}, 1
			for i = 1, 6 do
				local unit = walker(8, 40 * i, 100, 0)
				walkers[i] = unit
				function unit.isLocal(): boolean
					return own == i
				end
				physics:add(unit)
			end
			-- Each in turn stands on another and is pushed. Everybody else is far.
			for _, who in { 1, 4, 2, 6, 1 } do
				own = who
				for i, unit in walkers do
					unit.x, unit.y = 40 * i, 100
				end
				local unit = walkers[who]
				for _ = 1, 4 do
					physics:begin()
				end
				assert.near(unit.x, 40 * who, 0.01)
				walkers[if who == 3 then 5 else 3].x, walkers[if who == 3 then 5 else 3].y = unit.x + 3, unit.y
				for _ = 1, 4 do
					physics:begin()
				end
				assert.truthy(unit.x < 40 * who - 0.1, `{who} is at {unit.x}`)
			end
		end)
	end,

	["on a client only the bodies of its own unit's layer go where their units are, and it is pushed as if all did"] = function()
		-- plain: whether the units say their layer as UnitComp does, by which the process tells it without a call.
		local function run(plain: boolean): ({ number }, { any }, { any })
			local out, walkers, refs = {}, {}, {}
			entities.withWorld(60, 60, {}, function()
				Vars.net = {
					client = function(): boolean
						return true
					end,
				}
				local physics = PhysicsProcess.new()
				for i = 0, 24 do
					local w = walker(6 + i % 5 * 4, 10 + i * 12, 100 + i % 3 * 6, 0)
					w.type = { physics = true, allowLegStep = i % 4 == 3, legPhysicsLayer = true }
					w.elevation = if i % 4 == 2 then 1 else 0
					local layer = UnitComp.collisionLayer
					function w.isGrounded(self: any): boolean
						return self.elevation < 0.001
					end
					w.collisionLayer = if plain
						then layer
						else function(self: any): number
							return layer(self)
						end
					walkers[i + 1] = w
					physics:add(w)
				end
				local own = walkers[1]
				function own.isLocal(): boolean
					return true
				end
				for frame = 1, 400 do
					own.x = Num.f32(own.x + 0.7)
					own.y = Num.f32(own.y + (100 - own.y) * 0.02)
					own.elevation = if frame > 200 and frame < 260 then 1 else 0
					for i = 2, 25 do
						walkers[i].y = Num.f32(walkers[i].y + (if frame // 50 % 2 == 0 then -0.4 else 0.4))
					end
					physics:begin()
					table.insert(out, own.x)
					table.insert(out, own.y)
				end
				for i = 1, 25 do
					refs[i] = (physics.refs :: any):get(i - 1)
				end
			end)
			return out, walkers, refs
		end
		local want = run(false)
		local got, walkers, refs = run(true)
		assert.equal(got, want)
		local pushed, there, left = 0, 0, 0
		for frame = 2, 400 do
			pushed += if math.abs(want[frame * 2 - 1] - want[frame * 2 - 3] - 0.7) > 0.01 then 1 else 0
		end
		for i, w in walkers do
			local body = refs[i].body
			if i > 1 and w.elevation == 0 and not w.type.allowLegStep then
				there += if body.x == w.x and body.y == w.y then 1 else 0
			elseif i > 1 then
				left += if body.y ~= w.y then 1 else 0
			end
		end
		assert.truthy(pushed > 30, `pushed in {pushed}`)
		assert.equal({ there, left }, { 12, 12 })
	end,

	["one that nobody pushes has a float for a place after a step, as when Java's move adds 0 to it"] = function()
		entities.withWorld(30, 30, {}, function()
			local physics = PhysicsProcess.new()
			local places = { { 0.1, 50 }, { 50, 0.1 }, { -0, 100 }, { 100, -0 }, { 150, 150.25 } }
			local walkers = {}
			for i, place in places do
				walkers[i] = walker(8, place[1], place[2], 0)
				physics:add(walkers[i])
			end
			physics:begin()
			for i, place in places do
				local x, y = Num.f32(place[1] + 0), Num.f32(place[2] + 0)
				-- 1 / 0 and 1 / -0 differ
				local w = walkers[i]
				assert.equal({ w.x, w.y, 1 / w.x, 1 / w.y }, { x, y, 1 / x, 1 / y })
			end
		end)
	end,

	["it takes only what has physics, and a reset forgets it"] = function()
		entities.withWorld(4, 4, {}, function()
			local physics = PhysicsProcess.new()
			physics:begin()
			local ghost = walker(8, 0, 0, 0)
			ghost.type = { physics = false }
			physics:add(ghost)
			physics:add(nil)
			assert.equal({ ghost.hasPhysicsRef, physics.refs.size }, { false, 0 } :: { any })

			physics:add(walker(8, 0, 0, 0))
			assert.equal({ physics.refs.size, #(physics.physics :: any) }, { 1, 4 })
			assert.truthy(not physics:shouldProcess(), "its worlds run in begin")
			physics:reset()
			assert.equal({ physics.refs.size, physics.physics == nil }, { 0, true } :: { any })
		end)
	end,
})
