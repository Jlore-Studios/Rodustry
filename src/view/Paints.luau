--!strict
-- Rodustry: original file (GPL-3.0).
-- Skins as a client shows them (src/net/Skins, docs/API.md, "Skins"): the sprites of a unit or a turret, painted anew as the game
-- runs. Nothing is uploaded for a skin.
--
--   local paints = Paints.new(skins, read, make)     read and make: as Sheets has them, the host's
--   paints:of(id)                                    a skin's Paint, or nil if there is none of that id
--   paint.of[texture]                                the texture that shows a sprite in it, or false: it has none, or not yet
--   paints:retry()                                   there may be images now that there weren't
--   Paints.painted(pixels, width, height, skin)      the pixels of a sprite in a skin
--
-- A sprite is painted the first time that it is drawn in a skin, beside the frames, and shows as it is until then. A paint's version
-- counts what has come, for whoever keeps what it drew. DrawList takes the other texture as something draws (DrawList.paint), so from there on
-- it is like any other sprite.
--
-- What stays as it is: the cells of units, which show whose they are, whatever shines as a weapon heats up, shadows, liquids, and the parts of a sprite that
-- have a strong color of their own, by which a player knows what it is.
local Core = require("../core/arc/Core") :: any
local Skins = require("../net/Skins")
local Texture = require("../core/arc/graphics/Texture") :: any
local Threads = require("../core/arc/util/Threads") :: any

local floor, sqrt, abs, min, max, sin = math.floor, math.sqrt, math.abs, math.min, math.max, math.sin
local readu8, writeu8, readu32, writeu32 = buffer.readu8, buffer.writeu8, buffer.readu32, buffer.writeu32

local Paints = {}
Paints.__index = Paints

export type Pixels = { data: buffer, width: number, height: number }
export type Read = (region: any, ready: (Pixels?) -> ()) -> ()
export type Make = (width: number, height: number, pixels: buffer, ready: (object: any) -> ()) -> ()
export type Paint = { version: number, of: { [any]: any } }
export type Paints = typeof(setmetatable(
	{} :: {
		skins: Skins.Skins,
		read: Read,
		make: Make,
		paints: { [string]: Paint },
		-- How many sprites are painted or being painted, of all skins together.
		count: number,
		-- Those whose pixels couldn't be had, to be asked for again.
		missing: { { paint: Paint, texture: any } },
	},
	Paints
))

-- So many sprites are painted at most, and none that is larger than this to a side. Any more stay as they are.
local MOST, LARGEST = 600, 512
-- The brightness of what is darkest and lightest in upstream's sprites of units and turrets, but for their outlines.
local DARK, LIGHT = 0.2, 0.78
-- What of a color is its own: from so much on some of it stays, and all from FULL on.
local OWN, FULL = 0.3, 0.55
-- Where a sprite is darker than this it is its outline, or a gap, which no pattern goes over.
local OUTLINE = 0.29

-- Whether a sprite has the skin's colors alone, by its name: what a turret stands on. The pattern is the turret's.
function Paints.calm(name: string): boolean
	return string.find(name, "block%-%d$") ~= nil or string.find(name, "%-base$") ~= nil
end

-- Whether a sprite is painted, by its name.
function Paints.takes(name: string): boolean
	return string.find(name, "%-cell") == nil
		and string.find(name, "%-heat") == nil
		and string.find(name, "%-glow") == nil
		and string.find(name, "%-liquid") == nil
		and string.find(name, "%-full$") == nil
		and string.find(name, "%-shadow") == nil
		and string.find(name, "^circle") == nil
		and string.find(name, "^laser") == nil
		and string.find(name, "^item%-") == nil
		and string.find(name, "^liquid%-") == nil
		and string.find(name, "^status%-") == nil
		and string.find(name, "^particle") == nil
		and string.find(name, "beam") == nil
		and name ~= "white"
		and name ~= "error"
		and string.sub(name, 1, 1) ~= "\0"
