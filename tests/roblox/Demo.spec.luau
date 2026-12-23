--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's two entry scripts, run under Lune (tests/roblox/host.luau): the server ticks, and the client draws
-- its scene through the real draw list, renderer and parts, and the interface over it.

local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local players = require("./players")
local roblox: any = require("@lune/roblox")
local Core = require("../../src/core/arc/Core") :: any
local Space = require("../../roblox/shared/Space")
local Soloud = require("../../src/core/arc/audio/Soloud") :: any
local Vars = require("../../src/core/Vars") :: any

local function signal(): any
	local self: any = {}
	function self.Connect(_self: any, fn: any): any
		self.fire = fn
		return { Disconnect = function() end }
	end
	return self
end

local tests = {
	["the server counts its ticks and spawns no characters"] = function()
		local world = host.new()
		local heartbeat = signal()
		local attributes: { [string]: any } = {}
		world.services.RunService = { Heartbeat = heartbeat }
		world.services.Players = { CharacterAutoLoads = true, PlayerRemoving = host.signal() }
		world.services.ServerStorage = roblox.Instance.new("Folder")
		local remote: any = {}
		function world.makers.RemoteFunction(): any
			return remote
		end
		world.workspace.SetAttribute = function(_self: any, name: string, value: any)
			attributes[name] = value
		end
		world.load("roblox/server/init.server")
		heartbeat.fire(3 / 60)
		assert.equal(attributes.RodustryTicks, 3)
		assert.equal(world.services.Players.CharacterAutoLoads, false)
		assert.equal(remote.OnServerInvoke({}, "locales"), nil)
		assert.equal(#world.warnings, 0)
	end,

	["the client shows its scene and moves only what turns"] = function()
		local player = players.setup()
		local world = player.world
		local rendered = signal()
		local moved = 0
		local hidden = {}
		world.services.StarterGui = {
			SetCoreGuiEnabled = function(_self: any, part: any, on: boolean)
				hidden[part.Name] = not on
			end,
		}
		world.services.Players.LocalPlayer.WaitForChild = function(_self: any, name: string): any
			assert.equal(name, "PlayerGui")
			return player.parent
		end
		world.services.RunService = { RenderStepped = rendered }
		-- A real Folder stands in for the workspace, behind a table that has its camera and BulkMoveTo.
		local folder = roblox.Instance.new("Folder")
		world.workspace.CurrentCamera = { ViewportSize = roblox.Vector2.new(1280, 720) }
		world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
			moved = #parts
			for i, part in parts do
				part.CFrame = frames[i]
			end
		end
		local Backend = world.load("roblox/client/render/PartBackend")
		local new = Backend.new
		Backend.new = function(assets: any, _parent: any): any
			return new(assets, folder)
		end
		world.load("roblox/client/init.client")
		rendered.fire(0)
		local parts = folder:FindFirstChild("Sprites"):GetChildren()
		-- 81 tiles, two squares, an arrow and its shaft, and the two hexagons.
		assert.truthy(#parts > 85, tostring(#parts))
		assert.equal(moved, #parts)
		local floor, top = 0, -math.huge
		for _, part in parts do
			assert.truthy(part.CFrame.Y > 0, "on the screen")
			if math.abs(part.Size.X - 7.5 * Space.STUDS_PER_UNIT) < 1e-3 then
				floor += 1
			end
			top = math.max(top, part.CFrame.Y)
		end
		assert.equal(floor, 81)
		assert.near(world.workspace.CurrentCamera.CFrame.X, 0, 1e-6)
		-- A tick later the two squares have turned. Whatever they touch now may sit at another height.
		rendered.fire(1 / 60)
		assert.truthy(moved >= 2 and moved < 20, tostring(moved))
		assert.equal(#folder:FindFirstChild("Sprites"):GetChildren(), #parts)
		-- Still, nothing moves at all.
		moved = 0
		rendered.fire(0)
		assert.equal(moved, 0)
		-- The interface is over it.
		assert.equal(hidden.PlayerList, true)
		assert.equal(hidden.Chat, nil)
		assert.truthy(#player.parent:FindFirstChild("Rodustry"):GetChildren() > 100)
		assert.equal(#world.warnings, 0)
		Core.scene:resize(1, 1)
		world.workspace.CurrentCamera.ViewportSize = roblox.Vector2.new(1000, 700)
		rendered.fire(1 / 60)
		assert.equal(Core.scene:getWidth(), 1000)
	end,
}

return keep({ Core, Vars, FileSystem, Soloud }, tests)
