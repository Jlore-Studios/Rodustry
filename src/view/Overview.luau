--!strict
-- Rodustry: original file (GPL-3.0).
-- A core that lands or starts sees all of the map at first, and all of it at once is a hundred times as much as a client draws in a frame
-- else: a second or more for one picture, of which a tile has a third of a pixel. So while the camera is farther up than a player's can go,
--
--   - the map is one picture, with a pixel to a tile, which has the mean color of all that upstream draws there and its darkness: that is
--     what is left of a sprite that is so small
--   - and only a box around the camera's middle is drawn as ever, over it (Camera.detail). It has none at first, and as the camera comes
--     down more and more of what it sees, until it is all.
--
--   local overview = Overview.new()
--   overview:prepare(ticks)         some of the picture of this world's ground, as much as so many ticks of a flight have time for. All of it
--                                   without them, with Threads.rest in it
--   overview:begin()                what flies takes off or comes down: the picture gets its buildings
--   overview:frame(renderer)        before a frame of a flight is drawn: sets Camera.detail, and Renderer.overview, which draws it
--   overview:finish(renderer)       after the flight: the picture is gone, and all is drawn as ever
local Blocks: any = require("../core/content/Blocks")
local Core: any = require("../core/arc/Core")
local Draw: any = require("../core/arc/graphics/g2d/Draw")
local Groups: any = require("../core/gen/Groups")
local Pixmap: any = require("../core/arc/graphics/Pixmap")
local Rect: any = require("../core/arc/math/geom/Rect")
local Scl: any = require("../core/arc/scene/ui/layout/Scl")
local Texture: any = require("../core/arc/graphics/Texture")
local TextureRegion: any = require("../core/arc/graphics/g2d/TextureRegion")
local Threads: any = require("../core/arc/util/Threads")
local Time: any = require("../core/arc/util/Time")
local Vars: any = require("../core/Vars")

local band, bor, lshift, rshift = bit32.band, bit32.bor, bit32.lshift, bit32.rshift
local writeu32, readu32 = buffer.writeu32, buffer.readu32

local Overview = {}
Overview.__index = Overview

-- The box is at most as large as what a player sees who zooms out as far as upstream lets them, and there is one from this part of that
-- zoom on.
Overview.FROM = 0.3
-- As many buildings as a frame has room for in it.
Overview.MOST = 700

-- In how many ticks the ground's picture is made while a core starts: its camera sees more than a player's after 88 (CoreBlock's 160 with
-- Interp.pow3).
local TICKS = 60
-- A side of the squares that the floor is drawn in, in tiles and in world units, and where the first one begins.
local CHUNK = 30
local UNITS, START = CHUNK * 8, -4

-- Upstream's packer notes the mean color of a sprite, a floor's times the first and any other's times the second (its Generators' block colors).
local FLOOR, OTHER = 0.77, 1.1
-- How much of its tiles covers what isn't square: an ore, a boulder, a building. Measured from upstream's sprites, 0.28 to 0.41 for ores,
-- 0.6 for a boulder.
local ORE, THING, BUILDING = 0.35, 0.6, 0.6

local function mean(color: any, factor: number): (number, number, number)
	return math.min(color.r * 255 / factor, 255),
		math.min(color.g * 255 / factor, 255),
		math.min(color.b * 255 / factor, 255)
end

-- A tile's color without its building: 0 where nothing is drawn, as in space.
local function colorOf(tile: any, floor: any, overlay: any, block: any): number
	local air = Blocks.air
	local r, g, b, a = 0, 0, 0, 0
	local function over(what: any, factor: number, cover: number)
		if what == air or not what.hasColor then
			return
		end
		local r2, g2, b2 = mean(what.mapColor, factor)
		-- One that has another color on each tile says it so.
		local own = what:minimapColor(tile)
		if own ~= 0 then
			r2, g2, b2 = rshift(own, 24), band(rshift(own, 16), 255), band(rshift(own, 8), 255)
		end
		r, g, b, a = r + (r2 - r) * cover, g + (g2 - g) * cover, b + (b2 - b) * cover, 255
	end
	over(floor, FLOOR, 1)
	over(overlay, if overlay.wallOre then OTHER else FLOOR, ORE)
	over(block, OTHER, if block.squareSprite then 1 else THING)
	return bor(math.round(r), lshift(math.round(g), 8), lshift(math.round(b), 16), lshift(a, 24))
