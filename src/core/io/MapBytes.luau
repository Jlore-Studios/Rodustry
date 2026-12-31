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
-- A save that is written beside the game (SaveAhead) has a part of that written ahead, some sections in each tick, and yet all of what write()
-- gives then is as it is in that moment. The sections are made ahead, and so is what those buildings hold that only stand there, as walls and
-- power nodes do, three of four in a large base (isPlain). Nobody has to say that one of these changed: write() looks at each again, at all that a save
-- has of it, and what isn't as it was is written anew. That takes a tenth of writing it. All others are written in write() itself.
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
	-- For the specs: how many of the last write()'s buildings and tiles were written in it, and not taken over from what was written ahead.
	wrote: number,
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
			wrote = 0,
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

-- By class, whether a save has nothing of its buildings but what every building has.
local bare: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function isBare(class: any): boolean
	local is = bare[class]
	if is == nil then
		is = class.write == BuildingComp.write
			and class.writeAll == BuildingComp.writeAll
			and class.writeBase == BuildingComp.writeBase
			and class.version == BuildingComp.version
			and class.moduleBitmask == BuildingComp.moduleBitmask
			and class.catchUp == nil
		bare[class] = is
	end
	return is
end

-- Whether all that a save has of a building is what Stamps has room for. There is no fog.
local function isPlain(build: any): boolean
	return isBare(getmetatable(build))
		and build.items == nil
		and build.liquids == nil
		and build.timeScale == 1
		and build.lastDisabler == nil
end

-- What a save has of a section's plain buildings, as it was when they were written: by building, in their order, all that writeAllTo looks at.
type Stamps = {
	-- Which of the section's holders each is.
	places: { number },
	builds: { any },
	health: { number },
	rotation: { number },
	team: { any },
	enabled: { boolean },
	efficiency: { number },
	optional: { number },
	-- Its power module, if it has one, with that one's status and what it is linked with.
	power: { any },
	status: { number },
	links: { { number } | false },
}

-- Whether it is -0, which is 0 to ~= but has other bytes.
local function isMinus(value: number): boolean
	return value == 0 and 1 / value < 0
end

local NAN = 0 / 0

local function stamp(stamps: Stamps, place: number, build: any)
	local at = #stamps.places + 1
	local power = build.power
	stamps.places[at], stamps.builds[at] = place, build
	-- NaN is never what it was, so -0 is written again.
	stamps.health[at], stamps.rotation[at] = if isMinus(build.health) then NAN else build.health, build.rotation
	stamps.team[at], stamps.enabled[at] = build.team, build.enabled
	stamps.efficiency[at], stamps.optional[at] = build.efficiency, build.optionalEfficiency
	stamps.power[at] = power or false
	stamps.status[at] = if power == nil then 0 elseif isMinus(power.status) then NAN else power.status
	stamps.links[at] = if power ~= nil then table.move(power.links.items, 1, power.links.size, 1, {}) else false
end

-- Whether the power module that one had says the same.
local function linked(stamps: Stamps, at: number, power: any): boolean
	local links = stamps.links[at] :: { number }
	local items, size = power.links.items, power.links.size
	if stamps.status[at] ~= power.status or isMinus(power.status) or #links ~= size then
		return false
	end
	for i, link in links do
		if items[i] ~= link then
			return false
		end
	end
	return true
end

-- The places of those that aren't what they were, or nil if there are none. One that is no number (NaN) isn't what it was.
local function others(stamps: Stamps, holders: { any }): { number }?
	local builds, healths, rotations, teams = stamps.builds, stamps.health, stamps.rotation, stamps.team
	local enableds, efficiencies, optionals, powers = stamps.enabled, stamps.efficiency, stamps.optional, stamps.power
	local out: { number }? = nil
	for at, place in stamps.places do
		local build = holders[place].build
		if
			build ~= builds[at]
			or build.health ~= healths[at]
			or (healths[at] == 0 and isMinus(build.health))
			or build.rotation ~= rotations[at]
			or build.team ~= teams[at]
			or build.enabled ~= enableds[at]
			or build.efficiency ~= efficiencies[at]
			or build.optionalEfficiency ~= optionals[at]
			or build.timeScale ~= 1
			or build.lastDisabler ~= nil
			or build.items ~= nil
			or build.liquids ~= nil
			or (build.power or false) ~= powers[at]
			or (powers[at] and not linked(stamps, at, powers[at]))
		then
			local list: { number } = out or {}
			table.insert(list, place)
			out = list
		end
	end
	return out
end

-- What was written of a section ahead.
type Filled = {
	-- The section's bytes that this goes by. If it has others by now, all of it is written again.
	blocks: buffer,
	-- The same with what its plain buildings hold, and by holder where in them that begins and ends: nowhere yet, for the others.
	bytes: buffer,
	starts: { number },
	ends: { number },
	stamps: Stamps,
	-- Which holders are written in write(), in order.
	open: { number },
}

export type Ahead = {
	-- The map that it is of.
	of: any,
	filled: { Filled },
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

-- Writes ahead what write() can take over. Rests after each section and each few buildings (Threads.rest), and the world may go on meanwhile. Nil if it
-- is another world by then.
function MapBytes.ahead(self: MapBytes): Ahead?
	local world = Vars.world
	local tiles = world.tiles
	-- Whether it is another world by now, or this one's map is being made anew, of which nobody tells.
	local function gone(): boolean
		return world.tiles ~= tiles or tiles.kept ~= self
	end
	local ahead: Ahead = { of = self, filled = {} }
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
		local stamps: Stamps = {
			places = {},
			builds = {},
			health = {},
			rotation = {},
			team = {},
			enabled = {},
			efficiency = {},
			optional = {},
			power = {},
			status = {},
			links = {},
		}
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
			local build = tile.build
			if datas and datas[place] or Vars.state.rules.fog or not isPlain(build) then
				table.insert(open, place)
				if build ~= nil then
					-- So that write() has only some ticks to make up for.
					Idle.settled(build)
				end
			else
				stamp(stamps, place, build)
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
			{ blocks = bytes, bytes = output:toByteArray(), starts = starts, ends = ends, stamps = stamps, open = open }
	end
	return ahead
end

-- Writes the floors and the blocks to a stream, as writeMap does after the world's size, all of it as it is now.
-- ahead: what was written ahead, or nil.
function MapBytes.write(self: MapBytes, stream: any, rests: boolean?, ahead: Ahead?)
	if ahead ~= nil and (ahead.of ~= self or Vars.state.rules.fog) then
		-- Another map, or one of which a save has more than Stamps.
		ahead = nil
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
	local wrote = 0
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
			local again = others(filled.stamps, holders)
			if again ~= nil then
				places = table.move(places, 1, #places, #again + 1, again)
				table.sort(places)
			end
			wrote += #places
			for _, place in places do
				local start = starts[place]
				local at = room(output, start - done)
				copy(output.buf, at, bytes, done, start - done)
				done = ends[place]
				writeHolder(holders[place], datas and datas[place], writes, output)
			end
		else
			wrote += #holders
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
	self.wrote = wrote
end

return MapBytes
