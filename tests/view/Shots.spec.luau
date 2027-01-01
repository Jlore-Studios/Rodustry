--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's bullets, effects, fires and puddles, updated as the world is drawn (src/view/Shots). Each kind of bullet flies, turns, hits and
-- ends as upstream's own update has it with half the frames, and none flies on through what it hit.
local BulletType: any = require("../../src/core/entities/bullet/BulletType")
local ChildComp: any = require("../../src/core/entities/comp/ChildComp")
local Blocks: any = require("../../src/core/content/Blocks")
local Core: any = require("../../src/core/arc/Core")
local CrowdShots: any = require("../../src/view/CrowdShots")
local CrowdUnits = require("../../src/view/CrowdUnits")
local EntityGroup: any = require("../../src/core/entities/EntityGroup")
local Fire: any = require("../../src/core/entities/Fire")
local FlakBulletType: any = require("../../src/core/entities/bullet/FlakBulletType")
local Fx: any = require("../../src/core/content/Fx")
local Groups: any = require("../../src/core/gen/Groups")
local Liquids: any = require("../../src/core/content/Liquids")
local Mathf: any = require("../../src/core/arc/math/Mathf")
local Num = require("../../src/core/java/Num")
local Puddle: any = require("../../src/core/entities/Puddle")
local Puddles: any = require("../../src/core/entities/Puddles")
local Shots = require("../../src/view/Shots")
local Team: any = require("../../src/core/game/Team")
local Threads: any = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local heap = require("../../tools/memory/heap")
local keep = require("../keep")

local f32 = Num.f32

-- A client's world, in view as a whole, and run in it. It has units that stand, and no bullets yet.
local function client(run: (units: { any }) -> (), own: boolean?)
	keep({ Core, Vars }, {
		run = function()
			-- No crowd that another spec had.
			CrowdUnits.many(0)
			local busy = busyworld.new(0, 900, 400)
			local net = Vars.net
			local clientOf, delta, internal = rawget(net, "client"), Time.delta, Time.getInternalTime()
			local ok, why = pcall(function()
				Core.camera.position:set(360, 360)
				Core.camera:resize(4000, 4000)
				local units: { any } = {}
				for y = 16, 56, 8 do
					for i, name in { "dagger", "flare" } do
						table.insert(units, Vars.content:unit(name):spawn(Team.crux, (62 + i * 4) * 8, y * 8))
					end
				end
				Groups.unit:updatePhysics()
				Vars.state.teams:updateTeamStats()
				if not own then
					function net.client(): boolean
						return true
					end
				end
				run(units)
			end)
			net.client, Time.delta = clientOf, delta
			Time.setInternalTime(internal)
			busy.close()
			if not ok then
				error(why, 0)
			end
		end,
	}).run()
end

-- How long the frames are: the sum of any two is right to the bit.
local function deltaOf(frame: number): number
	return 1 + frame % 3 * 0.25
end

type Flight = {
	-- Where it is after each second frame, how old it is and which way it goes, as long as it lives.
	path: { { number } },
	-- What it hit, in turn, and the frame in which it ended.
	hits: { string },
	ended: number,
	speed: number,
	about: string,
}

type Runner = {
	-- update(waits): the bullets, after what a frame does before.
	update: (waits: boolean) -> (),
	-- Whether two frames are one.
	half: boolean?,
	-- Which frames wait: the even ones without it.
	wait: ((frame: number) -> boolean)?,
}

local function upstream()
	Groups.bullet:update()
	Groups.bullet:collide()
end

-- From where each kind of bullet is shot, and to where: at two units, past them, at others in a row, over the water where nobody is, and at walls.
local WAYS = { { 420, 260, 1 }, { 470, 226, -2 }, { 528, 60, 88 }, { 40, 20, 20 }, { 420, 440, 2 } }

