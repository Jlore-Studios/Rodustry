--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/GenerateFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: module form; a host may rest at each row; a tile that a filter leaves as it is isn't set again; a load applies filters together (applyAll).

-- A map generation filter: a pass over a map's tiles. A map keeps a list of them, which run each time it loads, and
-- the editor applies them by hand.
--
-- The translation:
--   - Java overloads apply by arity, and its subclasses override one form or the other. Here apply(tiles, input) is the
--     pass over the grid and applyGenerateInput(input) the filter on one tile, so each overrides on its own.
--   - noise's four forms are one method, told apart by their arguments: noise(input, scl, mag, octaves?, persistence?),
--     noise(seedOffset, input, scl, mag) and noise(x, y, scl, mag, octaves, persistence). rnoise's two are told apart
--     by their count.
--   - chance(x, y) is getChance: ScatterFilter and RandomItemFilter have a field of that name, and maps store filters
--     by their fields' names, so the fields keep theirs.
--   - Java packs a buffered tile's ids into a long (PackTile). Here they are three shorts of a buffer.
--   - packedData, a long, is packedHi and packedLo.
--   - A subclass's className stands for its class's simple name.
local Blocks = require("../../content/Blocks")
local Core = require("../../arc/Core")
local Floor = require("../../world/blocks/environment/Floor")
local Long = require("../../java/Long")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local OreBlock = require("../../world/blocks/environment/OreBlock")
local Pack = require("../../arc/util/Pack")
local Rand = require("../../arc/math/Rand")
local Ridged = require("../../arc/util/noise/Ridged")
local Simplex = require("../../arc/util/noise/Simplex")
local Threads = require("../../arc/util/Threads")
local Tile: any = require("../../world/Tile")
local Vars = require("../../Vars")

local f32, int32, toInt = Num.f32, Num.int32, Num.toInt

local seedr = Rand.new()

local GenerateFilter = {}
GenerateFilter.__index = GenerateFilter
GenerateFilter.className = "GenerateFilter"

-- A filter, whichever its class: subclasses add fields of their own.
export type GenerateFilter = any

function GenerateFilter.construct(self: any)
	self.seed = 0
end

local function isOre(block: any): boolean
	local mt = getmetatable(block)
	while mt ~= nil do
		if mt == OreBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- The overlay a tile keeps once its floor is set: an ore that needs a surface goes from a floor without one.
local function fitOverlay(floor: any, overlay: any): any
	return if not floor:hasSurface() and overlay:asFloor().needsSurface and isOre(overlay) then Blocks.air else overlay
end

-- What a filter made of a tile.
local function write(tile: any, input: any)
	if Floor.instanceOf(input.floor) then
		tile:setFloor(input.floor)
		tile:setOverlay(fitOverlay(input.floor, input.overlay))
	end

	if not tile:block():synthetic() and not input.block:synthetic() then
		tile:setBlock(input.block)
	end
	tile:setPackedData(input.packedHi, input.packedLo)
end

