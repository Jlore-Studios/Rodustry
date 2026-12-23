--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/MatMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: nothing but Luau's classes.

-- A GenericMesh that wraps and applies an additional transform to a generic mesh.
local Mat3D = require("../../arc/math/geom/Mat3D")

local MatMesh = {}
MatMesh.__index = MatMesh

local tmp = (Mat3D :: any).new()

function MatMesh.new(mesh: any, mat: any): any
	return setmetatable({ mesh = mesh, mat = mat }, MatMesh)
end

function MatMesh.render(self: any, params: any, projection: any, transform: any)
	self.mesh:render(params, projection, tmp:set(transform):mul(self.mat))
end

function MatMesh.dispose(self: any)
	self.mesh:dispose()
end

return MatMesh