-- The bullets of all kinds of the content, each kind by itself.
local function flights(runner: Runner, frames: number): { [string]: Flight }
	local out = {}
	client(function(units: { any })
		local walls: { any } = {}
		for y = 52, 60 do
			local tile = Vars.world:tile(60, y)
			tile:setBlock(Blocks.titaniumWall, Team.crux, 0)
			table.insert(walls, tile.build)
		end
		local places = {}
		for i, unit in units do
			places[i] = { unit.x, unit.y, unit.health }
		end
		local kinds = Vars.content:bullets()
		for k = 0, kinds.size - 1 do
			local kind = kinds:get(k)
			EntityGroup.lastId = 100000
			Mathf.rand:setSeed(0, k)
			Time.setInternalTime(0)
			Time.clear()
			Groups.bullet:clear()
			Groups.effect:clear()
			for i, unit in units do
				unit.x, unit.y, unit.health = places[i][1], places[i][2], places[i][3]
				unit.vel:setZero()
				unit:clearStatuses()
			end
			for _, wall in walls do
				wall.health = 1e6
			end
			local shot: { [any]: Flight } = {}
			local live: { any } = {}
			local flight: Flight? = nil
			local function hears(name: string)
				local was = kind[name]
				kind[name] = function(self: any, bullet: any, target: any, ...: any): any
					flight = shot[bullet]
					if flight ~= nil then
						local what = if type(target) == "table" and target.id ~= nil then ` {target.id}` else ""
						table.insert(flight.hits, name .. what)
					end
					return was(self, bullet, target, ...)
				end
			end
			for i, way in WAYS do
				local bullet = kind:create(nil, Team.sharded, way[1], way[2], way[3])
				if bullet ~= nil then
					local made = {
						path = {},
						hits = {},
						ended = 0,
						speed = bullet.vel:len(),
						about = `drag {kind.drag} accel {kind.accel} homing {kind.homingPower} weave {kind.weaveMag} speed {kind.speed} life {kind.lifetime} inaccuracy {kind.velocityScaleRandMin} pierce {kind.pierce} circle {kind.circleShooter}`,
					}
					shot[bullet] = made
					live[i] = bullet
					out[`{k} {i}`] = made
				end
			end
			for _, name in { "hitTile", "hitEntity", "despawned" } do
				hears(name)
			end
			local ok, why = pcall(function()
				for frame = 1, frames do
					-- A new one has the first frame for itself. Then two and two belong together.
					local first = frame % 2 == 0
					Time.delta = deltaOf(frame)
					if runner.half then
						if first then
							continue
						end
						Time.delta += if frame > 1 then deltaOf(frame - 1) else 0
					end
					Time.update()
					Groups.updatePooling()
					Groups.bullet:updatePhysics()
					Groups.unit:updatePhysics()
					runner.update(if runner.wait ~= nil then runner.wait(frame) else first)
					local left = false
					for i in WAYS do
						local bullet = live[i]
						if bullet ~= nil then
							if not bullet:isAdded() then
								shot[bullet].ended = frame
								-- The pool may give it again.
								shot[bullet], live[i] = nil, nil
							else
								left = true
								if not first then
									table.insert(
										shot[bullet].path,
										{ bullet.x, bullet.y, bullet.time, bullet.vel:angle() }
									)
								end
							end
						end
					end
					if not left then
						break
					end
				end
			end)
			for _, name in { "hitTile", "hitEntity", "despawned" } do
				rawset(kind, name, nil)
			end
			if not ok then
				error(`{kind.name or k}: {why}`, 0)
			end
		end
	end)
	return out
end

local FLAK = FlakBulletType :: any

-- How often a bullet hit each thing, in the order in which it met them.
local function met(flight: Flight): string
	local seen, out = {}, {}
	for _, hit in flight.hits do
		if not seen[hit] then
			seen[hit] = true
			table.insert(out, hit)
		end
	end
	return table.concat(out, ", ")
end

-- A bullet's kind, by the name that flights() gives it.
local function kindOf(name: string): any
	return Vars.content:bullets():get(tonumber(string.split(name, " ")[1]) :: number)
end

-- The bullets of a frame as in a crowd as large as can be.
local function crowded(waits: boolean)
	local from = CrowdUnits.FROM
	CrowdUnits.FROM = 1
	CrowdUnits.many(1000)
	CrowdUnits.watch(nil, -math.huge, -math.huge, math.huge, math.huge)
	local ok, why = pcall(Shots.updateBullets, waits)
	CrowdUnits.FROM = from
	CrowdUnits.many(0)
	if not ok then
		error(why, 0)
	end