-- The pass of a filter that needs no buffer, over a world that is being made. Most filters change few of a map's tiles,
-- and The Onset has fourteen filters over 262,144 tiles, so a tile that its filter left alone isn't set again.
--
-- That changes nothing: meanwhile setFloor, setOverlay and setBlock tell nobody, so all that is left of them for what a
-- tile already has is blockChanged, and what that does to a tile (ColoredWall's color), its packed data undoes. A tile of
-- another class (the editor's), one with a building or a larger block, and an ore on a floor without a surface are set.
local function applyMaking(self: any, tiles: any, input: any)
	local applyInput = self.applyGenerateInput
	local width = tiles.width
	local array = tiles.array

	for i = 0, width * tiles.height - 1 do
		local x = i % width
		if x == 0 then
			Threads.rest()
		end
		local tile = array[i + 1]
		if getmetatable(tile) ~= Tile or tile.build ~= nil then
			input:set(tile)
			applyInput(self, input)
			write(tile, input)
			continue
		end

		local floor, block, overlay = tile.floorField, tile.blockField, tile.overlayField
		local hi, lo = 0, 0
		if tile.data ~= 0 or tile.floorData ~= 0 or tile.overlayData ~= 0 or tile.extraData ~= 0 then
			hi, lo = tile:getPackedData()
		end
		-- input:set(tile)
		input.floor, input.block, input.overlay = floor, block, overlay
		input.x, input.y = tile.x, tile.y
		input.packedHi, input.packedLo = hi, lo
		applyInput(self, input)

		if
			input.floor ~= floor
			or input.block ~= block
			or input.overlay ~= overlay
			or input.packedHi ~= hi
			or input.packedLo ~= lo
			or block.size > 1
			or (overlay ~= Blocks.air and fitOverlay(floor, overlay) ~= overlay)
		then
			write(tile, input)
		end
	end
end

function GenerateFilter.apply(self: any, tiles: any, input: any)
	local width = tiles.width
	if self:isBuffered() then
		-- buffer of tiles used, each tile's three ids packed as shorts
		local size = width * tiles.height
		local packed = buffer.create(size * 6)

		for i = 0, size - 1 do
			if i % width == 0 then
				Threads.rest()
			end
			input:set(tiles:geti(i))
			self:applyGenerateInput(input)

			buffer.writei16(packed, i * 6, input.block.id)
			buffer.writei16(packed, i * 6 + 2, input.floor.id)
			buffer.writei16(packed, i * 6 + 4, input.overlay.id)
		end

		-- write to buffer
		local content = Vars.content
		for i = 0, size - 1 do
			if i % width == 0 then
				Threads.rest()
			end
			local tile = tiles:geti(i)

			local block: any = content:block(buffer.readi16(packed, i * 6))
			local floor: any = content:block(buffer.readi16(packed, i * 6 + 2))
			local overlay: any = content:block(buffer.readi16(packed, i * 6 + 4))

			if Floor.instanceOf(floor) then
				tile:setFloor(floor)
				tile:setOverlay(fitOverlay(floor, overlay))
			end

			if not tile:block():synthetic() and not block:synthetic() then
				tile:setBlock(block)
			end
		end
	else
		local world: any = Vars.world
		if world ~= nil and world.tiles == tiles and world:isGenerating() then
			applyMaking(self, tiles, input)
			return
		end
		for _, tile in tiles do
			if tile.x == 0 then
				Threads.rest()
			end
			input:set(tile)
			self:applyGenerateInput(input)
			write(tile, input)
		end
	end
end

-- Upstream has no leaves(). Whether this filter leaves every tile with these three as it is, wherever the tile is. A
-- filter that has it must do no more to a tile than its applyGenerateInput does to an input, must look at no other tile,
-- and must draw nothing from Mathf.rand: then a load can run it together with the ones beside it.
GenerateFilter.leaves = nil :: ((self: any, floor: any, block: any, overlay: any) -> boolean)?

-- One pass over a world that is being made with all of these filters, for what a pass with each of them would do. A tile
-- goes through them in turn, but only through those that don't leave its kind alone, and a map has few kinds of tiles.
local function applyTogether(filters: { any }, tiles: any, input: any)
	local count = #filters
	local width = tiles.width
	local array = tiles.array
	-- By a tile's floor, overlay and block: for each filter, the first from it on that could change such a tile, or
	-- count + 1. False if such a tile has to go through all of them.
	local kinds: { [number]: any } = {}

	local function nextOf(floor: any, block: any, overlay: any): any
		if block.size > 1 or (overlay ~= Blocks.air and fitOverlay(floor, overlay) ~= overlay) then
			return false
		end
		local nexts = table.create(count + 1, count + 1)
		for i = count, 1, -1 do
			nexts[i] = if filters[i]:leaves(floor, block, overlay) then nexts[i + 1] else i
		end
		return nexts
	end

	for i = 0, width * tiles.height - 1 do
		if i % width == 0 then
			Threads.rest()
		end
		local tile = array[i + 1]
		local at = 1
		if getmetatable(tile) == Tile and tile.build == nil then
			while at <= count do
				local floor, block, overlay = tile.floorField, tile.blockField, tile.overlayField
				local kind = floor.id + overlay.id * 65536 + block.id * 4294967296
				local nexts = kinds[kind]
				if nexts == nil then
					nexts = nextOf(floor, block, overlay)
					kinds[kind] = nexts
				end
				if not nexts then
					break
				end
				at = nexts[at]
				-- input:set(tile), but for the packed data, which no filter here reads.
				input.floor, input.block, input.overlay = floor, block, overlay
				input.x, input.y = tile.x, tile.y
				while at <= count do
					local filter = filters[at]
					filter:applyGenerateInput(input)
					at += 1
					if input.floor ~= floor or input.block ~= block or input.overlay ~= overlay then
						input.packedHi, input.packedLo = tile:getPackedData()
						write(tile, input)
						break
					end
					at = nexts[at]
				end
			end
		end
		while at <= count do
			input:set(tile)
			filters[at]:applyGenerateInput(input)
			write(tile, input)
			at += 1
		end
	end
end

-- Gives each filter a seed and applies it, one after another: what a map's load does with its list.
function GenerateFilter.applyAll(filters: any, tiles: any, input: any)
	local world: any = Vars.world
	local making = world ~= nil and world.tiles == tiles and world:isGenerating()

	local together: { any } = {}
	local function flush()
		if #together > 0 then
			applyTogether(together, tiles, input)
			table.clear(together)
		end
	end
	for _, filter in filters do
		if making and filter.leaves ~= nil then
			filter:randomize()
			table.insert(together, filter)
		else
			flush()
			filter:randomize()
			filter:apply(tiles, input)
		end
	end
	flush()
end

-- A new array of options for configuring this filter.
function GenerateFilter.options(self: any): { any }
	error(`AbstractMethodError: {self.className}.options`, 2)
end

-- Applies the actual filter on the input.
function GenerateFilter.applyGenerateInput(_self: any, _input: any) end

-- Draws any additional guides.
function GenerateFilter.draw(_self: any, _image: any) end

function GenerateFilter.simpleName(self: any): string
	return (string.gsub(string.lower(self.className), "filter", ""))
end

-- Localized display name.
function GenerateFilter.name(self: any): string
	return Core.bundle:get("filter." .. self:simpleName())
end

function GenerateFilter.icon(_self: any): string
	return "\0"
end

-- Sets the seed to a random number.
function GenerateFilter.randomize(self: any)
	self.seed = Mathf.randomInt(999999999)
end

-- Whether this filter needs a read/write buffer (e.g. not a 1:1 tile mapping).
function GenerateFilter.isBuffered(_self: any): boolean
	return false
end

-- Whether this filter can *only* be used while generating the map, e.g. is not undoable.
function GenerateFilter.isPost(_self: any): boolean
	return false
end

-- utility generation functions; + 10 is added as noise has similar values at 0,0

function GenerateFilter.noise(self: any, a: any, b: any, c: number, d: number?, e: number?, g: number?): number
	local seed: number = self.seed
	if type(a) == "table" then
		-- noise(input, scl, mag) and noise(input, scl, mag, octaves, persistence)
		local octaves, persistence = d or 1, e or 0
		return f32(Simplex.noise2d(seed, octaves, persistence, f32(1 / b), int32(a.x + 10), int32(a.y + 10)) * c)
	elseif type(b) == "table" then
		-- noise(seedOffset, input, scl, mag)
		return f32(Simplex.noise2d(int32(a + seed), 1, 0, f32(1 / c), int32(b.x + 10), int32(b.y + 10)) * (d :: number))
	end
	-- noise(x, y, scl, mag, octaves, persistence)
	return f32(Simplex.noise2d(seed, e :: number, g :: number, f32(1 / c), f32(a + 10), f32(b + 10)) * (d :: number))
end

-- rnoise(x, y, scl, mag) and rnoise(x, y, octaves, scl, falloff, mag).
function GenerateFilter.rnoise(
	self: any,
	x: number,
	y: number,
	a: number,
	b: number,
	falloff: number?,
	mag: number?
): number
	local seed = int32(self.seed + 1)
	if falloff == nil or mag == nil then
		return f32(Ridged.noise2d(seed, toInt(x), toInt(y), f32(1 / a)) * b)
	end
	return f32(Ridged.noise2d(seed, toInt(x), toInt(y), a, falloff, f32(1 / b)) * mag)
end

function GenerateFilter.getChance(self: any, x: number, y: number): number
	-- Mathf.randomSeed(long): Mathf's takes a number, which doesn't hold every long.
	local hi, lo = Pack.longInt(x, int32(y + self.seed))
	seedr:setSeedLong(Long.mul(hi, lo, 0, 99999))
	return seedr:nextFloat()
end

function GenerateFilter.copy(self: any): any
	return table.clone(self)
end

-- An input for generating at a certain coordinate. Should only be instantiated once.
local GenerateInput = {}
GenerateInput.__index = GenerateInput
GenerateFilter.GenerateInput = GenerateInput

type InputFields = {
	-- input size parameters
	x: number,
	y: number,
	width: number,
	height: number,
	-- output parameters
	floor: any,
	block: any,
	overlay: any,
	packedHi: number,
	packedLo: number,
	-- TileProvider: a tile at in-bounds coordinates.
	buffer: (number, number) -> any,
}

export type GenerateInput = typeof(setmetatable({} :: InputFields, GenerateInput))

function GenerateInput.new(): GenerateInput
	return setmetatable(
		{
			x = 0,
			y = 0,
			width = 0,
			height = 0,
			floor = nil,
			block = nil,
			overlay = nil,
			packedHi = 0,
			packedLo = 0,
			buffer = (nil :: any) :: (number, number) -> any,
		} :: InputFields,
		GenerateInput
	)
end

-- set(tile), and set(x, y, block, floor, overlay, packedHi, packedLo).
function GenerateInput.set(
	self: GenerateInput,
	x: any,
	y: number?,
	block: any,
	floor: any,
	overlay: any,
	packedHi: number?,
	packedLo: number?
)
	if y == nil then
		local tile = x
		local hi, lo = tile:getPackedData()
		self:set(tile.x, tile.y, tile:block(), tile:floor(), tile:overlay(), hi, lo)
		return
	end
	self.floor = floor
	self.block = block
	self.overlay = overlay
	self.x = x
	self.y = y
	self.packedHi = packedHi :: number
	self.packedLo = packedLo :: number
end

function GenerateInput.begin(self: GenerateInput, width: number, height: number, provider: (number, number) -> any)
	self.buffer = provider
	self.width = width
	self.height = height
end

function GenerateInput.tile(self: GenerateInput, x: number, y: number): any
	return self.buffer(Mathf.clampInt(toInt(x), 0, self.width - 1), Mathf.clampInt(toInt(y), 0, self.height - 1))
end

return GenerateFilter
