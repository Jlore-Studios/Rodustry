--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/play's client for the counts of the states (init.luau starts it): each function of the game's counts its calls, Roblox's objects are the
-- light stand-ins of tools/frame, and the client's clock stands, so that what it spreads over frames doesn't go by the machine.
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any

local checkout = require("../frame/checkout")
local counter = require("./counter")
local Profiler = require("../../bench/Profiler")
local side = require("../frame/side")
local standins = require("../frame/standins")

local profiler: any = Profiler.new()
profiler.wrap = counter.wrap
-- It has no clock whose cost it would have to find out.
profiler.within = 1

local heard = table.clone(net)
function heard.request(what: any): any
	local answer = net.request(what)
	if string.match(what.url, "%d/$") ~= nil then
		counter.bytes += #answer.body
	end
	return answer
end

local FOLDER = process.env.FOLDER or ""
local given: { [string]: any } = if FOLDER == "" then {} else checkout(FOLDER, process.args)
given["@lune/net"], given["../../tools/states/counter"] = heard, counter
given["../../tools/frame/standins"] = standins
local client = side("none", FOLDER, given, function(file: string, module: any)
	profiler:watch(file, module)
end, standins.tell, true)

-- The planets are meshes (roblox/client/render/Scene). These hold nothing, and are counted. A Vector3's methods can't be given to Luau's own vector.
local pixels = client.load("tests/roblox/pixels")
local service = pixels.service
function pixels.service(): any
	local assets = service()
	function assets.CreateEditableMesh(): any
		return standins.mesh()
	end
	assets.CreateEditableMeshAsync = assets.CreateEditableMesh
	function assets.CreateMeshPartAsync(): any
		return standins.Instance.new("MeshPart")
	end
	return assets
end
local host = client.load("tests/roblox/host")
local run = host.run
function host.run(path: string, source: string, environment: { [string]: any }): any
	return run(path, (string.gsub(source, "([%w_%.]+):Cross%(", "vector.cross(%1, ")), environment)
end

counter.told = standins.told
standins.hears = counter.hears
client.meter.told = standins.told
client.meter.shown = counter.shown
client.meter.frame = counter.frame
-- A module that keeps another's function gets the counted one, once all are there: the script's first line has it done again.
counter.settle = function()
	profiler:start()
end
counter.settle()
counter.begin()
client.start()
