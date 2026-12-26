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
--   overview:begin()                the picture gets its buildings. frame does it too, if nobody did
--   overview:frame(renderer)        before a frame of a flight is drawn: sets Camera.detail, and Renderer.overview, which draws it
--   overview:finish(renderer)       after the flight: the picture is gone, and all is drawn as ever
local Blocks: any = require("../core/content/Blocks")
local Core: any = require("../core/arc/Core")
local Draw: any = require("../core/arc/graphics/g2d/Draw")
local Pixmap: any = require("../core/arc/graphics/Pixmap")
local Rect: any = require("../core/arc/math/geom/Rect")
local Scl: any = require("../core/arc/scene/ui/layout/Scl")
local Team: any = require("../core/game/Team")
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
Overview.MOST = 2500

-- In how many ticks the ground's picture is made while a core starts: its camera sees more than a player's after 88 (CoreBlock's 160 with
-- Interp.pow3).
local TICKS = 60
-- And how many buildings are laid over it in each tick after that.
local LAID = 800
-- A side of the squares that the floor is drawn in, in tiles and in world units, and where the first one begins.
local CHUNK = 30
local UNITS, START = CHUNK * 8, -4

-- Upstream's packer notes the mean color of a sprite, a floor's times the first and any other's times the second (its Generators' block colors).
local FLOOR, OTHER = 0.77, 1.1
local ITEM = 1.4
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
		if what == air or not (what.hasColor or what.itemDrop ~= nil) then
			return
		end
		-- An ore has the color of its item, which its sprites are darker than.
		local r2, g2, b2 = mean(what.mapColor, if what.hasColor then factor else ITEM)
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

type Laying = { pixmap: any, builds: { any }, laid: number, colors: { [any]: { number } } }
type Squares = { left: number, right: number, bottom: number, top: number }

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
		-- What it is made of, while it is.
		laying: Laying?,
		counts: { number },
		-- The box, and its squares.
		box: any,
		has: Squares?,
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
		laying = nil,
		counts = {},
		box = Rect.new(),
		has = nil,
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
		self.tiles, self.made, self.laying = tiles, 0, nil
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

