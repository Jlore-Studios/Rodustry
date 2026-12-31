--!strict
-- Rodustry: original file (GPL-3.0).
-- What a change saves a server with a large base: this checkout and another one, in one process, tick by tick in turn.
--
--   lune run tools/bases/pair build/before [--length 4] [--settle 70] [--pairs 40] [--swap 1] [--client 1] [--fight 100] [--factory 14] [--uneven 0.1] [--x 520 --y 54] [--from build/late.campaign]
--
-- `build/before` is another checkout, inside of this one: `git archive <commit> src tests tools bench data | tar x -C build/before`,
-- with a link to upstream/. Both land in sector 27 (tools/bases), take the same ticks, and have to have the same hash after them. After
-- `settle` updates each update is timed, once here and once there, and who comes first alternates. A machine's moods last longer than an
-- update, so both have the same: the middle one of the ratios is within some 1% from run to run, where two runs of tools/bases are
-- 10% apart. The one that lands second takes 1% longer than the same code landed first: that is this checkout, or with `--swap 1` the
-- other. Everything is interpreted, as in Studio.
--
-- With `--from <file>` both go on with a campaign that `tools/bases/long --keep` wrote.
--
-- With `--client 1` the updates that are timed are a client's, whose view is at its core, or at the tile x, y: of the buildings (src/view/Turrets.luau) and
-- of the power graphs. It hears nothing of a server, and each side goes its own way, so the hashes may differ.
--
-- With `--fight 100` so many units fight in it (scene.luau) from the end of `settle` on, and the first second of that isn't timed. Turrets
-- that were placed together look for a target in the same update, so look at the long ones too, which are printed.
--
-- With `--factory 14` both land in Ground Zero, with a player's base of so many rows (factory.luau). With `--uneven 0.1` a client's frames are up to a
-- tenth longer or shorter, as those of a screen are.
local factory = require("./factory")
local fs = require("@lune/fs")
local process = require("@lune/process")
local loader = require("../../bench/loader")
local scene = require("./scene")
local start = require("./start")
local stats = require("../../bench/stats")

local folder: string? = nil
local from: string? = nil
local options: { [string]: number } =
	{ length = 4, settle = 70, pairs = 40, swap = 0, client = 0, fight = 0, factory = 0, uneven = 0, x = 0, y = 0 }
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil then
			folder = process.args[i]
		elseif name == "from" then
			i += 1
			from = process.args[i]
		else
			i += 1
			assert(options[name], `no option --{name}`)
			options[name] = assert(tonumber(process.args[i]), `--{name} takes a number`)
		end
		i += 1
	end
end
if folder == nil or not fs.isDir(`{folder}/src/core`) then
	print("pair takes the folder of another checkout, inside of this one")
	process.exit(2)
end

type Side = {
	name: string,
	world: any,
	times: { number },
	resting: () -> { [string]: number },
	frame: () -> (),
	fight: () -> (),
	landed: boolean,
}
local pulse: () -> number = loader.new("none")("bench/pulse")

