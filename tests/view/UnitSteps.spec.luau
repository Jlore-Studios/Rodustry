--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's short update of a unit (src/view/UnitSteps), held to upstream's: every kind of unit that has one, told the same by a
-- server, is the same after each frame, field by field, to the bit, and chance fell the same way.
local Api = require("../../src/api")
local ArmorPlateAbility: any = require("../../src/core/entities/abilities/ArmorPlateAbility")
local Core: any = require("../../src/core/arc/Core")
local EntityGroup: any = require("../../src/core/entities/EntityGroup")
local EntityIO: any = require("../../src/core/entities/EntityIO")
local Env: any = require("../../src/core/world/meta/Env")
local FarUnits = require("../../src/view/FarUnits")
local Groups: any = require("../../src/core/gen/Groups")
local Mathf: any = require("../../src/core/arc/math/Mathf")
local Num = require("../../src/core/java/Num")
local Rand: any = require("../../src/core/arc/math/Rand")
local Sounds: any = require("../../src/core/gen/Sounds")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local UnitSteps = require("../../src/view/UnitSteps")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local heap = require("../../tools/memory/heap")
local keep = require("../keep")

local f32 = Num.f32

-- A server's snapshots come every so many ticks.
local SNAPSHOT = 12
local FRAMES = 190

-- What the short way doesn't keep up (UnitSteps' header).
local UNKEPT = { drag = true, targetRotation = true }
-- What it calls 0 once nobody can see it.
local FADES = { warmup = true, smoothReload = true }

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
	local before = { unit.x, unit.y, unit.rotation, unit.baseRotation }
	unit.x, unit.y, unit.rotation = f32(x), f32(y), f32(rotation)
	if unit.baseRotation ~= nil then
		unit.baseRotation = f32((rotation + 340) % 360)
	end
	local sent = buffer()
	unit:writeSyncManual(sent)
	unit.x, unit.y, unit.rotation, unit.baseRotation = before[1], before[2], before[3], before[4]
	unit:readSyncManual(sent)
end

type Row = { [string]: any }

-- All numbers and answers of a table, and of what it holds that belongs to it.
local function note(into: Row, prefix: string, from: any)
	for key, value in from do
		if type(key) == "string" and not UNKEPT[key] then
			if type(value) == "number" then
				into[prefix .. key] = if FADES[key] and value < 1e-4 then 0 else value
			elseif type(value) == "boolean" then
				into[prefix .. key] = value
			end
		end
	end
end

local function row(unit: any): Row
	local out: Row = {}
	note(out, "", unit)
	note(out, "vel.", unit.vel)
	-- One that can't live there isn't counted any more.
	out.count = unit.team:data():countType(unit.type)
	for i, mount in unit.mounts do
		note(out, `mount{i}.`, mount)
		out[`mount{i}.bullet`] = mount.bullet ~= nil
	end
	for i, ability in unit.abilities do
		note(out, `ability{i}.`, ability)
	end
	for i, entry in unit.statuses do
		note(out, `status{i}.`, entry)
		out[`status{i}.effect`] = entry.effect.name
	end
	for i, half in unit.applied.bits do
		out[`applied{i}`] = half
	end
	for i, leg in unit.legs or {} do
		note(out, `leg{i}.`, leg)
		note(out, `leg{i}.joint.`, leg.joint)
		note(out, `leg{i}.base.`, leg.base)
	end
	for _, name in { "trail", "tleft", "tright" } do
		if unit[name] ~= nil then
			note(out, `{name}.`, unit[name])
			out[`{name}.points`] = unit[name].points.size
		end
	end
	return out
end

-- The units of all kinds of the content for which UnitSteps has a way, in a base with water, belts and walls.
local function names(): { string }
	local out = {}
	for _, kind in Vars.content:units() do
		if not kind.internal and not kind:isHidden() then
			table.insert(out, kind.name)
		end
	end
	return out
end

type Played = {
	rows: { { Row } },
	names: { string },
	chance: { number },
	-- How often each kind had UnitSteps.step, and in which frames, by the unit.
	short: { [string]: number },
	steps: { { [number]: boolean } },
	-- What was heard of each unit in each frame, but for its weapons.
	heard: { { [string]: number } },
	bullets: number,
}

type Play = {
	frames: number?,
	-- The environment from the middle on.
	env: number?,
	-- Whether step() and glide() are upstream's own update and interpolate(), at the same times.
	whole: boolean?,
	-- Where the camera is, or it sees all.
	x: number?,
}

