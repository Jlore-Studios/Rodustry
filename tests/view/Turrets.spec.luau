--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's turrets, updated in every other frame (src/view/Turrets): they shoot as often, stand turned as they were, and
-- miss no time. What can't wait doesn't.
local Core: any = require("../../src/core/arc/Core")
local FarBuildings = require("../../src/view/FarBuildings")
local Groups: any = require("../../src/core/gen/Groups")
local Horizon = require("../../src/view/Horizon")
local Idle: any = require("../../src/core/entities/Idle")
local Items: any = require("../../src/core/content/Items")
local Team: any = require("../../src/core/game/Team")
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
		-- The world before may have ended with a frame that they waited in. This one is one's own still, where none does.
		Turrets.update()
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

return keep({ Core, Horizon, Vars, Time }, {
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

	["a tractor beam and point defense wait too, miss no time, and the beam is heard in every frame"] = function()
		-- What each did over some frames of so many ticks: its updates, their ticks, how far it turned, and in how many frames it was heard.
		local function follow(block: string, delta: number, run: (frame: number) -> ()): { [string]: number }
			local seen = { updates = 0, ticks = 0, rotation = 0, heard = 0, shots = 0 }
			local build: any = nil
			local function each(frame: number)
				local before = seen.heard
				run(frame)
				seen.heard = math.min(seen.heard, before + 1)
			end
			local control = Vars.control
			played(120 // delta, delta, each, false, function()
				Vars.world:tile(58, 40):setBlock(Vars.content:block(block), Team.sharded, 0)
				build = Vars.world:build(58, 40)
				Vars.content:unit("flare"):spawn(Team.crux, 62 * 8, 45 * 8)
				Groups.unit:updatePhysics()
				Vars.state.teams:updateTeamStats()
				Vars.control = {
					sound = {
						loop = function(_, _, of: any)
							seen.heard += if of == build then 1 else 0
						end,
					},
				}
				Vars.headless = false
				local update = build.updateTile
				-- as an update with power has it
				build.updateConsumption = function(self: any)
					self.efficiency, self.potentialEfficiency, self.optionalEfficiency = 1, 1, 1
				end
				if block == "segment" then
					local target = {
						x = 60 * 8,
						y = 45 * 8,
						team = Team.crux,
						type = { hittable = true },
						damage = 1e9,
						isAdded = function()
							return true
						end,
						within = function()
							return true
						end,
						getX = function(self: any)
							return self.x
						end,
						getY = function(self: any)
							return self.y
						end,
					}
					build.timer = function(self: any)
						self.target = target
						return false
					end
				end
				local class = getmetatable(build)
				build.update = function(self: any)
					seen.updates += 1
					seen.ticks += Time.delta
					class.update(self)
				end
				assert.truthy(update == class.updateTile)
			end)
			seen.rotation = build.rotationField
			Vars.control = control
			return seen
		end
		for _, block in { "parallax", "segment" } do
			local want, got = follow(block, 2, all), follow(block, 2, inTurns)
			assert.equal(want.updates, 60)
			assert.equal(got.updates, 30, block)
			assert.equal(got.ticks, want.ticks, block)
			assert.near(got.rotation, want.rotation, 1, block)
			if block == "parallax" then
				assert.truthy(want.heard > 45, `it pulls: {want.heard}`)
				assert.truthy(got.heard >= want.heard - 4, `{got.heard} of {want.heard}`)
			end
		end
		-- 6 ticks of the 8 that a segment reloads in would leave it too few shots
		assert.equal(follow("segment", 3, inTurns).updates, 40)
	end,

	["a turret with a target in its range looks half as often for a better one, and without one as often as ever"] = function()
		local function looks(change: ((build: any) -> ())?, own: boolean?): number
			local count = 0
			played(120, 1, inTurns, own, function(builds: { any })
				for _, build in builds do
					if build.block.name == "lancer" then
						local class = getmetatable(build)
						build.findTarget = function(self: any)
							count += 1
							class.findTarget(self)
							if change ~= nil then
								change(self)
							end
						end
						-- as with power
						build.updateConsumption = function(self: any)
							self.efficiency, self.potentialEfficiency, self.optionalEfficiency = 1, 1, 1
						end
						return
					end
				end
			end)
			return count
		end
		local own = looks(nil, true)
		assert.truthy(own >= 5, `every 20 ticks: {own}`)
		local held = looks(nil)
		assert.truthy(held <= own // 2 + 1 and held >= 2, `{held} of {own}`)
		local none = looks(function(build: any)
			build.target = nil
		end)
		assert.truthy(none >= own - 1, `{none} of {own}`)
		-- one that is out of its range is no reason to wait
		local far = looks(function(build: any)
			if build.target ~= nil then
				-- the one it found has gone to a corner of the map
				build.target.x, build.target.y = 8, 8
			end
		end)
		assert.truthy(far > own // 2 + 1, `{far} of {own}`)
	end,

	["a turret out of the view has fewer updates the slower it reloads, and shoots as often"] = function()
		-- What it leaves standing until it has first looked around isn't what this is about.
		Horizon.on = false
		for _, delta in { 1, 3 } do
			local ticks = 960
			local function away()
				-- the view ends 11 tiles left of the first turret, whose shots reach into it
				local least = math.huge
				Groups.build:each(function(build: any)
					if SLOW[build.block.name] then
						least = math.min(least, build.x)
					end
				end)
				Core.camera:resize(80, 80)
				Core.camera.position:set(least - 21 * 8 - 40, 40 * 8)
			end
			local want = played(ticks // delta, delta, all, false, away)
			local got = played(ticks // delta, delta, inTurns, false, away)
			local shots = 0
			for i, seen in got do
				if SLOW[seen.name] then
					local span = if seen.name == "duo" then FarBuildings.HANDS else 16
					assert.truthy(
						math.abs(seen.updates - ticks / span) <= 1,
						`{seen.name}: {seen.updates} updates at {delta}`
					)
					assert.truthy(seen.ticks > ticks - span - delta and seen.ticks <= ticks, `{seen.ticks} ticks`)
					assert.truthy(
						math.abs(seen.shots - want[i].shots) <= 1,
						`{seen.name}: {seen.shots} for {want[i].shots} at {delta}`
					)
					shots += seen.shots
				end
			end
			assert.truthy(shots > 100, `{shots}`)
		end
	end,
})
