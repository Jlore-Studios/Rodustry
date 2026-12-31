--!strict
-- Rodustry: original file (GPL-3.0).
-- The lights in the dark, as one EditableImage over the world: what LightRenderer draws between its two steps goes into
-- a LightMap, and the map's picture into the image. SpriteFrame shows it where the darkness goes.
--
-- A light shows as a round glow of its size, whatever region it has: upstream's glow, circle-shadow, is nearly all of
-- them. A line's glow comes as three quads of circle-end: its middle, which says where it is, then its two ends.
--
-- The cells are as fine as they can be without the picture taking longer than one with LightMap's own cells did (cellFor): how much of the world
-- the last picture's lights went over says how long. With a core and a unit in a wide view that is 8 units where it was 16.

local Editable = require("./Editable")
local LaidDown = require("./LaidDown")
local LightMap = require("./LightMap")

local Lights = {}
Lights.__index = Lights

-- The cells there may be, the finest first.
local CELLS = { 4, 6, 8, 12, 16, 24 }
-- What a picture with LightMap's own cells may take, counted in cells that a light goes over: a part of its cells, and of those that lights
-- go over there. (docs/lanes/light.md has how it was measured.)
local PLAIN, LIT = 1 / 4, 0.85
-- Finer ones than now have to take that much less, so that the light doesn't change its look to and fro.
local LESS = 0.8

type Kept = { image: EditableImage? }

export type Lights = typeof(setmetatable(
	{} :: {
		map: LightMap.LightMap,
		-- An image for each size the picture has had: zooming goes through a few. One has none if Roblox gave none.
		images: { [number]: Kept },
		-- How many frames go by from one drawing to the next, and how many have.
		every: number,
		passed: number,
		-- How many of a line's quads are still to come.
		ends: number,
		-- How much of the world the last picture's lights went over, in square units, one counted for each. None yet, if nil.
		area: number?,
		-- How large the box was that it saw.
		seen: number,
	},
	Lights
))

function Lights.new(every: number): Lights
	return setmetatable({
		map = LightMap.new(),
		images = {},
		every = every,
		passed = every,
		ends = 0,
		area = nil :: number?,
		seen = 1,
	}, Lights)
end

-- How large the cells are for a box, where lights go over so much of the world: now is what they were.
function Lights.cellFor(width: number, height: number, beside: number, area: number?, now: number): number
	local plain = LightMap.cellOf(width, height)
	if area == nil then
		return plain
	end
	local cells = LightMap.across(width, beside, plain) * LightMap.across(height, beside, plain)
	local most = cells * PLAIN + area / (plain * plain) * LIT
	for _, cell in CELLS do
		if cell >= plain then
			break
		elseif area / (cell * cell) <= (if cell < now then most * LESS else most) then
			return cell
		end
	end
	return plain
end

-- Starts a frame that sees a box of the world, and may see as far as beside outside it until the next. False if the lights
-- stay as they were.
function Lights.begin(self: Lights, left: number, bottom: number, right: number, top: number, beside: number): boolean
	local map = self.map
	self.passed += 1
	if
		self.passed < self.every
		and left - beside >= map.x
		and bottom - beside >= map.y
		and right + beside <= map.x + map.columns * map.cell
		and top + beside <= map.y + map.rows * map.cell
	then
		return false
	end
	self.passed, self.ends = 0, 0
	local width, height, area = right - left, top - bottom, self.area
	if area ~= nil then
		-- What comes into view as it gets larger is taken to be as full of lights.
		area *= math.max(1, width * height / self.seen)
	end
	self.seen = width * height
	map:start(left, bottom, right, top, beside, Lights.cellFor(width, height, beside, area, map.cell))
	return true
end

-- A command between the two steps.
function Lights.draw(self: Lights, list: any, i: number)
	local kind = list:kind(i)
	if kind == list.SPRITE then
		local x, y, width, height, rotation = list:rect(i)
		if (x + y + width + height + rotation) * 0 == 0 then
			self.map:glow(x, y, width, height, rotation, list:color(i))
		end
	elseif kind == list.QUAD then
		local texture = list:source(i)
		local name = if texture ~= nil then texture.name else "white"
		if name == "circle-end" then
			self.ends = (self.ends + 2) % 3
			if self.ends ~= 2 then
				return
			end
		end
		local x1, y1, color = list:corner(i, 0)
		local x2, y2 = list:corner(i, 1)
		local x3, y3 = list:corner(i, 2)
		local x4, y4 = list:corner(i, 3)
		if (x1 + y1 + x2 + y2 + x3 + y3 + x4 + y4) * 0 ~= 0 then
			return
		end
		if name == "circle-end" then
			-- Across it from the first corner to the second, and along it from there to the third.
			local stroke = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 2
			self.map:line((x1 + x2) / 2, (y1 + y2) / 2, (x3 + x4) / 2, (y3 + y4) / 2, stroke, color)
		else
			self.map:quad(x1, y1, x2, y2, x3, y3, x4, y4, color)
		end
	end
end

-- Ends a frame's drawing, over an ambient color. The image stays as it is until finish.
function Lights.mix(self: Lights, ambient: any)
	local map = self.map
	map:write(ambient.r, ambient.g, ambient.b, ambient.a)
	self.area = map.reached * map.cell * map.cell
end

local function write(image: any, size: Vector2, pixels: buffer)
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
end

-- Puts it into the image: at once, or with what else is to be done `later`.
function Lights.finish(self: Lights, later: LaidDown.LaidDown?)
	local map = self.map
	local size, key = Vector2.new(map.columns, map.rows), map.columns * 65536 + map.rows
	local kept = self.images[key]
	if kept == nil then
		kept = { image = Editable.new(map.columns, map.rows) }
		self.images[key] = kept
	end
	local image = kept.image
	if image == nil then
		return
	elseif later ~= nil then
		later:add(write, image, size, map.pixels)
	else
		write(image, size, map.pixels)
	end
end

-- The image, and the box it covers: its middle, its width and its height. Nil if there is none.
function Lights.shown(self: Lights): (any?, number, number, number, number)
	local map = self.map
	local width, height = map.columns * map.cell, map.rows * map.cell
	local kept = self.images[map.columns * 65536 + map.rows]
	return if kept ~= nil then kept.image else nil, map.x + width / 2, map.y + height / 2, width, height
end

function Lights.destroy(self: Lights)
	for _, kept in self.images do
		if kept.image ~= nil then
			kept.image:Destroy()
		end
	end
	table.clear(self.images)
end

return Lights
