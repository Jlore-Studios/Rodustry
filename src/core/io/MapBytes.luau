--!strict
--!native
-- Rodustry: original file (GPL-3.0).

-- What SaveVersion.writeMap writes of the tiles, kept for the next time: a player who joins gets the whole map, and nearly all of it is as
-- it was for the one before. Tiles.kept holds one, from the first time that a world is written for a player (NetworkIO.writeWorld). The
-- bytes are writeMap's own, to the last.
--
-- writeMap goes over the map twice, for the floors and for the blocks, from run to run, and looks at nothing on its way but the tile where
-- it is, those of the run and the one behind it. So the map is kept in sections of SECTION tiles, each from the first run that begins in it to
-- the first that begins behind it, and a section says the same for as long as it begins where it did and none of the tiles it looked at has
-- changed. Whoever changes a tile's floor, overlay, block or building says so (touch: Tile's setters and Tiles.set), and then the sections that
-- looked at it are written again, and the ones after them if they begin elsewhere now.
--
-- What a building holds changes all the time, and so may a tile's own data. They aren't kept: a section has the tiles that have any, and where
-- in its bytes what they hold now goes.
local BuildingComp = require("../entities/comp/BuildingComp")
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream")
local DataOutputStream = require("../java/DataOutputStream")
local ReusableByteOutStream = require("../arc/util/io/ReusableByteOutStream")
local Threads = require("../arc/util/Threads")
local Vars = require("../Vars")
local Writes = require("../arc/util/io/Writes")

local writeAllTo = BuildingComp.writeAllTo

-- How many tiles a section is for. No fewer than a run has.
local SECTION = 1024
-- How many tiles a run has at most: the first, and a byte's worth after it.
local RUN = 256
-- How many bytes a section's tiles take at most without what they hold: a floor's run 5 and a block's tile 4.
local SCRATCH = (SECTION + RUN) * 5
-- What is written goes to the stream in pieces of about so many bytes.
local PIECE = 65536

local MapBytes = {}
MapBytes.__index = MapBytes

type Fields = {
	array: { any },
	width: number,
	len: number,
	-- By section, from 1: the index of the tile it begins with, that of the one behind it, and its bytes, or false if they are to be made again.
	floorFrom: { number },
	floorTo: { number },
	floors: { buffer | false },
	blockFrom: { number },
	blockTo: { number },
	blocks: { buffer | false },
	-- By section, the tiles that hold something, where in its bytes that goes, and which of them (by place) have data of their own.
	holders: { { any } },
	cuts: { { number } },
	datas: { { [number]: boolean } | false },
}

export type MapBytes = typeof(setmetatable({} :: Fields, MapBytes))

function MapBytes.new(tiles: any): MapBytes
	local len = tiles.width * tiles.height
	local sections = math.ceil(len / SECTION)
	return setmetatable(
		{
			array = tiles.array,
			width = tiles.width,
			len = len,
			floorFrom = table.create(sections, 0),
			floorTo = table.create(sections, 0),
			floors = table.create(sections, false) :: any,
			blockFrom = table.create(sections, 0),
			blockTo = table.create(sections, 0),
			blocks = table.create(sections, false) :: any,
			holders = table.create(sections),
			cuts = table.create(sections),
			datas = table.create(sections, false) :: any,
		} :: Fields,
		MapBytes
	)
end

-- Has the world's map kept from here on. Not while it is made, when nobody says what changes, and not an editor's.
function MapBytes.keep()
	local world = Vars.world
	local tiles: any = world.tiles
	if tiles.kept == nil and not world:isGenerating() and not Vars.state:isEditor() then
		tiles.kept = MapBytes.new(tiles)
	end
end

-- The tile at these coordinates has another floor, overlay, block or building.
function MapBytes.touch(self: MapBytes, x: number, y: number)
	local i = y * self.width + x
	local section = i // SECTION + 1
	if self.blocks[section] == nil then
		-- It isn't one of the map's: a preview's, or a payload's.
		return
	end
	self.floors[section] = false
	self.blocks[section] = false
	-- The section before may end in this one, by less than a run, and has looked at the tile behind its end.
	if section > 1 and i % SECTION < RUN then
		self.floors[section - 1] = false
		self.blocks[section - 1] = false
	end
end

-- Writes a section's floors from a tile on, as writeMap does, and returns the bytes and the tile that the next begins with.
local function floorsOf(self: MapBytes, from: number, till: number, out: buffer): (buffer, number)
	local array, len = self.array, self.len
	local writeu8, writeu32 = buffer.writeu8, buffer.writeu32
	local i, at = from, 0
	while i < till do
		local tile = array[i + 1]
		local floor, overlay = tile.floorField, tile.overlayField
		local j = i + 1
		local last = math.min(i + RUN, len)
		while j < last do
			local nextTile = array[j + 1]
			if nextTile.floorField ~= floor or nextTile.overlayField ~= overlay then
				break
			end
			j += 1
		end
		writeu32(out, at, bit32.byteswap(floor.id * 65536 + overlay.id))
		writeu8(out, at + 4, j - i - 1)
		at += 5
		i = j
	end
	local bytes = buffer.create(at)
	buffer.copy(bytes, 0, out, 0, at)
	return bytes, i
