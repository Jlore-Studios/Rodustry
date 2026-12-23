--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/NoiseMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, by how many arguments it gets.

local HexMesh = require("./HexMesh")
local HexMesher = require("./HexMesher")
local MeshBuilder = require("./MeshBuilder")
local Num = require("../../java/Num")
local Shaders = require("../Shaders")
local Simplex = require("../../arc/util/noise/Simplex")

local f32 = Num.f32

local NoiseMesh = setmetatable({}, HexMesh)
NoiseMesh.__index = NoiseMesh

local function noise(seed: number, octaves: number, persistence: number, scale: number, position: any): number
	return Simplex.noise3d(
		seed,
		octaves,
		persistence,
		scale,
		f32(5 + position.x),
		f32(5 + position.y),
		f32(5 + position.z)
	)
end

-- NoiseMesh(planet, seed, divisions, color, radius, octaves, persistence, scale, mag), and the two-color variant,
-- NoiseMesh(planet, seed, divisions, radius, octaves, persistence, scale, mag, color1, color2, coct, cper, cscl, cthresh).
function NoiseMesh.new(planet: any, seed: number, divisions: number, a: any, b: number, ...: any): any
	local color1: any, color2: any = nil, nil
	local radius, octaves, persistence, scale, mag
	local coct, cper, cscl, cthresh
	if type(a) == "number" then
		radius, octaves = a, b
		persistence, scale, mag, color1, color2, coct, cper, cscl, cthresh = ...
	else
		color1, radius = a, b
		octaves, persistence, scale, mag = ...
	end
	local self: any = setmetatable({}, NoiseMesh)
	self.planet = planet
	self.shader = Shaders.planet
	local mesher: any = table.clone(HexMesher)
	function mesher.getHeight(_: any, position: any): number
		return f32(noise(Num.int32(7 + seed), octaves, persistence, scale, position) * mag)
	end
	function mesher.getColor(_: any, position: any, out: any)
		if color2 == nil then
			out:set(color1)
		else
			local value = noise(Num.int32(8 + seed), coct, cper, cscl, position)
			out:set(if value > cthresh then color2 else color1)
		end
	end
	self.mesh = MeshBuilder.buildHex(mesher, divisions, radius, f32(0.2))
	return self
end

return NoiseMesh