end

-- Runs a frame's update as a host does that ends its own frame wherever it may, and calls between there. How often that was.
local function cutUp(update: (waits: boolean) -> (), waits: boolean, between: () -> ()): number
	local delta, count = Time.delta, 0
	Threads.setSlice(coroutine.yield :: any)
	local thread = coroutine.create(update :: (boolean) -> ())
	repeat
		local ok, why = coroutine.resume(thread, waits)
		if not ok then
			Threads.setSlice(nil)
			error(why, 0)
		end
		count += 1
		between()
		-- As long as it was, for whoever has the time between.
		assert.equal(Time.delta, delta)
	until coroutine.status(thread) == "dead"
	Threads.setSlice(nil)
	return count - 1
end

-- The effects of a list of lifetimes, updated for some frames by run: how old each was after every second frame, and -1 once it was gone.
local function ages(run: (waits: boolean) -> (), frames: number): { { number } }
	local out = {}
	client(function(units: { any })
		Groups.effect:clear()
		local effects: { any } = {}
		for frame = 1, frames do
			Time.delta = deltaOf(frame)
			Groups.updatePooling()
			-- They come at any time, between a frame that waits and one that doesn't too, and some go with a unit.
			if frame % 3 == 1 then
				Fx.hitBulletSmall:at(frame * 5, 40)
				Fx.smokeCloud:at(frame * 5, 60)
				for i = Groups.effect:size() - 2, Groups.effect:size() - 1 do
					table.insert(effects, Groups.effect.array.items[i + 1])
				end
				local last = effects[#effects]
				last.parent = units[1]
				last.rotWithParent = true
				ChildComp.add(last)
			end
			units[1].x += 0.5
			units[1].rotation += 3
			run(frame % 2 == 1)
			if frame % 2 == 0 then
				local row = {}
				for i, effect in effects do
					row[i] = if effect:isAdded() then effect.time + effect.x * 1000 + effect.y * 1e6 else -1
				end
				table.insert(out, row)
			end
		end
	end)
	return out
end

return {
	["every kind of bullet flies as it does with half the frames, and no farther than with all"] = function()
		local whole = flights({ update = upstream }, 170)
		local half = flights({ update = upstream, half = true }, 170)
		local short = flights({ update = Shots.updateBullets }, 170)
		local same, exact, hits = 0, 0, 0
		client(function()
			for name, got in short do
				local kind = kindOf(name)
				local want, all = half[name], whole[name]
				local small = kind.weaveMag ~= 0
					or kind.rotateSpeed ~= 0
					or kind.accel ~= 0
					or kind.circleShooter
					or kind.pierceBuilding and kind.speed > 0
				local seeks = kind.homingPower > 0 or kind.followAimSpeed > 0
				if small and not seeks then
					-- It has all its frames.
					assert.equal(got.path, all.path, name)
					assert.equal(got.hits, all.hits, name)
					assert.equal(got.ended, all.ended, name)
					exact += 1
					continue
				elseif not small and not seeks then
					for i, place in got.path do
						local own = want.path[i]
						if own ~= nil then
							local slack = if kind.drag == 0 then 0.01 else 1
							assert.near(place[1], own[1], slack, `{name}, {i}: x`)
							assert.near(place[2], own[2], slack, `{name}, {i}: y`)
							assert.near(place[3], own[3], 0.001, `{name}, {i}: time`)
							assert.near(place[4], own[4], 0.01, `{name}, {i}: angle`)
						end
					end
					same += 1
				end
				-- It ends when it does upstream, but for the frame that it waits in. Flak asks who is near once in 6 ticks, and what
				-- seeks finds its way in other steps: it hits the same one first.
				local loose = FLAK.instanceOf(kind) or seeks
				local slack = if loose then 4 else 2
				if seeks and kind.pierce then
					assert.equal(got.hits[1], all.hits[1], name)
				else
					assert.truthy(
						math.abs(got.ended - all.ended) <= slack,
						`{name} ended in {got.ended}, not {all.ended}`
					)
					-- What stands hits whom it happens to meet at its intervals.
					if not loose and kind.speed > 0 then
						assert.equal(met(got), met(all), name)
					end
				end
				if #got.hits > 1 or got.hits[1] ~= "despawned" then
					hits += 1
				end
			end
		end)
		assert.truthy(same > 400 and exact > 40 and hits > 100, `{same}, {exact}, {hits}`)
	end,

	["in a crowd a bullet hits what it hits, and ends when it does, with few updates of its own"] = function()
		local Bullet: any = require("../../src/core/entities/Bullet")
		local update, updates = Bullet.update, 0
		local each, got
		local ok, why = pcall(function()
			function Bullet.update(self: any)
				local kind = self.type
				if kind.speed > 0 and kind.trailLength <= 0 and kind.homingPower == 0 and kind.weaveMag == 0 then
					updates += 1
				end
				update(self)
			end
			flights({ update = Shots.updateBullets }, 170)
			each, updates = updates, 0
			got = flights({ update = crowded }, 170)
		end)
		Bullet.update = update
		if not ok then
			error(why, 0)
		end
		local all = flights({ update = upstream }, 170)
		local n, others = 0, 0
		client(function()
			for name, own in got do
				local kind, one = kindOf(name), all[name]
				-- A missile goes for another one of those that are as near, and what goes on through one is asked again every AGAIN ticks.
				if kind.homingPower > 0 or kind.followAimSpeed > 0 or kind.pierce then
					continue
				end
				n += 1
				assert.truthy(
					math.abs(own.ended - one.ended) <= 5,
					`{name} ended in {own.ended}, not {one.ended}, {own.about}`
				)
				if met(own) ~= met(one) then
					-- One at the end of its life when it meets somebody, or that passed by a hair.
					others += 1
				end
			end
		end)
		assert.truthy(n > 500 and others <= n // 40, `{others} of {n} met others`)
		assert.truthy(updates < each * 0.6, `{updates} updates, and {each} without a crowd`)
	end,

	["a host's frame may end between any two bullets, in a crowd or not, and all of them fly, hit and end the same"] = function()
		local Bullet: any = require("../../src/core/entities/Bullet")
		local update, plan = Bullet.update, CrowdShots.plan
		for _, run in { crowded, Shots.updateBullets } do
			local whole = flights({ update = run }, 120)
			-- What was done since a frame could last end, the most of it, and how often one did.
			local since, most, waits, all = 0, 0, 0, 0
			local function one()
				since += 1
				all += 1
				most = math.max(most, since)
			end
			local ok, cut = pcall(function(): any
				function Bullet.update(self: any)
					one()
					update(self)
				end
				function CrowdShots.plan(...: any): boolean
					one()
					return plan(...)
				end
				return flights({
					update = function(wait: boolean)
						waits += cutUp(run, wait, function()
							since = 0
						end)
					end,
				}, 120)
			end)
			Threads.setSlice(nil)
			Bullet.update, CrowdShots.plan = update, plan
			if not ok then
				error(cut, 0)
			end
			assert.equal(cut, whole)
			assert.truthy(all > 5000 and waits >= all, `{waits} for {all}`)
			assert.equal(most, 1)
		end
	end,

	["one whose way comes from small steps has all its frames"] = function()
		local ways: { [string]: (kind: any, bullet: any, units: { any }) -> () } = {
			accel = function(kind)
				kind.accel = 0.1
			end,
			rotates = function(kind)
				kind.rotateSpeed = 3
			end,
			circles = function(kind, bullet, units)
				kind.circleShooter, kind.circleShooterRadius = true, 30
				bullet.owner = units[1]
			end,
			mover = function(_, bullet)
				bullet.mover = function(self: any)
					self:moveRelative(0, math.sin(self.time) * 3)
				end
			end,
			sticks = function(kind)
				kind.sticky, kind.stickyExtraLifetime = true, 60
			end,
		}
		for name, how in ways do
			local function play(update: (waits: boolean) -> ()): { { number } }
				local out = {}
				client(function(units: { any })
					local kind = BulletType.new(4, 1)
					kind.lifetime = 50
					local target = units[1]
					local bullet = kind:create(nil, Team.sharded, target.x - 40, target.y - 5, 3)
					how(kind, bullet, units)
					for frame = 1, 30 do
						Time.delta = deltaOf(frame)
						Time.update()
						-- What it sticks to walks.
						if frame > 10 then
							target.x += 1
						end
						Groups.updatePooling()
						Groups.bullet:updatePhysics()
						Groups.unit:updatePhysics()
						update(frame % 2 == 0)
						out[frame] = { bullet.x, bullet.y, bullet.time, bullet.vel:angle(), bullet.vel:len() }
					end
					assert.equal(bullet.stickyTarget ~= nil, name == "sticks", name)
				end)
				return out
			end
			local got, want = play(Shots.updateBullets), play(upstream)
			if name == "sticks" then
				-- It meets its target on the way of two frames, and then goes with it in each.
				for frame = 11, 30 do
					assert.near(got[frame][1], want[frame][1], 0.01, `{frame}: x`)
					assert.near(got[frame][2], want[frame][2], 0.01, `{frame}: y`)
				end
			else
				assert.equal(got, want, name)
			end
		end
	end,

	["a bullet that is far from the view has its update once in a while, and ends where it does"] = function()
		local away = {
			update = function(waits: boolean)
				Core.camera:resize(200, 200)
				Core.camera.position:set(5000, 5000)
				Shots.updateBullets(waits)
			end,
		}
		local want, got = flights({ update = upstream }, 170), flights(away, 170)
		local hits = 0
		client(function()
			for name, all in want do
				local kind, own = kindOf(name), got[name]
				if
					kind.homingPower == 0
					and kind.followAimSpeed == 0
					and kind.speed > 1
					and not FLAK.instanceOf(kind)
				then
					local late = own.ended - all.ended
					-- One that goes through some ends in the update after the last.
					local most = if kind.pierce then 2 * Shots.SPAN else Shots.SPAN
					assert.truthy(
						late <= most and late >= -2,
						`{name} ended in {own.ended}, not {all.ended}, {met(own)} | {met(all)} {all.about}`
					)
					-- In the walls and turrets that it met, or in nothing.
					if string.sub(all.hits[1] or "", 1, 7) == "hitTile" then
						assert.equal(own.hits[1], all.hits[1], name)
						hits += 1
					end
				end
			end
		end)
		assert.truthy(hits > 20, `{hits}`)
	end,

	["it is updated at least once in SPAN ticks, at once when it comes into view, and never waits twice there"] = function()
		client(function()
			local kind = Vars.content:bullets():get(1)
			for i = 0, Vars.content:bullets().size - 1 do
				local other = Vars.content:bullets():get(i)
				if
					other.speed > 2
					and other.speed < 3
					and other.homingPower == 0
					and other.weaveMag == 0
					and other.drag == 0
				then
					kind = other
				end
			end
			Groups.bullet:clear()
			local bullet = kind:create(nil, Team.sharded, 100, 700, 0)
			bullet.lifetime = 1000
			local asked, update = 0, bullet.update
			bullet.update = function(self: any)
				asked += Time.delta
				update(self)
			end
			local function run(waits: boolean): number
				local before = asked
				Time.delta = 1.5
				Time.update()
				Groups.bullet:updatePhysics()
				Shots.updateBullets(waits)
				return asked - before
			end
			assert.equal(
				{ run(true), run(true), run(true), run(true), run(false), run(false) },
				{ 1.5, 0, 3, 0, 3, 1.5 }
			)
			Core.camera:resize(200, 200)
			Core.camera.position:set(-3000, 0)
			local got = {}
			for i = 1, 17 do
				got[i] = run(i % 2 == 0)
			end
			assert.equal(got, { 0, 0, 0, 0, 0, 0, 0, 12, 0, 0, 0, 0, 0, 0, 0, 12, 0 })
			run(false)
			Core.camera.position:set(bullet.x, bullet.y)
			assert.equal({ run(true), run(true), run(true) }, { 4.5, 0, 3 })
			assert.equal(bullet.time, asked)
			-- The pool gives it again, and it owes nothing of what it did.
			Core.camera.position:set(-3000, 0)
			run(false)
			bullet:remove()
			bullet.update = nil
			Groups.updatePooling()
			local again = kind:create(nil, Team.sharded, 100, 700, 0)
			assert.equal(again, bullet)
			run(false)
			assert.equal(again.time, 1.5)
			run(false)
			Core.camera.position:set(100, 700)
			run(false)
			assert.equal(again.time, 4.5)
		end)
	end,

	["a server and a world of one's own leave nothing out"] = function()
		client(function()
			local called = {}
			local function counts(name: string): any
				local group = Groups[name]
				return {
					array = group.array,
					update = function(_: any, filter: any)
						assert.equal(filter, nil)
						table.insert(called, name)
					end,
					collide = function()
						table.insert(called, `{name} collide`)
					end,
				}
			end
			local bullet, effect, all = Groups.bullet, Groups.effect, Groups.all
			Groups.bullet, Groups.effect, Groups.all = counts("bullet"), counts("effect"), counts("all")
			local ok, why = pcall(function()
				Shots.updateBullets(true)
				Shots.updateEffects(true)
				Shots.updateAll(true)
			end)
			Groups.bullet, Groups.effect, Groups.all = bullet, effect, all
			assert.truthy(ok, why)
			assert.equal(called, { "bullet", "bullet collide", "effect", "all" })
		end, true)
	end,

	["an effect is as old in each picture, and where what it goes with is"] = function()
		local want = ages(function()
			Groups.effect:update()
		end, 60)
		local got = ages(Shots.updateEffects, 60)
		local cuts, most = 0, 0
		assert.equal(
			ages(function(waits: boolean)
				local size = Groups.effect:size()
				cuts += cutUp(Shots.updateEffects, waits, function() end)
				most += if waits then 0 else size
			end, 60),
			got
		)
		-- One before each, in every frame that has them age.
		assert.truthy(most > 100 and cuts == most, `{cuts} for {most}`)
		assert.equal(got, want)
		local gone = 0
		for _, age in got[#got] do
			gone += if age == -1 then 1 else 0
		end
		assert.truthy(gone > 5 and gone < #got[#got], `{gone}`)
		-- None waits twice.
		client(function()
			Groups.effect:clear()
			Fx.hitBulletSmall:at(50, 40)
			local effect = Groups.effect.array.items[1]
			Time.delta = 1.5
			local times = {}
			for i = 1, 5 do
				Shots.updateEffects(true)
				times[i] = effect.time
			end
			assert.equal(times, { 0, 3, 3, 6, 6 })
			-- The pool gives it again after it waited, and it owes nothing of that.
			effect:remove()
			Groups.updatePooling()
			Fx.hitBulletSmall:at(50, 40)
			assert.equal(Groups.effect.array.items[1], effect)
			Shots.updateEffects(false)
			assert.equal(effect.time, 1.5)
		end)
	end,

	["fires burn, are heard and puddles dry as with half the frames, and the rest of Groups.all has each frame"] = function()
		local function run(update: (waits: boolean) -> (), half: boolean?): (any, number, number)
			local rows, heard, others = {}, 0, 0
			client(function()
				Mathf.rand:setSeed(0, 3)
				Vars.netClient = { addRemovedEntity = function() end } :: any
				function Vars.control.sound.loop(_: any, _sound: any, entity: any, volume: number)
					assert.equal(volume, f32(0.07))
					assert.truthy(entity:isAdded())
					heard += 1
				end
				Groups.all:clear()
				-- None waits twice, and an earlier spec may have ended with a frame that waited.
				Shots.updateAll(false)
				local all: { any } = {}
				for i = 1, 6 do
					local fire = Fire.create()
					fire.tile = Vars.world:tile(20 + i, 58)
					fire.lifetime = 100
					fire:set(fire.tile:worldx(), fire.tile:worldy())
					fire:add()
					all[i] = fire
					local tile = Vars.world:tile(30 + i * 3, 57)
					local puddle = Puddle.create()
					puddle.tile, puddle.liquid, puddle.amount = tile, Liquids.water, 10 * i
					puddle:set(tile:worldx(), tile:worldy())
					Puddles.register(puddle)
					puddle:add()
					all[6 + i] = puddle
				end
				local other = Fire.create()
				other.lifetime = 100
				other.update = function()
					assert.equal(Time.delta, if half then 3 else 1.5)
					others += 1
				end
				other:add()
				Time.setInternalTime(0)
				for frame = 1, 40 do
					Time.delta = 1.5
					if half then
						if frame % 2 == 1 then
							continue
						end
						Time.delta = 3
					end
					Time.update()
					Groups.updatePooling()
					update(frame % 2 == 1)
					if frame % 2 == 0 then
						local row = {}
						for i, entity in all do
							row[i] = if i <= 6
								then entity.time * 1000 + entity.animation
								elseif entity:isAdded() then entity.amount
								else -1
						end
						table.insert(rows, row)
					end
				end
				rows[#rows + 1] = { Mathf.rand.seed1lo }
			end)
			return rows, heard, others
		end
		local want = run(function()
			Groups.all:update()
		end, true)
		local _, loud = run(function()
			Groups.all:update()
		end)
		local got, heard, others = run(Shots.updateAll)
		assert.equal(got, want)
		assert.near(heard, loud, 6)
		assert.truthy(heard > 180, `{heard}`)
		assert.equal(others, 40)
		local cuts, there = 0, 0
		local again = run(function(waits: boolean)
			there += Groups.all:size()
			cuts += cutUp(Shots.updateAll, waits, function() end)
		end)
		assert.equal(again, want)
		-- One before each. Some puddles dry up on the way.
		assert.truthy(there > 300 and cuts >= there, `{cuts} for {there}`)
	end,

	["in a crowd a puddle has an update every PUDDLE ticks, for all of them, and dries as ever"] = function()
		local function run(much: boolean): ({ number }, number)
			local rows, updates = {}, 0
			client(function()
				Vars.netClient = { addRemovedEntity = function() end } :: any
				Groups.all:clear()
				Shots.updateAll(false)
				local tile = Vars.world:tile(33, 57)
				local puddle = Puddle.create()
				puddle.tile, puddle.liquid, puddle.amount = tile, Liquids.water, 40
				puddle:set(tile:worldx(), tile:worldy())
				Puddles.register(puddle)
				puddle:add()
				local update = Puddle.update
				function Puddle.update(self: any)
					updates += 1
					update(self)
				end
				local from = CrowdUnits.FROM
				local ok, why = pcall(function()
					CrowdUnits.FROM = 1
					CrowdUnits.many(if much then 1000 else 0)
					CrowdUnits.watch(nil, -math.huge, -math.huge, math.huge, math.huge)
					for frame = 1, 96 do
						Time.delta = 1.5
						Time.update()
						Groups.updatePooling()
						Shots.updateAll(frame % 2 == 1)
						if frame % 8 == 0 then
							table.insert(rows, if puddle:isAdded() then puddle.amount else -1)
						end
					end
				end)
				Puddle.update, CrowdUnits.FROM = update, from
				CrowdUnits.many(0)
				if not ok then
					error(why, 0)
				end
			end)
			return rows, updates
		end
		local want, all = run(false)
		local got, some = run(true)
		assert.truthy(all >= 48 and some <= 12, `{some} updates of {all}`)
		for i, amount in want do
			assert.near(got[i], amount, 0.01, `after {i * 12} ticks`)
		end
	end,

	["it holds nothing of a world that was left"] = function()
		-- How many bullets are there in another world yet, and the tiles.
		local function left(update: (waits: boolean) -> ()): (number, boolean)
			local probe = setmetatable({}, { __mode = "k" }) :: any
			client(function()
				for i = 0, 40 do
					local bullet = Vars.content:bullets():get(i):create(nil, Team.sharded, 420, 260, i)
					if bullet ~= nil then
						probe[bullet] = "bullet"
					end
				end
				probe[Vars.world.tiles] = "tiles"
				for frame = 1, 9 do
					Time.delta = 1
					Groups.bullet:updatePhysics()
					update(frame % 2 == 0)
				end
			end)
			local count, tiles = 0, false
			client(function()
				heap.collect()
				for _, name in probe do
					count += if name == "bullet" then 1 else 0
					tiles = tiles or name == "tiles"
				end
			end)
			return count, tiles
		end
		local want = left(upstream)
		local got, tiles = left(function(waits: boolean)
			Shots.updateBullets(waits)
			Shots.updateEffects(waits)
			Shots.updateAll(waits)
		end)
		-- The pool's.
		assert.equal(got, want)
		assert.equal(tiles, false)
	end,
}
