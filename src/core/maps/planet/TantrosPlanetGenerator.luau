--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/planet/TantrosPlanetGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but the core, which Schematics places.

-- Tantros's sectors: mats and dark sand under water.
--
-- Partial (port/status.json): generate_ errors "not yet ported" at its end, where Schematics places the core.
local Blocks = require("../../content/Blocks")
local Color = require("../../arc/graphics/Color")
local Geometry = require("../../arc/math/geom/Geometry")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PlanetGenerator = require("../generators/PlanetGenerator")
local Simplex = require("../../arc/util/noise/Simplex")
local Tmp = require("../../arc/util/Tmp")
local Vars = require("../../Vars")

local f32, toInt = Num.f32, Num.toInt

local TantrosPlanetGenerator = setmetatable({}, PlanetGenerator)
TantrosPlanetGenerator.__index = TantrosPlanetGenerator

export type TantrosPlanetGenerator = any

local function placeLaunchLoadout(_x: number, _y: number)
	error("TantrosPlanetGenerator: not yet ported (Schematics)", 2)
end

function TantrosPlanetGenerator.construct(self: any)
	PlanetGenerator.construct(self)
	self.c1, self.c2 = Color.valueOf("5057a6"), Color.valueOf("272766")

	self.arr = {
		{ Blocks.redmat, Blocks.redmat, Blocks.darksand, Blocks.bluemat, Blocks.bluemat },
	}

	self.baseSeed = 1
end

function TantrosPlanetGenerator.new(): any
	local self = setmetatable({}, TantrosPlanetGenerator)
	TantrosPlanetGenerator.construct(self)
	return self
end

function TantrosPlanetGenerator.getHeight(_self: any, _position: any): number
	return 0
end

function TantrosPlanetGenerator.getColor(self: any, position: any, out: any)
	local depth = f32(Simplex.noise3d(self.seed, 2, 0.56, f32(1.7), position.x, position.y, position.z) / 2)
	out:set(self.c1):lerp(self.c2, Mathf.clamp(Mathf.round(depth, f32(0.15)))):aFloat(f32(1 - f32(0.2)))
end

function TantrosPlanetGenerator.getSizeScl(_self: any): number
	return 2000
end

-- no weather... yet
function TantrosPlanetGenerator.addWeather(_self: any, _sector: any, _rules: any) end

function TantrosPlanetGenerator.genTile(self: any, position: any, tile: any)
	local rand = self.rand
	tile.floor = self:getBlock(position)

	if tile.floor == Blocks.redmat and rand:chance(0.1) then
		tile.block = Blocks.redweed
	end

	if tile.floor == Blocks.bluemat and rand:chance(0.03) then
		tile.block = Blocks.purbush
	end

	if tile.floor == Blocks.bluemat and rand:chance(0.002) then
		tile.block = Blocks.yellowCoral
	end
end

function TantrosPlanetGenerator.generate_(self: any)
	local world = Vars.world
	self:pass(function(x: number, y: number)
		local max = 0
		for _, p in Geometry.d8Field do
			max = math.max(max, world:getDarkness(x + p.x, y + p.y))
		end
		if max > 0 then
			self.block = self.floor:asFloor().wall
		end

		-- Upstream asks noise(x, y, 40, 1) > 0.9 here, and does nothing with it.
	end)

	placeLaunchLoadout(self.width // 2, self.height // 2)
end

function TantrosPlanetGenerator.rawHeight(self: any, position: any): number
	return Simplex.noise3d(self.seed, 8, f32(0.7), 1, position.x, position.y, position.z)
end

function TantrosPlanetGenerator.getBlock(self: any, positionOr: any): any
	local position = positionOr
	local height = self:rawHeight(position)
	Tmp.v31:set(position)
	position = Tmp.v33:set(position):scl(2)
	local temp = Simplex.noise3d(self.seed, 8, 0.6, 0.5, position.x, f32(position.y + 99), position.z)
	height = f32(height * f32(1.2))
	height = Mathf.clamp(height)

	-- Both indices are clamped by the inner array's length, as upstream has it.
	local arr = self.arr
	local columns = #arr[1]
	return arr[Mathf.clampInt(toInt(f32(temp * #arr)), 0, columns - 1) + 1][Mathf.clampInt(
		toInt(f32(height * columns)),
		0,
		columns - 1
	) + 1]
end

return TantrosPlanetGenerator
