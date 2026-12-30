--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/Edges.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the three getFacingEdge forms are one dispatching function, and polygons are made on demand.

-- The tiles around a block: for each block size, the ring of points just outside it (sorted by
-- angle) and the same ring clamped onto the block, plus the pixel-circle polygons the
-- renderer walks. The rings are built when this module loads, as upstream's static block
-- builds them, a polygon when it is first asked for, and getEdges and getInsideEdges hand out the shared arrays themselves, as
-- Java's do (Java's edges[j] is edges[j + 1] here).
--
-- The translation:
-- - getFacingEdge has three forms upstream: (Building, Building), (Tile, Tile) and
--   (Block, tilex, tiley, Tile). One function covers them: the Block form by its two numbers,
--   and a Tile first argument (its class is Tile) from a Building one (it carries a tile and
--   answers tileX and tileY).
-- - A size outside 0..maxBlockSize errors with upstream's RuntimeException texts, and size 0,
--   which reads slot -1 in Java, errors as Java's array does. The same for a polygon radius
--   outside 1..12.
-- - Arrays.sort with Float.compare is TimSort.sort with Obj.compareTo, Java's stable order.
-- The tables are held to Java's by data/upstream/vectors/edges.json.
local Geometry = require("../arc/math/geom/Geometry")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Point2 = require("../arc/math/geom/Point2")
local TimSort = require("../arc/struct/TimSort")
local Vars = require("../Vars")

local f32 = Num.f32
local toInt = Num.toInt

local Edges = {}

local maxRadius = 12
local maxBlockSize = Vars.maxBlockSize

-- Java's edges[size - 1] and edgeInside[size - 1], and polygons[(int)(radius * 2) - 1]: Luau
-- arrays from 1, so edges[size] here is Java's edges[size - 1].
local edges: { { any } } = {}
local edgeInside: { { any } } = {}
local polygons: { { any } } = {}

for i = 0, maxBlockSize - 1 do
	local half = f32(i / 2)
	local bot = -toInt(half) - 1
	local top = toInt(f32(half + f32(0.5))) + 1
	local ring: { any } = {}

	for j = 0, i do
		-- bottom
		table.insert(ring, Point2.new(bot + 1 + j, bot))
		-- top
		table.insert(ring, Point2.new(bot + 1 + j, top))
		-- left
		table.insert(ring, Point2.new(bot, bot + j + 1))
		-- right
		table.insert(ring, Point2.new(top, bot + j + 1))
	end

	TimSort.sort(ring, function(e1: any, e2: any): number
		return Obj.compareTo(Mathf.angle(e1.x, e1.y), Mathf.angle(e2.x, e2.y))
	end)
	edges[i + 1] = ring

	local inside: { any } = {}
	local lo = -toInt(half)
	local hi = toInt(f32(half + f32(0.5)))
	for _, point in ring do
		table.insert(inside, Point2.new(Mathf.clampInt(point.x, lo, hi), Mathf.clampInt(point.y, lo, hi)))
	end
	edgeInside[i + 1] = inside
end

-- For a global of Vars that the host hasn't made.
local function missing(what: string): never
	error(`Edges: {what} isn't set`, 3)
end

-- Vars.world, nil until a host loads a map, as upstream's is.
local function world(): any
	local found = (Vars :: any).world
	if found == nil then
		return missing("Vars.world")
	end
	return found
end

local TileClass: any
local function isTile(value: any): boolean
	TileClass = TileClass or (require :: any)("./Tile")
	local mt = getmetatable(value)
	while mt ~= nil do
		if mt == TileClass then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- getFacingEdge(block, tilex, tiley, other): the tile of a (possibly multiblock) block at
-- (tilex, tiley) that faces other. getFacingEdge(tile, other) and
-- getFacingEdge(building, otherBuilding) fall back to the tile itself when there is none.
function Edges.getFacingEdge(a: any, b: any, c: any?, d: any?): any
	if type(b) == "number" then
		local block, other = a, d
		local tilex = b :: number
		local tiley = c :: number
		if not block:isMultiblock() then
			return world():tile(tilex, tiley)
		end
		local size = block.size
		return world():tile(
			tilex + Mathf.clampInt(other.x - tilex, -Num.idiv(size - 1, 2), Num.idiv(size, 2)),
			tiley + Mathf.clampInt(other.y - tiley, -Num.idiv(size - 1, 2), Num.idiv(size, 2))
		)
	end
	if isTile(a) then
		local res = Edges.getFacingEdge(a:block(), a.x, a.y, b)
		return if res == nil then a else res
	end
	local res = Edges.getFacingEdge(a.block, a:tileX(), a:tileY(), b.tile)
	return if res == nil then a.tile else res
end

function Edges.getPixelPolygon(radius: number): { any }
	local r = f32(radius)
	if r < 1 or r > maxRadius then
		error(`Polygon size must be between 1 and {maxRadius}`, 2)
	end
	-- Each when it is first asked for: the 24 take most of this module's time, and nothing in the game asks.
	local index = toInt(f32(r * 2))
	local polygon = polygons[index]
	if polygon == nil then
		polygon = Geometry.pixelCircle(f32(index / 2))
		polygons[index] = polygon
	end
	return polygon
end

function Edges.getEdges(size: number): { any }
	if size < 0 or size > maxBlockSize then
		error(`Block size must be between 0 and {maxBlockSize}`, 2)
	end
	if size == 0 then
		error(`Index -1 out of bounds for length {maxBlockSize}`, 2)
	end
	return edges[size]
end

function Edges.getInsideEdges(size: number): { any }
	if size < 0 or size > maxBlockSize then
		error(`Block size must be between 0 and {maxBlockSize}`, 2)
	end
	if size == 0 then
		error(`Index -1 out of bounds for length {maxBlockSize}`, 2)
	end
	return edgeInside[size]
end

return Edges
