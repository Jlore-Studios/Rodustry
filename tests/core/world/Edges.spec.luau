--!strict
-- Rodustry: original file (GPL-3.0).
-- Edges (src/core/world/Edges.luau) against Edges.java: every size's edge and inside-edge rings and the
-- pixel polygons replayed from data/upstream/vectors/edges.json (tools/extract/Vectors.java), the size and
-- radius errors with upstream's texts, and getFacingEdge's three forms over real tiles in a fake world.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local loader = require("../../../bench/loader") :: any
local Block = require("../../../src/core/world/Block")
local Edges = require("../../../src/core/world/Edges")
local Num = require("../../../src/core/java/Num")
local Tile = require("../../../src/core/world/Tile")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/edges.json"))

local built: any = nil
local function withContent()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		built = Vars.content
	else
		Vars.content = built
	end
end

local function points(ring: { any }): { { number } }
	local out: { { number } } = {}
	for i, p in ring do
		out[i] = { p.x, p.y }
	end
	return out
end

-- A world that answers tile(x, y) from the tiles it is given, nothing anywhere else.
local function fakeWorld(tiles: { any }): any
	local byKey: { [string]: any } = {}
	for _, t in tiles do
		byKey[`{t.x},{t.y}`] = t
	end
	return {
		tile = function(_self: any, x: number, y: number): any
			return byKey[`{x},{y}`]
		end,
	}
end

