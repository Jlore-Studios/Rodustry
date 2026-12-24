--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/MeshBuilder.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step; buildHex's overloads dispatch on arguments.

-- Builds the planets' meshes: a sphere, a planet's surface of hexagons, and the outlines of its sectors.
--
-- The translation:
--   - Upstream packs a normal into one number where there is OpenGL 3. The port has none (Core.gl30), so normals are
--     three floats, as they are upstream without it.
--   - buildHex is synchronized upstream, and keeps its heights in an array that it uses again. Here each call has its own.
local Color = require("../../arc/graphics/Color")
local Gl = require("../../arc/graphics/Gl")
local HexMesher = require("./HexMesher")
local Icosphere = require("../../arc/math/geom/Icosphere")
local Mesh = require("../../arc/graphics/Mesh")
local Num = require("../../java/Num")
local PlanetGrid = require("./PlanetGrid")
local Threads = require("../../arc/util/Threads")
local Vec3 = require("../../arc/math/geom/Vec3")
local VertexAttribute = require("../../arc/graphics/VertexAttribute")

local f32 = Num.f32

local MeshBuilder = {}

local function begin(vertices: number, indices: number, normal: boolean, emissive: boolean, color: boolean?): any
	local attributes: { any } = { VertexAttribute.position3 }

	if normal then
		table.insert(attributes, VertexAttribute.normal)
	end

	if color ~= false then
		table.insert(attributes, VertexAttribute.color)
	end

	if emissive then
		table.insert(attributes, VertexAttribute.new(4, Gl.unsignedByte, true, "a_emissive"))
	end

	local mesh = Mesh.new(true, vertices, indices, attributes)

	mesh:getVerticesBuffer():setLimit(mesh:getVerticesBuffer():capacity())
	mesh:getVerticesBuffer():setPosition(0)

	if indices > 0 then
		mesh:getIndicesBuffer():setLimit(mesh:getIndicesBuffer():capacity())
		mesh:getIndicesBuffer():setPosition(0)
	end

	return mesh
end

local function end_(mesh: any): any
	mesh:getVerticesBuffer():setLimit(mesh:getVerticesBuffer():position())
	if mesh:getNumIndices() > 0 then
		mesh:getIndicesBuffer():setLimit(mesh:getIndicesBuffer():position())
	end

	return mesh
end

