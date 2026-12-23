--!strict
-- Rodustry: original file (GPL-3.0).
-- The Roblox layer's modules that need no Roblox: the fixed step and the mapping between the world and studs.

local assert = require("../assert")
local FixedStep = require("../../roblox/shared/FixedStep")
local Space = require("../../roblox/shared/Space")

return {
	["frames of any length add up to steps, and what is left over waits"] = function()
		local step = FixedStep.new(60, 5)
		assert.equal(step:advance(1 / 60), 1)
		assert.equal(step:advance(1 / 120), 0)
		assert.near(step:alpha(), 0.5, 1e-6)
		assert.equal(step:advance(1 / 120), 1)
		assert.near(step:alpha(), 0, 1e-6)
		assert.equal(step:advance(3 / 60), 3)
		-- A frame can't run time back.
		assert.equal(step:advance(-1), 0)
		-- A minute of 144 Hz frames is a minute of steps.
		local total = 0
		for _ = 1, 144 * 60 do
			total += step:advance(1 / 144)
		end
		assert.truthy(math.abs(total - 3600) <= 1, tostring(total))
		assert.equal(step.dropped, 0)
	end,

	["a frame that took too long runs the cap and drops the rest"] = function()
		local step = FixedStep.new(60, 4)
		assert.equal(step:advance(1), 4)
		assert.equal(step.dropped, 56)
		assert.equal(step:advance(1 / 60), 1)
		assert.equal(step:advance(4 / 60), 4)
		assert.equal(step.dropped, 56)
		assert.errors(function()
			FixedStep.new(0, 1)
		end, "must be positive")
		assert.errors(function()
			FixedStep.new(60, 0)
		end, "must be positive")
	end,

	["the world lies flat with north toward -Z, and a point under the mouse is where the camera shows it"] = function()
		local x, z = Space.toStuds(80, 24)
		assert.near(x, 4, 1e-9)
		assert.near(z, -1.2, 1e-9)
		local wx, wy = Space.toWorld(x, z)
		assert.near(wx, 80, 1e-9)
		assert.near(wy, 24, 1e-9)
		-- The top left corner, the middle and the bottom right of an 800 by 400 screen, over a view of 200 by 100.
		local cx, cy = Space.screenToWorld(0, 0, 800, 400, 50, 60, 200, 100)
		assert.equal(cx, -50)
		assert.equal(cy, 110)
		cx, cy = Space.screenToWorld(400, 200, 800, 400, 50, 60, 200, 100)
		assert.equal(cx, 50)
		assert.equal(cy, 60)
		cx, cy = Space.screenToWorld(800, 400, 800, 400, 50, 60, 200, 100)
		assert.equal(cx, 150)
		assert.equal(cy, 10)
	end,

	["the camera sees its view at any zoom, and is never too far from any of it for Roblox to draw"] = function()
		-- A phone as close as it gets (Renderer.maxZoomInGame), up to a 4K screen zoomed out all the way.
		local closest, narrowest = false, false
		for _, view in
			{ { 640, 320, 6 }, { 1139, 520, 4 }, { 1920, 1080, 1 }, { 1920, 1080, 0.5 }, { 3840, 2160, 0.5 } }
		do
			local width, height = view[1] / view[3], view[2] / view[3]
			local up, angle = Space.camera(height)
			-- Half of the view is under half the angle.
			assert.near(math.tan(math.rad(angle / 2)) * up, height * Space.STUDS_PER_UNIT / 2, 1e-6)
			-- Roblox's own limits, but for the last bits of a double.
			assert.truthy(angle > 0.999999 and angle < 120, `{angle} degrees`)
			-- At the lowest graphics quality Roblox drew what was 400 studs away, and nothing at 500.
			local toEdge = math.sqrt(width ^ 2 + height ^ 2) / 2 * Space.STUDS_PER_UNIT
			assert.truthy(math.sqrt(up ^ 2 + toEdge ^ 2) < 460, `{up} studs up, and {toEdge} to the corner`)
			closest = closest or up < Space.HIGHEST
			narrowest = narrowest or angle > 1.001
		end
		assert.truthy(closest and narrowest, "both ways to zoom")
	end,
}
