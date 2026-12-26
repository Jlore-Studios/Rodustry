--!strict
-- Rodustry: original file (GPL-3.0).
-- Sprites with every pixel white and as clear as it was. One lies over its sprite, tinted, where upstream's batch turns a
-- sprite's pixels toward a color (Draw.mixcol): a unit that was hit flashes white, and one that is healed flashes green.
-- A tint alone can only darken.
--
--   whites:get(name, u, v, u2, v2)     the image, or nil: it isn't here yet, or can't be had. And of a sprite of nearly one
--                                      color its darkest and lightest red, green and blue, for which it may need none
--
-- Each is made when it is first asked for, one after another, and stays. A frame has one, or as many as go into a part of it (Breaks.shareOf):
-- a volley that hits for the first time hits many kinds of units, and each of a kind's parts takes as long as a piece of the game's frame.
-- They count toward the 80 MB that a client has for what it can edit, so there are at most LIMIT pixels of them. The sprites after those only
-- have the tint.
-- made counts those that are there: whoever shows again only what changed (Screen) sees by it that there are more.
local Breaks = require("../Breaks")
local Sources = require("./Sources")

local Whites = {}
Whites.__index = Whites

-- 8 MB of pixels. The sprites of all units together are over 3 million pixels, so a game that shows nearly every kind
-- reaches it.
local LIMIT = 2 * 1048576

-- The darkest red, green and blue of what is seen of a sprite, and the lightest.
export type Range = { number }
type Kept = { name: string, u: number, v: number, u2: number, v2: number, image: EditableImage?, range: Range? }

-- A sprite whose colors are further from each other has no range that anyone asks for: SpriteFrame's NEAR to either side of a color.
local WIDEST = 56
-- What is as clear as this isn't seen.
local CLEAR = 26

export type Whites = typeof(setmetatable(
	{} :: {
		sources: Sources.Sources,
		kept: { [string]: Kept },
		-- The same by name, and there by a number of its coordinates, where one takes the place of another: what flashes asks in
		-- each frame, and making its key takes longer than all else.
		found: { [string]: { [number]: Kept } },
		-- Those that are still to be made, from the first on, and whether something makes them now.
		waiting: { Kept },
		busy: boolean,
		pixels: number,
		made: number,
	},
	Whites
))

function Whites.new(sources: Sources.Sources): Whites
	return setmetatable({
		sources = sources,
		kept = {},
		found = {},
		waiting = {},
		busy = false,
		pixels = 0,
		made = 0,
	}, Whites)
end

-- Makes an image white, and returns the range of the colors it had if they are near each other.
local function whiten(image: EditableImage): Range?
	local lowR, lowG, lowB, highR, highG, highB = 255, 255, 255, 0, 0, 0
	local near = true
	local size = image.Size
	local pixels = image:ReadPixelsBuffer(Vector2.zero, size)
	for at = 0, buffer.len(pixels) - 4, 4 do
		-- Most sprites have a dark and a light pixel among the first ones, and are asked no more.
		if near and buffer.readu8(pixels, at + 3) >= CLEAR then
			local r, g, b = buffer.readu8(pixels, at), buffer.readu8(pixels, at + 1), buffer.readu8(pixels, at + 2)
			lowR, lowG, lowB = math.min(lowR, r), math.min(lowG, g), math.min(lowB, b)
			highR, highG, highB = math.max(highR, r), math.max(highG, g), math.max(highB, b)
			near = highR - lowR <= WIDEST and highG - lowG <= WIDEST and highB - lowB <= WIDEST
		end
		buffer.writeu16(pixels, at, 0xffff)
		buffer.writeu8(pixels, at + 2, 0xff)
	end
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
	return if near and highR >= lowR then { lowR, lowG, lowB, highR, highG, highB } else nil
end

local function work(self: Whites)
	local since, length = os.clock(), 0
	while #self.waiting > 0 do
		local kept = table.remove(self.waiting, 1) :: Kept
		if self.pixels >= LIMIT then
			continue
		end
		local image = self.sources:fresh(kept.name, kept.u, kept.v, kept.u2, kept.v2)
		if image ~= nil then
			self.pixels += image.Size.X * image.Size.Y
			kept.range = whiten(image)
			kept.image = image
			self.made += 1
			if os.clock() - since >= Breaks.shareOf(0, length) then
				-- Whoever asks in this frame waits for the next one.
				length = task.wait() or 0
				since = os.clock()
			end
		end
	end
	self.busy = false
end

function Whites.get(self: Whites, name: string, u: number, v: number, u2: number, v2: number): (any?, Range?)
	local named, number = self.found[name], u * 65536 + v * 256 + u2 * 16 + v2
	if named == nil then
		named = {}
		self.found[name] = named
	end
	local last = named[number]
	if last ~= nil and last.u == u and last.v == v and last.u2 == u2 and last.v2 == v2 then
		return last.image, last.range
	end
	local key = `{name}\0{u}\0{v}\0{u2}\0{v2}`
	local kept = self.kept[key]
	if kept == nil then
		kept = { name = name, u = u, v = v, u2 = u2, v2 = v2, image = nil, range = nil }
		self.kept[key] = kept
		table.insert(self.waiting, kept)
		if not self.busy then
			self.busy = true
			task.spawn(work, self)
		end
	end
	named[number] = kept
	return kept.image, kept.range
end

-- What couldn't be had is asked for again: there are more images now.
function Whites.retry(self: Whites)
	table.clear(self.found)
	for key, kept in self.kept do
		if kept.image == nil and table.find(self.waiting, kept) == nil then
			self.kept[key] = nil
		end
	end
end

return Whites
