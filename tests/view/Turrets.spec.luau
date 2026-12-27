--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's turrets, updated in every other frame (src/view/Turrets): they shoot as often, stand turned as they were, and
-- miss no time. What can't wait doesn't.
local Core: any = require("../../src/core/arc/Core")
local Groups: any = require("../../src/core/gen/Groups")
local Idle: any = require("../../src/core/entities/Idle")
local Items: any = require("../../src/core/content/Items")
local Team: any = require("../../src/core/game/Team")
local Threads = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")

type Seen = { name: string, updates: number, ticks: number, shots: number, rotation: number }

-- The buildings of a world with turrets and what they shoot at, over some frames of so many ticks, updated by run. In a
-- server's game unless own is true.
local function play(
	frames: number,
	delta: number,
	run: (frame: number) -> (),
	own: boolean?,
	change: ((builds: { any }) -> ())?
): { Seen }
	local out: { Seen } = {}
	local busy = busyworld.new(0, 900, 400)
	local net = Vars.net
	-- All of it is in view: what is far waits by a rule of its own (FarBuildings.spec).
	Core.camera:resize(4000, 4000)
	local clientOf, before, internal = rawget(net, "client"), Time.delta, Time.getInternalTime()
	local ok, why = pcall(function()
		for y = 16, 56, 8 do
			Vars.content:unit("dagger"):spawn(Team.crux, 66 * 8, y * 8)
		end
		Groups.unit:updatePhysics()
		Vars.state.teams:updateTeamStats()
		local builds: { any } = {}
		Groups.build:each(function(build: any)
			local seen = { name = build.block.name, updates = 0, ticks = 0, shots = 0, rotation = 0 }
			table.insert(out, seen)
			table.insert(builds, build)
			local update = build.update
			build.update = function(self: any)
				seen.updates += 1
				seen.ticks += Time.delta
				update(self)
			end
			if build.shoot ~= nil then
				if build:acceptItem(build, Items.graphite) then
					for _ = 1, 10 do
						build:handleItem(build, Items.graphite)
					end
				end
				-- It shoots nothing, so nothing changes what it aims at.
				build.shoot = function()
					seen.shots += 1
				end
			end
		end)
		if change ~= nil then
			change(builds)
		end
		function net.client(): boolean
			return not own
		end
		Time.delta = delta
		for frame = 1, frames do
			Time.update()
			run(frame)
			assert.equal(Time.delta, delta)
		end
		for i, build in builds do
			out[i].rotation = build.rotationField or 0
		end
	end)
	net.client, Time.delta = clientOf, before
	Time.setInternalTime(internal)
	busy.close()
	if not ok then
		error(why, 0)
	end
	return out
end

-- The same, whose world leaves nothing behind for the next one's.
local function played(
	frames: number,
	delta: number,
	run: (frame: number) -> (),
	own: boolean?,
	change: ((builds: { any }) -> ())?,
	resting: boolean?
): { Seen }
	local out: { Seen } = {}
	keep({ Core, Vars, Idle }, {
		play = function()
			-- What is counted here is the updates that Turrets gives, so nothing rests but where a test has it.
			Idle.on = resting == true
			out = play(frames, delta, run, own, change)
		end,
	}).play()
	return out
end

local function all()
	Groups.build:update()
end

local function inTurns(frame: number)
	Turrets.update(frame % 2 == 1)
end

local SLOW = { duo = true, hail = true, lancer = true }

