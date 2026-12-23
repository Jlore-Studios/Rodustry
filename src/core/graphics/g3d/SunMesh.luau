--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/SunMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: its varargs are a Luau array.

local HexMesh = require("./HexMesh")
local HexMesher = require("./HexMesher")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Shaders = require("../Shaders")
local Simplex = require("../../arc/util/noise/Simplex")

local SunMesh = setmetatable({}, HexMesh)
SunMesh.__index = SunMesh

-- octaves to mag are doubles.
function SunMesh.new(
	planet: any,
	divisions: number,
	octaves: number,
	persistence: number,
	scl: number,
	pow: number,
	mag: number,
	colorScale: number,
	colors: { any }
): any
	local mesher: any = table.clone(HexMesher)
	function mesher.getColor(_: any, position: any, out: any)
		local noise = Simplex.noise3d(0, octaves, persistence, scl, position.x, position.y, position.z)
		local height = math.pow(noise, pow) * mag
		out:set(colors[Mathf.clamp(Num.toInt(height * #colors), 0, #colors - 1) + 1]):mul(colorScale)
	end
	local self = setmetatable({}, SunMesh)
	HexMesh.construct(self, planet, mesher, divisions, Shaders.unlit)
	return self
end

return SunMesh
