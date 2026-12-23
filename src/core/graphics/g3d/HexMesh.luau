--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/HexMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, by how many arguments it gets.

local MeshBuilder = require("./MeshBuilder")
local Num = require("../../java/Num")
local PlanetMesh = require("./PlanetMesh")
local Shaders = require("../Shaders")
local Vec3 = require("../../arc/math/geom/Vec3")

local f32 = Num.f32

local HexMesh = setmetatable({}, PlanetMesh)
HexMesh.__index = HexMesh

-- HexMesh(planet, divisions), HexMesh(planet, mesher, divisions, shader), and HexMesh() for a subclass that sets its
-- fields itself.
function HexMesh.construct(self: any, planet: any?, mesher: any?, divisions: number?, shader: any?)
	if planet == nil then
		return
	end
	if divisions == nil then
		mesher, divisions, shader = planet.generator, mesher, Shaders.planet
	end
	PlanetMesh.construct(
		self,
		planet,
		MeshBuilder.buildHex(mesher, divisions :: number, planet.radius, f32(0.2)),
		shader
	)
end

function HexMesh.new(planet: any?, mesher: any?, divisions: number?, shader: any?): any
	local self = setmetatable({}, HexMesh)
	HexMesh.construct(self, planet, mesher, divisions, shader)
	return self
end

function HexMesh.preRender(self: any, _params: any)
	local planet, shader = self.planet, Shaders.planet
	shader.planet = planet
	shader.emissive = planet.generator ~= nil and planet.generator:isEmissive()
	shader.lightDir:set(planet.solarSystem.position):sub(planet.position):rotate(Vec3.Y, planet:getRotation()):nor()
	shader.ambientColor:set(planet.solarSystem.lightColor)
end

return HexMesh