return keep({ Core, Vars, Time }, {
	["a turret that waits for every other frame shoots as often and misses no time"] = function()
		-- 60 frames a second, 20, and as few as there can be.
		for _, delta in { 1, 3, Vars.maxDeltaClient } do
			local frames = 1200 // delta // 2 * 2
			local want, got = played(frames, delta, all), played(frames, delta, inTurns)
			local shots = 0
			for i, seen in got do
				local was = want[i]
				assert.near(seen.ticks, was.ticks, 1e-3, seen.name)
				if SLOW[seen.name] then
					assert.equal(seen.updates, frames / 2, seen.name)
					assert.truthy(
						math.abs(seen.shots - was.shots) <= 1,
						`{seen.name}: {seen.shots} for {was.shots} at {delta}`
					)
					assert.near(seen.rotation, was.rotation, 0.01, seen.name)
					shots += seen.shots
				else
					-- A conveyor with nothing on it sleeps.
					assert.equal(seen.updates, was.updates, seen.name)
				end
			end
			assert.truthy(shots > 200, `{shots}`)
		end
	end,

	["a frame that waits between any two buildings has them as one that doesn't"] = function()
		local waits = 0
		local function run(frame: number)
			Turrets.update(frame % 2 == 0)
		end
		local function sliced(frame: number)
			local thread = coroutine.create(run)
			Threads.setSlice(function()
				waits += 1
				coroutine.yield()
			end)
			local ok, why = coroutine.resume(thread, frame)
			while ok and coroutine.status(thread) ~= "dead" do
				ok, why = coroutine.resume(thread)
			end
			Threads.setSlice(nil)
			assert.truthy(ok, tostring(why))
		end
		local want = played(60, 1, run)
		assert.equal(played(60, 1, sliced), want)
		assert.truthy(waits > 60 * 10, tostring(waits))
	end,

	["it shoots as often where buildings rest"] = function()
		local want, got = played(200, 3, all, false, nil, true), played(200, 3, inTurns, false, nil, true)
		local shots = 0
		for i, seen in got do
			if SLOW[seen.name] then
				assert.truthy(
					math.abs(seen.shots - want[i].shots) <= 1,
					`{seen.name}: {seen.shots} for {want[i].shots}`
				)
				shots += seen.shots
				assert.near(seen.rotation, want[i].rotation, 0.01, seen.name)
			end
		end
		assert.truthy(shots > 50, `{shots}`)
	end,

	["on a late client one that has a target looks for a better one a third as often, and shoots as often"] = function()
		local function looks(late: boolean, seldom: boolean?): ({ Seen }, { [string]: number }, { [string]: number })
			local found: { [string]: number }, own: { [string]: number } = {}, {}
			local seen = nil :: any
			Turrets.late, Turrets.seldom = late, seldom
			local ok, why = pcall(function()
				seen = played(
					120,
					8,
					function()
						Turrets.update(false)
					end,
					false,
					function(builds: { any })
						for _, build in builds do
							local find, name = build.findTarget, build.block.name
							if find ~= nil then
								own[name] = build.block.newTargetInterval
								build.findTarget = function(self: any)
									-- One without a target looks as often as ever.
									found[name] = (found[name] or 0) + if self.target ~= nil then 1 else 0
									find(self)
								end
							end
						end
					end
				)
			end)
			Turrets.late, Turrets.seldom = false, nil
			assert.truthy(ok, tostring(why))
			return seen, found, own
		end
		local want, often = looks(false)
		local shot = 0
		for _, way in { { true }, { false, true } } :: { { any } } do
			local got, seldom = looks(way[1], way[2])
			local some = 0
			for name, count in often do
				-- 960 ticks in frames of 8: once in 24, and once in 64.
				if SLOW[name] and count > 0 then
					some += 1
					assert.truthy(count >= 35, `{name} looked {count} times`)
					assert.truthy(seldom[name] < count * 0.45, `{name} looked {seldom[name]} times of {count}`)
				end
			end
			assert.truthy(some >= 2, `{some} kinds had a target`)
			for i, seen in got do
				assert.equal(seen.shots, want[i].shots, seen.name)
				assert.near(seen.rotation, want[i].rotation, 1e-3, seen.name)
				shot += seen.shots
			end
		end
		assert.truthy(shot > 40, `{shot} shots`)
		-- And not if it is switched off.
		local _, off = looks(true, false)
		assert.equal(off, often)
	end,

	["it takes another as soon as ever once its target is gone, and a nearer one after LOOK ticks at most"] = function()
		local function after(seldom: boolean, change: (turret: any) -> any): number
			local duo, wanted, took = nil :: any, nil :: any, 0
			Turrets.seldom = seldom
			local ok, why = pcall(
				played,
				80,
				4,
				function(frame: number)
					if frame == 40 then
						assert.truthy(duo.target ~= nil, "it has a target")
						wanted = change(duo)
						Groups.unit:updatePhysics()
						Vars.state.teams:updateTeamStats()
					end
					Turrets.update(false)
					if frame >= 40 and took == 0 and duo.target ~= nil and (wanted == nil or duo.target == wanted) then
						took = (frame - 39) * 4
					end
				end,
				false,
				function(builds: { any })
					for _, build in builds do
						duo = if duo == nil and build.block.name == "duo" then build else duo
					end
					-- What it hears of a unit that is gone.
					Vars.netClient = { addRemovedEntity = function() end }
					-- Two that it reaches.
					for i = 1, 2 do
						Vars.content:unit("dagger"):spawn(Team.crux, duo.x + 40 + i * 8, duo.y)
					end
					Groups.unit:updatePhysics()
					Vars.state.teams:updateTeamStats()
				end
			)
			Turrets.seldom = nil
			assert.truthy(ok, tostring(why))
			return took
		end
		local function gone(turret: any): any
			turret.target:remove()
			return nil
		end
		local function nearer(turret: any): any
			return Vars.content:unit("dagger"):spawn(Team.crux, turret.x + 16, turret.y)
		end
		local often, seldom = after(false, gone), after(true, gone)
		assert.truthy(often > 0 and seldom > 0 and seldom <= often, `{often} ticks, {seldom}`)
		often, seldom = after(false, nearer), after(true, nearer)
		assert.truthy(often > 0 and often <= 24, `{often} ticks`)
		assert.truthy(seldom > 0 and seldom <= Turrets.LOOK + 4, `{seldom} ticks`)
	end,

	["how often a block's turrets look is as it was once the client isn't late, or the world is its own"] = function()
		local function intervals(): { [string]: number }
			local out: { [string]: number } = {}
			for _, block in Vars.content:blocks() do
				if type(block.newTargetInterval) == "number" then
					out[block.name] = block.newTargetInterval
				end
			end
			return out
		end
		for _, way in { "fast", "own" } do
			local before, raised, back = nil :: any, nil :: any, nil :: any
			local ok, why = pcall(played, 3, 4, function(frame: number)
				if frame == 1 then
					Vars.content:block("hail").newTargetInterval = 90
					before = intervals()
				end
				Turrets.late = frame == 2 or way == "own"
				local net = Vars.net
				local clientOf = net.client
				if frame == 3 and way == "own" then
					function net.client(): boolean
						return false
					end
				elseif frame == 1 then
					Turrets.late = false
				end
				Turrets.update(false)
				net.client = clientOf
				if frame == 2 then
					raised = intervals()
				elseif frame == 3 then
					back = intervals()
					Vars.content:block("hail").newTargetInterval = 20
				end
			end)
			Turrets.late = false
			assert.truthy(ok, tostring(why))
			assert.equal({ raised.duo, raised.lancer, raised.hail }, { 60, 60, 90 })
			assert.equal(back, before, way)
		end
	end,

	["none waits twice in a row, and none in a world of one's own"] = function()
		local function always()
			Turrets.update(true)
		end
		-- The first frame is one of those they wait in.
		for _, seen in played(9, 2, always) do
			assert.equal(seen.updates, if SLOW[seen.name] then 4 else 9, seen.name)
		end
		for _, seen in played(9, 2, always, true) do
			assert.equal(seen.updates, 9, seen.name)
			assert.equal(seen.ticks, 18, seen.name)
		end
	end,

	["a turret that a player controls doesn't wait, nor one that reloads faster than two slow frames"] = function()
		local held = 0
		local seen = played(10, 2, inTurns, false, function(builds: { any })
			for i, build in builds do
				if build.block.name == "duo" then
					held = i
					local unit = build:unit()
					function unit.isPlayer(): boolean
						return true
					end
					function unit.getPlayer(): any
						return Vars.player
					end
					return
				end
			end
		end)
		assert.equal(seen[held].updates, 10)
		assert.equal(seen[held].ticks, 20)
		-- The longest of two frames, twice as fast.
		assert.truthy(Turrets.LEAST_RELOAD > 2 * Vars.maxDeltaClient * 2)
	end,
})
