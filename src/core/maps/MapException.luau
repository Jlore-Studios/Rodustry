--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/MapException.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a table to raise with error(), printing as Java's does.

-- What a map that can't be played raises, with the map.
local MapException = {}
MapException.__index = MapException

export type MapException = typeof(setmetatable({} :: { map: any, message: string }, MapException))

function MapException.new(map: any, s: string): MapException
	return setmetatable({ map = map, message = s }, MapException)
end

function MapException.getMessage(self: MapException): string
	return self.message
end

function MapException.toString(self: MapException): string
	return `mindustry.maps.MapException: {self.message}`
end

MapException.__tostring = MapException.toString

return MapException