-- Plays the units, updated by run. The server's word is the same each time.
local function played(run: (frame: number) -> (), how: Play): Played
	EntityGroup.lastId = 100000
	Mathf.rand:setSeed(0, 11)
	local busy = busyworld.new(0, 900, 400)
	local net = Vars.net
	local clientOf, delta = rawget(net, "client"), Time.delta
	local clock = 60000
	function EntityIO.millis(): number
		return math.floor(clock * 1000 / 60)
	end
	Time.setInternalTime(0)
	local out: Played = { rows = {}, names = {}, chance = {}, short = {}, steps = {}, heard = {}, bullets = 0 }
	local step, glide = UnitSteps.step, UnitSteps.glide
	local frames = how.frames or FRAMES
	local ok, why = pcall(function()
		busyworld.look(how.x or 360, 260, 1)
		local said = Rand.new(0, 5)
		local units: { any }, ways = {}, {}
		local number: { [any]: number }, hears = {}, {}
		for i, name in names() do
			-- Over the river, the drills, the belts and the walls.
			local x, y = 80 + i % 8 * 60, 8 + i // 8 * 56
			local unit = Vars.content:unit(name):spawn(if i % 2 == 0 then Team.crux else Team.sharded, x, y)
			units[i], out.names[i], number[unit], out.steps[i] = unit, name, i, {}
			local kind = unit.type
			for _, sound in { kind.loopSound, kind.moveSound, kind.tankMoveSound } do
				hears[sound] = sound ~= Sounds.none
			end
			ways[i] = { x = x, y = y, rotation = 20 }
			unit.team:data():updateCount(unit.type, 1000)
			if i % 5 == 0 then
				table.insert(unit.abilities, ArmorPlateAbility.new())
			end
			-- As one that was in deep water.
			unit.drownTime = if i % 7 == 0 then 0.5 else 0
			told(unit, x, y, 20)
			unit:snapSync()
			unit:updateLastPosition()
		end
		function net.client(): boolean
			return true
		end
		local at = 0
		function UnitSteps.step(unit: any, kind: any, dx: number?, dy: number?)
			out.short[unit.type.name] = (out.short[unit.type.name] or 0) + 1
			out.steps[number[unit]][at] = true
			if how.whole then
				unit:update()
				return
			end
			step(unit, kind, dx, dy)
		end
		if how.whole then
			function UnitSteps.glide(unit: any)
				unit:interpolate()
			end
		end
		function Vars.control.sound.loop(_: any, sound: any, unit: any, volume: number, pitch: number?)
			if hears[sound] and number[unit] ~= nil then
				out.heard[at][`{number[unit]} {sound.name or sound}`] = volume * (pitch or 1)
			end
		end
		for frame = 1, frames do
			at = frame
			out.heard[frame] = {}
			if how.env ~= nil and frame == frames // 2 then
				Vars.state.rules.env = how.env
			end
			-- Frames aren't all as long.
			Time.delta = f32(1 + frame % 3 * 0.25)
			clock += Time.delta
			Time.update()
			for i, unit in units do
				if (frame + i) % SNAPSHOT == 1 and unit:isAdded() then
					local way = ways[i]
					if said:random(1) < 0.8 then
						way.rotation = (way.rotation + said:range(80) + 360) % 360
						local far = unit.type.speed * SNAPSHOT
						way.x = math.clamp(way.x + math.cos(math.rad(way.rotation)) * far, 4, 700)
						way.y = math.clamp(way.y + math.sin(math.rad(way.rotation)) * far, -6, 480)
						unit.vel:trns(f32(way.rotation), f32(unit.type.speed))
					else
						unit.vel:setZero()
					end
					told(unit, way.x, way.y, way.rotation)
				end
				-- What else a snapshot or a bullet does to a unit, seldom: most rest most of the time, as in a game.
				if (frame + i * 7) % 60 == 5 and unit:isAdded() and frame > 60 then
					local what = said:randomInt(6)
					if what <= 1 then
						local shoots = said:random(1) < 0.6
						unit:aim(unit.x + said:range(90), unit.y + said:range(90))
						unit:controlWeapons(shoots, shoots)
					elseif what == 2 then
						unit:apply(if said:random(1) < 0.5 then StatusEffects.burning else StatusEffects.overdrive, 25)
					elseif what == 3 then
						unit.shield = 5
						unit:damage(8)
					elseif what == 4 then
						unit:heal(3)
						unit.wasHealed = true
					elseif what == 5 then
						unit:controlWeapons(false, false)
						unit:clearStatuses()
					end
				end
				-- One that boosts lands and starts again.
				if unit.type.canBoost and frame % 50 == 20 then
					unit.elevation = if unit.elevation > 0.5 then 0 else 1
				end
			end
			Groups.bullet:updatePhysics()
			Groups.unit:updatePhysics()
			run(frame)
			local seen = {}
			for i, unit in units do
				seen[i] = row(unit)
			end
			out.rows[frame] = seen
			out.chance[frame] = Mathf.rand.seed1lo
			out.bullets = math.max(out.bullets, Groups.bullet:size())
		end
	end)
	UnitSteps.step, UnitSteps.glide = step, glide
	net.client, Time.delta = clientOf, delta
	busy.close()
	if not ok then
		error(why, 0)
	end
	return out
