--!strict
-- Rodustry: original file (GPL-3.0).
-- What tools/frame/client measures of the client's frames: tools/play/client hands it each frame, and a script asks it with
-- `measure(name, frames)`.
--
-- By stage, a clock is around few functions, each called some times a frame, so what it costs can't be seen. By function
-- (BY=function), one is around every function there is, and each time is without what that costs, as well as that can be told
-- (bench/Profiler): it says where to look, and the stages say whether something is faster.
local process = require("@lune/process") :: any

local Groups = require("../../src/core/gen/Groups") :: any
local changes = require("./changes")
local sparks = require("./sparks")
local kinds = require("../bases/kinds")
local Profiler = require("../../bench/Profiler")
local still = require("../garbage/still")

local clock = require("./clock")

local meter = {}

-- What a frame is made of, by the names that the profiler gives functions, in the order they are printed.
meter.STAGES = {
	"HostApplication.frame",
	"Logic.update",
	"Logic.updateEntities",
	"EntityCollisions.updatePhysics",
	"Turns.updateBullets",
	"Turns.updateEffects",
	"Turns.updateAll",
	"Turns.updateUnits",
	"Turns.updateBuildings",
	"Turns.updateTeamStats",
	"AsyncCore.begin",
	"EntityGroup.update",
	"PowerGraphs.update",
	"PowerGraph.update",
	"NetClient.update",
	"NetClient.entitySnapshot",
	"Control.update",
	"Stage.game",
	"Renderer.update",
	"EntityGroup.draw",
	"BlockRenderer.drawBlocks",
	"WorldView.show",
	"Screen.frame",
	"UI.update",
	"Scene.act",
	"Scene.draw",
	"SpriteFrame.show",
	"PartBackend.move",
	"ScreenBackend.finish",
	"Images.draw",
	"Lights.finish",
}

meter.byFunction = process.env.BY == "function"
meter.memory = process.env.BY == "memory"
-- What the world's draw list is made of (changes.luau), which takes far longer than a frame: the times mean nothing then.
meter.changes = process.env.CHANGES == "1"
-- What effects and bullets are in it, and what shows them (sparks.luau). The same goes for the times.
meter.sparks = process.env.SPARKS == "1"
-- The profiler, and what Roblox was told, if tools/frame/client is what loaded this.
meter.profiler = nil :: Profiler.Profiler?
meter.told = nil :: { [string]: number }?
-- What writes it all down (recorder.luau), if RECORD says where.
meter.recorder = nil :: any
-- Which objects there are, with CENSUS=1 (standins.census), for tools/memory.
meter.census = nil :: (() -> { any })?

-- Of what a SpriteFrame showed, in all the frames: the draw list's commands, and the sprites that showed them.
type Drawn = { name: string, commands: number, sprites: number }
type Frames = { times: { number }, yards: { number }, made: { number }, drawn: { Drawn }, of: { [string]: Drawn } }

local listening: Frames? = nil

-- The same work after each frame, of a frame's kind (fields, calls, arithmetic): how fast the machine is just then. A
-- container's speed changes by a third from one minute to the next, and a frame's time over this one's doesn't. It makes no
-- tables, or it would pay for the garbage of the frame before it.
local yard = { at = 0, sum = 0, last = 0 }
function yard.step(self: any, by: number): number
	self.at += 1
	self.sum = (self.sum + by * 0.5) % 1024
	self.last = by
	return self.sum
end
function meter.yardstick(): number
	local began = os.clock()
	for i = 1, 8000 do
		if yard:step(i) > yard.last then
			yard.at = 0
		end
	end
	return os.clock() - began
end

-- The screen's pixels to a unit of the world, of what is shown now.
meter.pixels = 1

-- tools/frame/client: a SpriteFrame has shown a list, the world's or the interface's, which has no light.
function meter.shown(frame: any, list: any)
	if listening == nil then
		return
	end
	-- The interface has one for each of its panes.
	local name = if frame.options.lights ~= nil then "the world" else "the interface"
	local drawn = listening.of[name]
	if drawn == nil then
		drawn = { name = name, commands = 0, sprites = 0 }
		listening.of[name] = drawn
		table.insert(listening.drawn, drawn)
	end
	drawn.commands += list.count
	if meter.changes and frame.options.lights ~= nil then
		changes.see(frame, list)
	end
	if meter.sparks and frame.options.lights ~= nil then
		sparks.see(frame, list, meter.pixels)
	end
	local function count(one: any)
		for _, pool in one.order do
			drawn.sprites += pool.used
		end
	end
	count(frame)
	for _, kept in frame.kept do
		if not kept.hidden then
			count(kept.frame)
		end
	end
end

-- tools/play/client: counts what is written into an image that was made as the game runs, since Roblox has to load an image
-- anew that was written into. Each size of image has a row of its own.
function meter.watch(image: any, size: any)
	local told = meter.told
	if told == nil then
		return
	end
	for _, name in { "WritePixelsBuffer", "ReadPixelsBuffer", "DrawRectangle", "DrawImageTransformed", "DrawTriangle" } do
		local write = image[name]
		local key = `EditableImage:{name}, {size.X} by {size.Y}`
		image[name] = function(...): any
			told[key] = (told[key] or 0) + 1
			return clock.outside(write, ...)
		end
	end