local function land(name: string, at: string, play: (Side) -> ())
	local load = loader.new("none")
	local function own(path: string): any
		return load(at .. path)
	end
	local host = own("tests/hostcampaign")
	host.closing(function()
		local world = start(own, host, if options.factory > 0 then "groundZero" else "serpulo-27", from)
		if options.factory > 0 then
			factory(own, options.factory)
		end
		local Groups = own("src/core/gen/Groups")
		-- How many rest, by kind.
		local function resting(): { [string]: number }
			local idle, by = Groups.build.idle, {}
			for place, build in Groups.build.array.items do
				if idle ~= nil and idle.untils[place] > idle.clock then
					by[build.block.name] = (by[build.block.name] or 0) + 1
				end
			end
			return by
		end
		local Core, Time, Vars = own("src/core/arc/Core"), own("src/core/arc/util/Time"), own("src/core/Vars")
		local Turrets = own("src/view/Turrets")
		-- one from before they took turns has none
		local graphs = if fs.isFile(`{at}src/view/PowerGraphs.luau`) then own("src/view/PowerGraphs") else nil
		local camera, net, drawn, frames = Core.camera, Vars.net, false, 0
		-- What a client's frame does with the buildings. Every other one draws the world.
		local function frame()
			if Core.camera == camera then
				Core.camera = own("src/core/arc/graphics/Camera").new()
				Core.camera:resize(480, 270)
				if options.x > 0 then
					Core.camera.position:set(options.x * 8, options.y * 8)
				else
					Core.camera.position:set(Vars.state.rules.defaultTeam:core())
				end
				net.client = function(): boolean
					return true
				end
				-- as roblox/client/Breaks has it, whose frames are cut in slices
				local till = math.huge
				own("src/core/arc/util/Threads").setSlice(function()
					if os.clock() >= till then
						coroutine.yield()
					end
				end)
				-- the world has just come, and nobody rests yet
				own("src/core/entities/Idle").wakeAll()
			end
			drawn = not drawn
			frames += 1
			Time.delta = options.length * (1 + options.uneven * math.sin(frames * 2.4))
			Time.update()
			Vars.state.updateId += 1
			if graphs ~= nil then
				graphs.update()
			else
				Groups.powerGraph:update()
			end
			Turrets.update(not drawn, true)
		end
		play({
			name = name,
			world = world,
			times = {},
			resting = resting,
			frame = frame,
			fight = function()
				scene(own, options.fight)
			end,
			landed = false,
		})
		Core.camera, net.client = camera, nil
	end)()
end

local length, client = options.length, options.client ~= 0

local function step(side: Side, timed: boolean)
	local began = os.clock()
	if side.landed then
		side.frame()
	else
		side.world:step(length, length)
	end
	if timed then
		table.insert(side.times, (os.clock() - began) * 1000)
	end
end

local function both(play: (Side, Side) -> ())
	local other = `{folder}/`
	if options.swap ~= 0 then
		land("now", "", function(now)
			land("before", other, function(before)
				play(before, now)
			end)
		end)
	else
		land("before", other, function(before)
			land("now", "", function(now)
				play(before, now)
			end)
		end)
	end
end

both(function(before, now)
	for _ = 1, options.settle do
		step(before, false)
		step(now, false)
	end
	if options.fight > 0 then
		before.fight()
		now.fight()
		for _ = 1, 60 // length do
			step(before, false)
			step(now, false)
		end
	end
	if client then
		-- until most have come to rest
		before.landed, now.landed = true, true
		for _ = 1, 160 // length do
			step(before, false)
			step(now, false)
		end
	end
	local pulses = {}
	for i = 1, options.pairs do
		step(if i % 2 == 0 then before else now, true)
		step(if i % 2 == 0 then now else before, true)
		table.insert(pulses, pulse())
	end
	local ratios = {}
	for i, took in now.times do
		table.insert(ratios, took / before.times[i])
	end
	for _, side in { before, now } do
		print(
			string.format(
				"%-6s the middle update %.1f ms, %.1f pulses, all %.0f ms: %s",
				side.name,
				stats.percentile(side.times, 0.5),
				stats.percentile(side.times, 0.5) / stats.percentile(pulses, 0.5),
				stats.mean(side.times) * #side.times,
				side.world:hash()
			)
		)
	end
	print(string.format("now takes %.3f of the time", stats.percentile(ratios, 0.5)))
	local function of(measure: ({ number }) -> number): number
		return measure(now.times) / measure(before.times)
	end
	print(
		string.format(
			"%.3f of the mean, %.3f of the tick that 95 in 100 are within, %.3f of the longest",
			of(stats.mean),
			of(function(times)
				return stats.percentile(times, 0.95)
			end),
			of(function(times)
				return stats.percentile(times, 1)
			end)
		)
	)
	local was, is, kinds = before.resting(), now.resting(), {}
	for _, by in { was, is } do
		for kind in by do
			if (was[kind] or 0) ~= (is[kind] or 0) and table.find(kinds, kind) == nil then
				table.insert(kinds, kind)
			end
		end
	end
	table.sort(kinds)
	for _, kind in kinds do
		print(`  {kind}: {was[kind] or 0} rested, now {is[kind] or 0}`)
	end
	if not client and before.world:hash() ~= now.world:hash() then
		print("ANOTHER WORLD")
		process.exit(1)
	end
end)
