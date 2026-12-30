--!strict
-- Rodustry: original file (GPL-3.0).
-- States beside a client that runs under Lune (tests/roblox/host, tools/play), where there is no Studio: what it does there is what it
-- does in Roblox, but for the numbers of Roblox's own.
local fs = require("@lune/fs")
local serde = require("@lune/serde") :: any

local host = require("../../tests/roblox/host")
local Results = require("./Results")

local function beside(world: any): any
	local PATH = "tools/states/States.luau"
	world.services.Stats = world.services.Stats or { RenderCPUFrameTime = 0.004, SceneDrawcallCount = 100 }
	return host.run(PATH, fs.readFile(PATH), {
		game = world.game,
		os = world.os,
		task = world.task,
		require = function(what: any): any
			return if type(what) == "string" then Results else world.load(what.path)
		end,
	})
end

local function encode(value: any): string
	return serde.encode("json", value)
end

-- What the server of tools/play is told, which runs a text: sets a scene (Scenes.luau).
local function scene(name: string): string
	local source = fs.readFile("tools/states/Scenes.luau")
	return `kept.scenes = kept.scenes or (function(...) {source}\nend)()(module) return kept.scenes.{name}()`
end

return { beside = beside, encode = encode, scene = scene }
