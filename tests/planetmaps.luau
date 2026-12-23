--!strict
-- Rodustry: original file (GPL-3.0).
-- What the specs of the planets' generators share: the vectors of data/upstream/vectors/planets.json, a planet's
-- generator set up as the content's is, and a map's rows and a building's bytes as Java
-- hashes them.

local fs = require("@lune/fs")
local json = require("../tools/json")
local AsteroidGenerator = require("../src/core/maps/planet/AsteroidGenerator")
local ByteArrayOutputStream = require("../src/core/java/ByteArrayOutputStream")
local DataOutputStream = require("../src/core/java/DataOutputStream")
local ErekirPlanetGenerator = require("../src/core/maps/planet/ErekirPlanetGenerator")
local Num = require("../src/core/java/Num")
local SerpuloPlanetGenerator = require("../src/core/maps/planet/SerpuloPlanetGenerator")
local TantrosPlanetGenerator = require("../src/core/maps/planet/TantrosPlanetGenerator")
local Writes = require("../src/core/arc/util/io/Writes")

local planetmaps = {}

local vectors = json.decode(fs.readFile("data/upstream/vectors/planets.json"))
planetmaps.vectors = vectors

local float = Num.intBitsToFloat

function planetmaps.generatorOf(planet: string): any
	if planet == "serpulo" then
		return SerpuloPlanetGenerator.new()
	elseif planet == "erekir" then
		return ErekirPlanetGenerator.new()
	elseif planet == "tantros" then
		return TantrosPlanetGenerator.new()
	end
	local generator = AsteroidGenerator.new()
	for name, value in vectors.asteroids[planet] do
		generator[name] = if value[1] == "F" then float(value[2]) else value[2]
	end
	return generator
end

-- The rows of a map as Java hashes them, by the ids of its floors, overlays and blocks.
function planetmaps.rowsOf(tiles: any): { number }
	local rows = {}
	for y = 0, tiles.height - 1 do
		local hash = 1
		for x = 0, tiles.width - 1 do
			local tile = tiles:getn(x, y)
			hash = (hash * 31 + tile:floorID()) % 4294967296
			hash = (hash * 31 + tile:overlayID()) % 4294967296
			hash = (hash * 31 + tile:blockID()) % 4294967296
		end
		rows[y + 1] = Num.int32(hash)
	end
	return rows
end

-- Java's Arrays.hashCode of a building's bytes, as it is saved.
function planetmaps.hashOf(build: any): number
	local stream = ByteArrayOutputStream.new()
	build:writeAll(Writes.new(DataOutputStream.new(stream)))
	local bytes = stream:toByteArray()
	local hash = 1
	for i = 0, buffer.len(bytes) - 1 do
		hash = (hash * 31 + buffer.readi8(bytes, i)) % 4294967296
	end
	return Num.int32(hash)
end

return planetmaps
