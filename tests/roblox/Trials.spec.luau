--!strict
-- Rodustry: original file (GPL-3.0).
-- NOT TO BE MERGED, as roblox/client/render/Trials: each switch takes away what it says, in a world that is running, and what it took is
-- back after it. A run flies its laps by itself, and tells what the long frames had.
local assert = require("../assert")
local busyworld = require("./busyworld")
local host = require("./host")
local keep = require("../keep")
local meshes = require("./meshes")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Core = require("../../src/core/arc/Core") :: any
local Vars = require("../../src/core/Vars") :: any

local WIDTH, HEIGHT = 1280, 720

local function newEye(x: number, y: number): any
	local position = { x = x, y = y }
	function position.set(self: any, toX: number, toY: number)
		self.x, self.y = toX, toY
	end
	return { position = position }
end

return keep({ Core, Vars }, {
	["a switch takes away what it says, and that is back after it"] = function()
		local world = host.new()
		world.services.AssetService = meshes.service(world.contents)
		world.services.RunService = {}
		world.workspace.BulkMoveTo = function() end
		local gui, off = roblox.Instance.new("ScreenGui"), roblox.Instance.new("ScreenGui")
		off.Enabled = false
		local playerGui = {
			GetDescendants = function(): { any }
				return { gui, off }
			end,
		}
		world.services.Players = {
			LocalPlayer = {
				WaitForChild = function(): any
					return playerGui
				end,
			},
		}
		local folder, assets = roblox.Instance.new("Folder"), Assets.new()
		assets.assets = setmetatable({}, {
			__index = function(_self: any, name: any): any
				return { image = `rbxassetid://{name}`, width = 32, height = 32 }
			end,
		}) :: any
		local busy = busyworld.new(4, WIDTH, HEIGHT)
		local ok, why = pcall(function()
			local view = world.load("roblox/client/render/WorldView").new(assets, folder)
			local trials = world.load("roblox/client/render/Trials")
			local wrote = 0
			local own = trials.wrote
			function trials.wrote(size: any)
				wrote += 1
				own(size)
			end
			local function frame(way: string, times: number?): number
				if trials.way ~= way then
					trials.set(way)
				end
				wrote = 0
				for _ = 1, times or 1 do
					busyworld.step(busy)
					busyworld.frame(busy, 480, 200, 4)
					assert.truthy(view:show(busy.list, WIDTH) ~= nil, "the camera has where to look")
					busy.list:begin()
				end
				return wrote
			end
			local function floors(): number
				local n = 0
				for _, child in folder:GetChildren() do
					n += if child.Name == "Floor" then #child:GetChildren() else 0
				end
				return n
			end
			local sprites = folder:FindFirstChild("Sprites")
			assert.truthy(frame("as it is", 8) > 0, "images are written")
			local painted = floors()
			assert.truthy(painted > 0, "a floor")
			trials.start()
			frame("sprites")
			assert.equal(sprites.Parent, nil, "no sprites")
			assert.equal(floors(), painted, "the floor stays")
			frame("stand")
			assert.equal(sprites.Parent, folder, "the sprites are back")
			frame("interface")
			assert.equal(gui.Enabled, false, "no interface")
			frame("stand")
			assert.equal(gui.Enabled, true, "it is back")
			assert.equal(off.Enabled, false, "and what was off stays so")
			-- Rows of a shadow's image that are drawn anew, and are there once they may be.
			local images = view.images
			local function shadow()
				for _, target in images.targets do
					if target.mask ~= nil then
						target.first, target.last = 0, 3
						images.target = target
						images:finish()
						return
					end
				end
				error("a shadow")
			end
			frame("images", 2)
			wrote = 0
			shadow()
			assert.equal(wrote, 0, "nothing is written")
			assert.equal(frame("images"), 0, "nor in the next")
			assert.equal(frame("stand"), 1, "and then it is")
			assert.equal(frame("stand"), 0, "once")
			frame("bare", 4)
			assert.equal(floors(), 0, "no floor")
			frame("anew", 8)
			assert.equal(floors(), painted, "painted anew")
			frame("bare", 2)
			frame("", 8)
			assert.equal(floors(), painted, "and after the trial")
		end)
		busy.close()
		if not ok then
			error(why, 0)
		end
	end,
	["a lap goes round a square, and ends where it began"] = function()
		local world = host.new()
		world.services.RunService = {}
		local trials = world.load("roblox/client/render/Trials")
		local x, y = trials.at(0)
		local far = 0
		for n = 1, 600 do
			local toX, toY = trials.at(n / 60)
			local step = math.abs(toX - x) + math.abs(toY - y)
			assert.near(step, 0.4, 1e-6, "24 tiles a second")
			far = math.max(far, toX, toY)
			x, y = toX, toY
		end
		assert.equal(far, 60)
		assert.near(x, 0, 1e-6)
		assert.near(y, 0, 1e-6)
	end,
	["a run goes through all of them in turns, and tells the long frames from the others"] = function()
		local world = host.new()
		local clock = 1
		world.os = {
			clock = function(): number
				-- What waits by the clock sees it go on.
				clock += 1e-6
				return clock
			end,
		}
		local waiting: { { thread: thread, at: number } } = {}
		world.task = {
			spawn = function(what: any)
				local ok, err = coroutine.resume(coroutine.create(what))
				assert.truthy(ok, tostring(err))
			end,
			wait = function(seconds: number)
				table.insert(waiting, { thread = coroutine.running(), at = clock + seconds })
				coroutine.yield()
			end,
		}
		local run = { PreAnimation = host.signal(), Heartbeat = host.signal() }
		world.services.RunService = run
		world.services.Stats = { RenderCPUFrameTime = 0.004, RenderGPUFrameTime = 0.002 }
		local playerGui = {
			GetDescendants = function(): { any }
				return {}
			end,
		}
		world.services.Players = {
			LocalPlayer = {
				WaitForChild = function(): any
					return playerGui
				end,
			},
		}
		local set, changed = {} :: { [string]: any }, host.signal()
		world.workspace.GetAttribute = function(_self: any, name: string): any
			return set[name]
		end
		world.workspace.SetAttribute = function(_self: any, name: string, value: any)
			set[name] = value
			if name == "RodustryTrial" then
				changed:fire()
			end
		end
		world.workspace.GetAttributeChangedSignal = function(): any
			return changed
		end
		local trials = world.load("roblox/client/render/Trials")
		trials.ROUNDS = 2
		local forgot = 0
		trials.floors = {
			forget = function()
				forgot += 1
			end,
		}
		local eye, ran, seen = newEye(800, 400), {} :: { [string]: number }, {} :: { string }
		local function frame(n: number)
			trials.frame(function()
				ran[trials.way] = (ran[trials.way] or 0) + 1
				trials.fly(eye, 1 / 60)
				clock += 0.003
			end)
			-- Each fiftieth frame with a floor to paint waits for that.
			local long = trials.way == "anew" and n % 50 == 0
			if long then
				trials.count("sprites painted", 500)
			end
			clock += 0.002
			run.PreAnimation:fire()
			clock += 0.001
			run.Heartbeat:fire()
			clock += if long then 0.03 else 0.01
			for i = #waiting, 1, -1 do
				if waiting[i].at <= clock then
					local ok, err = coroutine.resume((table.remove(waiting, i) :: any).thread)
					assert.truthy(ok, tostring(err))
				end
			end
			if seen[#seen] ~= trials.way then
				table.insert(seen, trials.way)
			end
		end
		trials.follow()
		frame(0)
		world.workspace:SetAttribute("RodustryTrial", "run")
		local frames = 0
		while set.RodustryTrials == nil do
			frames += 1
			assert.truthy(frames < 40000 and #world.warnings == 0, "it ends: " .. table.concat(world.warnings, " "))
			frame(frames)
		end
		assert.equal(#world.warnings, 0, table.concat(world.warnings, "\n"))
		assert.equal(trials.way, "", "the game is as it was")
		assert.equal(ran.idle, nil, "the game doesn't run while it is idle")
		assert.equal(set.RodustryTrial, nil, "another can begin")
		assert.equal(eye.position.x, 800, "the camera is where it was")
		assert.equal(#run.Heartbeat.heard, 0, "nothing listens any more")
		assert.truthy(forgot >= 6, "the floor is forgotten where it says so")
		for _, way in trials.WAYS do
			assert.truthy(table.find(seen, way) ~= nil, way)
			assert.truthy(string.find(set.RodustryTrials, `| {way} |`, 1, true) ~= nil, way)
		end
		local text: string = set.RodustryTrials
		local long = string.match(text, "| (anew: the longest[^\n]*)") :: string
		local others = string.match(text, "| (anew: the others[^\n]*)") :: string
		local cells = string.split(long, " | ")
		assert.near(tonumber(cells[3]) :: number, 36, 0.2, "ms: " .. long)
		assert.near(tonumber(cells[4]) :: number, 3, 0.1, "our script: " .. long)
		assert.near(tonumber(cells[5]) :: number, 2, 0.1, "until PreAnimation: " .. long)
		assert.near(tonumber(cells[6]) :: number, 1, 0.1, "until Heartbeat: " .. long)
		assert.near(tonumber(cells[7]) :: number, 30, 0.2, "until the next: " .. long)
		assert.near(tonumber(cells[8]) :: number, 500, 1, "sprites painted: " .. long)
		assert.near(tonumber(string.split(others, " | ")[3]) :: number, 16, 0.2, "ms of the others: " .. others)
	end,
})
