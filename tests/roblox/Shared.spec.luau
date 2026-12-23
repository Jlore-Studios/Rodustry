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
		assert.equal(x, 40)
		assert.equal(z, -12)
		local wx, wy = Space.toWorld(x, z)
		assert.equal(wx, 80)
		assert.equal(wy, 24)
		-- The camera's height and field of view cover the view: half of it is under half the angle.
		local height = Space.cameraHeight(400)
		assert.near(math.tan(math.rad(Space.FIELD_OF_VIEW / 2)) * height, 100, 1e-6)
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
}
