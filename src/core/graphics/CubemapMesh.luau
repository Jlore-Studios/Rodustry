--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/CubemapMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a cubemap is the name of its folder, for the host to draw.

-- A box around the camera that shows a cubemap: the stars around the planets. The map is { name = "cubemaps/stars/" },
-- the folder of upstream's assets with its six sides (right, left, top, bottom, front and back). Its filter is linear.
local Gl = require("../arc/graphics/Gl")
local Mesh = require("../arc/graphics/Mesh")
local Shader = require("../arc/graphics/gl/Shader")
local VertexAttribute = require("../arc/graphics/VertexAttribute")

local CubemapMesh = {}
CubemapMesh.__index = CubemapMesh

export type CubemapMesh = any

-- stylua: ignore
local vertices = {
	-1, 1, -1, -1, -1, -1, 1, -1, -1, 1, -1, -1, 1, 1, -1, -1, 1, -1,
	-1, -1, 1, -1, -1, -1, -1, 1, -1, -1, 1, -1, -1, 1, 1, -1, -1, 1,
	1, -1, -1, 1, -1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, 1, -1, -1,
	-1, -1, 1, -1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, 1, -1, -1, 1,
	-1, 1, -1, 1, 1, -1, 1, 1, 1, 1, 1, 1, -1, 1, 1, -1, 1, -1,
	-1, -1, -1, -1, -1, 1, 1, -1, -1, 1, -1, -1, -1, -1, 1, 1, -1, 1,
}

function CubemapMesh.new(map: any): CubemapMesh
	local mesh = Mesh.new(true, #vertices, 0, { VertexAttribute.position3 })
	mesh:getVerticesBuffer():setLimit(#vertices)
	mesh:getVerticesBuffer():put(vertices, 0, #vertices)
	return setmetatable({ map = map, mesh = mesh, shader = Shader.new("cubemap") }, CubemapMesh)
end

function CubemapMesh.setCubemap(self: CubemapMesh, map: any)
	self.map = map
end

function CubemapMesh.render(self: CubemapMesh, projection: any)
	Gl.bindTexture(self.map)
	self.shader:bind()
	self.shader:setUniformi("u_cubemap", 0)
	self.shader:setUniformMatrix4("u_proj", projection.val)
	self.mesh:render(self.shader, Gl.triangles)
end

function CubemapMesh.dispose(self: CubemapMesh)
	self.mesh:dispose()
end

return CubemapMesh
