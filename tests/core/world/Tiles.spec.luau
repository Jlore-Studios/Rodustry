--!strict
-- Rodustry: original file (GPL-3.0).
-- Tiles (src/core/world/Tiles.luau) against Tiles.java: the grid queries, the iteration forms, the tmp states
-- and the bounds errors. fill() needs Tile's content air, so these tests share one built loader.

local assert = require("../../assert")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Tiles = require("../../../src/core/world/Tiles")
local Vars = require("../../../src/core/Vars")

local built: any = nil
local function setup()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		built = Vars.content
	else
		Vars.content = built
	end
end

local function tiles33(): any
	setup()
	local tiles = Tiles.new(3, 3)
	tiles:fill()
	return tiles
end

return {
	["new makes an empty grid; fill covers it with air tiles"] = function()
		setup()
		local tiles = Tiles.new(3, 4)
		assert.equal(tiles.width, 3)
		assert.equal(tiles.height, 4)
		assert.equal(tiles:geti(0), nil)
		tiles:fill()
		local first = tiles:geti(0)
		assert.equal({ first.x, first.y }, { 0, 0 })
		local last = tiles:get(2, 3)
		assert.equal({ last.x, last.y }, { 2, 3 })
		assert.equal(last.blockField, last.floorField)
		assert.equal(last.overlayField, last.floorField)
	end,

	["inInt bounds-checks, get returns nil out of bounds"] = function()
		local tiles = tiles33()
		assert.truthy(tiles:inInt(0, 0))
		assert.truthy(tiles:inInt(2, 2))
		assert.truthy(not tiles:inInt(3, 0))
		assert.truthy(not tiles:inInt(0, 3))
		assert.truthy(not tiles:inInt(-1, 0))
		assert.truthy(tiles:get(1, 1) ~= nil)
		assert.equal(tiles:get(3, 0), nil)
		assert.equal(tiles:get(-1, 2), nil)
	end,

	["getn throws Java's message out of bounds, getc clamps"] = function()
		local tiles = tiles33()
		assert.errors(function()
			tiles:getn(3, 0)
		end, "IllegalArgumentException: 3, 0 out of bounds: width=3, height=3")
		assert.errors(function()
			tiles:getn(0, -1)
		end, "IllegalArgumentException")
		assert.equal(tiles:getc(5, 5), tiles:get(2, 2))
		assert.equal(tiles:getc(-5, -5), tiles:get(0, 0))
		assert.equal(tiles:getc(1, 1), tiles:get(1, 1))
	end,

	["set, seti and geti address the row-major array"] = function()
		local tiles = tiles33()
		local tile = tiles:get(0, 0)
		tiles:set(2, 1, tile)
		assert.equal(tiles:get(2, 1), tile)
		assert.equal(tiles:geti(1 * 3 + 2), tile)
		tiles:seti(0, tile)
		assert.equal(tiles:get(0, 0), tile)
	end,

	["getp unpacks a packed position, eachTile visits every tile"] = function()
		local tiles = tiles33()
		assert.equal(tiles:getp(Point2.pack(2, 1)), tiles:get(2, 1))
		assert.equal(tiles:getp(Point2.pack(9, 9)), nil)
		local count = 0
		tiles:eachTile(function(tile: any)
			count += 1
			assert.truthy(tile ~= nil)
		end)
		assert.equal(count, 9)
	end,

	["each visits every x, y in column order"] = function()
		local tiles = tiles33()
		local seen = {}
		tiles:each(function(x: number, y: number)
			table.insert(seen, { x, y })
		end)
		assert.equal(#seen, 9)
		assert.equal(seen[1], { 0, 0 })
		assert.equal(seen[2], { 0, 1 })
		assert.equal(seen[4], { 1, 0 })
		assert.equal(seen[9], { 2, 2 })
	end,

	["for in tiles iterates the whole grid in row order"] = function()
		local tiles = tiles33()
		local count = 0
		for index, tile in tiles do
			count += 1
			assert.equal(index, count - 1)
			assert.truthy(tile ~= nil)
		end
		assert.equal(count, 9)
	end,

	["the iterator walks the grid and remove is Java's"] = function()
		local tiles = tiles33()
		local it = tiles:iterator()
		local count = 0
		while it:hasNext() do
			assert.equal(it:next(), tiles:geti(count))
			count += 1
		end
		assert.equal(count, 9)
		assert.truthy(not it:hasNext())
		assert.errors(function()
			it:next()
		end, "NoSuchElementException")
		assert.errors(function()
			it:remove()
		end, "UnsupportedOperationException")
	end,

	["puddles and fires store what the caller stored"] = function()
		local tiles = tiles33()
		assert.equal(tiles:getPuddle(4), nil)
		assert.equal(tiles:getFire(4), nil)
		tiles:setPuddle(4, "puddle")
		tiles:setFire(4, "fire")
		assert.equal(tiles:getPuddle(4), "puddle")
		assert.equal(tiles:getFire(4), "fire")
	end,

	["the tmp states read back zero until set, and round-trip longs"] = function()
		local tiles = tiles33()
		local hi, lo = tiles:getTmpFloorState(4)
		assert.equal({ hi, lo }, { 0, 0 })
		hi, lo = tiles:getTmpBlockState(4)
		assert.equal({ hi, lo }, { 0, 0 })
		tiles:setTmpFloorState(4, 18, 52)
		tiles:setTmpBlockState(4, 4294967295, 4294967295)
		hi, lo = tiles:getTmpFloorState(4)
		assert.equal({ hi, lo }, { 18, 52 })
		hi, lo = tiles:getTmpBlockState(4)
		assert.equal({ hi, lo }, { 4294967295, 4294967295 })
		-- Neighboring entries stay zero; the two states are separate buffers.
		hi, lo = tiles:getTmpFloorState(5)
		assert.equal({ hi, lo }, { 0, 0 })
		hi, lo = tiles:getTmpBlockState(3)
		assert.equal({ hi, lo }, { 0, 0 })
	end,

	["a fresh grid clears the tmp states"] = function()
		local tiles = tiles33()
		tiles:setTmpFloorState(0, 7, 9)
		local resized = Tiles.new(3, 3)
		local hi, lo = resized:getTmpFloorState(0)
		assert.equal({ hi, lo }, { 0, 0 })
	end,
}
