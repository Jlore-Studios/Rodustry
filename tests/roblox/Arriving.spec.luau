--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees from Roblox's loading screen until the game has its own (roblox/first and roblox/client/Arriving).

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core")
local host = require("./host")
local keep = require("../keep")
local KeptFiles = require("../../roblox/shared/KeptFiles")
local roblox: any = require("@lune/roblox")
local Vars = require("../../src/core/Vars") :: any

local ATTRIBUTE = "RodustryArriving"

-- Runs the script of ReplicatedFirst. arrives gives what the last place showed. Returns the player's screens, what was there when
-- Roblox's own went, and what the script has done later.
local function first(world: any, playerGui: any, arrives: () -> any): ({ any }, { () -> () })
	local seen: { any }, later: { () -> () } = {}, {}
	local player = world.services.Players or {}
	world.services.Players = player
	player.LocalPlayer = player.LocalPlayer or {}
	player.LocalPlayer.WaitForChild = function(_self: any, name: string): any
		assert.equal(name, "PlayerGui")
		return playerGui
	end
	world.services.TeleportService = {
		GetArrivingTeleportGui = function(_self: any): any
			return arrives()
		end,
	}
	world.services.ReplicatedFirst = {
		RemoveDefaultLoadingScreen = function(_self: any)
			seen = playerGui:GetChildren()
		end,
	}
	world.task.delay = function(seconds: number, run: () -> ())
		assert.truthy(seconds > 60)
		table.insert(later, run)
	end
	world.load("roblox/first/init.client")
	return seen, later
end

local function nothing(): any
	return nil
end

-- What a frame before the first of the game's own has: whether the player's screen is still covered by the arrival's.
local function covered(playerGui: any): boolean
	for _, gui in playerGui:GetChildren() do
		if gui:GetAttribute(ATTRIBUTE) then
			return true
		end
	end
	return false
end

return keep({ Core, Vars }, {
	["who comes from elsewhere sees a dark screen, before Roblox's own goes"] = function()
		local world, parent = host.new(), roblox.Instance.new("Folder")
		local seen, later = first(world, parent, nothing)
		assert.equal(#seen, 1)
		local gui = seen[1]
		assert.equal({ gui.ClassName, gui.ResetOnSpawn, gui.ScreenInsets.Name }, { "ScreenGui", false, "None" })
		local back = gui:FindFirstChild("Back")
		assert.equal({ back.Size.X.Scale, back.Size.Y.Scale, back.BackgroundTransparency }, { 1, 1, 0 })
		assert.equal({ back.BackgroundColor3.R, back.BackgroundColor3.G, back.BackgroundColor3.B }, { 0, 0, 0 })
		-- A client that never comes to it doesn't leave the player in the dark.
		assert.equal(#later, 1)
		later[1]()
		assert.equal(#parent:GetChildren(), 0)
		-- It can be gone by then.
		later[1]()
	end,

	["who comes from another place sees on what that one showed"] = function()
		local world, parent = host.new(), roblox.Instance.new("Folder")
		local sent = roblox.Instance.new("ScreenGui")
		sent.Name = "OnTheWay"
		local seen = first(world, parent, function(): any
			return sent
		end)
		assert.equal(#seen, 1)
		assert.equal({ seen[1].Name, seen[1].ResetOnSpawn }, { "OnTheWay", false })
		world.load("roblox/client/Arriving").done(parent)
		assert.equal(#parent:GetChildren(), 0)
	end,

	["without what can be shown there is the dark screen"] = function()
		for _, arrives in
			{
				function(): any
					error("no teleport", 0)
				end,
				function(): any
					return roblox.Instance.new("Folder")
				end,
			}
		do
			local world, parent = host.new(), roblox.Instance.new("Folder")
			assert.equal(first(world, parent, arrives)[1].Name, ATTRIBUTE)
		end
	end,

	["only the arrival's screen is taken away"] = function()
		local world, parent = host.new(), roblox.Instance.new("Folder")
		roblox.Instance.new("ScreenGui").Parent = parent
		first(world, parent, nothing)
		assert.equal(#parent:GetChildren(), 2)
		world.load("roblox/client/Arriving").done(parent)
		assert.equal(#parent:GetChildren(), 1)
		assert.equal(covered(parent), false)
	end,

	["it goes as soon as the player is told that the server starts"] = function()
		local world, parent = host.new(), roblox.Instance.new("Folder")
		local seconds = 0
		world.os = setmetatable({
			clock = function(): number
				return seconds
			end,
		}, { __index = os })
		first(world, parent, nothing)
		function world.task.wait()
			local told = parent:FindFirstChild("RodustryWaiting") ~= nil
			-- One of the two is always there, and never both.
			assert.equal(covered(parent), not told)
			assert.equal(told, seconds >= 1)
			seconds += 0.5
			if seconds == 5 then
				world.replicated[KeptFiles.GET] = {}
			end
		end
		world.load("roblox/client/Waiting").forServer(parent)
		assert.equal(seconds, 5)
	end,

	["it stays until the game's own loading screen is drawn, and goes with that"] = function()
		local before, drawn = nil :: boolean?, nil :: number?
		clients.playing(false, function(shown)
			assert.equal(before, true)
			assert.equal(covered(shown.player.parent), true)
			shown.frame(1)
			assert.equal(covered(shown.player.parent), false)
			drawn = 0
			for _, object in shown.player.parent:GetDescendants() do
				if (object.ClassName == "Frame" or object.ClassName == "ImageLabel") and object.Visible then
					drawn = (drawn :: number) + 1
				end
			end
			assert.truthy(drawn > 2)
			shown.load()
		end, function(player)
			first(player.world, player.parent, nothing)
			before = covered(player.parent)
		end)()
	end,
})
