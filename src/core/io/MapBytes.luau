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
--
-- A save that is written beside the game (SaveAhead) has what the buildings hold written ahead, too, some sections in each tick: a large base's takes a
-- tenth of a second. What write() then takes of it is as old as that. Written in the end, as they are then, are those that the rest of a
-- save speaks of, too (atLast), and those that changed otherwise than by what they hold.
local BuildingComp = require("../entities/comp/BuildingComp")
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream")
local DataOutputStream = require("../java/DataOutputStream")
local Idle = require("../entities/Idle")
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
-- A host may rest after each so many buildings whose contents are written ahead.
local HELD = 32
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

-- By block, whether its buildings are always written in the end: the rest of a save has what they hold, or had it a moment ago, and it would be lost
-- or there twice. That is a core's and a storage's items, which the sector's info has and which research and builders are paid with, and whatever
-- takes in units and buildings, gives them out, or has one of its own. And what runs a map's program: a processor that is older than the units that it
-- just made would make them again.
local last: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function atLast(block: any): boolean
	local is = last[block]
	if is == nil then
		is = block.privileged
			or block.acceptsPayload
			or block.outputsPayload
			or block.acceptsUnitPayloads
			or block.unitType ~= nil
			or (require :: any)("../world/blocks/storage/StorageBlock").instanceOf(block)
			or (require :: any)("../world/blocks/payloads/PayloadBlock").instanceOf(block)
			or (require :: any)("../world/blocks/ConstructBlock").instanceOf(block)
			or (require :: any)("../world/blocks/campaign/LaunchPad").instanceOf(block)
			or (require :: any)("../world/blocks/campaign/LandingPad").instanceOf(block)
			or (require :: any)("../world/blocks/campaign/Accelerator").instanceOf(block)
		last[block] = is
	end
	return is
end

-- What a section's buildings held, written ahead.
type Filled = {
	-- The section's bytes that this goes by. If it has others by now, all of it is written again.
	blocks: buffer,
	-- The same with what the buildings hold, and by building where in them that begins and ends.
	bytes: buffer,
	starts: { number },
	ends: { number },
	-- Which of them, in order, are written in the end.
	open: { number },
}

export type Ahead = {
	-- The map that it is of.
	of: any,
	filled: { Filled },
	-- Those that have changed since, but for what they hold (Idle.changed, Idle.relinked, Idle.handed).
	changed: { [any]: boolean },
}

-- What a tile has in the place of its cut: its own data, if it has any, and what its building holds, after the length of that.
local function writeHolder(tile: any, hasData: boolean?, writes: any, output: any)
	local build = tile.build
	if hasData then
		local at = ByteArrayOutputStream.room(output, 7)
		local out = output.buf
		buffer.writeu8(out, at, tile.data)
		buffer.writeu8(out, at + 1, tile.floorData)
		buffer.writeu8(out, at + 2, tile.overlayData)
		buffer.writeu32(out, at + 3, bit32.byteswap(tile.extraData))
		if build == nil then
			return
		end
		local isCenter = build.tile == tile
		at = ByteArrayOutputStream.room(output, 1)
		buffer.writeu8(output.buf, at, if isCenter then 1 else 0)
		if not isCenter then
			return
		end
	end
	local at = ByteArrayOutputStream.room(output, 4) + 4
	writeAllTo(build, writes, output)
	buffer.writeu32(output.buf, at - 4, bit32.byteswap(output.count - at))
end

