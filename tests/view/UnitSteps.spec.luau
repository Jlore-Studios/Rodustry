--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's short update of a unit (src/view/UnitSteps), held to upstream's: every kind of unit that has one, told the same by a
-- server, is the same after each frame, field by field, to the bit, and chance fell the same way.
local Api = require("../../src/api")
local ArmorPlateAbility: any = require("../../src/core/entities/abilities/ArmorPlateAbility")
local Blocks: any = require("../../src/core/content/Blocks")
local Core: any = require("../../src/core/arc/Core")
local CrowdUnits = require("../../src/view/CrowdUnits")
local LateTree: any = require("../../src/core/entities/LateTree")
local EntityGroup: any = require("../../src/core/entities/EntityGroup")
local EntityIO: any = require("../../src/core/entities/EntityIO")
local Env: any = require("../../src/core/world/meta/Env")
local FarUnits = require("../../src/view/FarUnits")
local Groups: any = require("../../src/core/gen/Groups")
local Mathf: any = require("../../src/core/arc/math/Mathf")
local Num = require("../../src/core/java/Num")
local Rand: any = require("../../src/core/arc/math/Rand")
local RepairFieldAbility: any = require("../../src/core/entities/abilities/RepairFieldAbility")
local Seq: any = require("../../src/core/arc/struct/Seq")
local Sounds: any = require("../../src/core/gen/Sounds")
local StatusEffects: any = require("../../src/core/content/StatusEffects")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Treads = require("../../src/view/Treads")
local UnitSteps = require("../../src/view/UnitSteps")
local Units: any = require("../../src/core/entities/Units")
local Vars: any = require("../../src/core/Vars")
local Weapon: any = require("../../src/core/type/Weapon")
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

-- What a player sees last for a while, or cool down.
-- stylua: ignore
local LASTS = {
	"shieldAlpha", "hitTime", "healTime", "statuses", "health", "mount1.recoil", "mount1.heat", "mount1.reload", "mount1.warmup",
}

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
	out.statuses = unit.statuses.size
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
	-- In which frames each let go of a shot, by the unit.
	shots: { { number } },
	-- How often each did fire.
	fired: { number },
}