end

-- As BlockRenderer draws the darkness: how much of the light is left.
local function light(darkness: number): number
	return if darkness <= 0 then 1 else 1 - math.min((darkness + 0.5) / 4, 1)
end

local function dimmed(color: number, left: number): number
	if left == 1 then
		return color
	end
	return bor(
		math.round(band(color, 255) * left),
		lshift(math.round(band(rshift(color, 8), 255) * left), 8),
		lshift(math.round(band(rshift(color, 16), 255) * left), 16),
		band(color, 0xff000000)
	)
end

export type Overview = typeof(setmetatable(
	{} :: {
		-- The world that the ground's picture is of, its pixels from the top left, and how many rows are made.
		tiles: any,
		ground: buffer,
		made: number,
		-- The colors of tiles of one kind.
		known: { [number]: number },
		-- While something flies: all of it, and how many buildings each square of the map has.
		texture: any,
		region: any,
		counts: { number },
		box: any,
		draw: () -> (),
	},
	Overview
))

function Overview.new(): Overview
	local self: any = {
		tiles = nil,
		ground = buffer.create(0),
		made = 0,
		known = {},
		texture = nil,
		region = nil,
		counts = {},
		box = Rect.new(),
	}
	function self.draw()
		local tiles = self.tiles
		if self.region ~= nil and tiles ~= nil then
			Draw.rect(self.region, tiles.width * 4 - 4, tiles.height * 4 - 4, tiles.width * 8, tiles.height * 8)
		end
	end
	return setmetatable(self, Overview) :: any
end

function Overview.prepare(self: Overview, ticks: number?)
	local world = Vars.world
	local tiles = world.tiles
	if self.tiles ~= tiles then
		self.tiles, self.made = tiles, 0
		self.ground = buffer.create(tiles.width * tiles.height * 4)
		table.clear(self.known)
	end
	local width, height = tiles.width, tiles.height
	if self.made >= height then
		return
	end
	local till = if ticks == nil then height else math.min(height, self.made + math.ceil(height * ticks / TICKS))
	local ground, known, edge = self.ground, self.known, world:edgeDarkness()
	local air = Blocks.air
	for row = self.made, till - 1 do
		if ticks == nil then
			Threads.rest()
			if Vars.world.tiles ~= tiles then
				-- Another world came meanwhile.
				return
			end
		end
		local y = height - 1 - row
		for x = 0, width - 1 do
			local tile = tiles:getn(x, y)
			local floor, overlay = tile.floorField, tile.overlayField
			local block = if tile.build ~= nil then air else tile.blockField
			local kind = (block.id * 4096 + floor.id) * 4096 + overlay.id
			local color = known[kind]
			if color == nil then
				color = colorOf(tile, floor, overlay, block)
				if floor:minimapColor(tile) == 0 and block:minimapColor(tile) == 0 then
					known[kind] = color
				end
			end
			-- World.getDarkness
			local darkness = edge(x, y)
			if block ~= air and tile:isDarkened() then
				darkness = math.max(darkness, tile.data)
			end
			writeu32(ground, (row * width + x) * 4, if darkness > 0 then dimmed(color, light(darkness)) else color)
		end
		self.made = row + 1
	end
end

