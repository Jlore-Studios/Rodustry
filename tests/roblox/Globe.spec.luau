--!strict
-- Rodustry: derived from Mindustry core/assets/shaders/planet.vert at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: functions for one corner, clouds.vert and unlit.vert too, which the client's tiles are held to.
-- A planet's tiles and their light, against upstream's planet.vert, clouds.vert and unlit.vert, said again here line by
-- line for each corner.
local assert = require("../assert")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core: any = require("../../src/core/arc/Core")
local DrawList = require("../../src/view/DrawList")
local Gl = require("../../src/core/arc/graphics/Gl")
local Globe = require("../../roblox/client/render/Globe")
local glsl = require("./glsl")
local HexMesher = require("../../src/core/graphics/g3d/HexMesher")
local keep = require("../keep")
local MeshBuilder = require("../../src/core/graphics/g3d/MeshBuilder")
local PlanetGrid = require("../../src/core/graphics/g3d/PlanetGrid")
local Shader = require("../../src/core/arc/graphics/gl/Shader")

-- Hills, a color for each place, some that glow, and holes.
local function hills(emits: boolean, holes: boolean): any
	local mesher: any = table.clone(HexMesher)
	function mesher.getHeight(_: any, v: any): number
		return math.abs(math.sin(v.x * 5) * math.cos(v.y * 7))
	end
	function mesher.getColor(_: any, v: any, out: any)
		out:set(math.abs(v.x), math.abs(v.y), math.abs(v.z), if v.y > 0 then 0.5 else 1)
	end
	function mesher.getEmissiveColor(_: any, v: any, out: any)
		if v.x > 0.2 then
			out:set(1, math.abs(v.y), 0.25, 0.8)
		end
	end
	function mesher.isEmissive(_: any): boolean
		return emits
	end
	function mesher.skip(_: any, v: any): boolean
		return holes and v.z > 0.5
	end
	return mesher
end

local function stepOf(mesh: any): any
	local list = DrawList.new()
	Core.batch = list
	list:begin()
	mesh:render(Shader.new("planet"), Gl.triangles)
	return list:source(0)
end

local LIGHT = glsl.normalize({ 0.5, 0.3, -0.8 })
-- A quarter turn around y, and a move.
local TRANS = { 0, 0, -1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 4, 1, -2, 1 }
local UNIFORMS = {
	u_lightdir = LIGHT,
	u_ambientColor = { 0.9, 1, 0.8 },
	u_campos = { 7, 3, -5 },
	u_emissive = 1,
	u_trans = TRANS,
	u_alpha = 0.5,
}

local clamp = math.clamp

local function planet(position: glsl.Vec, normal: glsl.Vec, color: { number }, emits: { number }, u: any): glsl.Vec
	local specular: glsl.Vec = { 0, 0, 0 }
	local lightReflect = glsl.normalize(glsl.reflect(normal, u.u_lightdir))
	local vertexEye = glsl.normalize(glsl.sub(u.u_campos, glsl.point(u.u_trans, position)))
	local albedo = 1 - color[4]
	local specularFactor = glsl.dot(vertexEye, lightReflect)
	if specularFactor > 0 then
		specular = glsl.mul({ 1, 1, 1 }, specularFactor ^ 40 * albedo)
	end
	local facing = clamp((glsl.dot(normal, u.u_lightdir) + 1) / 2, 0, 1)
	local norc = glsl.mul(glsl.add(u.u_ambientColor, specular), 0.01 + facing)
	local emissive = emits[4] * u.u_emissive * math.min(math.max(0, (1 - norc[1]) * 1.2) ^ 3, 1.1)
	return glsl.mul(glsl.mix(color, emits, emissive), glsl.mix(norc, 1, emissive))
end

