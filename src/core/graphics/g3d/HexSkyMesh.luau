--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/HexSkyMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: nothing but Luau's classes.

local Gl = require("../../arc/graphics/Gl")
local HexMesher = require("./HexMesher")
local Mat3D = require("../../arc/math/geom/Mat3D")
local Mathf = require("../../arc/math/Mathf")
local MeshBuilder = require("./MeshBuilder")
local Num = require("../../java/Num")
local PlanetMesh = require("./PlanetMesh")
local Shaders = require("../Shaders")
local Simplex = require("../../arc/util/noise/Simplex")
local Time = require("../../arc/util/Time")
local Vec3 = require("../../arc/math/geom/Vec3")

local f32 = Num.f32

local HexSkyMesh = setmetatable({}, PlanetMesh)
HexSkyMesh.__index = HexSkyMesh

local mat = (Mat3D :: any).new()

-- HexSkyMesh() leaves everything unset, and speed 0.
function HexSkyMesh.new(
	planet: any?,
	seed: number?,
	speed: number?,
	radius: number?,
	divisions: number?,
	color: any?,
	octaves: number?,
	persistence: number?,
	scl: number?,
	thresh: number?
): any
	local self: any = setmetatable({ speed = speed or 0 }, HexSkyMesh)
	if planet == nil then
		return self
	end
	local mesher: any = table.clone(HexMesher)
	function mesher.getHeight(_: any, _position: any): number
		return 1
	end
	function mesher.getColor(_: any, _position: any, out: any)
		out:set(color)
	end
	function mesher.skip(_: any, position: any): boolean
		return Simplex.noise3d(
			Num.int32(7 + (seed :: number)),
			octaves :: number,
			persistence :: number,
			scl :: number,
			position.x,
			f32(position.y * 3),
			position.z
		) >= (thresh :: number)
	end
	PlanetMesh.construct(
		self,
		planet,
		MeshBuilder.buildHex(mesher, divisions :: number, planet.radius, radius :: number),
		Shaders.clouds
	)
	return self
end

function HexSkyMesh.relRot(self: any): number
	return f32(f32(Time.globalTime * self.speed) / 40)
end

function HexSkyMesh.render(self: any, params: any, projection: any, _transform: any)
	-- don't waste performance rendering 0-alpha clouds
	if params.planet == self.planet and Mathf.zero(f32(1 - params.uiAlpha), f32(0.01)) then
		return
	end

	self:preRender(params)
	self.shader:bind()
	self.shader:setUniformMatrix4("u_proj", projection.val)
	self.shader:setUniformMatrix4(
		"u_trans",
		mat:setToTranslation(self.planet.position):rotate(Vec3.Y, f32(self.planet:getRotation() + self:relRot())).val
	)
	self.shader:apply()
	self.mesh:render(self.shader, Gl.triangles)
end

function HexSkyMesh.preRender(self: any, params: any)
	local planet, clouds = self.planet, Shaders.clouds
	clouds.planet = planet
	clouds.lightDir
		:set(planet.solarSystem.position)
		:sub(planet.position)
		:rotate(Vec3.Y, f32(planet:getRotation() + self:relRot()))
		:nor()
	clouds.ambientColor:set(planet.solarSystem.lightColor)
	clouds.alpha = if params.planet == planet then f32(1 - params.uiAlpha) else 1
end

return HexSkyMesh