end

-- With COLLECTOR=stopped, and always by memory, nothing is freed as frames are measured (tools/garbage). COLLECTOR=cost says too what the
-- collector takes for a MB.
meter.stopped = meter.memory or process.env.COLLECTOR ~= nil
local bytes = 0

-- tools/play/client: one of Roblox's frames begins.
function meter.begin()
	bytes = still.bytes()
end

-- tools/play/client: what a frame took, in seconds.
function meter.frame(seconds: number)
	if listening ~= nil then
		table.insert(listening.made, still.bytes() - bytes)
		table.insert(listening.times, seconds)
		table.insert(listening.yards, meter.yardstick())
		if meter.recorder ~= nil then
			meter.recorder.frame()
		end
	end
end

local function sorted(times: { number }): { number }
	local copy = table.clone(times)
	table.sort(copy)
	return copy
end

-- Plays frames, and prints what they took.
function meter.measure(name: string, count: number, play: (count: number) -> ())
	local profiler, told = meter.profiler, meter.told
	local frames: Frames = { times = {}, yards = {}, made = {}, drawn = {}, of = {} }
	if told ~= nil then
		table.clear(told)
	end
	if process.env.COLLECTOR == "cost" then
		local cost = still.cost()
		print(
			string.format(
				"%.0f MB are in use. A MB of garbage takes the collector %.2f ms, and making it %.2f. The longest piece: %.1f ms",
				cost.live,
				cost.each,
				cost.making,
				cost.longest
			)
		)
	elseif meter.stopped then
		still.stop()
	end
	if profiler ~= nil then
		profiler:start()
	end
	listening = frames
	if meter.recorder ~= nil then
		meter.recorder.begin()
	end
	local found = nil
	if process.env.BY == "kind" then
		found = kinds.measure(Groups.build, function()
			play(count)
		end)
	else
		play(count)
	end
	listening = nil
	if profiler ~= nil then
		profiler:stop()
	end
	local times, sum = sorted(frames.times), 0
	for _, seconds in times do
		sum += seconds
	end
	print(
		string.format(
			"%s: %.2f ms a frame, the middle one %.2f, 95 in 100 within %.2f, the longest %.2f",
			name,
			sum / count * 1000,
			times[math.ceil(#times / 2)] * 1000,
			times[math.ceil(#times * 0.95)] * 1000,
			times[#times] * 1000
		)
	)
	local yards, middle = sorted(frames.yards), math.ceil(#times / 2)
	if meter.stopped then
		local made, all = sorted(frames.made), 0
		for _, size in made do
			all += size / 1024
		end
		print(
			string.format(
				"  %.1f KB made a frame, the middle one %.1f, 95 in 100 within %.1f, the most %.1f",
				all / count,
				made[middle] / 1024,
				made[math.ceil(#made * 0.95)] / 1024,
				made[#made] / 1024
			)
		)
	end
	print(string.format("  %.1f yardsticks of %.3f ms", times[middle] / yards[middle], yards[middle] * 1000))
	for _, drawn in frames.drawn do
		print(
			string.format(
				"  %s: %d commands on %d sprites",
				drawn.name,
				drawn.commands // count,
				drawn.sprites // count
			)
		)
	end
	if meter.changes then
		changes.print()
	end
	if meter.sparks then
		sparks.print()
	end
	if found ~= nil then
		kinds.print(found, count, 32)
	end
	if profiler ~= nil then
		local unit = if meter.memory then 1 else 1000
		local rows = profiler.rows
		if not (meter.byFunction or meter.memory) then
			print(string.format("  %-28s %8s %8s", "with what it calls", "ms", "calls"))
			for _, stage in meter.STAGES do
				local total, calls = 0, 0
				for _, row in rows do
					if row.name == stage then
						total += row.total
						calls += row.calls
					end
				end
				if calls > 0 then
					print(string.format("  %-28s %8.2f %8.1f", stage, total / count * unit, calls / count))
				end
			end
		else
			local most = tonumber(process.env.ROWS) or 60
			for _, by in { "own", "total" } do
				print(string.format("  by %s: %6s %9s %9s", by, "own", "total", "calls"))
				for _, row in profiler:top(by :: any, most) do
					print(
						string.format(
							"  %8.3f %9.3f %9.1f  %s",
							row.own / count * unit,
							row.total / count * unit,
							row.calls / count,
							row.name
						)
					)
				end
			end
		end
	end
	if told ~= nil then
		local names = {}
		for key in told do
			table.insert(names, key)
		end
		table.sort(names, function(a, b)
			return if told[a] ~= told[b] then told[a] > told[b] else a < b
		end)
		print("  what Roblox was told, a frame:")
		for i = 1, math.min(tonumber(process.env.ROWS) or 24, #names) do
			print(string.format("  %8.1f  %s", told[names[i]] / count, names[i]))
		end
	end
end

return meter
