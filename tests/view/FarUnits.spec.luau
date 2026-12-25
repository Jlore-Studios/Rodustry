--!strict
-- Rodustry: original file (GPL-3.0).
-- The units far outside a client's view (src/view/FarUnits): they are where they are with every unit updated in every frame,
-- have the rest of their update seldom, and are as they should be once they are seen.
local Core: any = require("../../src/core/arc/Core")
local FarUnits = require("../../src/view/FarUnits")
local Groups: any = require("../../src/core/gen/Groups")
local Sounds: any = require("../../src/core/gen/Sounds")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local Team: any = require("../../src/core/game/Team")
local Threads = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local UnitSteps = require("../../src/view/UnitSteps")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")

-- A server's snapshots come every so many ticks.
local SNAPSHOT = 12
local KINDS = { "dagger", "nova", "mace", "atrax", "flare", "fortress" }

local function buffer(): any
	local values: { number }, at = {}, 0
	return {
		put = function(_: any, value: number)
			table.insert(values, value)
		end,
		get = function(): number
			at += 1
			return values[at]
		end,
	}
end

-- A snapshot of a unit, as the server has it.
local function told(unit: any, x: number, y: number, rotation: number)
	local before = { unit.x, unit.y, unit.rotation }
	unit.x, unit.y, unit.rotation = x, y, rotation
	local sent = buffer()
	unit:writeSyncManual(sent)
	unit.x, unit.y, unit.rotation = before[1], before[2], before[3]
	unit:readSyncManual(sent)
end

type Seen = { x: number, y: number, rotation: number, walk: number, base: number, updates: number, ticks: number }

-- Units that walk to the right for some frames, past a camera that stands at (x, y), updated by run. What each was in each
-- frame, by the frame and the unit's number, both from 1.
local function played(
	frames: number,
	x: number,
	y: number,
	run: () -> (),
	change: ((units: { any }) -> ())?
): { { Seen } }
	local busy = busyworld.new(0, 900, 400)
	local net = Vars.net
	local clientOf, delta, global = rawget(net, "client"), Time.delta, Time.globalTime
	local out: { { Seen } } = {}
	local ok, why = pcall(function()
		busyworld.look(x, y, 3)
		local units, updates, ticks = {}, {}, {}
		for i, name in KINDS do
			local unit = Vars.content:unit(name):spawn(Team.crux, 40 + i * 4, y - 60 + i * 16)
			units[i], updates[i], ticks[i] = unit, 0, 0
			local update = unit.update
			unit.update = function(self: any)
				updates[i] += 1
				ticks[i] += Time.delta
				update(self)
			end
			told(unit, unit.x, unit.y, 20)
			unit:snapSync()
			unit:updateLastPosition()
		end
		if change ~= nil then
			change(units)
		end
		function net.client(): boolean
			return true
		end
		Time.delta = 1
		for frame = 1, frames do
			Time.globalTime = global + frame
			if frame % SNAPSHOT == 1 then
				for i, unit in units do
					told(unit, 40 + i * 4 + frame * unit.type.speed, y - 60 + i * 16 + math.sin(frame / 50) * 8, 20)
				end
			end
			Groups.unit:updatePhysics()
			run()
			assert.equal(Time.delta, 1)
			local seen: { Seen } = {}
			for i, unit in units do
				seen[i] = {
					x = unit.x,
					y = unit.y,
					rotation = unit.rotation,
					walk = unit.walkTime or 0,
					base = unit.baseRotation or 0,
					updates = updates[i],
					ticks = ticks[i],
				}
			end
			out[frame] = seen
		end
	end)
	net.client, Time.delta, Time.globalTime = clientOf, delta, global
	busy.close()
	if not ok then
		error(why, 0)
	end
	return out
end

-- The same, whose world leaves nothing behind for the next one's.
local function walk(
	frames: number,
	x: number,
	y: number,
	run: () -> (),
	change: ((units: { any }) -> ())?
): { { Seen } }
	local out: { { Seen } } = {}
	keep({ Core, Vars }, {
		walk = function()
			out = played(frames, x, y, run, change)
		end,
	}).walk()
	return out
end

local function all()
	Groups.unit:update()
end