end

-- A number from 0 to 1 that goes by two whole ones, the same everywhere.
local function hash(x: number, y: number, salt: number): number
	local n = bit32.bxor(x * 374761 + salt * 668265, y * 1274126177 % 4294967296) % 4294967296
	n = bit32.bxor(n, bit32.rshift(n, 13)) * 60493 % 4294967296
	n = bit32.bxor(n, bit32.rshift(n, 16))
	return n / 4294967296
end

-- Smooth noise from 0 to 1.
local function noise(x: number, y: number, salt: number): number
	local left, top = floor(x), floor(y)
	local across, down = x - left, y - top
	across, down = across * across * (3 - 2 * across), down * down * (3 - 2 * down)
	local above = hash(left, top, salt) * (1 - across) + hash(left + 1, top, salt) * across
	local below = hash(left, top + 1, salt) * (1 - across) + hash(left + 1, top + 1, salt) * across
	return above * (1 - down) + below * down
end

-- Each says of a place, in cells of the pattern's from the sprite's middle, how much paint is there, from 0 to 1, and which. fine: how
-- large a pixel is in cells.
type Pattern = (x: number, y: number, fine: number) -> (number, number)

local function edge(value: number, at: number, fine: number): number
	return min(1, max(0, (value - at) / fine + 0.5))
end

