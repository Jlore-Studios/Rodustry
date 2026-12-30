--!strict
-- Rodustry: original file (GPL-3.0).
-- What it costs a client to count its frames (roblox/client/FrameReport, Server.start's frameReport), interpreted, as Roblox runs it:
--
--   lune run tools/frame/report
--
-- A game's interface of 16 parts, and a world with as many units as each row says, half of them on the screen. A round is 2,000 frames
-- by turns with 2,000 empty ones, and there are 25. The memory is what 20,000 frames add to it: Luau collects nothing while nothing is made.
-- Roblox's two numbers of Stats are fields here: there each read is a call into the engine.
local loader = require("../../bench/loader")

local ROUNDS, FRAMES = 25, 2000

local function signal(): any
	return { Connect = function() end }
end

local attributes: { [string]: any } = { Seconds = 1e9, Shows = false }
local remote = {
	GetAttribute = function(_self: any, name: string): any
		return attributes[name]
	end,
	FireServer = function() end,
}
local services: { [string]: any } = {
	GuiService = {},
	Players = { LocalPlayer = {
		GetAttribute = function(): any
			return nil
		end,
	} },
	UserInputService = { WindowFocusReleased = signal(), WindowFocused = signal(), InputBegan = signal() },
	Stats = { RenderCPUFrameTime = 0.005, RenderGPUFrameTime = 0.004 },
}

local load = loader.new("none")
local function node(path: string): any
	return {
		path = path,
		WaitForChild = function(_self: any, name: string): any
			return node(`{path}/{name}`)
		end,
	}
end
services.ReplicatedStorage = {
	WaitForChild = function(_self: any, _name: string): any
		return node("src")
	end,
	FindFirstChild = function(): any
		return remote
	end,
}
local fs = require("@lune/fs")
local file = "roblox/client/FrameReport.luau"
local FrameReport = loader.run(file, fs.readFile(file), false, { "game", "require" }, {
	{
		GetService = function(_self: any, name: string): any
			return services[name]
		end,
	},
	function(what: any): any
		return load(what.path)
	end,
})

local Vars, Core, Groups, Team =
	load("src/core/Vars"), load("src/core/arc/Core"), load("src/core/gen/Groups"), load("src/core/game/Team")
local children = {}
for i = 1, 16 do
	children[i] = setmetatable({ visibleField = true }, { __index = { a = i } })
end
Core.scene = { root = { children = { size = #children, items = children } } }
Core.camera = { position = { x = 0, y = 0 }, width = 800, height = 400 }
Vars.clientLoaded = true
Vars.player = { team = Team.sharded }
Vars.ui = {
	loadfrag = {
		shown = function(): boolean
			return false
		end,
	},
	minimapfrag = { shownField = false },
}
Vars.state = {
	isMenu = function(): boolean
		return false
	end,
}
Vars.renderer = { blocks = { tileview = { size = 200 }, tileExtraCachedView = { size = 300 } } }

for _, count in { 0, 60, 400, 800 } do
	local units = {}
	for i = 1, count do
		units[i] = { x = if i % 2 == 0 then 0 else 5000, y = 0, team = if i % 4 == 0 then Team.crux else Team.sharded }
	end
	Groups.unit = { array = { size = count, items = units } }
	local app: any = { step = function() end }
	local plain = { step = app.step }
	FrameReport.follow(app, false)
	local function run(of: any, frames: number): number
		local began = os.clock()
		for _ = 1, frames do
			of:step(0.016, true)
		end
		return (os.clock() - began) / frames * 1e6
	end
	run(app, FRAMES)
	local took: { number } = {}
	for round = 1, ROUNDS do
		took[round] = run(app, FRAMES) - run(plain, FRAMES)
	end
	table.sort(took)
	local before = gcinfo()
	run(app, 20000)
	local made = gcinfo() - before
	print(
		string.format(
			"%d units: %.2f microseconds a frame in the middle of %d rounds, %.2f to %.2f. Memory after 20,000 frames: %+d KB",
			count,
			took[ROUNDS // 2 + 1],
			ROUNDS,
			took[1],
			took[ROUNDS],
			made
		)
	)
end
