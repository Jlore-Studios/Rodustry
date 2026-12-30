--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/play's client as a player's computer runs it, to measure its frames: FRAME=1 sh tools/play/run.sh <script>.
--
-- `lune run` compiles all code to native, and Roblox does so on servers and on Android only. On a PC, a Mac, an iPhone and a
-- console every module is interpreted. So this loads the client's with the bench's loader, interpreted. KIND=server is a phone
-- with Android: native where a file says --!native.
--
-- Roblox's own objects are light stand-ins (standins.luau), which count what they are told, so no picture is taken. Their time
-- is in the frame's, and isn't Roblox's: what a part costs there is what docs/lanes/speed.md says of Studio.
--
-- FOLDER=build/before/ plays the client of another checkout, inside of this one (tools/before.sh), on this one's server.
--
-- measure(name, frames) in a script prints what they took: meter.luau says how, by BY=stage, kind, function or memory. With SPIKES=1,
-- spikes(name, run) prints what the longest frames did (spikes.luau). CALLS=1 counts the calls of Roblox's methods by line (calls.luau).
local process = require("@lune/process") :: any

local checkout = require("./checkout")
local clock = require("./clock")
local loader = require("../../bench/loader")
local meshes = require("./meshes")
local Profiler = require("../../bench/Profiler")
local roundings = require("../rounding/count")
local side = require("./side")
local recorder = require("./recorder")
local STAGES = require("./stages")
local spikes = require("./spikes")
local standins = require("./standins")

local FOLDER = process.env.FOLDER or ""
local KIND = (process.env.KIND or "none") :: loader.Kind

local budget: any = nil
local profiler = Profiler.new(
	if process.env.BY == "memory" then "memory" else "time",
	if process.env.BUDGET ~= nil
		then function(): number
			return budget.now()
		end
		else clock.now
)
-- All functions have a clock, or only the stages: those of a frame's that draws are called thousands of times.
local stages: { [string]: boolean }? = nil
if spikes.on then
	stages = if spikes.byFunction then nil else {}
elseif process.env.BY ~= "function" and process.env.BY ~= "memory" then
	stages = {}
	for _, name in STAGES do
		(stages :: any)[name] = true
	end
end

-- BY=roundings counts what is rounded to a 32-bit float (tools/rounding), and says nothing of the time.
if process.env.BY == "roundings" then
	roundings.install()
end

local client = side(
	KIND,
	FOLDER,
	if FOLDER == "" then nil else checkout(FOLDER, process.args),
	function(file: string, module: any)
		profiler:watch(file, module, stages)
		if budget ~= nil then
			budget.watch(file, module)
		end
	end,
	standins.tell
)
meshes(client, true)
local meter = client.meter
budget = if process.env.BUDGET ~= nil then client.load("tools/frame/budget") else nil
if budget ~= nil then
	budget.profiler, budget.told = profiler, standins.told
end
meter.profiler, meter.told, meter.census = profiler, standins.told, standins.census
meter.guis = standins.guis
if recorder.path ~= nil then
	meter.recorder = recorder
end
if spikes.on then
	spikes.told = standins.told
	if spikes.byFunction then
		spikes.profiler = profiler
	end
end
if process.env.BY == "roundings" then
	meter.profiler = roundings.asProfiler(meter) :: any
end
client.start()
