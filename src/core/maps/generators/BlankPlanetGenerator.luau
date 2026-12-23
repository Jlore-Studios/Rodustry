--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/generators/BlankPlanetGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none beyond the language.

-- A planet generator that provides no weather, height, color or bases. Override generate_().
local Num = require("../../java/Num")
local PlanetGenerator = require("./PlanetGenerator")

local BlankPlanetGenerator = setmetatable({}, PlanetGenerator)
BlankPlanetGenerator.__index = BlankPlanetGenerator

export type BlankPlanetGenerator = any

function BlankPlanetGenerator.construct(self: any)
	PlanetGenerator.construct(self)
end

function BlankPlanetGenerator.new(): any
	local self = setmetatable({}, BlankPlanetGenerator)
	BlankPlanetGenerator.construct(self)
	return self
end

function BlankPlanetGenerator.addWeather(_self: any, _sector: any, _rules: any) end

function BlankPlanetGenerator.generateTilesSector(self: any, tiles: any, sec: any, params: any)
	self.tiles = tiles
	self.sector = sec
	self.rand:setSeed(Num.int32(sec.id + params.seedOffset + self.baseSeed))

	tiles:fill()

	self:generate(tiles, params)
end

return BlankPlanetGenerator
