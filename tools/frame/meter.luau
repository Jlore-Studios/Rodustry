--!strict
-- Rodustry: original file (GPL-3.0).
-- What tools/frame/client measures of the client's frames: tools/play/client hands it each frame, and a script asks it with
-- `measure(name, frames)`.
--
-- By stage, a clock is around few functions, each called some times a frame, so what it costs can't be seen. By function
-- (BY=function), one is around every function there is, and each time is without what that costs, as well as that can be told
-- (bench/Profiler): it says where to look, and the stages say whether something is faster.
local process = require("@lune/process") :: any

local Profiler = require("../../bench/Profiler")

local meter = {}

-- What a frame is made of, by the names that the profiler gives functions, in the order they are printed.
meter.STAGES = {
	"HostApplication.frame",
	"Logic.update",
	"NetClient.update",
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
-- The profiler, and what Roblox was told, if tools/frame/client is what loaded this.
meter.profiler = nil :: Profiler.Profiler?
meter.told = nil :: { [string]: number }?

-- Of what a SpriteFrame showed, in all the frames: the draw list's commands, and the sprites that showed them.
type Drawn = { commands: number, sprites: number }
type Frames = { times: { number }, yards: { number }, drawn: { Drawn }, of: { [any]: Drawn } }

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
local function yardstick(): number
	local began = os.clock()
	for i = 1, 8000 do
		if yard:step(i) > yard.last then
			yard.at = 0
		end
	end
	return os.clock() - began
end
-- Studio's 32.5 ms of script a frame (docs/lanes/speed.md) over what the fight took in yardsticks when that was measured.
local STUDIO = 32.5 / 35.2

-- tools/frame/client: a SpriteFrame has shown a list. The world's comes before the interface's in a frame.
function meter.shown(frame: any, list: any)
	if listening == nil then
		return
	end
	local drawn = listening.of[frame]
	if drawn == nil then
		drawn = { commands = 0, sprites = 0 }
		listening.of[frame] = drawn
		table.insert(listening.drawn, drawn)
	end
	drawn.commands += list.count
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

-- tools/play/client: what a frame took, in seconds.
function meter.frame(seconds: number)
	if listening ~= nil then
		table.insert(listening.times, seconds)
		table.insert(listening.yards, yardstick())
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
	local frames: Frames = { times = {}, yards = {}, drawn = {}, of = {} }
	if told ~= nil then
		table.clear(told)
	end
	if profiler ~= nil then
		profiler:start()
	end
	listening = frames
	play(count)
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
	print(
		string.format(
			"  %.2f yardsticks of %.3f ms, about %.1f ms in Studio",
			times[middle] / yards[middle],
			yards[middle] * 1000,
			times[middle] / yards[middle] * STUDIO
		)
	)
	for i, drawn in frames.drawn do
		print(
			string.format(
				"  %s: %d commands on %d sprites",
				if i == 1 then "the world" else "the interface",
				drawn.commands // count,
				drawn.sprites // count
			)
		)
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
		for i = 1, math.min(24, #names) do
			print(string.format("  %8.1f  %s", told[names[i]] / count, names[i]))
		end
	end
end

return meter