function Overview.begin(self: Overview, flies: any?)
	self:prepare()
	local tiles = self.tiles
	local width, height = tiles.width, tiles.height
	local pixmap = Pixmap.new(width, height)
	local pixels = pixmap:getPixels()
	buffer.copy(pixels, 0, self.ground)
	local edge, fog = Vars.world:edgeDarkness(), Vars.state.rules.fog
	local across = math.ceil(width / CHUNK)
	local counts = table.create(across * math.ceil(height / CHUNK), 0)
	local colors: { [any]: { number } } = {}
	local n = 0
	for _, build in Groups.build do
		n += 1
		if n % 256 == 0 then
			Threads.rest()
		end
		local tile, block = build.tile, build.block
		if build == flies or tile == nil or (fog and not build.wasVisible) then
			continue
		end
		local size = block.size
		local left, bottom = tile.x - (size - 1) // 2, tile.y - (size - 1) // 2
		local square = math.clamp(tile.y // CHUNK, 0, math.ceil(height / CHUNK) - 1) * across + tile.x // CHUNK + 1
		counts[square] += 1
		if not block.hasColor then
			continue
		end
		local color = colors[block]
		if color == nil then
			color = { mean(block.mapColor, OTHER) }
			colors[block] = color
		end
		local cover = if block.squareSprite then 1 else BUILDING
		for y = math.max(bottom, 0), math.min(bottom + size, height) - 1 do
			for x = math.max(left, 0), math.min(left + size, width) - 1 do
				local at = ((height - 1 - y) * width + x) * 4
				local under, left_ = readu32(pixels, at), cover * light(edge(x, y))
				local r, g, b = band(under, 255), band(rshift(under, 8), 255), band(rshift(under, 16), 255)
				writeu32(
					pixels,
					at,
					bor(
						math.round(r * (1 - cover) + color[1] * left_),
						lshift(math.round(g * (1 - cover) + color[2] * left_), 8),
						lshift(math.round(b * (1 - cover) + color[3] * left_), 16),
						0xff000000
					)
				)
			end
		end
	end
	self.counts = counts
	if self.texture ~= nil then
		self.texture:dispose()
	end
	self.texture = Texture.new(pixmap)
	self.texture:setFilter(Texture.TextureFilter.linear)
	self.region = TextureRegion.new(self.texture)
end

-- The buildings in the squares from left to right and bottom to top.
local function count(self: Overview, left: number, bottom: number, right: number, top: number): number
	local tiles, counts = self.tiles, self.counts
	local across, up = math.ceil(tiles.width / CHUNK), math.ceil(tiles.height / CHUNK)
	local sum = 0
	for y = math.max(bottom, 0), math.min(top, up - 1) do
		for x = math.max(left, 0), math.min(right, across - 1) do
			sum += counts[y * across + x + 1]
		end
	end
	return sum
end

-- How much of the world a player sees from side to side at most.
local function widest(): number
	return Core.graphics:getWidth() / Scl.scl(Vars.renderer.minZoom)
end

-- The box to draw as ever for a camera, or nil if that is all it sees. It has whole squares of the floor, since each is one picture.
function Overview.boxOf(self: Overview, x: number, y: number, width: number, height: number): any?
	local most = widest()
	local part = most / width
	if part >= 1 then
		return nil
	end
	local box = self.box
	local grown = math.clamp((part - Overview.FROM) / (1 - Overview.FROM), 0, 1)
	-- From the square in the middle on.
	local middleX, middleY = (x - START) // UNITS, (y - START) // UNITS
	if grown == 0 then
		return box:set(x, y, 0, 0)
	end
	local wide, high = most * grown / 2, most * grown * height / width / 2
	local left, right = (x - wide - START) // UNITS, (x + wide - START) // UNITS
	local bottom, top = (y - high - START) // UNITS, (y + high - START) // UNITS
	while count(self, left, bottom, right, top) > Overview.MOST and (left < right or bottom < top) do
		-- The farthest side goes.
		local far = math.max(middleX - left, right - middleX, middleY - bottom, top - middleY)
		if middleX - left == far then
			left += 1
		elseif right - middleX == far then
			right -= 1
		elseif middleY - bottom == far then
			bottom += 1
		else
			top -= 1
		end
	end
	-- A little less, so that no square beside it is touched.
	return box:set(
		left * UNITS + START + 1,
		bottom * UNITS + START + 1,
		(right - left + 1) * UNITS - 2,
		(top - bottom + 1) * UNITS - 2
	)
end

function Overview.frame(self: Overview, renderer: any)
	local camera = Core.camera
	local position = camera.position
	if widest() >= camera.width then
		camera.detail, renderer.overview = nil, nil
		if self.tiles ~= Vars.world.tiles or self.made < Vars.world:height() then
			self:prepare(math.max(1, Time.delta))
		end
		return
	end
	if self.region == nil or self.tiles ~= Vars.world.tiles then
		self:begin(renderer.launchAnimator)
	end
	camera.detail = self:boxOf(position.x, position.y, camera.width, camera.height)
	renderer.overview = self.draw
end

function Overview.finish(self: Overview, renderer: any?)
	Core.camera.detail = nil
	if renderer ~= nil then
		renderer.overview = nil
	end
	if self.texture ~= nil then
		self.texture:dispose()
	end
	self.texture, self.region = nil, nil
	self.tiles, self.made, self.ground = nil, 0, buffer.create(0)
	table.clear(self.known)
	table.clear(self.counts)
end

return Overview
