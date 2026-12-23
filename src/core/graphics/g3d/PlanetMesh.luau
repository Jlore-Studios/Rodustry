--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/PlanetMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: nothing but Luau's classes.

-- Defines a mesh that is rendered for a planet. Subclasses provide a mesh and a shader.
local Gl = require("../../arc/graphics/Gl")

local PlanetMesh = {}
PlanetMesh.__index = PlanetMesh

export type PlanetMesh = any

-- PlanetMesh(planet, mesh, shader), and PlanetMesh() for a subclass that sets them itself.
function PlanetMesh.construct(self: PlanetMesh, planet: any?, mesh: any?, shader: any?)
	self.planet = planet
	self.mesh = mesh
	self.shader = shader
end

function PlanetMesh.new(planet: any?, mesh: any?, shader: any?): PlanetMesh
	local self = setmetatable({}, PlanetMesh)
	PlanetMesh.construct(self, planet, mesh, shader)
	return self
end

-- Should be overridden to set up any shader parameters such as planet position, normals, etc.
function PlanetMesh.preRender(_self: PlanetMesh, _params: any) end

function PlanetMesh.render(self: PlanetMesh, params: any, projection: any, transform: any)
	if self.mesh:isDisposed() then
		return
	end

	self:preRender(params)
	self.shader:bind()
	self.shader:setUniformMatrix4("u_proj", projection.val)
	self.shader:setUniformMatrix4("u_trans", transform.val)
	self.shader:apply()
	self.mesh:render(self.shader, Gl.triangles)
end

function PlanetMesh.dispose(self: PlanetMesh)
	self.mesh:dispose()
end

return PlanetMesh
