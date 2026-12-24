--!strict
-- Rodustry: original file (GPL-3.0).
-- SaveVersion.writeMap gathers a map's bytes in pieces, where upstream writes each value to the stream. Both have to
-- come to the same bytes: here is upstream's loop, on maps with buildings, data, long runs and a chunk larger than a
-- piece. And Tile.newRun and Tile.setRun make what Tile.new and setBlock make one by one.
local Blocks = require("../../../src/core/content/Blocks") :: any
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local Rand = require("../../../src/core/arc/math/Rand")
local SaveIO = require("../../../src/core/io/SaveIO") :: any
local Team = require("../../../src/core/game/Team") :: any
local Tile = require("../../../src/core/world/Tile") :: any
local Tiles = require("../../../src/core/world/Tiles") :: any
local Vars = require("../../../src/core/Vars") :: any
local World = require("../../../src/core/core/World") :: any
local assert = require("../../assert")
local keep = require("../../keep")
local maptiles = require("../../maptiles")

local WIDTH, HEIGHT = 90, 70

local function byHand(self: any, stream: any)
	local tiles = Vars.world.tiles
	local len = WIDTH * HEIGHT
	stream:writeShort(WIDTH)
	stream:writeShort(HEIGHT)
	local i = 0
	while i < len do
		local tile = tiles:geti(i)
		stream:writeShort(tile:floorID())
		stream:writeShort(tile:overlayID())
		local consecutives = 0
		local j = i + 1
		while j < len and consecutives < 255 do
			local nextTile = tiles:geti(j)
			if nextTile:floorID() ~= tile:floorID() or nextTile:overlayID() ~= tile:overlayID() then
				break
			end
			consecutives += 1
			j += 1
		end
		stream:writeByte(consecutives)
		i += consecutives + 1
	end
	i = 0
	while i < len do
		local tile = tiles:geti(i)
		stream:writeShort(tile:blockID())
		local savedata = tile:shouldSaveData()
		stream:writeByte((if tile.build ~= nil then 1 else 0) + (if savedata then 4 else 0))
		if savedata then
			stream:writeByte(tile.data)
			stream:writeByte(tile.floorData)
			stream:writeByte(tile.overlayData)
			stream:writeInt(tile.extraData)
		end
		if tile.build ~= nil then
			stream:writeBoolean(tile:isCenter())
			if tile:isCenter() then
				self:writeChunk(stream, function(out: any)
					out:b(tile.build:version())
					tile.build:writeAll(out)
				end)
			end
		elseif not savedata then
			local consecutives = 0
			local j = i + 1
			while j < len and consecutives < 255 do
				local nextTile = tiles:geti(j)
				if nextTile:blockID() ~= tile:blockID() or nextTile:shouldSaveData() then
					break
				end
				consecutives += 1
				j += 1
			end
			stream:writeByte(consecutives)
			i += consecutives
		end
		i += 1
	end
end

local function bytesOf(write: (stream: any) -> ()): (string, number)
	local bytes = ByteArrayOutputStream.new()
	local stream = DataOutputStream.new(bytes)
	write(stream)
	return buffer.tostring(bytes:toByteArray()), stream:size()
end

local function newWorld()
	Vars.headless = true
	maptiles.withContent()
	Vars.world = World.new()
	Vars.world:setGenerating(true)
	Vars.world.tiles = Tiles.new(WIDTH, HEIGHT)
end

local function all(tile: any): { any }
	return {
		tile.x,
		tile.y,
		tile.floorField,
		tile.overlayField,
		tile.blockField,
		tile.data,
		tile.floorData,
		tile.overlayData,
		tile.extraData,
		tile.changing,
		tile.build or false,
	}
end

