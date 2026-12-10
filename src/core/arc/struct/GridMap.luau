--!strict
-- Rodustry: derived from Arc arc-core/src/arc/struct/GridMap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau.

-- A 2-dimensional hashmap that stores objects using an x/y coordinate.
--
-- Each (x, y) is the LongMap key ((long)x << 32) | (y & 0xffffffffL): x's 32 bits are its high half and y's its low
-- half. get(x, y) and get(x, y, defaultValue) are one method: with a third argument, nil or not, a missing coordinate
-- returns it, as Java's get(int, int, T) does.
local LongMap = require("./LongMap")

local TWO32 = 4294967296

local GridMap = {}
GridMap.__index = GridMap

type Fields = {
	map: LongMap.LongMap,
}

export type GridMap = typeof(setmetatable({} :: Fields, GridMap))

-- Java's x instanceof GridMap.
function GridMap.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == GridMap
end

function GridMap.new(): GridMap
	return setmetatable({ map = LongMap.new() } :: Fields, GridMap)
end

-- Java's static getHash(x, y), as hi, lo.
local function getHash(x: number, y: number): (number, number)
	return x % TWO32, y % TWO32
end

-- get(x, y): the value at (x, y), or nil. get(x, y, defaultValue): defaultValue if nothing is at (x, y); a coordinate
-- mapped to nil gives nil.
function GridMap.get(self: GridMap, x: number, y: number, ...: any): any
	local hi, lo = getHash(x, y)
	if select("#", ...) > 0 and not self.map:containsKey(hi, lo) then
		return (...)
	end
	return self.map:get(hi, lo)
end

function GridMap.containsKey(self: GridMap, x: number, y: number): boolean
	return self.map:containsKey(getHash(x, y))
end

function GridMap.put(self: GridMap, x: number, y: number, t: any)
	local hi, lo = getHash(x, y)
	self.map:put(hi, lo, t)
end

function GridMap.remove(self: GridMap, x: number, y: number)
	self.map:remove(getHash(x, y))
end

-- The map's values iterator (LongMap's values()).
function GridMap.values(self: GridMap): any
	return self.map:values()
end

-- The map's keys iterator (LongMap's keys()): each key is ((long)x << 32) | (y & 0xffffffffL), as hi, lo.
function GridMap.keys(self: GridMap): any
	return self.map:keys()
end

function GridMap.clear(self: GridMap)
	self.map:clear()
end

function GridMap.size(self: GridMap): number
	return self.map.size
end

return GridMap
