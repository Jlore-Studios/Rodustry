--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's two entry scripts, run under Lune (tests/roblox/host.luau): the server ticks, and the client draws
-- its scene through the real draw list, renderer and parts.

local assert = require("../assert")
local host = require("./host")
local roblox: any = require("@lune/roblox")
local Core = require("../../src/core/arc/Core")
local Space = require("../../roblox/shared/Space")

local function signal(): any
	local self: any = {}
	function self.Connect(_self: any, fn: any): any
		self.fire = fn
		return { Disconnect = function() end }
	end
	return self
end

return {
	["the server counts its ticks and spawns no characters"] = function()
		local world = host.new()
		local heartbeat = signal()
		local attributes: { [string]: any } = {}
		world.services.RunService = { Heartbeat = heartbeat }
		world.services.Players = { CharacterAutoLoads = true }
		world.workspace.SetAttribute = function(_self: any, name: string, value: any)
			attributes[name] = value
		end
		world.load("roblox/server/init.server")
		heartbeat.fire(3 / 60)
		assert.equal(attributes.RodustryTicks, 3)
		assert.equal(world.services.Players.CharacterAutoLoads, false)
		assert.equal(#world.warnings, 0)
	end,

	["the client shows its scene and moves only what turns"] = function()
		local world = host.new()
		local rendered = signal()
		local moved = 0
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
		local core: any = Core
		core.batch, core.camera, core.atlas = nil, nil, nil
	end,
}