-- Writes what the buildings hold ahead, for write() to take. Rests after each section and each few buildings (Threads.rest), and the world may go on
-- meanwhile. Nil if it is another world by then.
function MapBytes.ahead(self: MapBytes): Ahead?
	local world = Vars.world
	local tiles = world.tiles
	-- Whether it is another world by now, or this one's map is being made anew, of which nobody tells.
	local function gone(): boolean
		return world.tiles ~= tiles or tiles.kept ~= self
	end
	local ahead: Ahead = { of = self, filled = {}, changed = setmetatable({}, { __mode = "k" }) :: any }
	Idle.heard = ahead.changed
	local scratch = buffer.create(SCRATCH)
	local output = ReusableByteOutStream.new(PIECE)
	local writes = Writes.new(DataOutputStream.new(output))
	local from = 0
	for section = 1, #self.blocks do
		Threads.rest()
		if gone() then
			return nil
		end
		local floorFrom = if section == 1 then 0 else self.floorTo[section - 1]
		if not self.floors[section] or self.floorFrom[section] ~= floorFrom then
			self.floorFrom[section] = floorFrom
			self.floors[section], self.floorTo[section] =
				floorsOf(self, floorFrom, math.min(section * SECTION, self.len), scratch)
		end
		if section > 1 then
			from = self.blockTo[section - 1]
		end
		local bytes: any = self.blocks[section]
		if not bytes or self.blockFrom[section] ~= from then
			self.blockFrom[section] = from
			bytes, self.blockTo[section] = blocksOf(self, section, from, math.min(section * SECTION, self.len), scratch)
			self.blocks[section] = bytes
		end

		local holders, cuts, datas = self.holders[section], self.cuts[section], self.datas[section] :: any
		local starts, ends, open = table.create(#cuts, 0), table.create(#cuts, 0), {}
		output:reset()
		local done, torn = 0, false
		for place, tile in holders do
			if place % HELD == 0 then
				Threads.rest()
				if gone() then
					return nil
				elseif self.blocks[section] ~= bytes then
					torn = true
					break
				end
			end
			local cut = cuts[place]
			local at = ByteArrayOutputStream.room(output, cut - done)
			buffer.copy(output.buf, at, bytes, done, cut - done)
			done = cut
			starts[place] = output.count
			if datas and datas[place] or atLast(tile.blockField) then
				table.insert(open, place)
			else
				writeHolder(tile, false, writes, output)
			end
			ends[place] = output.count
		end
		if torn then
			-- written in the end
			continue
		end
		local rest = buffer.len(bytes) - done
		local at = ByteArrayOutputStream.room(output, rest)
		buffer.copy(output.buf, at, bytes, done, rest)
		ahead.filled[section] =
			{ blocks = bytes, bytes = output:toByteArray(), starts = starts, ends = ends, open = open }
	end
	return ahead
end

-- Writes the floors and the blocks to a stream, as writeMap does after the world's size.
-- ahead: what buildings hold where it was written ahead, or nil.
function MapBytes.write(self: MapBytes, stream: any, rests: boolean?, ahead: Ahead?)
	-- By section, whether a building of it changed since.
	local stirred: { [number]: boolean } = {}
	if ahead ~= nil then
		if ahead.of == self and Idle.heard == ahead.changed then
			Idle.heard = nil
			for build in ahead.changed do
				local tile = build.tile
				if tile ~= nil then
					stirred[(tile.y * self.width + tile.x) // SECTION + 1] = true
				end
			end
		else
			-- Another save has begun since, and nobody told this one what changed. Or it is another map.
			ahead = nil
		end
	end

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
	local copy, room = buffer.copy, ByteArrayOutputStream.room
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

		local holders, cuts, datas = self.holders[section], self.cuts[section], self.datas[section] :: any
		local done = 0
		local filled = if ahead ~= nil then ahead.filled[section] else nil
		if filled ~= nil and filled.blocks == bytes then
			local starts, ends, places = filled.starts, filled.ends, filled.open
			bytes = filled.bytes
			if stirred[section] then
				places = {}
				local changed, nextOpen = (ahead :: Ahead).changed, 1
				for place, tile in holders do
					if filled.open[nextOpen] == place then
						nextOpen += 1
						table.insert(places, place)
					elseif changed[tile.build] then
						table.insert(places, place)
					end
				end
			end
			for _, place in places do
				local start = starts[place]
				local at = room(output, start - done)
				copy(output.buf, at, bytes, done, start - done)
				done = ends[place]
				writeHolder(holders[place], datas and datas[place], writes, output)
			end
		else
			for place, tile in holders do
				local cut = cuts[place]
				local at = room(output, cut - done)
				copy(output.buf, at, bytes, done, cut - done)
				done = cut
				writeHolder(tile, datas and datas[place], writes, output)
			end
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