type Play = {
	frames: number?,
	-- The environment from the middle on.
	env: number?,
	-- Whether step() and glide() are upstream's own update and interpolate(), at the same times.
	whole: boolean?,
	-- Where the camera is, or it sees all.
	x: number?,
	-- Whether all are of one team, so that chance doesn't say who is hit.
	peace: boolean?,
	-- Whether nothing happens to them but what `before` does.
	quiet: boolean?,
	-- no river
	dry: boolean?,
	-- How many times as long the frames are.
	longer: number?,
	-- Whom the player points at, and whom they have selected, by the unit.
	points: number?,
	selects: number?,
	-- Whether the legs of insects are drawn from their sheets, as a crowd's are.
	sheeted: boolean?,
	-- From which frame on the server says nothing more.
	silent: number?,
	-- Whether all units are in view.
	wide: boolean?,
	-- What else happens before a frame's update.
	before: ((frame: number, units: { any }) -> ())?,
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
	local out: Played =
		{ rows = {}, names = {}, chance = {}, short = {}, steps = {}, heard = {}, bullets = 0, shots = {}, fired = {} }
	local step, glide, release = UnitSteps.step, UnitSteps.glide, Weapon.release
	local shoot = Weapon.shootUnit
	local frames = how.frames or FRAMES
	local ok, why = pcall(function()
		busyworld.look(how.x or 360, 260, 1)
		if how.wide then
			Core.camera:resize(4000, 4000)
		end
		if how.dry then
			local tiles = Vars.world.tiles
			for i = 0, tiles.width * tiles.height - 1 do
				tiles:geti(i).floorField = Blocks.stone
			end
		end
		local said = Rand.new(0, 5)
		local units: { any }, ways = {}, {}
		local number: { [any]: number }, hears = {}, {}
		for i, name in names() do
			-- Over the river, the drills, the belts and the walls.
			local x, y = 80 + i % 8 * 60, 8 + i // 8 * 56
			local unit =
				Vars.content:unit(name):spawn(if i % 2 == 0 or how.peace then Team.crux else Team.sharded, x, y)
			units[i], out.names[i], number[unit], out.steps[i] = unit, name, i, {}
			local kind = unit.type
			for _, sound in { kind.loopSound, kind.moveSound, kind.tankMoveSound } do
				hears[sound] = sound ~= Sounds.none
			end
			ways[i], out.shots[i], out.fired[i] = { x = x, y = y, rotation = 20 }, {}, 0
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
		function UnitSteps.step(unit: any, kind: any, there: boolean?, silent: boolean?)
			out.short[unit.type.name] = (out.short[unit.type.name] or 0) + 1
			out.steps[number[unit]][at] = true
			if how.whole then
				unit:update()
				return
			end
			step(unit, kind, there, silent)
		end
		function Weapon.release(self: any, unit: any, mount: any)
			if number[unit] ~= nil then
				table.insert(out.shots[number[unit]], at)
			end
			release(self, unit, mount)
		end
		function Weapon.shootUnit(self: any, unit: any, ...: any)
			if number[unit] ~= nil then
				out.fired[number[unit]] += 1
			end
			shoot(self, unit, ...)
		end
		local input: any = setmetatable({}, { __index = Core.input })
		Core.input = input
		function input.mouseWorldX(): number
			return if how.points ~= nil then units[how.points].x + 3 else -1000
		end
		function input.mouseWorldY(): number
			return if how.points ~= nil then units[how.points].y - 3 else -1000
		end
		Vars.control.input.selectedUnits = if how.selects ~= nil then Seq.with(units[how.selects]) else Seq.new()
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
			Time.delta = f32((1 + frame % 3 * 0.25) * (how.longer or 1))
			clock += Time.delta
			Time.update()
			for i, unit in units do
				if how.sheeted and unit.legs ~= nil then
					Treads.sheeted(unit)
				end
				if (frame + i) % SNAPSHOT == 1 and unit:isAdded() and (how.silent == nil or frame < how.silent) then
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
					-- As NetClient does.
					FarUnits.catch(unit)
					told(unit, way.x, way.y, way.rotation)
				end
				-- What else a snapshot or a bullet does to a unit, seldom: most rest most of the time, as in a game.
				if (frame + i * 7) % 60 == 5 and unit:isAdded() and frame > 60 and not how.quiet then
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
			if how.before ~= nil then
				how.before(frame, units)
			end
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
	UnitSteps.step, UnitSteps.glide, Weapon.release, Weapon.shootUnit = step, glide, release, shoot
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

-- With every unit gone through in every frame (CALM), which is what has upstream's state after each.
local function plain(run: (frame: number) -> ()): (frame: number) -> ()
	return function(frame: number)
		local before = FarUnits.CALM
		FarUnits.CALM = 0
		local ok, why = pcall(run, frame)
		FarUnits.CALM = before
		if not ok then
			error(why, 0)
		end
	end
end

-- With so many units in view being a crowd: with 1, all go as roughly as any do. gap: CrowdUnits.GAP. A client that another spec started may have left its own.
local function rough(run: (frame: number) -> (), from: number?, gap: number?): (frame: number) -> ()
	return function(frame: number)
		local before, gapBefore = CrowdUnits.FROM, CrowdUnits.GAP
		CrowdUnits.FROM, CrowdUnits.GAP = from or 1, gap or 0
		local ok, why = pcall(run, frame)
		CrowdUnits.FROM, CrowdUnits.GAP = before, gapBefore
		if not ok then
			error(why, 0)
		end
	end
end

-- What can go roughly of the kinds that a crowd is made of.
local CROWD = { "dagger", "mace", "fortress", "nova", "atrax" }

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

-- As roblox/client/Turns has a late client's frames: the first of three draws the world, and what waits for
-- the picture has its turn in the last.
local function pictures(frame: number)
	local since = (frame - 1) % 3
	FarUnits.update(since ~= 1, since ~= 2)
end

-- The same with the switch as it is told in each frame.
local function switched(on: (frame: number) -> boolean): (frame: number) -> ()
	return function(frame: number)
		local before = FarUnits.ONCE
		FarUnits.ONCE = on(frame)
		local ok, why = pcall(pictures, frame)
		FarUnits.ONCE = before
		if not ok then
			error(why, 0)
		end
	end
end

local tests = {
	["every kind of unit is as upstream's update has it, in every frame"] = function()
		local want = play(all)
		local got = play(plain(function()
			FarUnits.update(false)
		end))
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
		local got = play(
			plain(function()
				FarUnits.update(false)
			end),
			how
		)
		compare(want, got)
	end,

	["one in view waits every other frame, a shooting one too, and is then as upstream's update has it after both"] = function()
		local some = plain(function(frame: number)
			FarUnits.update(frame % 2 == 1)
		end)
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

	["a calm one in view has one update for each picture, and all else as ever: shots, statuses, shields and where it is"] = function()
		local LONG, how: Play = 360, { frames = 360, longer = 3, peace = true }
		-- Some are hit, with no shield, and mended by those of them that mend, who stand close.
		function how.before(frame: number, units: { any })
			for i, unit in units do
				if (frame + i * 13) % 50 == 0 and unit:isAdded() then
					unit:damage(20)
				end
				for _, ability in unit.abilities do
					if ability.healTimer ~= nil then
						ability.range = 300
					end
				end
			end
			Vars.state.teams:updateTeamStats()
		end
		local want = play(
			switched(function()
				return false
			end),
			how
		)
		local got = play(
			switched(function()
				return true
			end),
			how
		)
		local once, shots, lasted, mended = 0, 0, 0, 0
		for i, name in want.names do
			local steps, before = got.steps[i], want.steps[i]
			for frame = 1, LONG do
				local own, unit = got.rows[frame][i], want.rows[frame][i]
				assert.equal(
					{ own.x, own.y, own.rotation, own.deltaX, own.deltaY },
					{ unit.x, unit.y, unit.rotation, unit.deltaX, unit.deltaY },
					`{name}, frame {frame}`
				)
				-- Each picture, the first of three frames, has had an update of it since the last.
				if frame % 3 == 1 and frame > 3 and next(steps) ~= nil then
					assert.truthy(steps[frame - 1] or steps[frame - 2] or steps[frame], `{name}, picture {frame}`)
					if steps[frame - 1] and not steps[frame - 2] and not steps[frame] then
						once += 1
					end
				end
				-- What lasts and fades is as far as it was with an update more or less.
				if frame > 1 then
					for _, key in LASTS do
						if unit[key] ~= nil and math.max(unit[key], 0) ~= math.max(own[key], 0) then
							-- A floor's status, as of water, may begin with the update before the picture, up to three frames later or sooner.
							local rows = if unit[key] > 0 then want.rows else got.rows
							local began = key == "statuses" and rows[math.max(frame - 3, 1)][i][key] == 0
							if not began then
								error(`{name}, frame {frame}: {key} is {own[key]}, not {unit[key]}`, 0)
							end
						end
						lasted += if unit[key] ~= nil and unit[key] > 0 then 1 else 0
					end
					-- In a picture an insect's legs are where they were, and a mech is as far in its stride.
					if frame % 3 == 1 then
						for key, value in unit do
							if string.sub(key, 1, 3) == "leg" and value ~= own[key] then
								error(`{name}, picture {frame}: {key} is {own[key]}, not {value}`, 0)
							end
						end
						if unit.walkTime ~= nil and unit.walkExtension ~= nil then
							assert.near(own.walkTime, unit.walkTime, 1, `{name}, picture {frame}`)
						end
					end
					mended += if unit.health > want.rows[frame - 1][i].health then 1 else 0
				end
			end
			-- The same shots in the same frames.
			assert.equal(got.shots[i], want.shots[i], `{name}'s shots`)
			shots += #want.shots[i]
			if next(before) ~= nil then
				local a, b = 0, 0
				for _ in steps do
					a += 1
				end
				for _ in before do
					b += 1
				end
				assert.truthy(a <= b * 1.05 + 2, `{name}: {a} updates, and {b} before`)
			end
		end
		assert.truthy(
			once > 500 and shots > 200 and lasted > 1000 and mended > 100,
			`{once} waited, {shots} shots, {lasted} lasted, {mended} mended`
		)

		-- Switched off and on as it goes, even between two pictures, it has the same shots too.
		local both = play(
			switched(function(frame: number): boolean
				return frame // 7 % 2 == 0
			end),
			how
		)
		for i, name in want.names do
			assert.equal(both.shots[i], want.shots[i], `{name}'s shots, switched`)
			for frame = 1, LONG do
				local own, unit = both.rows[frame][i], want.rows[frame][i]
				assert.equal({ own.x, own.y, own.health }, { unit.x, unit.y, unit.health }, `{name}, frame {frame}`)
			end
		end
	end,

	["a repair field that waits mends the same units in the same frames, and one that has nobody to mend waits on"] = function()
		local LONG, how: Play = 420, { frames = 420, longer = 3, peace = true, quiet = true }
		function how.before(frame: number, units: { any })
			for i, unit in units do
				local mends = false
				for _, ability in unit.abilities do
					if ability.healTimer ~= nil then
						mends, ability.range = true, 200
					end
				end
				-- Nobody is hurt for a long time first.
				if not mends and frame > 200 and (frame + i * 31) % 90 == 0 then
					unit:damage(60)
				end
			end
			-- Where the units of a team are, whom a repair field asks.
			Vars.state.teams:updateTeamStats()
		end
		local function run(on: boolean): Played
			return play(
				switched(function()
					return on
				end),
				how
			)
		end
		local want, got = run(false), run(true)
		local mended, waited, menders = 0, 0, 0
		for i, name in want.names do
			for frame = 2, LONG do
				local own, unit = got.rows[frame][i], want.rows[frame][i]
				assert.equal(own.health, unit.health, `{name}, frame {frame}`)
				mended += if unit.health > want.rows[frame - 1][i].health then 1 else 0
			end
			if name == "nova" or name == "poly" then
				menders += 1
				for frame = 130, 200 do
					waited += if got.steps[i][frame] then 0 else 1
				end
			end
		end
		assert.truthy(mended > 50 and menders == 2, `{mended} mended by {menders}`)
		-- Two of three frames, but while one wades. If they went by their timer alone, it would be one of three.
		assert.truthy(waited >= 64, `{waited} waited`)
	end,

	["a repair field takes the first of the hurt as the team's tree has them, asked anew after RANKS ticks"] = function()
		keep({ Core, Vars, RepairFieldAbility }, {
			look = function()
				local busy = busyworld.new(0, 900, 400)
				local net, tick = Vars.net, Vars.state.tick
				local clientOf = rawget(net, "client")
				UnitSteps.RANKS = 8
				local ok, why = pcall(function()
					function net.client(): boolean
						return true
					end
					local units = {}
					for i = 1, 60 do
						units[i] =
							Vars.content:unit("nova"):spawn(Team.sharded, 300 + i * 37 % 60 * 3, 200 + i * 23 % 60 * 3)
						units[i]:damage(30)
					end
					local function ask(fields: (each: (any) -> ()) -> ()): { number }
						local ids = {}
						fields(function(unit: any)
							if #ids < 6 and unit:damaged() then
								table.insert(ids, unit.id)
							end
						end)
						return ids
					end
					local function both(): ({ number }, { number })
						Groups.unit:updatePhysics()
						Vars.state.teams:updateTeamStats()
						UnitSteps.begin(true)
						local got = ask(function(each)
							RepairFieldAbility.nearby(Team.sharded, 390, 290, 90, each, 6)
						end)
						local want = ask(function(each)
							Units.nearby(Team.sharded, 390, 290, 90, each)
						end)
						UnitSteps.finish()
						return got, want
					end
					local got, want = both()
					assert.equal(#want, 6)
					assert.equal(got, want)
					local function scatter()
						for i, unit in units do
							unit:set(300 + i * 11 % 60 * 3, 200 + i * 41 % 60 * 3)
						end
					end
					scatter()
					Vars.state.tick = tick + 7
					got, want = both()
					assert.equal(#got, 6)
					assert.truthy(table.concat(got, " ") ~= table.concat(want, " "), "still the old order")
					Vars.state.tick = tick + 8
					got, want = both()
					assert.equal(got, want)
				end)
				net.client, Vars.state.tick = clientOf, tick
				RepairFieldAbility.nearby, UnitSteps.RANKS = nil, 0
				busy.close()
				if not ok then
					error(why, 0)
				end
			end,
		}).look()
	end,

	["one that the player points at or has selected has all its updates as ever"] = function()
		local function counts(how: Play, on: boolean): { number }
			how.frames, how.longer, how.peace = 90, 3, true
			local got, out = play(
				switched(function()
					return on
				end),
				how
			), {}
			for i, steps in got.steps do
				out[i] = 0
				for _ in steps do
					out[i] += 1
				end
			end
			return out
		end
		local as, once = counts({}, false), counts({}, true)
		local tried = 0
		for i, count in as do
			if once[i] < count * 0.75 and tried < 3 then
				tried += 1
				for _, how in { { points = i }, { selects = i } } :: { any } do
					local own = counts(how, true)
					assert.near(own[i], count, 1)
					assert.truthy(own[i] > once[i])
				end
			end
		end
		assert.equal(tried, 3)
	end,

	["a far one is as upstream's update has it after the 24 ticks"] = function()
		-- 96 frames are 120 ticks, so that FarUnits' own time is as far in its 24 for both.
		local want = play(plain(FarUnits.update :: any), { frames = 96, whole = true, x = 4000 })
		local got = play(plain(FarUnits.update :: any), { frames = 96, x = 4000 })
		compare(want, got)
		local few = 0
		for _, count in got.short do
			few += if count < 20 then 1 else 0
		end
		assert.truthy(few > 30, `{few} kinds waited`)
	end,

	["one that strolls is in each picture as with every unit gone through in each frame, and only carried on in between"] = function()
		-- Every other frame draws the world.
		local function some(frame: number)
			FarUnits.update(frame % 2 == 1)
		end
		for _, how in
			{
				{ frames = 240, peace = true },
				{ frames = 240, peace = true, quiet = true, dry = true },
				{ frames = 240, peace = true, dry = true },
				{ frames = 240, peace = true, x = 4000 },
			} :: { Play }
		do
			local each, want, got = play(all, how), play(plain(some), how), play(some, how)
			local fewer, still = 0, 0
			local gone, goes = 0, 0
			for i, name in got.names do
				local had, has, edge = 0, 0, false
				for frame = 1, 240 do
					local unit, own = each.rows[frame][i], got.rows[frame][i]
					local where = `{name}, frame {frame}, x {how.x}`
					had += if want.steps[i][frame] then 1 else 0
					has += if got.steps[i][frame] then 1 else 0
					-- Only this server has one on foot leave the map: its update puts it back to the edge, and it walks along that, as often as it has one.
					edge = edge or unit.y <= 0 or own.y <= 0
					if frame % 2 == 1 then
						assert.equal(
							{ own.x, if edge then 0 else own.y, own.rotation, own.isShooting },
							{ unit.x, if edge then 0 else unit.y, unit.rotation, unit.isShooting },
							where
						)
						local plainly = want.rows[frame][i]
						if how.x == nil then
							assert.near(own.health, plainly.health, 1, `{where}: health`)
						end
						-- With every update one has walked what it had gone by the last frame, and a stroller all that it has gone. It doesn't add up.
						local next_ = if frame < 240 then each.rows[frame + 1][i] else unit
						if own.walkTime ~= nil and how.x == nil and not edge then
							assert.truthy(
								own.walkTime > plainly.walkTime - 1 and own.walkTime < next_.walkTime + 0.3,
								`{where}: walked {own.walkTime}, not {plainly.walkTime} to {next_.walkTime}`
							)
						end
						if own.baseRotation ~= nil and how.x == nil then
							local off = math.abs((own.baseRotation - plainly.baseRotation + 180) % 360 - 180)
							assert.truthy(off < 12, `{where}: legs {off} off`)
						end
						for key, value in plainly do
							if
								how.x == nil
								and (key:find("^mount%d+%.recoil") or key:find("^mount%d+%.heat") or key == "hitTime")
							then
								-- Below 0 nothing shows it.
								assert.near(math.max(own[key], 0), math.max(value, 0), 0.35, `{where}: {key}`)
							end
						end
					elseif frame > 1 then
						-- What is on the screen glides on in this one too, so nobody may stand in it.
						local last = got.rows[frame - 1][i]
						if not edge then
							assert.near(own.x, unit.x, 0.6, `{where}: carried`)
							assert.near(own.y, unit.y, 0.6, `{where}: carried`)
						end
						still += if last.x ~= own.x
								and last.walkTime == own.walkTime
								and last.rotation == own.rotation
							then 1
							else 0
					end
					-- What a turret takes for its speed is no more than ever.
					gone += math.sqrt(unit.deltaX ^ 2 + unit.deltaY ^ 2)
					goes += math.sqrt(own.deltaX ^ 2 + own.deltaY ^ 2)
				end
				fewer += if has < had / 2 then 1 else 0
				if how.quiet and table.find({ "dagger", "mace", "nova", "fortress" }, name) ~= nil then
					-- What a crowd is made of, once in CALM ticks for once in two frames.
					assert.truthy(has < had / 2, `{name} had {has} for {had}`)
				end
				if how.x == nil then
					assert.near(#got.shots[i], #want.shots[i], 1, `{name}'s shots`)
					if #want.shots[i] > 0 then
						assert.near(got.shots[i][1], want.shots[i][1], 2, `{name}'s first shot`)
					end
				end
			end
			assert.truthy(goes < gone * 1.1 and goes > gone * 0.9, `{goes} instead of {gone}`)
			assert.truthy(still > 300, `{still} were passed over`)
			assert.truthy(not how.quiet or fewer > 8, `{fewer} had fewer`)
		end
	end,

	["in a crowd a unit is where it is in every frame, within half a pixel, with its health, and the rest comes as late as it may"] = function()
		-- As a computer has the frames, and as a late client does.
		local function other(frame: number)
			FarUnits.update(frame % 2 == 1)
		end
		local function third(frame: number)
			local since = (frame - 1) % 3
			FarUnits.update(since ~= 1, since ~= 2, since == 0)
		end
		for _, case in
			{
				{
					run = other,
					every = 2,
					how = { frames = 240, peace = true, quiet = true, dry = true, sheeted = true },
				},
				{ run = other, every = 2, how = { frames = 240, peace = true, sheeted = true } },
				{ run = third, every = 3, how = { frames = 240, peace = true, sheeted = true } },
				{ run = other, every = 2, how = { frames = 240, peace = true, longer = 2, sheeted = true } },
			} :: { { run: (number) -> (), every: number, how: Play } }
		do
			local how, longer = case.how, case.how.longer or 1
			local each = play(all, how)
			local want = play(plain(case.run), how)
			local got = play(rough(case.run), how)
			local roughly = 0
			for i, name in got.names do
				if not table.find(CROWD, name) then
					continue
				end
				local had, has, edge = 0, 0, false
				local since, longest = 0, 0
				for frame = 1, 240 do
					local unit, own = each.rows[frame][i], got.rows[frame][i]
					local where = `{name}, frame {frame} of every {case.every}`
					edge = edge or unit.y <= 0 or own.y <= 0
					if edge or own.dead then
						break
					end
					-- The way of a frame is some 0.5 for the fastest.
					assert.near(own.x, unit.x, 0.05, `{where}: x`)
					assert.near(own.y, unit.y, 0.05, `{where}: y`)
					assert.equal(own.isShooting, unit.isShooting, where)
					assert.equal(own.shield, unit.shield, where)
					assert.near(own.health, unit.health, 1, `{where}: health`)
					since += f32((1 + frame % 3 * 0.25) * longer)
					had += if want.steps[i][frame] then 1 else 0
					if got.steps[i][frame] then
						has += 1
						longest, since = math.max(longest, since), 0
					end
					if (frame - 1) % case.every == 0 then
						local plainly = want.rows[frame][i]
						local off = math.abs((own.rotation - unit.rotation + 180) % 360 - 180)
						-- The clock has whole milliseconds, and it turns by some 5 in a tick.
						assert.truthy(off < 0.4, `{where}: turned {off} off`)
						if own.baseRotation ~= nil then
							off = math.abs((own.baseRotation - plainly.baseRotation + 180) % 360 - 180)
							-- An insect turns its by so much a tick, and upstream's by as much in each update, however long that is.
							assert.truthy(
								off < (if own.totalLength ~= nil then 45 else 25) * longer,
								`{where}: legs {off} off`
							)
						end
						-- They are put in their places in the first frames.
						if own.totalLength ~= nil and frame > 4 then
							assert.near(own.totalLength, unit.totalLength, 2.5 * longer, `{where}: walked`)
						end
						if own.walkTime ~= nil then
							-- By as much as it has gone, after 240 frames too, where upstream's walks what it had gone by the last frame.
							local next_ = if frame < 240 then each.rows[frame + 1][i] else unit
							assert.truthy(
								own.walkTime > unit.walkTime - 1.5 * longer
									and own.walkTime < next_.walkTime + 1.5 * longer,
								`{where}: walked {own.walkTime}, not {unit.walkTime} to {next_.walkTime}`
							)
						end
						-- A flash is as long.
						assert.near(
							math.max(own.hitTime, 0),
							math.max(plainly.hitTime, 0),
							0.35 * longer,
							`{where}: flash`
						)
						if name ~= "nova" then
							-- A nova's own field mends as late as the rest of it comes.
							assert.near(
								math.max(own.healTime, 0),
								math.max(plainly.healTime, 0),
								0.25 * longer,
								`{where}: heals`
							)
						end
					end
				end
				-- The longest that anything of it is late.
				assert.truthy(longest <= CrowdUnits.MOST + 6 * longer, `{name} had nothing for {longest} ticks`)
				roughly += if has < had / 3 then 1 else 0
				if how.quiet and not edge then
					assert.truthy(has <= 14, `{name} had {has} for {had}`)
				end
				if #want.shots[i] > 0 and not edge then
					assert.near(got.shots[i][1], want.shots[i][1], 3, `{name}'s first shot`)
				end
			end
			assert.truthy(roughly >= if how.quiet then #CROWD else 1, `{roughly} went roughly`)
		end
	end,

	["one of a crowd that shoots begins at once, and fires nearly as often"] = function()
		local how: Play = {
			frames = 240,
			peace = true,
			quiet = true,
			dry = true,
			sheeted = true,
			wide = true,
			before = function(frame, units)
				for _, unit in units do
					if frame >= 61 and frame <= 201 then
						-- Before it, or the weapons that don't turn wait.
						local way = math.rad(unit.rotation)
						unit:aim(unit.x + math.cos(way) * 40, unit.y + math.sin(way) * 40)
						unit:controlWeapons(frame < 201, frame < 201)
					end
				end
			end,
		}
		local function run(frame: number)
			FarUnits.update(frame % 2 == 1)
		end
		local want, got = play(plain(run), how), play(rough(run), how)
		-- With a gap one whose weapon is ready and still turns, or lets its pair go first, isn't left until the crowd's next period.
		local gapped = play(rough(run, 1, 20), how)
		for i, name in got.names do
			if table.find(CROWD, name) then
				assert.truthy(
					gapped.fired[i] >= want.fired[i] * 0.45,
					`{name} fired {gapped.fired[i]} for {want.fired[i]}`
				)
				assert.truthy(gapped.shots[i][2] <= 80, `{name} was left until {gapped.shots[i][2]}`)
				assert.truthy(want.fired[i] >= 3, `{name} fired {want.fired[i]}`)
				assert.truthy(
					got.fired[i] >= want.fired[i] * 0.7 and got.fired[i] <= want.fired[i],
					`{name} fired {got.fired[i]} for {want.fired[i]}`
				)
				-- One that hovers has to land first.
				assert.near(got.shots[i][1], want.shots[i][1], 9, `{name}'s first shot`)
				assert.truthy(
					want.shots[i][1] > 62 or got.shots[i][1] <= 62,
					`{name}'s first shot at {got.shots[i][1]}`
				)
				-- And it stops.
				assert.truthy(got.steps[i][201], name)
			end
		end
	end,

	["with a GAP the shooting ones of a large crowd have few steps, fliers too, but for those that the player's unit aims at, or that aim at it"] = function()
		local kinds = { "dagger", "fortress", "flare", "zenith" }
		-- What a player's unit is to CrowdUnits. By the case, how it stands to the units.
		local own = { x = -2000, y = -2000, aimX = -2000, aimY = -2000 }
		local function go(gap: number, seen: ((unit: any) -> ())?): Played
			local watch = CrowdUnits.watch
			function CrowdUnits.watch(_: any, ...: number)
				watch(own, ...)
			end
			own.x, own.y, own.aimX, own.aimY = -2000, -2000, -2000, -2000
			local got
			local ok, why = pcall(function()
				got = play(
					rough(function(frame: number)
						FarUnits.update(frame % 2 == 1)
					end, 1, gap),
					{
						frames = 300,
						wide = true,
						peace = true,
						quiet = true,
						dry = true,
						sheeted = true,
						before = function(_, units)
							for _, unit in units do
								local way = math.rad(unit.rotation)
								unit:aim(unit.x + math.cos(way) * 40, unit.y + math.sin(way) * 40)
								unit:controlWeapons(true, true)
								if seen ~= nil and unit.type.name == "dagger" then
									seen(unit)
								end
							end
						end,
					}
				)
			end)
			CrowdUnits.watch = watch
			if not ok then
				error(why, 0)
			end
			return got
		end
		local function steps(got: Played, i: number): number
			local count = 0
			for _ in got.steps[i] do
				count += 1
			end
			return count
		end
		local ever, few = go(0), go(20)
		local aimed = go(20, function(unit)
			own.aimX, own.aimY = unit.x, unit.y
		end)
		local aims = go(20, function(unit)
			own.x, own.y = unit.aimX, unit.aimY
		end)
		for i, name in few.names do
			if table.find(kinds, name) == nil then
				continue
			end
			local every, some = steps(ever, i), steps(few, i)
			assert.truthy(some <= every * 0.4, `{name} had {some} steps, and {every} without a gap`)
			-- It shoots all the while, only less often.
			assert.truthy(few.fired[i] >= ever.fired[i] * 0.45, `{name} fired {few.fired[i]} for {ever.fired[i]}`)
			if name == "dagger" then
				-- Those that the player looks at or is shot by.
				for what, got in { ["that is aimed at"] = aimed, ["that aims"] = aims } do
					assert.truthy(steps(got, i) >= every * 0.85, `one {what} had {steps(got, i)} steps of {every}`)
					assert.truthy(
						got.fired[i] >= ever.fired[i] * 0.9,
						`one {what} fired {got.fired[i]} for {ever.fired[i]}`
					)
				end
			end
		end
	end,

	["with fewer units in view than a crowd has all is as without, and it gets rougher with more"] = function()
		local how: Play = { frames = 90, peace = true }
		local function run(frame: number)
			FarUnits.update(frame % 2 == 1)
		end
		compare(play(plain(run), how), play(plain(rough(run, 1000)), how))
		-- How often each has its steps, in 240 ticks.
		local counts = {}
		for _, from in { 1000, 40, 25, 4 } do
			local got, count = play(rough(run, from), { frames = 190, peace = true, quiet = true, dry = true }), 0
			for i, name in got.names do
				if table.find(CROWD, name) then
					for _ in got.steps[i] do
						count += 1
					end
				end
			end
			table.insert(counts, count)
		end
		assert.truthy(counts[2] <= counts[1], `{table.concat(counts, " ")}`)
		assert.truthy(counts[3] < counts[2] and counts[4] < counts[3], `{table.concat(counts, " ")}`)
	end,

	["a crowd that is one no more is exact again within MOST ticks, and all of it doesn't have its update in one frame"] = function()
		local how: Play = { frames = 240, peace = true, quiet = true, dry = true }
		local function run(frame: number)
			FarUnits.update(frame % 2 == 1)
		end
		local each = play(all, how)
		local want = play(plain(run), how)
		local got = play(function(frame: number)
			rough(run, if frame < 100 then 1 else 1000)(frame)
		end, how)
		local together = 0
		for frame = 100, 103 do
			-- Whoever has it goes on with one in each second frame.
			local count = 0
			for i, name in got.names do
				count += if got.steps[i][frame]
						and not got.steps[i][frame - 2]
						and table.find(CROWD, name)
					then 1
					else 0
			end
			together = math.max(together, count)
		end
		assert.truthy(together <= #CROWD / 2 + 1, `{together} at once`)
		for i, name in got.names do
			if not table.find(CROWD, name) then
				continue
			end
			for frame = 151, 239, 2 do
				local own, plainly = got.rows[frame][i], want.rows[frame][i]
				assert.near(own.x, plainly.x, 0.05, `{name}, frame {frame}`)
				assert.near(own.rotation, plainly.rotation, 0.4, `{name}, frame {frame}`)
				if own.walkTime ~= nil and plainly.y > 0 then
					assert.near(
						own.walkTime,
						plainly.walkTime,
						2.5,
						`{name}, frame {frame}: walked {each.rows[frame][i].walkTime}`
					)
				end
			end
		end
	end,

	["a crowd that hears nothing more stands where upstream has it stand"] = function()
		local how: Play = { frames = 90, peace = true, quiet = true, dry = true, silent = 40, sheeted = true }
		local each = play(all, how)
		local got = play(
			rough(function(frame: number)
				FarUnits.update(frame % 2 == 1)
			end),
			how
		)
		local stood = 0
		for i, name in got.names do
			if table.find(CROWD, name) then
				for frame = 40, 90 do
					local own, unit = got.rows[frame][i], each.rows[frame][i]
					assert.near(own.x, unit.x, 0.05, `{name}, frame {frame}`)
					assert.near(own.y, unit.y, 0.05, `{name}, frame {frame}`)
				end
				stood += if each.rows[90][i].x == each.rows[80][i].x and got.rows[90][i].x == got.rows[80][i].x
					then 1
					else 0
			end
		end
		assert.equal(stood, #CROWD)
	end,

	["a crowd is turned as it goes in a picture that nobody expected"] = function()
		local how: Play = { frames = 120, peace = true, quiet = true, dry = true, sheeted = true }
		local each = play(all, how)
		local function off(settles: boolean): number
			local got = play(
				rough(function(frame: number)
					FarUnits.update(frame % 2 == 1)
					if settles then
						FarUnits.settle()
					end
				end),
				how
			)
			local worst = 0
			for i, name in got.names do
				for frame = 1, if table.find(CROWD, name) then 120 else 0 do
					local own, unit = got.rows[frame][i], each.rows[frame][i]
					worst = math.max(worst, math.abs((own.rotation - unit.rotation + 180) % 360 - 180))
				end
			end
			return worst
		end
		assert.truthy(off(false) > 2)
		assert.truthy(off(true) < 0.5)
	end,

	["one of a crowd that is a player's from now on is exact in the next frame"] = function()
		local taken
		local got = play(
			rough(function(frame: number)
				FarUnits.update(frame % 2 == 1)
			end),
			{
				frames = 90,
				peace = true,
				quiet = true,
				dry = true,
				before = function(frame, units)
					if frame == 60 then
						for i, unit in units do
							if unit.type.name == "mace" then
								taken = i
								assert.truthy(CrowdUnits.roughs[unit] ~= nil)
								Vars.player.unit = unit
							end
						end
					elseif frame > 61 and taken ~= nil then
						assert.equal(CrowdUnits.roughs[units[taken]], nil)
					end
				end,
			}
		)
		assert.equal(got.steps[taken][60], true)
	end,

	["a far one that strolls and has any ability may begin to shoot"] = function()
		local shot = 0
		local got = play(function(frame: number)
			FarUnits.update(frame % 2 == 1)
		end, {
			frames = 60,
			peace = true,
			quiet = true,
			x = 4000,
			before = function(frame, units)
				if frame == 41 then
					for _, unit in units do
						unit:aim(unit.x + 40, unit.y)
						unit:controlWeapons(true, true)
						shot += #unit.abilities
					end
				end
			end,
		})
		assert.truthy(shot > 5)
		for i, name in got.names do
			for frame = 45, 60 do
				if got.rows[frame][i].isShooting and not got.rows[frame][i].dead and frame % 2 == 0 then
					assert.truthy(got.steps[i][frame] or got.short[name] == nil, `{name}, frame {frame}`)
				end
			end
		end
	end,

	["a far one that strolls and has any ability may come into view"] = function()
		-- Those that come have a step at once, or in the frame after if they are only carried on in the first.
		-- As much later as it takes for each to have had its last step far away in any kind of frame.
		for case = 0, 7 do
			local comes = 41 + case % 2
			local able = 0
			local got = play(function(frame: number)
				if frame == 1 then
					Time.delta += case * 3
				end
				FarUnits.update(frame % 2 == 1)
			end, {
				frames = 60,
				peace = true,
				quiet = true,
				x = 4000,
				before = function(frame, units)
					if frame == comes then
						busyworld.look(360, 260, 1)
						for _, unit in units do
							able += #unit.abilities
						end
					end
				end,
			})
			assert.truthy(able > 5)
			for i, name in got.names do
				if got.short[name] ~= nil and not got.rows[comes][i].dead then
					assert.truthy(got.steps[i][comes] or got.steps[i][comes + 1], `{name}, coming at {comes}`)
				end
			end
		end
	end,

	["one that was passed over is where it belongs before a picture that nobody expected"] = function()
		local how: Play = { frames = 240, peace = true, quiet = true, dry = true }
		local each = play(all, how)
		-- The second frame of each two is drawn as well.
		local function settled(settles: boolean): number
			local got = play(function(frame: number)
				FarUnits.update(frame % 2 == 1)
				if settles then
					FarUnits.settle()
				end
			end, how)
			local off = 0
			for frame, units in each.rows do
				for i, unit in units do
					local own = got.rows[frame][i]
					if
						own.x ~= unit.x
						or math.max(own.y, 0) ~= math.max(unit.y, 0)
						or own.rotation ~= unit.rotation
					then
						off += 1
					end
				end
			end
			return off
		end
		assert.truthy(settled(false) > 500)
		assert.equal(settled(true), 0)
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

return keep({ Core, Vars, UnitSteps, EntityIO, LateTree }, tests)
