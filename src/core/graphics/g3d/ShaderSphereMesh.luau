--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/ShaderSphereMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: nothing but Luau's classes.

local MeshBuilder = require("./MeshBuilder")
local PlanetMesh = require("./PlanetMesh")

local ShaderSphereMesh = setmetatable({}, PlanetMesh)
ShaderSphereMesh.__index = ShaderSphereMesh

function ShaderSphereMesh.new(planet: any, shader: any, divisions: number): any
	local self = setmetatable({}, ShaderSphereMesh)
	PlanetMesh.construct(self, planet, MeshBuilder.buildIcosphere(divisions, planet.radius), shader)
	return self
end

return ShaderSphereMesh
