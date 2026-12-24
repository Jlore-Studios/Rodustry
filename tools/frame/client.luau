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
-- spikes(name, run) prints what the longest frames did (spikes.luau).
local process = require("@lune/process") :: any

local checkout = require("./checkout")
local clock = require("./clock")
local loader = require("../../bench/loader")
local Profiler = require("../../bench/Profiler")
local side = require("./side")
local recorder = require("./recorder")
local spikes = require("./spikes")
local standins = require("./standins")

local FOLDER = process.env.FOLDER or ""
local KIND = (process.env.KIND or "none") :: loader.Kind

local profiler = Profiler.new(if process.env.BY == "memory" then "memory" else "time", clock.now)
local stages: { [string]: boolean }? = nil

local client = side(
	KIND,
	FOLDER,
	if FOLDER == "" then nil else checkout(FOLDER, process.args),
	function(file: string, module: any)
		profiler:watch(file, module, stages)
	end,
	standins.tell
)
local meter = client.meter
meter.profiler, meter.told, meter.census = profiler, standins.told, standins.census
if recorder.path ~= nil then
	meter.recorder = recorder
end
if spikes.on then
	spikes.told = standins.told
	if spikes.byFunction then
		spikes.profiler = profiler
	end
elseif not (meter.byFunction or meter.memory) then
	stages = {}
	for _, name in meter.STAGES do
		(stages :: any)[name] = true
	end
end
if spikes.on and not spikes.byFunction then
	stages = {}
end
client.start()