return keep(
	{ Vars },
	maptiles.spec({
		["a map is written to the same bytes in pieces as value by value"] = function()
			newWorld()
			local tiles, rand = Vars.world.tiles, Rand.new(11)
			local floors = { Blocks.stone, Blocks.stone, Blocks.sand, Blocks.coloredFloor }
			local walls = { Blocks.air, Blocks.air, Blocks.air, Blocks.stoneWall, Blocks.coloredWall }
			for i = 0, WIDTH * HEIGHT - 1 do
				-- long runs in the first half, short ones in the other
				local long = i < WIDTH * HEIGHT // 2
				local floor = if long then Blocks.stone else floors[rand:randomInt(#floors - 1) + 1]
				local overlay = if long or not rand:chance(0.2)
					then Blocks.air
					elseif rand:chance(0.2) then Blocks.runeOverlay
					else Blocks.oreCopper
				local wall = if long then Blocks.air else walls[rand:randomInt(#walls - 1) + 1]
				local tile = Tile.new(i % WIDTH, i // WIDTH, floor, overlay, wall)
				if tile:shouldSaveData() then
					tile.data, tile.floorData, tile.overlayData = rand:randomInt(255) - 128, -1, 5
					tile.extraData = rand:nextInt()
				end
				tiles:seti(i, tile)
			end
			local builds = 0
			for _ = 1, 120 do
				local tile = tiles:get(rand:randomInt(2, WIDTH - 3), rand:randomInt(2, HEIGHT - 3))
				local block = if rand:chance(0.5) then Blocks.router else Blocks.siliconSmelter
				tile:setBlock(block, Team.sharded, 0)
				builds += 1
			end
			-- Chunks of more than a piece and of more than two, and ones that fill pieces to different ends.
			for i, size in { 70000, 140000, 65536, 65535, 30000, 40000, 65530, 1, 0 } do
				local tile = tiles:get(i * 9, 5)
				tile:setBlock(Blocks.router, Team.sharded, 0)
				tile.build.write = function(_: any, writes: any)
					writes:b(buffer.create(size))
				end
			end

			local version = SaveIO.getSaveWriter()
			local want, wantSize = bytesOf(function(stream)
				byHand(version, stream)
			end)
			local got, gotSize = bytesOf(function(stream)
				version:writeMap(stream)
			end)
			assert.truthy(#want > 410000, "it has the large chunks")
			assert.equal(#got, #want, "length")
			assert.truthy(got == want, "bytes")
			assert.equal(gotSize, wantSize, "what the stream counts")
		end,

		["a run of tiles is what they are one by one"] = function()
			newWorld()
			local tiles = Vars.world.tiles
			local kinds: { { any } } = {
				{ Blocks.stone.id, Blocks.air.id, Blocks.air.id },
				{ Blocks.sand, Blocks.oreCopper, Blocks.boulder },
				{ Blocks.deepwater.id, Blocks.spawn.id, Blocks.air },
			}
			for i, kind in kinds do
				local from, count = i * WIDTH - 7, WIDTH + 20
				assert.truthy(Tile.newRun(tiles.array, WIDTH, from, count, kind[1], kind[2], kind[3]), `run {i}`)
				assert.equal(tiles:geti(from + count), nil, `run {i} ends`)
				for at = from, from + count - 1 do
					local want = Tile.new(at % WIDTH, at // WIDTH, kind[1], kind[2], kind[3])
					assert.equal(all(tiles:geti(at)), all(want), `run {i}, tile {at}`)
					assert.truthy(getmetatable(tiles:geti(at)) == Tile)
				end
				table.clear(tiles.array)
			end
			-- What takes more is left to Tile.new.
			assert.equal(Tile.newRun(tiles.array, WIDTH, 0, 5, Blocks.stone, Blocks.air, Blocks.router), false)
			assert.equal(Tile.newRun(tiles.array, WIDTH, 0, 5, Blocks.stone, Blocks.air, Blocks.stoneWall), false)
			assert.equal(Tile.newRun(tiles.array, WIDTH, 0, 5, -1, Blocks.air, Blocks.air), false)
			Vars.world:setGenerating(false)
			assert.equal(Tile.newRun(tiles.array, WIDTH, 0, 5, Blocks.stone, Blocks.air, Blocks.air), false)
			Vars.world:setGenerating(true)
			assert.equal(next(tiles.array), nil, "nothing was made")
		end,

		["a run of blocks is what setBlock sets one by one"] = function()
			newWorld()
			local tiles = Vars.world.tiles
			for _, block in { Blocks.air, Blocks.stoneWall, Blocks.coloredWall, Blocks.router, Blocks.boulder } do
				local results: { any } = {}
				for _, run in { true, false } do
					for i = 0, WIDTH * HEIGHT - 1 do
						tiles:seti(i, Tile.new(i % WIDTH, i // WIDTH, Blocks.stone, Blocks.air, Blocks.sandWall))
					end
					tiles:geti(205):setBlock(Blocks.siliconSmelter, Team.sharded, 0)
					if run then
						Tile.setRun(tiles.array, 200, 30, block)
					else
						for i = 200, 229 do
							tiles:geti(i):setBlock(block)
						end
					end
					local result = {}
					for i = 0, WIDTH * 6 - 1 do
						local tile = tiles:geti(i)
						local built = if tile.build == nil
							then "-"
							else `{tile.build.block.name} {tile.build.tile:pos()}`
						result[i + 1] = `{tile.blockField.name} {tile.data} {tile.extraData} {built}`
					end
					table.insert(results, result)
				end
				assert.equal(results[1], results[2], block.name)
			end
		end,

		["a map's context fails where a run leaves the map, with the tiles before it made"] = function()
			newWorld()
			local tiles = Vars.world.tiles
			local context = Vars.world.context
			local last = WIDTH * HEIGHT - 1
			local ok, err = pcall(context.createRun, last - 3, 10, Blocks.stone.id, Blocks.air.id)
			assert.equal(ok, false)
			assert.truthy(string.find(tostring(err), "ArrayIndexOutOfBoundsException", 1, true) ~= nil, tostring(err))
			assert.equal(tiles:geti(last):floorID(), Blocks.stone.id)
			assert.equal(tiles:geti(last + 1), nil)
			ok = pcall(context.setRun, last - 3, 10, Blocks.boulder)
			assert.equal(ok, false)
			assert.equal(tiles:geti(last).blockField, Blocks.boulder)
		end,
	})
)