local PATTERNS: { [string]: Pattern } = {
	camo = function(x, y, fine)
		local second = noise(x * 1.1 + 40, y * 1.1, 2)
		if second > 0.62 then
			return edge(second, 0.62, fine), 2
		end
		return edge(noise(x * 0.9, y * 0.9, 1), 0.52, fine), 1
	end,

	stripes = function(x, y, fine)
		local at = (x + y) * 0.62 % 1
		return min(edge(at, 0, fine), edge(-at, -0.5, fine)), 1
	end,

	tiger = function(x, y, fine)
		local bent = y * 0.95 + (noise(x * 0.8, y * 0.5, 3) - 0.5) * 2.2
		local wave = sin(bent * 3.1416)
		-- Each is thicker at its middle than at its ends.
		local thick = 0.62 + 0.36 * abs(noise(x * 0.7 + 9, floor(bent) * 3.7, 4) * 2 - 1)
		return edge(abs(wave), thick, fine * 2), floor(bent) % 2 + 1
	end,

	cracks = function(x, y, fine)
		local column, row = floor(x), floor(y)
		local first, second = 9, 9
		for i = column - 1, column + 1 do
			for j = row - 1, row + 1 do
				local dx, dy = i + hash(i, j, 5) - x, j + hash(i, j, 6) - y
				local far = dx * dx + dy * dy
				if far < first then
					first, second = far, first
				elseif far < second then
					second = far
				end
			end
		end
		local gap = sqrt(second) - sqrt(first)
		return edge(-gap, -0.11, fine * 1.2), if gap < 0.045 then 2 else 1
	end,

	circuit = function(x, y, fine)
		-- A line through the middle of each cell, along or down, that ends in a dot or goes on.
		local column, row = floor(x), floor(y)
		local dx, dy = x - column - 0.5, y - row - 0.5
		local way = hash(column, row, 7)
		local line = 0
		if way < 0.4 then
			line = edge(-abs(dy), -0.09, fine)
		elseif way < 0.8 then
			line = edge(-abs(dx), -0.09, fine)
		end
		if hash(column, row, 8) < 0.45 then
			local far = sqrt(dx * dx + dy * dy)
			local ring = edge(-abs(far - 0.2), -0.08, fine)
			if far < 0.16 then
				line = 0
			end
			line = max(line, ring)
		end
		return line, if hash(column // 2, row // 2, 9) < 0.5 then 1 else 2
	end,

	hive = function(x, y, fine)
		-- How far it is to the edge of the nearest of two sets of hexagons.
		local wide, high = 1, 1.7321
		local ax, ay = (x + 0.5) % wide - 0.5, (y + high / 2) % high - high / 2
		local bx, by = x % wide - 0.5, y % high - high / 2
		if bx * bx + by * by < ax * ax + ay * ay then
			ax, ay = bx, by
		end
		ax, ay = abs(ax), abs(ay)
		return edge(max(ax, ax * 0.5 + ay * 0.866), 0.41, fine), 1
	end,

	stars = function(x, y, fine)
		-- A star in most cells, some with rays, before clouds.
		local column, row = floor(x * 1.6), floor(y * 1.6)
		local chance = hash(column, row, 10)
		if chance < 0.62 then
			local dx = x * 1.6 - column - 0.2 - 0.6 * hash(column, row, 11)
			local dy = y * 1.6 - row - 0.2 - 0.6 * hash(column, row, 12)
			local far, size = sqrt(dx * dx + dy * dy), 0.09 + 0.1 * hash(column, row, 13)
			local star = edge(-far, -size, fine * 1.6)
			if chance < 0.16 then
				star = max(star, edge(-min(abs(dx), abs(dy)) * 6 - far, -size * 3.4, fine * 3))
			end
			if star > 0 then
				return star, if chance < 0.3 then 1 else 3
			end
		end
		return max(0, noise(x * 0.8, y * 0.8, 14) - 0.5) * 0.9, 2
	end,

	shine = function(x, y, _fine)
		local at = (x * 0.8 + y * 0.45) * 0.36 % 1
		local band = max(0, 1 - abs(at - 0.5) * 7)
		return band * band * 0.75, 1
	end,
}

-- A sprite's pixels in a skin, four bytes each from the top left. calm: without its pattern. rest: called after each row.
function Paints.painted(
	data: buffer,
	width: number,
	height: number,
	skin: Skins.Skin,
	calm: boolean?,
	rest: (() -> ())?
): buffer
	local out = buffer.create(width * height * 4)
	-- The color for each brightness.
	local reds, greens, blues = table.create(256, 0), table.create(256, 0), table.create(256, 0)
	local colors = skin.colors
	for i = 0, 255 do
		local at = i / 255 * (#colors - 1)
		local whole = min(floor(at), #colors - 2)
		local part, from, to = at - whole, colors[whole + 1], colors[whole + 2]
		reds[i + 1] = from[1] + (to[1] - from[1]) * part
		greens[i + 1] = from[2] + (to[2] - from[2]) * part
		blues[i + 1] = from[3] + (to[3] - from[3]) * part
	end
	local pattern: Pattern? = if skin.pattern ~= nil and not calm then PATTERNS[skin.pattern] else nil
	local paint, glows = skin.paint, skin.glows
	local cell = min(24, max(11, max(width, height) / 5.5))
	local fine, halfX, halfY = 1 / cell, width / 2, height / 2
	for row = 0, height - 1 do
		for column = 0, width - 1 do
			local at = (row * width + column) * 4
			local alpha = readu8(data, at + 3)
			if alpha == 0 then
				-- What is clear has a color too, which is mixed into the edge beside it.
				writeu32(out, at, readu32(data, at))
				continue
			end
			local red, green, blue = readu8(data, at), readu8(data, at + 1), readu8(data, at + 2)
			local bright = (0.299 * red + 0.587 * green + 0.114 * blue) / 255
			local light = min(1, max(0, (bright - DARK) / (LIGHT - DARK)))
			local index = floor(light * 255 + 0.5) + 1
			local r, g, b = reds[index], greens[index], blues[index]
			if pattern ~= nil and bright > OUTLINE then
				local much, which = pattern((column + 0.5 - halfX) / cell, (row + 0.5 - halfY) / cell, fine)
				if much > 0 then
					local color = paint[min(which, #paint)]
					local shade = if glows then 0.82 + 0.18 * light else min(1, 0.5 + 0.6 * light)
					r += (color[1] * shade - r) * much
					g += (color[2] * shade - g) * much
					b += (color[3] * shade - b) * much
				end
			end
			local most, least = max(red, green, blue), min(red, green, blue)
			local strong = (most - least) / 255
			if strong > OWN then
				local own = min(1, (strong - OWN) / (FULL - OWN))
				r += (red - r) * own
				g += (green - g) * own
				b += (blue - b) * own
			end
			writeu8(out, at, floor(min(255, max(0, r)) + 0.5))
			writeu8(out, at + 1, floor(min(255, max(0, g)) + 0.5))
			writeu8(out, at + 2, floor(min(255, max(0, b)) + 0.5))
			writeu8(out, at + 3, alpha)
		end
		if rest ~= nil then
			rest()
		end
	end
	return out
end

function Paints.new(skins: Skins.Skins, read: Read, make: Make): Paints
	return setmetatable(
			{ skins = skins, read = read, make = make, paints = {}, count = 0, missing = {} },
			Paints
		) :: any
end

-- Has a sprite painted, and the paint hear of it.
local function ask(self: Paints, paint: Paint, skin: Skins.Skin, texture: any)
	self.count += 1
	-- Its part of its image: a page of many has no more of it than what isn't clear.
	local u, v, u2, v2 = 0, 0, 1, 1
	local region = if Core.atlas ~= nil then Core.atlas:find(texture.name) else nil
	if region ~= nil and region.texture == texture then
		u, v, u2, v2 = region.u, region.v, region.u2, region.v2
	end
	self.read({ texture = texture, u = u, v = v, u2 = u2, v2 = v2 }, function(pixels: Pixels?)
		if pixels == nil then
			self.count -= 1
			table.insert(self.missing, { paint = paint, texture = texture })
			return
		elseif max(pixels.width, pixels.height) > LARGEST then
			return
		end
		Threads.beside(function()
			local width, height = pixels.width, pixels.height
			local made = Paints.painted(pixels.data, width, height, skin, Paints.calm(texture.name), Threads.rest)
			-- And all of the image again, as whoever draws it says which part it wants.
			local wide, high = floor(width / (u2 - u) + 0.5), floor(height / (v2 - v) + 0.5)
			local left, top = floor(u * wide + 0.5), floor(v * high + 0.5)
			if wide ~= width or high ~= height then
				local part = made
				made = buffer.create(wide * high * 4)
				for row = 0, height - 1 do
					buffer.copy(made, ((top + row) * wide + left) * 4, part, row * width * 4, width * 4)
				end
			end
			self.make(wide, high, made, function(object: any)
				-- Of the same name, for what is made of a sprite's shape.
				local shown = Texture.new(texture.name, texture.width, texture.height)
				shown.uWrap, shown.vWrap = texture.uWrap, texture.vWrap
				-- It isn't a sheet of many: what shows it has a part of it as of any sprite.
				shown.object, shown.single = object, true
				paint.of[texture] = shown
				paint.version += 1
			end)
		end)
	end)
end

function Paints.of(self: Paints, id: string): Paint?
	local known: Paint? = self.paints[id]
	if known ~= nil then
		return known
	end
	local skin = self.skins[id]
	if skin == nil then
		return nil
	end
	local paint: Paint = { version = 0, of = nil :: any }
	paint.of = setmetatable({}, {
		__index = function(all: any, texture: any): any
			-- False until it is there, so that it is asked for once.
			rawset(all, texture, false)
			if texture.name ~= nil and texture.object == nil and self.count < MOST and Paints.takes(texture.name) then
				ask(self, paint, skin, texture)
			end
			return rawget(all, texture)
		end,
	}) :: any
	self.paints[id] = paint
	return paint
end

-- What couldn't be had is asked for again as it is drawn next.
function Paints.retry(self: Paints)
	local missing = self.missing
	self.missing = {}
	for _, one in missing do
		one.paint.of[one.texture] = nil
	end
end

return table.freeze(Paints)
