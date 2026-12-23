--!strict
-- Rodustry: original file (GPL-3.0).
-- A camera from its matrix, against upstream's own (Camera3D), from random places.
local assert = require("../assert")
local Camera3D: any = require("../../src/core/arc/graphics/g3d/Camera3D")
local Core: any = require("../../src/core/arc/Core")
local Eye = require("../../roblox/client/render/Eye")
local glsl = require("./glsl")
local keep = require("../keep")
local Rand = require("../../src/core/arc/math/Rand") :: any
local Vec3: any = require("../../src/core/arc/math/geom/Vec3")

local rand = Rand.new(11)
local function random(from: number, to: number): number
	return from + (to - from) * rand:nextDouble()
end

local function camera(): any
	local cam = Camera3D.new()
	cam.fov, cam.far = random(20, 100), 150
	cam:resize(random(200, 2000), random(200, 2000))
	cam.position:set(random(-9, 9), random(-9, 9), random(-9, 9))
	cam.up:set(0, 1, 0)
	cam:lookAt(Vec3.new(random(-2, 2), random(-2, 2), random(-2, 2)))
	cam:update()
	return cam
end

local function near(got: { number }, want: any, what: string)
	for i, name in { "x", "y", "z" } do
		assert.near(got[i], want[name], 1e-4, `{what}.{name}`)
	end
end

return keep({ Core }, {
	["a camera is found again in its matrix"] = function()
		for n = 1, 60 do
			local cam = camera()
			local eye = Eye.of(cam.combined.val)
			near({ eye.x, eye.y, eye.z }, cam.position, `{n}: position`)
			near(eye.forward, cam.direction, `{n}: forward`)
			near(eye.up, cam.up:cpy():nor(), `{n}: up`)
			near(eye.right, cam.direction:cpy():crs(cam.up):nor(), `{n}: right`)
			assert.near(eye.fov, cam.fov, 1e-3)
			assert.near(eye.halfWidth / eye.halfHeight, cam.width / cam.height, 1e-3)
		end
	end,

	["a point is where upstream has it, and comes back"] = function()
		for n = 1, 60 do
			local cam = camera()
			local eye, m = Eye.of(cam.combined.val), cam.combined.val
			local x, y, z = random(-3, 3), random(-3, 3), random(-3, 3)
			local sx, sy, w = Eye.project(m, x, y, z)
			-- Its distance along the way the camera looks.
			local deep = Vec3.new(x, y, z):sub(cam.position):dot(cam.direction)
			assert.near(w, deep, 1e-3, `{n}: w`)
			if w > 0.1 then
				local want = glsl.point(m, { x, y, z })
				assert.near(sx, want[1] / want[4], 1e-9)
				assert.near(sy, want[2] / want[4], 1e-9)
				near({ Eye.point(eye, sx, sy, w) }, { x = x, y = y, z = z }, `{n}: back`)
			end
		end
	end,

	["a ball hides what is behind it"] = function()
		local both = { 0, 0 }
		for _ = 1, 1500 do
			local cam = camera()
			local eye = Eye.of(cam.combined.val)
			local x, y, z = random(-6, 6), random(-6, 6), random(-6, 6)
			local bx, by, bz, radius = random(-2, 2), random(-2, 2), random(-2, 2), random(0.5, 3)
			-- The way there, in small steps, all but its ends.
			local touches, least = false, math.huge
			for i = 1, 999 do
				local t = i / 1000
				local px, py, pz = eye.x + (x - eye.x) * t, eye.y + (y - eye.y) * t, eye.z + (z - eye.z) * t
				local off = math.sqrt((px - bx) ^ 2 + (py - by) ^ 2 + (pz - bz) ^ 2) - radius
				least = math.min(least, math.abs(off))
				touches = touches or off < 0
			end
			-- A camera inside the ball sees out of it.
			local inside = math.sqrt((eye.x - bx) ^ 2 + (eye.y - by) ^ 2 + (eye.z - bz) ^ 2) < radius
			if least < 0.02 and not touches then
				continue
			end
			local hidden = Eye.hidden(eye, x, y, z, bx, by, bz, radius)
			assert.equal(hidden, touches and not inside)
			both[if hidden then 1 else 2] += 1
		end
		assert.truthy(both[1] > 50 and both[2] > 50, `{both[1]} hidden, {both[2]} not`)
	end,
})