-- Lays buildings over the ground, so many of them at most, and returns whether all are.
local function lay(self: Overview, most: number): boolean
	local tiles = self.tiles
	local width, height = tiles.width, tiles.height
	local across, up = math.ceil(width / CHUNK), math.ceil(height / CHUNK)
	local before = self.laying
	local laying: Laying
	if before ~= nil then
		laying = before
	else
		local builds = {}
		-- Groups.build has only those that update, and no wall.
		for _, team in Team.all do
			local data = Vars.state.teams:getOrNull(team)
			if data ~= nil then
				for _, build in data.buildings do
					table.insert(builds, build)
				end
			end
		end
		laying = { pixmap = Pixmap.new(width, height), builds = builds, laid = 0, colors = {} }
		self.laying = laying
		buffer.copy(laying.pixmap:getPixels(), 0, self.ground)
		self.counts = table.create(across * up, 0)
	end
	local pixels, builds, counts, colors = laying.pixmap:getPixels(), laying.builds, self.counts, laying.colors
	local edge, fog = Vars.world:edgeDarkness(), Vars.state.rules.fog
	local till = math.min(#builds, laying.laid + most)
	for n = laying.laid + 1, till do
		if n % 256 == 0 then
			Threads.rest()
		end
		local build = builds[n]
		local tile, block = build.tile, build.block
		if tile == nil or (fog and not build.wasVisible) then
			continue
		end
		local size = block.size
		local left, bottom = tile.x - (size - 1) // 2, tile.y - (size - 1) // 2
		counts[tile.y // CHUNK * across + tile.x // CHUNK + 1] += 1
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
				local under, seen = readu32(pixels, at), cover * light(edge(x, y))
				local red, green, blue = band(under, 255), band(rshift(under, 8), 255), band(rshift(under, 16), 255)
				writeu32(
					pixels,
					at,
					bor(
						math.round(red * (1 - cover) + color[1] * seen),
						lshift(math.round(green * (1 - cover) + color[2] * seen), 8),
						lshift(math.round(blue * (1 - cover) + color[3] * seen), 16),
						0xff000000
					)
				)
			end
		end
	end
	laying.laid = till
	return till == #builds
end

-- The picture is there from here on.
local function show(self: Overview)
	if self.texture ~= nil then
		self.texture:dispose()
	end
	self.texture = Texture.new((self.laying :: any).pixmap)
	self.texture:setFilter(Texture.TextureFilter.linear)
	self.region = TextureRegion.new(self.texture)
	self.laying = nil
end

function Overview.begin(self: Overview)
	self:prepare()
	lay(self, math.huge)
	show(self)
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

-- The squares to draw as ever for a camera, from left to right and bottom to top, or nil if there are none yet.
local function squaresFor(self: Overview, width: number, height: number): (number?, number, number, number)
	local position = Core.camera.position
	local x, y = position.x - START, position.y - START
	local most = widest()
	local wide, high = width / 2, height / 2
	local far = width > most
	if far then
		local part = most / width
		local grown = (part - Overview.FROM) / (1 - Overview.FROM)
		if grown <= 0 then
			return nil, 0, 0, 0
		end
		wide, high = most * grown / 2, most * grown * height / width / 2
	end
	local left, right, bottom, top = (x - wide) // UNITS, (x + wide) // UNITS, (y - high) // UNITS, (y + high) // UNITS
	if far then
		local middleX, middleY = x // UNITS, y // UNITS
		while (left < right or bottom < top) and count(self, left, bottom, right, top) > Overview.MOST do
			-- The farthest side goes.
			local away = math.max(middleX - left, right - middleX, middleY - bottom, top - middleY)
			if middleX - left == away then
				left += 1
			elseif right - middleX == away then
				right -= 1
			elseif middleY - bottom == away then
				bottom += 1
			else
				top -= 1
			end
		end
	end
	return left, bottom, right, top
end

-- The box to draw as ever, or nil if that is all that the camera sees. It has whole squares of the floor, since each of them is one picture,
-- and gets one more side of them in a frame: whatever is seen for the first time takes several times as long as it does then.
function Overview.boxOf(self: Overview, width: number, height: number): any?
	local left, bottom, right, top = squaresFor(self, width, height)
	local box, position = self.box, Core.camera.position
	if left == nil then
		self.has = nil
		return box:set(position.x, position.y, 0, 0)
	end
	local before = self.has
	local x, y = (position.x - START) // UNITS, (position.y - START) // UNITS
	local has: Squares = before or { left = x, right = x, bottom = y, top = y }
	self.has = has
	if has.left > right or has.right < left or has.bottom > top or has.top < bottom then
		-- The camera is elsewhere.
		has.left, has.right, has.bottom, has.top = x, x, y, y
	elseif before ~= nil then
		has.left, has.right = math.max(has.left, left), math.min(has.right, right)
		has.bottom, has.top = math.max(has.bottom, bottom), math.min(has.top, top)
		-- The one that is missing the most.
		local missing = math.max(has.left - left, right - has.right, has.bottom - bottom, top - has.top)
		if missing > 0 then
			if has.left - left == missing then
				has.left -= 1
			elseif right - has.right == missing then
				has.right += 1
			elseif has.bottom - bottom == missing then
				has.bottom -= 1
			else
				has.top += 1
			end
		end
	end
	if has.left == left and has.right == right and has.bottom == bottom and has.top == top and not self:far() then
		return nil
	end
	-- A little less, so that no square beside it is touched.
	return box:set(
		has.left * UNITS + START + 1,
		has.bottom * UNITS + START + 1,
		(has.right - has.left + 1) * UNITS - 2,
		(has.top - has.bottom + 1) * UNITS - 2
	)
end

-- Whether the camera is farther up than a player's goes.
function Overview.far(_self: Overview): boolean
	return Core.camera.width > widest()
end

-- Whether what started has left the camera where no player's can be, over the same world.
function Overview.left(self: Overview, renderer: any): boolean
	return self.tiles == Vars.world.tiles and renderer.camerascale < renderer:minScale() * 0.99
end

function Overview.frame(self: Overview, renderer: any)
	local camera, tiles = Core.camera, Vars.world.tiles
	if self.region == nil or self.tiles ~= tiles then
		if not self:far() then
			-- One that starts is as near as ever. The picture is made until it isn't.
			camera.detail, renderer.overview = nil, nil
			local ticks = math.max(1, Time.delta)
			if self.tiles ~= tiles or self.made < tiles.height then
				self:prepare(ticks)
				return
			elseif not lay(self, math.ceil(ticks * LAID)) then
				return
			end
			show(self)
		else
			self:begin()
		end
		-- All that is seen was drawn before.
		local left, bottom, right, top = squaresFor(self, camera.width, camera.height)
		self.has = if left ~= nil and not self:far()
			then { left = left, bottom = bottom, right = right, top = top }
			else nil
	end
	camera.detail = self:boxOf(camera.width, camera.height)
	-- Also under a view that is drawn as ever: a square of the floor may come later than it is seen.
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
	self.texture, self.region, self.laying, self.has = nil, nil, nil, nil
	self.tiles, self.made, self.ground = nil, 0, buffer.create(0)
	table.clear(self.known)
	table.clear(self.counts)
end

return Overview