end

local function all()
	Groups.unit:update()
end

local function play(run: (frame: number) -> (), how: Play?): Played
	local out: Played
	keep({ Core, Vars }, {
		play = function()
			out = played(run, how or {})
		end,
	}).play()
	return out
end

local function compare(want: Played, got: Played)
	assert.equal(got.names, want.names)
	for frame, units in want.rows do
		for i, unit in units do
			local own = got.rows[frame][i]
			for key, value in unit do
				if own[key] ~= value and not (value ~= value and own[key] ~= own[key]) then
					error(`{want.names[i]}, frame {frame}: {key} is {own[key]}, not {value}`, 0)
				end
			end
			for key in own do
				if unit[key] == nil then
					error(`{want.names[i]}, frame {frame}: {key} is {own[key]}, not nil`, 0)
				end
			end
		end
		assert.equal(got.chance[frame], want.chance[frame], `chance, frame {frame}`)
	end
end

-- Whether the same was heard of the units in each frame, as loud but for `slack`.
local function hear(want: Played, got: Played, slack: number)
	local heard = 0
	for frame, sounds in want.heard do
		local own = got.heard[frame]
		for key, loud in sounds do
			heard += 1
			if own[key] == nil or math.abs(own[key] - loud) > slack then
				error(`frame {frame}: {key} is as loud as {own[key]}, not {loud}`, 0)
			end
		end
		for key in own do
			-- A tank is heard by its way in both frames, which may be long enough when neither is.
			assert.truthy(sounds[key] ~= nil or slack > 0.1, `frame {frame}: {key}`)
		end
	end
	assert.truthy(heard > 200, `{heard} heard`)
end

