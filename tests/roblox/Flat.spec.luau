--!strict
-- Rodustry: original file (GPL-3.0).
-- What is drawn over the planets, on the flat screen: the port's own batches (VertexBatch3D, PlaneBatch3D) and sector
-- lines, through Flat into a draw list.
local assert = require("../assert")
local Camera3D: any = require("../../src/core/arc/graphics/g3d/Camera3D")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core: any = require("../../src/core/arc/Core")
local DrawList = require("../../src/view/DrawList")
local Eye = require("../../roblox/client/render/Eye")
local Flat = require("../../roblox/client/render/Flat")
local Gl = require("../../src/core/arc/graphics/Gl") :: any
local keep = require("../keep")
local MeshBuilder = require("../../src/core/graphics/g3d/MeshBuilder")
local PlaneBatch3D: any = require("../../src/core/arc/graphics/g3d/PlaneBatch3D")
local Planet = require("../../src/core/type/Planet") :: any
local PlanetGrid = require("../../src/core/graphics/g3d/PlanetGrid")
local Shaders = require("../../src/core/graphics/Shaders") :: any
local Vec3: any = require("../../src/core/arc/math/geom/Vec3")
local VertexBatch3D: any = require("../../src/core/arc/graphics/g3d/VertexBatch3D")

local WIDTH, HEIGHT = 1280, 720
local WHITE = Color.new(1, 1, 1, 1)
local IDENTITY = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 }

local function camera(x: number, y: number, z: number): any
	local cam = Camera3D.new()
	cam.fov, cam.far = 60, 150
	cam:resize(WIDTH, HEIGHT)
	cam.position:set(x, y, z)
	cam.up:set(0, 1, 0)
	cam:lookAt(Vec3.new(0, 0, 0))
	cam:update()
	return cam
end

local function view(cam: any, balls: { Flat.Ball }?): Flat.View
	return {
		eye = Eye.of(cam.combined.val),
		balls = balls or {},
		left = 0,
		bottom = 0,
		width = WIDTH,
		height = HEIGHT,
		culls = false,
		texture = nil,
	}
end

-- The steps that draw() leaves, as Scene would give them.
local function steps(draw: () -> ()): { any }
	local list = DrawList.new()
	Core.batch = list
	list:begin()
	draw()
	list:finish()
	local out, texture = {}, nil
	for i = 0, list.count - 1 do
		local source = list:source(i)
		if source.name == "mesh" then
			local step = table.clone(source)
			step.texture = texture
			table.insert(out, step)
		elseif source.call == "bindTexture" then
			texture = source.texture
		end
	end
	return out
end

local function flat(at: Flat.View, meshes: { any }): any
	local list = DrawList.new()
	list:begin()
	for _, step in meshes do
		at.texture = step.texture
		if step.shader.name == "planetgrid" then
			Flat.grid(list, at, step)
		else
			Flat.mesh(list, at, step)
		end
	end
	list:finish()
	return list
end

-- Where a point is on the screen, in pixels from the bottom left.
local function pixel(cam: any, x: number, y: number, z: number): (number, number)
	local sx, sy = Eye.project(cam.combined.val, x, y, z)
	return (sx + 1) / 2 * WIDTH, (sy + 1) / 2 * HEIGHT
end