return {
	["a polygon is made when somebody asks, and then once"] = function()
		-- Another copy of the modules, as they are when a client starts.
		local fresh = loader.new("none")
		local geometry, asked = fresh("src/core/arc/math/geom/Geometry"), 0
		local circle = geometry.pixelCircle
		geometry.pixelCircle = function(...: any): any
			asked += 1
			return circle(...)
		end
		local edges = fresh("src/core/world/Edges")
		assert.equal(asked, 0)
		local polygon = edges.getPixelPolygon(3)
		assert.truthy(rawequal(polygon, edges.getPixelPolygon(3)))
		assert.equal(asked, 1)
	end,

	["the edge rings, inside rings and polygons are Java's, table by table"] = function()
		for _, entry in vectors.sizes do
			assert.equal(points(Edges.getEdges(entry.size)), entry.edges, `edges of size {entry.size}`)
			assert.equal(points(Edges.getInsideEdges(entry.size)), entry.inside, `inside edges of size {entry.size}`)
			assert.truthy(
				rawequal(Edges.getEdges(entry.size), Edges.getEdges(entry.size)),
				"the shared array itself, as Java hands out"
			)
		end
		for _, entry in vectors.polygons do
			local ring = Edges.getPixelPolygon(Num.intBitsToFloat(entry.radius))
			local got: { { number } } = {}
			for i, p in ring do
				got[i] = { Num.floatToRawIntBits(p.x) % 4294967296, Num.floatToRawIntBits(p.y) % 4294967296 }
			end
			assert.equal(got, entry.points, `polygon at radius bits {entry.radius}`)
		end
	end,

	["a bad size or radius errors with upstream's text, and size 0 reads slot -1"] = function()
		for _, entry in vectors.sizeErrors do
			local read = if entry.inside then Edges.getInsideEdges else Edges.getEdges
			local ok, err = pcall(read, entry.size)
			assert.truthy(not ok, `size {entry.size} errors`)
			local want = string.match(entry.error, ": (.+)$")
			assert.truthy(
				string.find(tostring(err), want, 1, true) ~= nil,
				`size {entry.size}: expected {want}, got {tostring(err)}`
			)
		end
		for _, entry in vectors.polygonErrors do
			assert.errors(function()
				Edges.getPixelPolygon(Num.intBitsToFloat(entry.radius))
			end, "Polygon size must be between 1 and 12")
		end
		-- The boundaries themselves are legal.
		assert.truthy(#Edges.getPixelPolygon(1) > 0)
		assert.truthy(#Edges.getPixelPolygon(12) > 0)
		assert.equal(#Edges.getEdges(1), 4)
		assert.equal(#Edges.getEdges(16), 64)
	end,

	["getFacingEdge clamps a multiblock's face onto the block, in all three forms"] = function()
		withContent()
		local size3: any = {
			size = 3,
			isMultiblock = function(_self: any): boolean
				return true
			end,
		}
		local size4: any = {
			size = 4,
			isMultiblock = function(_self: any): boolean
				return true
			end,
		}
		local size1: any = {
			size = 1,
			isMultiblock = function(_self: any): boolean
				return false
			end,
		}
		local tiles: { any } = {}
		for x = 0, 9 do
			for y = 0, 9 do
				table.insert(tiles, Tile.new(x, y))
			end
		end
		local varsAny = Vars :: any
		local savedWorld = varsAny.world
		varsAny.world = fakeWorld(tiles)
		local function at(x: number, y: number): any
			return varsAny.world:tile(x, y)
		end

		-- The Block form: a 3x3 at (4,4) faces (9,4) through its east middle, (0,9)
		-- through its northwest corner, and its own centre through itself.
		assert.truthy(rawequal(Edges.getFacingEdge(size3, 4, 4, at(9, 4)), at(5, 4)))
		assert.truthy(rawequal(Edges.getFacingEdge(size3, 4, 4, at(0, 9)), at(3, 5)))
		assert.truthy(rawequal(Edges.getFacingEdge(size3, 4, 4, at(4, 4)), at(4, 4)))
		-- An even size clamps by -(size - 1) / 2 one way and size / 2 the other.
		assert.truthy(rawequal(Edges.getFacingEdge(size4, 4, 4, at(9, 0)), at(6, 3)))
		assert.truthy(rawequal(Edges.getFacingEdge(size4, 4, 4, at(0, 9)), at(3, 6)))
		-- Not a multiblock: the tile itself, and nil off the map.
		assert.truthy(rawequal(Edges.getFacingEdge(size1, 2, 7, at(9, 9)), at(2, 7)))
		assert.equal(Edges.getFacingEdge(size3, 0, 0, Tile.new(-5, 0)), nil, "the clamped face can be off the map")

		-- The Tile form falls back to the tile when there is no facing tile: this
		-- tile's block is air, so its face is itself until the world runs out.
		assert.truthy(rawequal(Edges.getFacingEdge(at(2, 2), at(8, 8)), at(2, 2)))
		local lone = Tile.new(40, 40)
		assert.truthy(rawequal(Edges.getFacingEdge(lone, at(8, 8)), lone), "no tile there: itself")

		-- The Building form reads the building's block and tile position.
		local function fakeBuild(block: any, tile: any): any
			return {
				block = block,
				tile = tile,
				tileX = function(self: any): number
					return self.tile.x
				end,
				tileY = function(self: any): number
					return self.tile.y
				end,
			}
		end
		local big = fakeBuild(size3, at(4, 4))
		local small = fakeBuild(size1, at(4, 9))
		assert.truthy(rawequal(Edges.getFacingEdge(big, small), at(4, 5)), "the north face")
		assert.truthy(rawequal(Edges.getFacingEdge(small, big), at(4, 9)), "a single tile faces as itself")
		local lost = fakeBuild(size3, lone)
		assert.truthy(rawequal(Edges.getFacingEdge(lost, small), lone), "no facing tile: its own tile")

		-- A real Block hands its size's rings out through Block's accessors.
		local wall = Block.new("edgespec-wall")
		wall.size = 2
		assert.truthy(rawequal(wall:getEdges(), Edges.getEdges(2)))
		assert.truthy(rawequal(wall:getInsideEdges(), Edges.getInsideEdges(2)))

		local other = at(9, 4)
		assert.errors(function()
			-- Another spec in this process may have left a world.
			varsAny.world = nil
			local ok, err = pcall(function()
				Edges.getFacingEdge(size3, 4, 4, other)
			end)
			varsAny.world = savedWorld
			if not ok then
				error(err, 0)
			end
		end, "Vars.world isn't set", "no world loaded")
	end,
}