end

-- And its blocks, up to what buildings hold and tiles have of their own.
local function blocksOf(self: MapBytes, section: number, from: number, till: number, out: buffer): (buffer, number)
	local array, len = self.array, self.len
	local writeu8 = buffer.writeu8
	local holders: { any }, cuts: { number } = {}, {}
	local datas: { [number]: boolean } | false = false
	local i, at = from, 0
	while i < till do
		local tile = array[i + 1]
		local block = tile.blockField
		local blockID = block.id
		local savedata = tile.floorField.saveData or tile.overlayField.saveData or block.saveData
		local build = tile.build
		writeu8(out, at, blockID // 256)
		writeu8(out, at + 1, blockID)
		writeu8(out, at + 2, bit32.bor(if build ~= nil then 1 else 0, if savedata then 4 else 0))
		at += 3
		local j = i + 1
		if savedata then
			-- Its data, and then whether it is its building's center.
			table.insert(holders, tile)
			table.insert(cuts, at)
			local own: { [number]: boolean } = datas or {}
			own[#holders] = true
			datas = own
		elseif build ~= nil then
			local isCenter = build.tile == tile
			writeu8(out, at, if isCenter then 1 else 0)
			at += 1
			if isCenter then
				table.insert(holders, tile)
				table.insert(cuts, at)
			end
		else
			local floor = tile.floorField
			local last = math.min(i + RUN, len)
			while j < last do
				local nextTile = array[j + 1]
				if nextTile.blockField ~= block then
					break
				end
				local nextFloor = nextTile.floorField
				if nextFloor ~= floor then
					if nextFloor.saveData then
						break
					end
					floor = nextFloor
				end
				if nextTile.overlayField.saveData then
					break
				end
				j += 1
			end
			writeu8(out, at, j - i - 1)
			at += 1
		end
		i = j
	end
	self.holders[section], self.cuts[section], self.datas[section] = holders, cuts, datas
	local bytes = buffer.create(at)
	buffer.copy(bytes, 0, out, 0, at)
	return bytes, i
end

-- Writes the floors and the blocks to a stream, as writeMap does after the world's size.
function MapBytes.write(self: MapBytes, stream: any, rests: boolean?)
	local len = self.len
	local scratch = buffer.create(SCRATCH)

	local from = 0
	for section, kept in self.floors do
		if rests then
			Threads.rest()
		end
		local bytes = kept :: any
		if not bytes or self.floorFrom[section] ~= from then
			self.floorFrom[section] = from
			bytes, self.floorTo[section] = floorsOf(self, from, math.min(section * SECTION, len), scratch)
			self.floors[section] = bytes
		end
		from = self.floorTo[section]
		stream:write(bytes, 0, buffer.len(bytes))
	end

	local output = ReusableByteOutStream.new(PIECE * 2)
	local writes = Writes.new(DataOutputStream.new(output))
	local writeu8, writeu32, copy = buffer.writeu8, buffer.writeu32, buffer.copy
	local room = ByteArrayOutputStream.room
	from = 0
	for section, kept in self.blocks do
		if rests then
			Threads.rest()
		end
		local bytes = kept :: any
		if not bytes or self.blockFrom[section] ~= from then
			self.blockFrom[section] = from
			bytes, self.blockTo[section] = blocksOf(self, section, from, math.min(section * SECTION, len), scratch)
			self.blocks[section] = bytes
		end
		from = self.blockTo[section]

		local cuts, datas = self.cuts[section], self.datas[section] :: any
		local done = 0
		for place, tile in self.holders[section] do
			local cut = cuts[place]
			-- The bytes up to it, and room for a chunk's length.
			local at = room(output, cut - done + 4)
			copy(output.buf, at, bytes, done, cut - done)
			at += cut - done
			done = cut
			local build = tile.build
			if datas and datas[place] then
				output.count = at
				at = room(output, 12)
				local out = output.buf
				writeu8(out, at, tile.data)
				writeu8(out, at + 1, tile.floorData)
				writeu8(out, at + 2, tile.overlayData)
				writeu32(out, at + 3, bit32.byteswap(tile.extraData))
				at += 7
				if build ~= nil then
					writeu8(out, at, if build.tile == tile then 1 else 0)
					at += 1
				end
				if build == nil or build.tile ~= tile then
					output.count = at
					continue
				end
				output.count = at + 4
			end
			at += 4
			writeAllTo(build, writes, output)
			writeu32(output.buf, at - 4, bit32.byteswap(output.count - at))
		end
		local rest = buffer.len(bytes) - done
		local at = room(output, rest)
		copy(output.buf, at, bytes, done, rest)

		if output.count >= PIECE then
			stream:write(output:getBytes(), 0, output:size())
			output:reset()
		end
	end
	stream:write(output:getBytes(), 0, output:size())
end

return MapBytes
