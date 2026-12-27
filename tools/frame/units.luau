--!strict
-- Rodustry: original file (GPL-3.0).
-- What the units, bullets and effects of a fight cost a client in a server's game, by part, interpreted: this checkout and another one, in
-- one process, frame by frame in turn. Half a minute.
--
--   lune run tools/frame/units [build/before] [--shoot 1] [--frames 240] [--length 2] [--swap 1] [--rows 40] [--count 400] [--pictures 3]
--
-- 120 units like those of tools/play/fight.txt walk by a base, 55 of them in view, and are told where they are every 12 ticks, as a server
-- tells them. More than 120 are those of tools/play/throng.txt, seven in ten of them in view. With `--shoot 1` they shoot, and so does
-- the base. `length` is a frame's, in ticks: 2 are 30 frames a second. `pictures` is in which of the frames the world is drawn: every second one,
-- or as roblox/client/Slow has a late client: `--count 400 --length 4 --pictures 3` is Studio's crowd. Without another checkout, `--rows` prints what each function
-- takes. A client's whole frame is tools/frame/pair.sh's to compare.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Profiler = require("../../bench/Profiler")
local loader = require("../../bench/loader")
local stats = require("../../bench/stats")

local folder: string? = nil
local options: { [string]: number } =
	{ shoot = 0, frames = 240, length = 2, swap = 0, rows = 0, count = 120, pictures = 2 }
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil then
			folder = process.args[i]
		else
			i += 1
			assert(options[name], `no option --{name}`)
			options[name] = assert(tonumber(process.args[i]), `--{name} takes a number`)
		end
		i += 1
	end
end

local KINDS = { "dagger", "nova", "mace", "dagger", "atrax", "dagger", "fortress", "nova" }
local PARTS = { "physics", "async", "teams", "units", "effects", "bullets" }
local COUNT, SNAPSHOT = options.count, 12
if COUNT > 120 then
	-- stylua: ignore
	KINDS = {
		"mace", "nova", "mace", "atrax", "mace", "dagger", "nova", "mace", "fortress", "mace", "nova", "dagger", "mace", "atrax", "mace", "nova",
		"fortress",
	}
end

type Side = { name: string, times: { [string]: { number } }, frame: (timed: boolean) -> (), seen: () -> string }

