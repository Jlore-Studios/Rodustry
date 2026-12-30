--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/SunMesh.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: its varargs are a Luau array, and with SunMesh.later, a host's switch, it is made when it is first drawn.

local HexMesh = require("./HexMesh")
local HexMesher = require("./HexMesher")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PlanetGrid = require("./PlanetGrid")
local Shaders = require("../Shaders")
local Simplex = require("../../arc/util/noise/Simplex")

local SunMesh = setmetatable({}, HexMesh)
SunMesh.__index = SunMesh

-- Whether a sun's mesh, which takes as long as a planet's, waits until it is drawn or a host has it made (SunMesh.make). Off, as upstream's.
SunMesh.later = false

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
	local function make()
		HexMesh.construct(self, planet, mesher, divisions, Shaders.unlit)
	end
	if SunMesh.later then
		self.unmade = make
	else
		make()
	end
	return self
end

-- Not upstream's: makes what waits, if it does.
function SunMesh.make(self: any)
	local make = self.unmade
	if make ~= nil then
		self.unmade = nil
		make()
		-- The grid that it shares with the planets' meshes.
		PlanetGrid.release()
	end
end

function SunMesh.render(self: any, params: any, projection: any, transform: any)
	self:make()
	if self.mesh == nil then
		-- Disposed before anybody saw it.
		return
	end
	HexMesh.render(self, params, projection, transform)
end

function SunMesh.dispose(self: any)
	self.unmade = nil
	if self.mesh ~= nil then
		HexMesh.dispose(self)
	end
end

return SunMesh
