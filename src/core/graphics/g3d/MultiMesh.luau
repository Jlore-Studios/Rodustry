--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/MultiMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: its varargs are a Luau array.

local MultiMesh = {}
MultiMesh.__index = MultiMesh

function MultiMesh.new(meshes: { any }): any
	return setmetatable({ meshes = meshes }, MultiMesh)
end

function MultiMesh.render(self: any, params: any, projection: any, transform: any)
	for _, v in self.meshes do
		v:render(params, projection, transform)
	end
end

function MultiMesh.dispose(self: any)
	for _, mesh in self.meshes do
		mesh:dispose()
	end
end

return MultiMesh