return keep({ Core }, {
	["triangles are where the camera sees them, and two that make a rectangle are one quad"] = function()
		local cam = camera(0, 0, 4)
		local meshes = steps(function()
			local batch = VertexBatch3D.new(100, false, true, 0)
			batch:proj(cam.combined)
			batch:tri(Vec3.new(0, 0, 0), Vec3.new(1, 0, 0), Vec3.new(0, 1, 0), Color.new(1, 0, 0, 1))
			batch:quad(Vec3.new(-1, -1, 0), Vec3.new(1, -1, 0), Vec3.new(1, -0.5, 0), Vec3.new(-1, -0.5, 0), WHITE)
			batch:flush(Gl.triangles)
		end)
		local list = flat(view(cam), meshes)
		assert.equal(list.count, 2)
		for n, want in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 0, 1 } } do
			local x, y, color = list:corner(0, n - 1)
			local wx, wy = pixel(cam, want[1], want[2], 0)
			assert.near(x, wx, 0.01)
			assert.near(y, wy, 0.01)
			assert.equal(bit32.band(color, 0xffffff), 0x0000ff)
		end
		local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
		for n = 0, 3 do
			local x, y = list:corner(1, n)
			minX, maxX, minY, maxY = math.min(minX, x), math.max(maxX, x), math.min(minY, y), math.max(maxY, y)
		end
		local left, bottom = pixel(cam, -1, -1, 0)
		local right, top = pixel(cam, 1, -0.5, 0)
		for _, pair in { { minX, left }, { minY, bottom }, { maxX, right }, { maxY, top } } do
			assert.near(pair[1], pair[2], 0.01)
		end
	end,

	["a triangle that faces away isn't drawn while OpenGL culls, and one behind the camera never is"] = function()
		local cam = camera(0, 0, 4)
		local meshes = steps(function()
			local batch = VertexBatch3D.new(100, false, true, 0)
			batch:proj(cam.combined)
			-- tri2 draws both its sides.
			batch:tri2(Vec3.new(0, 0, 0), Vec3.new(1, 0, 0), Vec3.new(0, 1, 0), WHITE)
			batch:tri2(Vec3.new(0, 0, 6), Vec3.new(1, 0, 6), Vec3.new(0, 1, 6), WHITE)
			batch:flush(Gl.triangles)
		end)
		local at = view(cam)
		assert.equal(flat(at, meshes).count, 2)
		at.culls = true
		assert.equal(flat(at, meshes).count, 1)
	end,

	["what a planet hides isn't drawn, nor what is off the screen"] = function()
		local cam = camera(0, 0, 4)
		local meshes = steps(function()
			local batch = VertexBatch3D.new(100, false, true, 0)
			batch:proj(cam.combined)
			for _, at in { { 0, 0, -2 }, { 0, 0, 2 }, { 1.8, 0, -2 }, { 30, 0, -2 } } do
				batch:vertex(Vec3.new(at[1], at[2], at[3]), WHITE)
				batch:vertex(Vec3.new(at[1] + 0.1, at[2], at[3]), WHITE)
			end
			batch:flush(Gl.lines)
		end)
		assert.equal(flat(view(cam), meshes).count, 3)
		local list = flat(view(cam, { { x = 0, y = 0, z = 0, radius = 1 } }), meshes)
		assert.equal(list.count, 2)
		-- A line is one of the list's units wide, along its way.
		local x1, y1 = list:corner(0, 0)
		local x2, y2 = list:corner(0, 1)
		local x3, y3 = list:corner(0, 2)
		assert.near(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2), 1, 1e-3)
		local fromX, fromY = pixel(cam, 0, 0, 2)
		local toX, toY = pixel(cam, 0.1, 0, 2)
		assert.near((x1 + x2) / 2, fromX, 0.01)
		assert.near((y1 + y2) / 2, fromY, 0.01)
		assert.near(x3, toX, 0.01)
		assert.near(math.abs(y3 - toY), 0.5, 0.01)
	end,

	["the way from one sector to another is a ribbon, as wide as it is seen"] = function()
		local cam = camera(0, 3, 4)
		local from, to = Vec3.new(-0.6, 0.3, 0.75):nor(), Vec3.new(0.5, 0.2, 0.8):nor()
		local planet: any = setmetatable({ radius = 1 }, Planet)
		local meshes = steps(function()
			local batch = VertexBatch3D.new(100, false, true, 0)
			batch:proj(cam.combined)
			planet:drawArcLine(batch, from, to, WHITE, WHITE, 1, 80, 25, 0.05)
		end)
		local list = flat(view(cam, { { x = 0, y = 0, z = 0, radius = 1 } }), meshes)
		assert.equal(list.count, 25)
		-- Each piece goes on where the one before ends, from over the one sector to over the other. The curve begins at its end.
		local endX, endY = pixel(cam, to.x * 1.17, to.y * 1.17, to.z * 1.17)
		local lastX, lastY = pixel(cam, from.x * 1.17, from.y * 1.17, from.z * 1.17)
		local widest = 0
		for n = 0, list.count - 1 do
			local ax, ay = list:corner(n, 0)
			local bx, by = list:corner(n, 1)
			local cx, cy = list:corner(n, 2)
			local dx, dy = list:corner(n, 3)
			assert.near((ax + bx) / 2, endX, 0.1)
			assert.near((ay + by) / 2, endY, 0.1)
			endX, endY = (cx + dx) / 2, (cy + dy) / 2
			widest = math.max(widest, math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2))
		end
		assert.near(endX, lastX, 0.1)
		assert.near(endY, lastY, 0.1)
		-- 0.1 units, some 3.5 before the camera.
		local unit = HEIGHT / 2 / math.tan(math.rad(30)) / 3.5
		assert.truthy(widest > 0.07 * unit and widest < 0.12 * unit, `{widest} of {unit / 10}`)
	end,

	["a loop of lines closes"] = function()
		local cam = camera(0, 3, 4)
		local meshes = steps(function()
			local batch = VertexBatch3D.new(100, false, true, 0)
			batch:proj(cam.combined)
			for n = 0, 9 do
				batch:vertex(Vec3.new(math.cos(n * math.pi / 5), 0, math.sin(n * math.pi / 5)), WHITE)
			end
			batch:flush(Gl.lineLoop)
		end)
		assert.equal(flat(view(cam), meshes).count, 10)
	end,

	["the sectors' lines fade with their distance from the mouse"] = function()
		local cam = camera(0, 0, 4)
		local color = Color.new(1, 0.5, 0.25, 1)
		local mouse = Vec3.new(0, 0, 1.17)
		local meshes = steps(function()
			local shader = Shaders.planetGrid
			local mesh = MeshBuilder.buildPlanetGrid(PlanetGrid.create(2), color, 1.17)
			shader.mouse:set(mouse)
			shader:bind()
			shader:setUniformMatrix4("u_proj", cam.combined.val)
			shader:setUniformMatrix4("u_trans", IDENTITY)
			shader:apply()
			mesh:render(shader, Gl.lines)
		end)
		local list = flat(view(cam, { { x = 0, y = 0, z = 0, radius = 1 } }), meshes)
		-- Each of the grid's lines whose ends are near enough, and on this side of the planet.
		local want = {}
		for _, tile in PlanetGrid.create(2).tiles do
			for i, corner in tile.corners do
				local next = tile.corners[i % #tile.corners + 1]
				local function left(v: any): number
					return 1 - math.sqrt((v.x * 1.17) ^ 2 + (v.y * 1.17) ^ 2 + (v.z * 1.17 - 1.17) ^ 2)
				end
				local a, b = left(corner.v), left(next.v)
				if a > 0 then
					table.insert(want, { corner.v, a, next.v, math.max(b, 0) })
				end
			end
		end
		assert.truthy(#want > 20)
		assert.near(list.count, #want, 2)
		local n = 0
		for _, line in want do
			local x, y = pixel(cam, line[1].x * 1.17, line[1].y * 1.17, line[1].z * 1.17)
			if n >= list.count then
				break
			end
			local gx, gy, c = list:corner(n, 0)
			if math.abs(gx - x) > 1 or math.abs(gy - y) > 1 then
				continue
			end
			n += 1
			for k, base in { 1, 0.5, 0.25, 1 } do
				assert.near(bit32.extract(c, (k - 1) * 8, 8) / 255, base * line[2], 0.012)
			end
		end
		assert.equal(n, list.count)
	end,

	["a sprite on a plane is as large and as turned as it is seen"] = function()
		local cam = camera(0, 0, 4)
		local region = { texture = { name = "icon" }, u = 0.25, v = 0.5, u2 = 0.75, v2 = 1 }
		local meshes = steps(function()
			local projector = PlaneBatch3D.new()
			projector.outer = Core.batch
			projector:setScaling(1 / 100)
			projector:proj(cam.combined)
			-- Its up is to the left of the screen.
			projector:setPlane(Vec3.new(0.5, 0, 1), Vec3.new(-1, 0, 0), Vec3.new(0, 1, 0))
			projector:setPackedColor(Color.new(0, 1, 0, 1):toFloatBits())
			projector:draw(region, -20, -10, 20, 10, 40, 20, 0)
			projector:flush()
		end)
		assert.equal(#meshes, 1)
		local at = view(cam)
		at.culls = true
		local list = flat(at, meshes)
		assert.equal(list.count, 1)
		assert.equal(list:kind(0), list.SPRITE)
		assert.equal(list:source(0), region.texture)
		assert.equal({ list:uv(0) }, { 0.25, 0.5, 0.75, 1 })
		assert.equal(bit32.band(list:color(0), 0xffffff), 0x00ff00)
		local x, y, width, height, rotation = list:rect(0)
		local px, py = pixel(cam, 0.5, 0, 1)
		assert.near(x, px, 0.01)
		assert.near(y, py, 0.01)
		-- A unit, 3 before the camera.
		local unit = HEIGHT / 2 / math.tan(math.rad(30)) / 3
		assert.near(width, 0.4 * unit, 0.05)
		assert.near(height, 0.2 * unit, 0.05)
		assert.near(rotation % 360, 90, 0.01)
		-- From behind there is nothing.
		local back = camera(0, 0, -4)
		for _, step in meshes do
			step.shader.uniforms.u_proj = back.combined.val
		end
		local other = view(back)
		other.culls = true
		assert.equal(flat(other, meshes).count, 0)
	end,

	["a line on a plane is a plain quad"] = function()
		local cam = camera(0, 0, 4)
		local meshes = steps(function()
			local projector = PlaneBatch3D.new()
			projector.outer = Core.batch
			projector:setScaling(1 / 100)
			projector:proj(cam.combined)
			projector:setPlane(Vec3.new(0, 0, 1), Vec3.new(0, 1, 0), Vec3.new(1, 0, 0))
			local c = Color.new(1, 0, 0, 1):toFloatBits()
			local quad = {}
			for _, corner in { { 0, 0 }, { 0, 10 }, { 30, 10 }, { 30, 0 } } do
				for _, value in { corner[1], corner[2], c, 0.5, 0.5, 0 } do
					table.insert(quad, value)
				end
			end
			projector:drawVertices({ name = "white" }, quad, 0, 24)
			projector:flush()
		end)
		local list = flat(view(cam), meshes)
		assert.equal(list.count, 1)
		assert.equal(list:kind(0), list.QUAD)
		for n, corner in { { 0, 0 }, { 0, 0.1 }, { 0.3, 0.1 }, { 0.3, 0 } } do
			local x, y = list:corner(0, n - 1)
			local wx, wy = pixel(cam, corner[1], corner[2], 1)
			assert.near(x, wx, 0.01)
			assert.near(y, wy, 0.01)
		end
	end,
})