local tests = {
	["a far unit is where it was in every frame, and has the rest of its update every 24 ticks"] = function()
		local want, got = walk(360, 4000, 200, all), walk(360, 4000, 200, FarUnits.update)
		for frame, units in want do
			for i, unit in units do
				local own = got[frame][i]
				assert.equal(
					{ own.x, own.y, own.rotation },
					{ unit.x, unit.y, unit.rotation },
					`{KINDS[i]}, frame {frame}`
				)
			end
		end
		local each: { [number]: number } = {}
		for i in KINDS do
			assert.equal(want[360][i].updates, 360)
			assert.equal(got[360][i].updates, 360 / FarUnits.SPAN)
			-- What it was told of time is what went by.
			assert.truthy(got[360][i].ticks > 360 - FarUnits.SPAN and got[360][i].ticks <= 360)
			for frame = 2, 1 + FarUnits.SPAN do
				if got[frame][i].updates > got[frame - 1][i].updates then
					each[frame] = (each[frame] or 0) + 1
				end
			end
		end
		-- Not all in the same frame.
		for _, count in each do
			assert.equal(count, 1)
		end
	end,

	["a unit that comes into view is as it would be, and is updated in each frame from before that"] = function()
		local x = 400
		local want, got = walk(700, x, 200, all), walk(700, x, 200, FarUnits.update)
		local left, seenOnce = x - 150, 0
		for i, name in KINDS do
			local shown: number? = nil
			for frame = 1, 700 do
				local unit, own = want[frame][i], got[frame][i]
				assert.equal({ own.x, own.y, own.rotation }, { unit.x, unit.y, unit.rotation }, `{name}, frame {frame}`)
				if shown == nil and unit.x > left - 8 then
					shown = frame
					seenOnce += 1
					assert.truthy(frame > 1 and own.updates < frame, name)
				end
				if shown ~= nil and unit.x < x + 150 then
					assert.equal(own.updates - got[shown - 1][i].updates, frame - shown + 1, `{name}, frame {frame}`)
					assert.near(own.ticks, frame, 1e-6)
					-- Its way since its last update is a straight line.
					assert.near(own.walk, unit.walk, 0.5, `{name}'s walk, frame {frame}`)
					assert.near(own.base, unit.base, 0.5, `{name}'s legs, frame {frame}`)
				end
			end
		end
		assert.truthy(seenOnce >= 4, `{seenOnce} were seen`)
	end,

	["in view, a unit waits for one frame if it is asked to, and is where it was in each"] = function()
		local waits, frame = true, 0
		local function some()
			frame += 1
			FarUnits.update(waits and frame % 2 == 1)
		end
		-- The flare draws a trail.
		local function trail(units: { any })
			units[5].type = setmetatable({ trailLength = 3 }, { __index = units[5].type })
		end
		local want, got = walk(60, 100, 200, all, trail), walk(60, 100, 200, some, trail)
		for at, units in want do
			for i, unit in units do
				local own = got[at][i]
				assert.equal(
					{ own.x, own.y, own.rotation },
					{ unit.x, unit.y, unit.rotation },
					`{KINDS[i]}, frame {at}`
				)
				-- It has each.
				local each = KINDS[i] == "flare"
				assert.equal(own.updates, if each then at else at // 2)
				assert.near(own.ticks, if each then at else at // 2 * 2, 1e-6)
				if at % 2 == 0 then
					assert.near(own.walk, unit.walk, 0.5, `{KINDS[i]}'s walk, frame {at}`)
					assert.near(own.base, unit.base, 0.5, `{KINDS[i]}'s legs, frame {at}`)
				end
			end
		end
		-- Asked in every frame, it goes without every other one.
		local always = walk(48, 100, 200, function()
			FarUnits.update(true)
		end, trail)
		for i, name in KINDS do
			assert.equal(always[48][i].updates, if name == "flare" then 48 else 24)
		end
	end,

	["calm ones wait for the picture, and one that comes into view before it has its update at once"] = function()
		local step, input = UnitSteps.step, nil :: any
		local frame = 0
		local steps: { number } = {}
		local ok, why = pcall(walk, 60, 100, 200, function()
			frame += 1
			steps[frame] = 0
			if input == nil then
				-- The world's own, which goes with it.
				input = setmetatable({}, { __index = Core.input })
				Core.input = input
				function input.mouseWorldX(): number
					return -1000
				end
				input.mouseWorldY = input.mouseWorldX
				Vars.control.input.selectedUnits = { size = 0 }
			end
			-- The player looks elsewhere for a while.
			busyworld.look(if frame >= 20 and frame < 30 then 4000 else 100, 200, 3)
			-- The picture comes with every tenth frame.
			FarUnits.update(false, frame % 10 ~= 9)
		end, function(units: { any })
			for _, unit in units do
				-- As they come, so that they have the short update.
				unit.update = nil
			end
			function UnitSteps.step(unit: any, kind: any)
				steps[frame] += 1
				step(unit, kind)
			end
		end)
		UnitSteps.step = step
		assert.truthy(ok, tostring(why))
		-- The flare has one in each frame if it draws a trail.
		local always = steps[45]
		assert.truthy(always <= 1, `{always}`)
		for at = 41, 60 do
			assert.equal(steps[at], if at % 10 == 9 then #KINDS else always, `frame {at}`)
		end
		assert.equal(steps[30], #KINDS)
	end,

	["one whose weapon still cools down, reloads or charges isn't calm, nor is one that something fades on"] = function()
		local asked = 0
		walk(4, 100, 200, function()
			busyworld.look(100, 200, 3)
			FarUnits.update()
		end, function(units: { any })
			local unit = units[1]
			assert.equal(unit.type.name, "dagger")
			unit.update = nil
			unit:apply(StatusEffects.none, 0)
			unit.statuses:clear()
			unit.applied:clear()
			unit.healTime, unit.drownTime, unit.healthMultiplier = 0, 0, 1
			local kind: any = UnitSteps.of(unit)
			local function calm(): boolean
				return UnitSteps.calm(unit, kind)
			end
			local function without(owner: any, field: string, value: any)
				local had = owner[field]
				owner[field] = value
				assert.equal(calm(), false, field)
				owner[field] = had
				assert.equal(calm(), true, field)
				asked += 1
			end
			for _, mount in unit.mounts do
				mount.reload, mount.recoil, mount.heat, mount.warmup, mount.smoothReload = 0, 0, 0, 0, 0
			end
			assert.equal(calm(), true)
			for _, mount in unit.mounts do
				for _, field in { "reload", "recoil", "heat", "warmup", "smoothReload" } do
					without(mount, field, 0.5)
				end
				without(mount, "charging", true)
				without(mount, "bullet", {})
				without(mount, "sound", {})
			end
			without(unit, "healTime", 0.5)
			without(unit, "drownTime", 0.5)
			without(unit, "healthMultiplier", 2)
		end)
		assert.equal(asked, 2 * 8 + 3)
	end,

	["a frame that waits between any two units has them as one that doesn't"] = function()
		local waits = 0
		-- As a client whose frame goes on in Roblox's next one (roblox/client/Pace).
		local function sliced(run: () -> ()): () -> ()
			return function()
				local thread = coroutine.create(run)
				Threads.setSlice(function()
					waits += 1
					coroutine.yield()
				end)
				repeat
					local ok, why = coroutine.resume(thread)
					assert.truthy(ok, tostring(why))
				until coroutine.status(thread) == "dead"
				Threads.setSlice(nil)
			end
		end
		local function run()
			FarUnits.update(true)
		end
		for _, x in { 200, 4000 } do
			local got, want = walk(60, x, 200, sliced(run)), walk(60, x, 200, run)
			for frame, units in want do
				for i, unit in units do
					local own = got[frame][i]
					if x == 4000 then
						-- In which frame a far one has its turn goes by its number, which is another in each world.
						assert.equal({ own.x, own.y }, { unit.x, unit.y }, `{frame}, {KINDS[i]}`)
					else
						assert.equal(own, unit, `{frame}, {KINDS[i]}`)
					end
				end
			end
		end
		assert.equal(waits, 2 * 60 * #KINDS)
	end,

	["the beam of a far vela that mends is heard in each frame, as with every unit updated"] = function()
		-- How often its two beams ask for the sound in the last 48 frames.
		local function heard(run: () -> ()): number
			local vela: any = nil
			local frame, frames = 0, 0
			walk(144, 4000, 200, function()
				frame += 1
				-- Where the units of a team are, which the beam looks for one in.
				Vars.state.teams:updateTeamStats()
				run()
			end, function(units: { any })
				-- A fortress that is as good as dead, and stands still beside it.
				local wounded = units[6]
				wounded.health = 1
				vela = Vars.content:unit("vela"):spawn(Team.crux, wounded.x + 20, wounded.y)
				function Vars.control.sound.loop(_: any, sound: any, unit: any, volume: number)
					if sound == Sounds.beamHeal and unit == vela and volume > 0 and frame > 96 then
						frames += 1
					end
				end
			end)
			return frames
		end
		local want = heard(all)
		assert.truthy(want >= 48, `{want}`)
		assert.equal(heard(FarUnits.update), want)
	end,

	["what shoots, falls or is the player's has each frame, and so has every unit where there is no server"] = function()
		local function counts(change: ((units: { any }) -> ())?): { number }
			local last = walk(48, 4000, 200, FarUnits.update, change)[48]
			local out = {}
			for i in KINDS do
				out[i] = last[i].updates
			end
			return out
		end
		assert.equal(counts(nil), { 2, 2, 2, 2, 2, 2 })
		assert.equal(
			counts(function(units: { any })
				units[1].isShooting = true
				units[2].isLocal = function(): boolean
					return true
				end
				units[4].isPlayer = function(): boolean
					return true
				end
			end),
			{ 48, 48, 2, 48, 2, 2 }
		)
		local own = walk(48, 4000, 200, function()
			local client = Vars.net.client
			function Vars.net.client(): boolean
				return false
			end
			FarUnits.update()
			Vars.net.client = client
		end)
		for i in KINDS do
			assert.equal(own[48][i].updates, 48)
		end
	end,
}

return keep({ Core, Vars }, tests)
