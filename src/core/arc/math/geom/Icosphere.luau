--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/math/geom/Icosphere.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step.

-- The faces hold indices of vertices from 0, as Java's do.
local FloatSeq = require("../../struct/FloatSeq")
local IntSeq = require("../../struct/IntSeq")
local Mathf = require("../Mathf")
local MeshResult = require("./MeshResult")
local Num = require("../../../java/Num")
local Vec3 = require("./Vec3")

local f32 = Num.f32

local function v(x: number, y: number, z: number): Vec3.Vec3
	return Vec3.new(x, y, z):nor()
end

local t = f32(f32(Mathf.sqrt(5) - 1) / 2)
-- stylua: ignore
local baseVert = {
	v(-1, -t, 0), v(0, 1, t), v(0, 1, -t), v(1, t, 0), v(1, -t, 0), v(0, -1, -t), v(0, -1, t), v(t, 0, 1), v(-t, 0, 1),
	v(t, 0, -1), v(-t, 0, -1), v(-1, t, 0),
}
-- stylua: ignore
local baseFace = {
	{3, 7, 1}, {4, 7, 3}, {6, 7, 4}, {8, 7, 6}, {7, 8, 1}, {9, 4, 3}, {2, 9, 3}, {2, 3, 1}, {11, 2, 1}, {10, 2, 11},
	{10, 9, 2}, {9, 5, 4}, {6, 4, 5}, {0, 6, 5}, {0, 11, 8}, {11, 1, 8}, {10, 0, 5}, {10, 5, 9}, {0, 8, 6}, {0, 10, 11},
}

local Icosphere = {}

-- Adds the vertex halfway between two others, on the sphere. Returns its index.
local function halfway(from: number, to: number, vertices: FloatSeq.FloatSeq): number
	local x = f32(vertices:get(3 * from) + vertices:get(3 * to))
	local y = f32(vertices:get(3 * from + 1) + vertices:get(3 * to + 1))
	local z = f32(vertices:get(3 * from + 2) + vertices:get(3 * to + 2))
	local length = Vec3.len(x, y, z)
	local index = vertices.size // 3
	vertices:add(f32(x / length), f32(y / length), f32(z / length))
	return index
end

local function subdivide(
	v1: number,
	v2: number,
	v3: number,
	vertices: FloatSeq.FloatSeq,
	faces: IntSeq.IntSeq,
	level: number
)
	if level == 0 then
		faces:add(v1, v2, v3)
	else
		local indexA = halfway(v1, v2, vertices)
		local indexB = halfway(v3, v2, vertices)
		local indexC = halfway(v1, v3, vertices)

		subdivide(v1, indexA, indexC, vertices, faces, level - 1)
		subdivide(indexA, v2, indexB, vertices, faces, level - 1)
		subdivide(indexC, indexB, v3, vertices, faces, level - 1)
		subdivide(indexA, indexB, indexC, vertices, faces, level - 1)
	end
end

function Icosphere.create(level: number): MeshResult.MeshResult
	local data = MeshResult.new()

	for _, vert in baseVert do
		data.vertices:add(vert.x, vert.y, vert.z)
	end

	for _, f in baseFace do
		subdivide(f[1], f[2], f[3], data.vertices, data.indices, level)
	end

	return data
end

return Icosphere