-- Where the ith walks up from. All stay on the map, which is 720 wide: a unit off it takes the long way (UnitSteps' live).
local function placeOf(i: number): (number, number)
	if COUNT > 120 then
		return 340 + i % 40 * 9, 30 + i // 40 * (400 / COUNT) * 26
	end
	return 500 + i % 40 * 5 + i // 41 * 40, 120 + i * 3
end

local pulse: () -> number = loader.new("none")("bench/pulse")

local function side(name: string, at: string, profiler: Profiler.Profiler?): Side
	local load = loader.new("none", function(file: string, module: any)
		if profiler ~= nil and string.sub(file, 1, 4) == "src/" then
			profiler:watch(file, module)
		end
	end)
	local function own(path: string): any
		return load(at .. path)
	end
	local busyworld = own("tests/roblox/busyworld")
	local Groups, Time, Vars = own("src/core/gen/Groups"), own("src/core/arc/util/Time"), own("src/core/Vars")
	local EntityIO, FarUnits = own("src/core/entities/EntityIO"), own("src/view/FarUnits")
	local Turrets = own("src/view/Turrets")
	-- A checkout may not have it yet.
	local Shots = if fs.isFile(at .. "src/view/Shots.luau") then own("src/view/Shots") else nil
	local crux = own("src/core/game/Team").crux
	busyworld.new(0, 911, 416)
	own("src/api").settleClasses()
	busyworld.look(if COUNT > 120 then 500 else 620, if COUNT > 120 then 250 else 330, if COUNT > 120 then 1.8 else 3)
	local units: { any } = {}
	for i = 1, COUNT do
		local x, y = placeOf(i)
		local unit = Vars.content:unit(KINDS[i % #KINDS + 1]):spawn(crux, x, y)
		unit:updateLastPosition()
		unit.health = 1e6
		units[i] = unit
	end
	-- And one of the player's, over whom they walk.
	local mine = Vars.content:unit("alpha"):spawn(own("src/core/game/Team").sharded, 480, 200)
	function mine.isLocal(): boolean
		return true
	end
	function mine.update() end
	function Vars.net.client(): boolean
		return true
	end
	-- Nobody points at any of them, or has selected one.
	local input = own("src/core/arc/Core").input
	function input.mouseWorldX(): number
		return -100
	end
	input.mouseWorldY = input.mouseWorldX
	Vars.control.input.selectedUnits = { size = 0 }
	local clock, frames, shoots = 60000, 0, options.shoot ~= 0
	function EntityIO.millis(): number
		return math.floor(clock * 1000 / 60)
	end

	-- A server's word: they walk up and down.
	local function tell(unit: any, i: number)
		-- As NetClient does. A checkout may not have it yet.
		if FarUnits.catch ~= nil then
			FarUnits.catch(unit)
		end
		local x, y = placeOf(i)
		y += math.abs((frames * options.length * 0.4 + i) % 200 - 100)
		local before = { unit.x, unit.y, unit.rotation }
		local went = if y > unit.y then 90 else 270
		unit.x, unit.y, unit.rotation = x, y, if shoots then 180 else went
		local values, place = {}, 0
		unit:writeSyncManual({
			put = function(_: any, value: number)
				table.insert(values, value)
			end,
		})
		unit.x, unit.y, unit.rotation = before[1], before[2], before[3]
		unit:readSyncManual({
			get = function(): number
				place += 1
				return values[place]
			end,
		})
		unit.vel:trns(went, 0.4)
		if shoots then
			unit:aim(480, y)
			unit:controlWeapons(true, true)
		end
		if frames <= SNAPSHOT then
			unit:snapSync()
		end
	end

	-- As roblox/client/Turns has them: what waits as the world is drawn, and what goes once with each picture.
	local function turn(): (boolean, boolean?)
		local every = options.pictures
		if every == 2 then
			return frames % 2 == 1, nil
		end
		local since = frames % every
		return since == 0 or since == every - 1 or since % 2 == 0, since ~= every - 1
	end
	local own_: { [string]: () -> () } = {
		physics = function()
			Groups.bullet:updatePhysics()
			Groups.unit:updatePhysics()
		end,
		async = function()
			Vars.unitPhysics:begin()
		end,
		teams = function()
			if frames % 2 == 0 then
				Vars.state.teams:updateTeamStats()
			end
		end,
		units = function()
			FarUnits.update(turn())
		end,
		effects = function()
			if Shots ~= nil then
				Shots.updateEffects(frames % 2 == 0)
				Shots.updateAll(frames % 2 == 0)
			else
				Groups.effect:update()
				Groups.all:update()
			end
		end,
		bullets = function()
			if Shots ~= nil then
				Shots.updateBullets(frames % 2 == 0)
			else
				Groups.bullet:update()
				Groups.bullet:collide()
			end
		end,
	}
	local times: { [string]: { number } } = {}
	for _, part in PARTS do
		times[part] = {}
	end
	return {
		name = name,
		times = times,
		frame = function(timed: boolean)
			frames += 1
			clock += options.length
			Time.delta = options.length
			Time.update()
			Vars.state.updateId += 1
			Vars.state.tick += options.length
			for i, unit in units do
				if (frames * options.length + i) % SNAPSHOT < options.length then
					tell(unit, i)
				end
			end
			for _, part in PARTS do
				if part == "bullets" and shoots then
					Turrets.update(frames % 2 == 0)
				end
				local began = os.clock()
				own_[part]()
				if timed then
					table.insert(times[part], (os.clock() - began) * 1000)
				end
			end
		end,
		seen = function(): string
			local x, walked = 0, 0
			for _, unit in units do
				x += unit.x * 3 + unit.y
				walked += unit.walkTime or 0
			end
			return `{Groups.unit:size()} units, {Groups.bullet:size()} bullets, {Groups.draw:size()} drawn, at {x}, walked {walked}`
		end,
	}
end

local profiler = if options.rows > 0 then Profiler.new() else nil
local sides: { Side } = {}
if folder ~= nil and options.swap ~= 0 then
	table.insert(sides, side("now", ""))
	table.insert(sides, side("before", `{folder}/`))
elseif folder ~= nil then
	assert(fs.isDir(`{folder}/src/core`), "units takes the folder of another checkout, inside of this one")
	table.insert(sides, side("before", `{folder}/`))
	table.insert(sides, side("now", ""))
else
	table.insert(sides, side("now", "", profiler))
end
for _ = 1, 60 do
	for _, one in sides do
		one.frame(false)
	end
end
if profiler ~= nil then
	profiler:start()
end
local pulses = {}
for i = 1, options.frames do
	for j = 1, #sides do
		sides[(i + j) % #sides + 1].frame(true)
	end
	table.insert(pulses, pulse())
end
if profiler ~= nil then
	profiler:stop()
	for _, by in { "own", "total" } do
		print(`by {by}, us a frame: own, total, calls`)
		for _, line in profiler:top(by :: any, options.rows) do
			local n = options.frames
			print(
				string.format(
					"%8.1f %8.1f %8.1f  %s",
					line.own / n * 1e6,
					line.total / n * 1e6,
					line.calls / n,
					line.name
				)
			)
		end
	end
end

local middle = stats.percentile(pulses, 0.5)
print(string.format("us a frame (a pulse is %.0f)   %s", middle * 1000, table.concat(PARTS, "  ")))
local means: { [string]: { [string]: number } } = {}
table.sort(sides, function(a: Side, _b: Side): boolean
	return a.name == "before"
end)
for _, one in sides do
	local all, line = 0, {}
	means[one.name] = {}
	for _, part in PARTS do
		-- The frames from one picture to the next are one. The tenth of the frames that took longest are the machine's.
		local times, sorted = one.times[part], {}
		for i = options.pictures, #times, options.pictures do
			local sum = 0
			for j = i - options.pictures + 1, i do
				sum += times[j]
			end
			table.insert(sorted, sum / options.pictures)
		end
		table.sort(sorted)
		local sum, count = 0, math.ceil(#sorted * 0.9)
		for i = 1, count do
			sum += sorted[i]
		end
		means[one.name][part] = sum / count
		all += sum / count
		table.insert(line, string.format("%7.0f", sum / count * 1000))
	end
	means[one.name].all = all
	print(string.format("%-6s all %7.0f  %s", one.name, all * 1000, table.concat(line, " ")))
	print(`       {one.seen()}`)
end
if means.before ~= nil then
	local line = {}
	for _, part in PARTS do
		table.insert(line, string.format("%.2f", means.now[part] / means.before[part]))
	end
	print(
		string.format(
			"now takes %.3f of the time, by part %s",
			means.now.all / means.before.all,
			table.concat(line, " ")
		)
	)
end
