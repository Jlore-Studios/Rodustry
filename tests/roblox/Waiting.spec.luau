--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees while the server hasn't begun, and if it never does (roblox/client/Waiting).

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core")
local host = require("./host")
local keep = require("../keep")
local KeptFiles = require("../../roblox/shared/KeptFiles")
local roblox: any = require("@lune/roblox")
local Vars = require("../../src/core/Vars") :: any

type Told = { gui: any, text: string?, leave: any, kicked: string? }

-- Waits with a clock that goes on by a second each time, and has look see what is shown by then.
local function wait(look: (second: number, told: Told, world: any) -> (), there: boolean?): any
	local world = host.new()
	local parent = roblox.Instance.new("Folder")
	local told: Told = { gui = nil, text = nil, leave = nil, kicked = nil }
	local seconds = 0
	world.os = setmetatable({
		clock = function(): number
			return seconds
		end,
	}, { __index = os })
	world.services.Players = {
		LocalPlayer = {
			Kick = function(_self: any, why: string)
				told.kicked = why
			end,
		},
	}
	function world.makers.TextButton(): any
		told.leave = { Activated = host.signal() }
		return told.leave
	end
	if there then
		world.replicated[KeptFiles.GET] = {}
	end
	function world.task.wait()
		told.gui = parent:FindFirstChild("RodustryWaiting")
		told.text = if told.gui ~= nil then told.gui:FindFirstChild("Text").Text else nil
		look(seconds, told, world)
		seconds += 1
		assert.truthy(seconds < 1000, "it waits for ever")
	end
	world.load("roblox/client/Waiting").forServer(parent)
	return parent
end

return keep({ Core, Vars }, {
	["the client asks the server for nothing before it is there, and has its packs then"] = function()
		local early: { string }, asked, waits = {}, 0, 0
		clients.playing(false, function(shown)
			assert.truthy(waits > 10)
			assert.equal(early, {})
			assert.equal(asked, 1)
			shown.load()
		end, function(player)
			local world = player.world
			local storage, there = world.services.ReplicatedStorage, table.clone(world.replicated)
			-- What the server makes isn't there yet: its remotes, but not what the place itself has.
			for name in there do
				if name ~= "RodustryImages" then
					world.replicated[name] = nil
				end
			end
			local find = storage.WaitForChild
			function storage.WaitForChild(self: any, name: string): any
				if there[name] ~= nil and world.replicated[name] == nil then
					table.insert(early, name)
				end
				return find(self, name)
			end
			local invoke = there.RodustryPacks.InvokeServer
			there.RodustryPacks.InvokeServer = function(...: any): any
				asked += 1
				return invoke(...)
			end
			function world.task.wait()
				waits += 1
				if waits == 20 then
					for name, made in there do
						world.replicated[name] = made
					end
				end
			end
		end)()
	end,

	["a server that is there is not waited for"] = function()
		local parent = wait(function()
			error("it waits")
		end, true)
		assert.equal(#parent:GetChildren(), 0)
	end,

	["one that starts is told of, until it is there"] = function()
		local seen: { string } = {}
		local parent = wait(function(second: number, told: Told, world: any)
			seen[second + 1] = told.text or ""
			assert.equal(told.leave, nil)
			if second == 12 then
				world.replicated[KeptFiles.GET] = {}
			end
		end)
		assert.equal({ seen[1], seen[2], seen[13] }, { "", "The server is starting.", "The server is starting." })
		assert.equal(#parent:GetChildren(), 0)
	end,

	["one that never does leaves the player a text and a way out, and may still come"] = function()
		local parent = wait(function(second: number, told: Told, world: any)
			if second < 40 then
				assert.equal(told.leave, nil)
			elseif second == 40 then
				assert.truthy(string.find(told.text :: string, "hasn't started", 1, true))
				assert.equal(told.leave.Text, "Leave")
				assert.equal(told.leave.Parent, told.gui)
				assert.equal(told.kicked, nil)
				told.leave.Activated:fire()
				assert.equal(told.kicked, "The server hadn't started.")
			elseif second == 100 then
				world.replicated[KeptFiles.GET] = {}
			end
		end)
		assert.equal(#parent:GetChildren(), 0)
	end,
})
