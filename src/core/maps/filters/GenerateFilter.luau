--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/GenerateFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: module form; a host may rest at each row; a tile that a filter leaves as it is isn't set again.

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