-- Note that the resulting icosphere does not have normals or a color.
function MeshBuilder.buildIcosphere(divisions: number, radius: number): any
	local result = Icosphere.create(divisions)

	local mesh = begin(result.vertices.size // 3, result.indices.size, false, false, false)

	if result.vertices.size >= 65535 then
		error(
			"RuntimeException: Due to index size limits, only meshes with a maximum of 65535 vertices are supported. If you want more than that, make your own non-indexed mesh builder.",
			2
		)
	end

	local items = result.vertices.items
	for i = 1, result.vertices.size do
		items[i] = f32(items[i] * radius)
	end

	mesh:getVerticesBuffer():put(items, 0, result.vertices.size)
	mesh:getIndicesBuffer():put(result.indices.items, 0, result.indices.size)

	return end_(mesh)
end

function MeshBuilder.buildPlanetGrid(grid: any, color: any, scale: number): any
	local mesh = begin(#grid.tiles * 12, 0, false, false)

	local col = color:toFloatBits()
	local floats = { 0, 0, 0, 0, 0, 0, 0, 0 }

	for _, tile in grid.tiles do
		local c = tile.corners

		for i = 1, #c do
			local v1 = c[i].v
			local v2 = c[i % #c + 1].v

			floats[1] = f32(v1.x * scale)
			floats[2] = f32(v1.y * scale)
			floats[3] = f32(v1.z * scale)
			floats[4] = col

			floats[5] = f32(v2.x * scale)
			floats[6] = f32(v2.y * scale)
			floats[7] = f32(v2.z * scale)
			floats[8] = col

			mesh:getVerticesBuffer():put(floats)
		end
	end

	return end_(mesh)
end

local function setNormal(
	v1x: number,
	v1y: number,
	v1z: number,
	v2x: number,
	v2y: number,
	v2z: number,
	v3x: number,
	v3y: number,
	v3z: number,
	out: any
)
	local x, y, z = f32(v2x - v1x), f32(v2y - v1y), f32(v2z - v1z)
	local vx, vy, vz = f32(v3x - v1x), f32(v3y - v1y), f32(v3z - v1z)

	local cx = f32(f32(y * vz) - f32(z * vy))
	local cy = f32(f32(z * vx) - f32(x * vz))
	local cz = f32(f32(x * vy) - f32(y * vx))

	out:set(cx, cy, cz):nor()
end

local function vert(mesh: any, floats: { number }, v: any, height: number, normal: any, color: number, emissive: number)
	floats[1] = f32(v.x * height)
	floats[2] = f32(v.y * height)
	floats[3] = f32(v.z * height)

	floats[4] = normal.x
	floats[5] = normal.y
	floats[6] = normal.z

	floats[7] = color
	if #floats > 7 then
		floats[8] = emissive
	end

	mesh:getVerticesBuffer():put(floats)
end

local planetGenerator: any = nil

-- mesher instanceof PlanetGenerator. That module needs the game's, so it is required on first use.
local function isPlanetGenerator(mesher: any): boolean
	if planetGenerator == nil then
		planetGenerator = (require :: any)("../../maps/generators/PlanetGenerator")
	end
	local class = getmetatable(mesher)
	while class ~= nil do
		if class == planetGenerator then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

-- buildHex(mesher, divisions, radius, intensity), or buildHex(color, divisions, radius) for a sphere of one color.
function MeshBuilder.buildHex(a: any, divisions: number, radius: number, intensity: number?): any
	local mesher, strength = a, intensity
	if getmetatable(a) == Color then
		mesher, strength = table.clone(HexMesher) :: any, 0
		function mesher.getColor(_: any, _position: any, out: any)
			out:set(a)
		end
	end
	local scale: number = strength :: number
	local grid = PlanetGrid.create(divisions)

	if isPlanetGenerator(mesher) then
		mesher.seed = mesher.baseSeed
	end

	local emit = mesher:isEmissive()

	local indexed = #grid.tiles * 6 < 65535

	local mesh = begin(
		if indexed then #grid.tiles * 6 else #grid.tiles * 12,
		if indexed then #grid.tiles * 4 * 3 else 0,
		true,
		emit
	)

	-- cache heights in an array to prevent redundant calls to getHeight
	local heights = table.create(#grid.corners, 0)
	for i, corner in grid.corners do
		heights[i] = f32(f32(1 + f32(mesher:getHeight(corner.v) * scale)) * radius)
		Threads.rest()
	end
	local position = 0

	local shorts = table.create(12, 0)
	local floats = table.create(if emit then 8 else 7, 0)
	local nor = Vec3.new()

	local tmpCol = Color.new()
	-- SerpuloPlanetGenerator.glows
	local glows = if emit and mesher.glows ~= nil then mesher:glows() else nil

	for _, tile in grid.tiles do
		-- A planet has thousands, and takes a second.
		Threads.rest()
		if mesher:skip(tile.v) then
			continue
		end

		local c = tile.corners

		local h1 = heights[c[1].id + 1]
		local h2 = heights[c[3].id + 1]
		local h3 = heights[c[5].id + 1]

		local v1 = c[1].v
		local v2 = c[3].v
		local v3 = c[5].v

		setNormal(
			f32(v1.x * h1),
			f32(v1.y * h1),
			f32(v1.z * h1),
			f32(v2.x * h2),
			f32(v2.y * h2),
			f32(v2.z * h2),
			f32(v3.x * h3),
			f32(v3.y * h3),
			f32(v3.z * h3),
			nor
		)

		tmpCol:set(1, 1, 1, 1)
		mesher:getColor(tile.v, tmpCol)
		local color = tmpCol:toFloatBits()

		local emissive = 0

		if emit then
			tmpCol:set(0, 0, 0, 0)
			mesher:getEmissiveColor(tile.v, tmpCol, glows)
			emissive = tmpCol:toFloatBits()
		end

		if indexed then
			for _, corner in c do
				vert(mesh, floats, corner.v, heights[corner.id + 1], nor, color, emissive)
			end

			-- A fan of triangles from the first corner.
			for i = 0, #c - 3 do
				shorts[i * 3 + 1] = position
				shorts[i * 3 + 2] = position + i + 1
				shorts[i * 3 + 3] = position + i + 2
			end

			mesh:getIndicesBuffer():put(shorts, 0, (#c - 2) * 3)

			position += #c
		else
			for i = 2, #c - 1 do
				for _, corner in { c[1], c[i], c[i + 1] } do
					vert(mesh, floats, corner.v, heights[corner.id + 1], nor, color, emissive)
				end
			end
		end
	end

	return end_(mesh)
end

return MeshBuilder
