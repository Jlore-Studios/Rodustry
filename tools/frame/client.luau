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
-- measure(name, frames) in a script prints what they took: meter.luau says how, by BY=stage, kind, function or memory.
local process = require("@lune/process") :: any

local loader = require("../../bench/loader")
local Profiler = require("../../bench/Profiler")
local images = require("../play/images")
local standins = require("./standins")

local KIND = (process.env.KIND or "none") :: loader.Kind

local profiler = Profiler.new(if process.env.BY == "memory" then "memory" else "time")
local stages: { [string]: boolean }? = nil

local function watch(file: string, module: any)
	profiler:watch(file, module, stages)
end

local load = loader.new(KIND, function(file: string, module: any)
	if string.sub(file, 1, 4) == "src/" then
		watch(file, module)
	elseif file == "tools/play/images.luau" then
		-- Packing the sprites isn't what is measured, and takes half a minute without native code.
		module.get = images.get
	end
end)
local meter = load("tools/frame/meter")
meter.profiler, meter.told, meter.census = profiler, standins.told, standins.census
if not (meter.byFunction or meter.memory) then
	stages = {}
	for _, name in meter.STAGES do
		(stages :: any)[name] = true
	end
end

local LIGHT = { "CFrame", "Color3", "Enum", "Instance", "UDim2", "Vector2", "Vector3" }
local host = load("tests/roblox/host")
local new = host.new
function host.new(): any
	local world = new()
	world.services.Lighting = standins.Instance.new("Lighting")
	world.services.SoundService = standins.Instance.new("SoundService")
	return world
end
function host.run(path: string, source: string, environment: { [string]: any }): any
	local own = environment.Instance
	for _, name in LIGHT do
		environment[name] = (standins :: any)[name]
	end
	-- What the specs' own objects stand in for, a TextBox and its kind, stays theirs.
	environment.Instance = {
		new = function(class: string): any
			return if class == "TextBox" or class == "TextButton" then own.new(class) else standins.Instance.new(class)
		end,
	}
	local moving = environment.workspace.BulkMoveTo
	if moving ~= nil and environment.workspace.light == nil then
		environment.workspace.light = true
		environment.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any }, _mode: any)
			standins.tell("parts moved", #parts)
			if process.env.CENSUS ~= nil then
				-- The census asks where they are.
				for i, part in parts do
					part.CFrame = frames[i]
				end
			end
		end
	end
	local names, values = {}, {}
	for name in environment do
		table.insert(names, name)
	end
	table.sort(names)
	for i, name in names do
		values[i] = environment[name]
	end
	local native = KIND == "native" or (KIND == "server" and string.find(source, "%-%-!native%s") ~= nil)
	local module = loader.run(`{path}.luau`, source, native, names, values)
	watch(`{path}.luau`, module)
	if path == "roblox/client/render/SpriteFrame" then
		local show = module.show
		function module.show(self: any, list: any, ...: any)
			show(self, list, ...)
			meter.shown(self, list)
		end
	end
	return module
end

load("tools/play/client")