-- Every tile's color against the shader's at each of its corners. The glint alone differs from corner to corner.
local function compare(emits: boolean, uniforms: any, glint: number)
	local mesh = MeshBuilder.buildHex(hills(emits, false), 3, 1, 0.2)
	local step = stepOf(mesh)
	local globe = Globe.of(step)
	assert.equal(globe.count, #PlanetGrid.create(3).tiles)
	local colors: { number } = {}
	globe:shade("planet", uniforms, 0, globe.count, function(tile, color)
		colors[tile + 1] = color
	end)
	local data, size = step.vertices, mesh.vertexSize
	local distinct: { [number]: boolean } = {}
	for i, tile in globe.triangleTiles do
		local color = colors[tile + 1]
		distinct[color] = true
		local corner = globe.triangles[i * 3 - 2]
		local at = corner * size
		local function vec(from: number): glsl.Vec
			return {
				buffer.readf32(data, at + from),
				buffer.readf32(data, at + from + 4),
				buffer.readf32(data, at + from + 8),
			}
		end
		local function bytes(from: number): { number }
			local out = {}
			for n = 0, 3 do
				out[n + 1] = buffer.readu8(data, at + from + n) / 255
			end
			return out
		end
		local want = planet(vec(0), vec(12), bytes(24), if emits then bytes(28) else { 0, 0, 0, 0 }, uniforms)
		for n = 1, 3 do
			local got = color // 256 ^ (n - 1) % 256 / 255
			assert.near(got, clamp(want[n], 0, 1), glint, `triangle {i}, {n}`)
		end
	end
	local count = 0
	for _ in distinct do
		count += 1
	end
	assert.truthy(count > 100)
end

return keep({ Core }, {
	["a tile has the color the shader gives it, with its glow and its glint"] = function()
		local still = table.clone(UNIFORMS)
		compare(true, still, 0.09)
		compare(false, still, 0.09)
		-- A camera far off sees one glint over a whole tile.
		still.u_campos = { 7e4, 3e4, -5e4 }
		compare(true, still, 0.003)
		still.u_emissive = 0
		compare(true, still, 0.003)
	end,

	["the triangles are the mesh's, with indices or without"] = function()
		for _, divisions in { 3, 6 } do
			local mesh = MeshBuilder.buildHex(Color.white, divisions, 1.5)
			local step = stepOf(mesh)
			local globe = Globe.of(step)
			local grid = PlanetGrid.create(divisions)
			assert.equal(#globe.triangles, step.count)
			assert.equal(#globe.triangleTiles, step.count / 3)
			assert.equal(globe.count, #grid.tiles)
			assert.near(globe.radius, 1.5, 1e-5)
			assert.near(globe.reach, 1.5, 1e-5)
			for i, tile in globe.triangleTiles do
				-- A tile's triangles are around its middle.
				local v = grid.tiles[tile + 1].v
				for n = 1, 3 do
					local at = globe.triangles[(i - 1) * 3 + n] * 3
					local dot = globe.positions[at + 1] * v.x
						+ globe.positions[at + 2] * v.y
						+ globe.positions[at + 3] * v.z
					assert.truthy(dot / 1.5 > 0.95)
				end
			end
		end
	end,

	["clouds are lit without a glint, and keep their alpha apart"] = function()
		local mesher = hills(false, true)
		function mesher.getColor(_: any, _v: any, out: any)
			out:set(0.5, 0.6, 0.7, 0.75)
		end
		local globe = Globe.of(stepOf(MeshBuilder.buildHex(mesher, 3, 1, 0.1)))
		assert.truthy(globe.count > 100 and globe.count < #PlanetGrid.create(3).tiles, "it has holes")
		assert.near(globe.alpha, 0.75, 0.005)
		globe:shade("clouds", UNIFORMS, 0, globe.count, function(tile, color)
			local at = tile * 14
			local normal = { globe.tiles[at + 4], globe.tiles[at + 5], globe.tiles[at + 6] }
			local lit = 0.01 + clamp((glsl.dot(normal, LIGHT) + 1) / 2, 0, 1)
			for n, base in { 0.5, 0.6, 0.7 } do
				local want = base * UNIFORMS.u_ambientColor[n] * lit
				assert.near(color // 256 ^ (n - 1) % 256 / 255, clamp(want, 0, 1), 0.005)
			end
		end)
	end,

	["a mesh without colors is white, and the sun is its own color"] = function()
		local ball = Globe.of(stepOf(MeshBuilder.buildIcosphere(2, 0.7)))
		assert.near(ball.radius, 0.7, 1e-5)
		local heard = {}
		ball:shade("unlitwhite", {}, 0, ball.count, function(_, color)
			table.insert(heard, color)
		end)
		assert.equal(heard, { 0xffffff })
		local sun = Globe.of(stepOf(MeshBuilder.buildHex(Color.new(1, 0.5, 0, 1), 2, 1)))
		local count = 0
		sun:shade("unlit", {}, 0, sun.count, function(_, color)
			count += 1
			assert.equal(color, 255 + 127 * 256)
		end)
		assert.equal(count, sun.count)
	end,

	["only a color that isn't what it was is told, a part of the tiles at a time"] = function()
		local globe = Globe.of(stepOf(MeshBuilder.buildHex(hills(true, false), 3, 1, 0.2)))
		local count = 0
		local function heard()
			count += 1
		end
		globe:shade("planet", UNIFORMS, 0, 100, heard)
		assert.equal(count, 100)
		globe:shade("planet", UNIFORMS, 100, 1e6, heard)
		assert.equal(count, globe.count)
		globe:shade("planet", UNIFORMS, 0, globe.count, heard)
		assert.equal(count, globe.count)
		local turned = table.clone(UNIFORMS)
		turned.u_lightdir = glsl.normalize({ 0.5, 0.31, -0.8 })
		globe:shade("planet", turned, 0, globe.count, heard)
		assert.truthy(count > globe.count and count < globe.count * 2)
	end,
})