local tests = {
	["every kind of unit is as upstream's update has it, in every frame"] = function()
		local want = play(all)
		local got = play(function()
			FarUnits.update(false)
		end)
		compare(want, got)
		hear(want, got, 1e-5)
		assert.truthy(want.bullets > 20, `{want.bullets} bullets`)
		local whole = {}
		for _, name in want.names do
			if (got.short[name] or 0) < FRAMES / 2 then
				table.insert(whole, name)
			end
		end
		-- Every kind that a player can have or meet has the short way.
		assert.equal(whole, {})
	end,

	["in an environment that some can't live in, and that comes as they go"] = function()
		local how = { frames = 60, env = Env.space + Env.scorching }
		local want = play(all, how)
		local got = play(function()
			FarUnits.update(false)
		end, how)
		compare(want, got)
	end,

	["one in view waits every other frame, a shooting one too, and is then as upstream's update has it after both"] = function()
		local function some(frame: number)
			FarUnits.update(frame % 2 == 1)
		end
		local want, got = play(some, { frames = 120, whole = true }), play(some, { frames = 120 })
		compare(want, got)
		local each, every = play(all, { frames = 120 }), 0
		for i, name in got.names do
			local steps, shot = got.steps[i], 0
			for frame = 1, 120 do
				local unit, own = each.rows[frame][i], got.rows[frame][i]
				-- To the last bit, since one that waits is where the server said all the same.
				assert.equal(
					{ own.x, own.y, own.rotation, own.deltaX, own.deltaY },
					{ unit.x, unit.y, unit.rotation, unit.deltaX, unit.deltaY },
					`{name}, frame {frame}`
				)
				if frame > 1 and next(steps) ~= nil then
					assert.truthy(steps[frame] or steps[frame - 1], `{name} waited in frame {frame} too`)
				end
				if own.isShooting and not steps[frame] then
					shot += 1
				end
			end
			every += if shot > 0 then 1 else 0
		end
		assert.truthy(every >= 4, `{every} kinds waited while they shot`)
		-- What sounds as it goes is heard in the frames between.
		-- A weapon's recoil is in a unit's speed once it has shot.
		hear(each, got, 0.15)
	end,

	["in a crowd one that doesn't shoot waits up to 6 ticks, moves in every frame and walks in every other"] = function()
		local MANY = FarUnits.MANY
		local function some(frame: number)
			FarUnits.update(frame % 2 == 1)
		end
		local few = play(some, { frames = 120 })
		FarUnits.MANY = 5
		local ok, crowd = pcall(play, some, { frames = 120 })
		FarUnits.MANY = MANY
		assert.truthy(ok, tostring(crowd))
		local waited, walked = 0, 0
		for i, name in few.names do
			local longest, last = 0, 2
			for frame = 2, 120 do
				local want, got = few.rows[frame][i], crowd.rows[frame][i]
				assert.equal(
					{ got.x, got.y, got.rotation, got.deltaX, got.deltaY },
					{ want.x, want.y, want.rotation, want.deltaX, want.deltaY },
					`{name}, frame {frame}`
				)
				if crowd.steps[i][frame] then
					longest, last = math.max(longest, frame - last), frame
				elseif want.isShooting and few.steps[i][frame] and frame > 3 then
					error(`{name} shot in frame {frame} and waited`, 0)
				end
				-- Its feet are where they were with few, but that two short ways aren't always as long as both in one.
				if want.walkTime ~= nil and frame % 2 == 0 then
					assert.near(got.walkTime, want.walkTime, 0.5 + want.walkTime * 0.02, `{name}, frame {frame}`)
					walked += if want.walkTime > 5 then 1 else 0
				end
			end
			-- A frame has 1.25 ticks on average, and one at least.
			assert.truthy(longest <= 7, `{name} waited for {longest} frames`)
			waited += if longest >= 4 then 1 else 0
		end
		assert.truthy(waited > 15, `{waited} kinds waited`)
		assert.truthy(walked > 200, `{walked} walked`)
	end,

	["a far one is as upstream's update has it after the 24 ticks"] = function()
		-- 96 frames are 120 ticks, so that FarUnits' own time is as far in its 24 for both.
		local want = play(FarUnits.update :: any, { frames = 96, whole = true, x = 4000 })
		local got = play(FarUnits.update :: any, { frames = 96, x = 4000 })
		compare(want, got)
		local few = 0
		for _, count in got.short do
			few += if count < 20 then 1 else 0
		end
		assert.truthy(few > 30, `{few} kinds waited`)
	end,

	["nothing holds a world that was left, while no unit is updated in another"] = function()
		local core = { block = "core-shard", x = 30, y = 30, team = "sharded" }
		local base = {
			core,
			{ block = "duo", x = 5, y = 5, team = "sharded" },
			{ block = "vault", x = 9, y = 5, team = "sharded" },
		}
		local probe: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
		local function open(blocks: { any }): any
			return Api.createWorld({ map = { width = 40, height = 40, blocks = blocks }, mode = "sandbox", seed = 1 })
		end
		keep({ Core, Vars }, {
			leave = function()
				local game = open(base)
				Core.camera = {
					bounds = function(_: any, rect: any)
						rect:set(0, 0, 320, 320)
					end,
				} :: any
				for _, name in { "dagger", "atrax", "flare" } do
					Vars.content:unit(name):spawn(Team.crux, 80, 80)
				end
				game:step(1)
				local net = Vars.net
				local clientOf = rawget(net, "client")
				function net.client(): boolean
					return true
				end
				local steps, step = 0, UnitSteps.step
				function UnitSteps.step(unit: any, kind: any)
					steps += 1
					step(unit, kind)
				end
				FarUnits.update(false)
				UnitSteps.step, net.client = step, clientOf
				assert.equal(steps, 3)
				-- They lead to every building.
				probe[Vars.world.tiles] = "tiles"
				game:close()
			end,
		}).leave()
		-- One in which none is.
		local empty = open({ core })
		heap.collect()
		local left = {}
		for _, name in probe do
			table.insert(left, name)
		end
		empty:close()
		assert.equal(left, {})
	end,

	["what is known of a type isn't kept for another world"] = function()
		for _, size in { 40, 90 } do
			keep({ Core, Vars }, {
				world = function()
					local busy = busyworld.new(0, 900, 400)
					local dagger = Vars.content:unit("dagger")
					local clip = dagger.clipSize
					local unit = dagger:spawn(Team.crux, 100, 100)
					dagger.clipSize = size
					UnitSteps.begin()
					local half = (UnitSteps.of(unit) :: any).half
					dagger.clipSize = clip
					busy.close()
					assert.equal(half, size / 2)
				end,
			}).world()
		end
	end,
}

return keep({ Core, Vars, UnitSteps, EntityIO }, tests)
