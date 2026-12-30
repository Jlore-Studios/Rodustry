--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- The sectors that are filled with a color in the planet view (PlanetRenderer.fill), as one image over the planet.
--
-- Each is a fan of half clear triangles, and side by side they must neither leave a gap nor cover a pixel twice. Labels do
-- both: a turned one's place and size are whole pixels, so the planet shone through between two dark sectors. Here a pixel
-- is of the one triangle that its middle is in, as it is for OpenGL.
--
--   Fills.new(coarser)                          coarser: how many times as large its pixels are, or as they are if it's left out
--   fills:begin()
--   fills:add(ax, ay, bx, by, cx, cy, color, under)    a triangle, y up, and its color as a draw list has it. One that
--                                               is under those before it shows only where none of them is
--   fills:finish(left, bottom, right, top)      the image and its box, less what is out of that box, or nil
--   fills:covers(x, y)                          whether the last image has something there

local Editable = require("./Editable")

local Fills = {}
Fills.__index = Fills

-- How many pixels an image has on a side at most. On a larger planet, each covers two of the screen's or more.
local LARGEST = 512
-- An image's sides are multiples of this, so that a planet that turns or grows seldom needs another.
local STEP = 64
-- A triangle's numbers.
local STRIDE = 8

local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local readu32, writeu32 = buffer.readu32, buffer.writeu32

-- An image, its middle and its size, in the list's units.
export type Placed = { image: EditableImage, x: number, y: number, width: number, height: number }

export type Fills = typeof(setmetatable(
	{} :: {
		coarser: number,
		-- This frame's triangles, and those that the image has.
		new: { number },
		count: number,
		old: { number },
		oldCount: number,
		box: { number },
		pixels: buffer,
		wide: number,
		high: number,
		placed: Placed?,
		-- Whether there was anything to show.
		shown: boolean,
		-- Whether there was no memory for an image.
		failed: boolean,
	},
	Fills
))

function Fills.new(coarser: number?): Fills
	return setmetatable({
		coarser = coarser or 1,
		new = {},
		count = 0,
		old = {},
		oldCount = 0,
		box = { 0, 0, 0, 0 },
		pixels = buffer.create(0),
		wide = 0,
		high = 0,
		placed = nil :: Placed?,
		shown = false,
		failed = false,
	}, Fills)
end

function Fills.begin(self: Fills)
	self.count = 0
	self.shown = false
end

function Fills.add(
	self: Fills,
	ax: number,
	ay: number,
	bx: number,
	by: number,
	cx: number,
	cy: number,
	color: number,
	under: boolean?
)
	local new, at = self.new, self.count * STRIDE
	new[at + 1], new[at + 2], new[at + 3], new[at + 4] = ax, ay, bx, by
	new[at + 5], new[at + 6], new[at + 7] = cx, cy, color
	new[at + 8] = if under then 1 else 0
	self.count += 1
end

function Fills.free(self: Fills)
	local placed = self.placed
	if placed ~= nil then
		placed.image:Destroy()
		self.placed = nil
	end
	self.wide, self.high, self.oldCount, self.failed = 0, 0, 0, false
end

-- One color over another, neither of them clear.
local function over(front: number, back: number): number
	local a, b = bit32.rshift(front, 24) / 255, bit32.rshift(back, 24) / 255
	local left = b * (1 - a)
	local alpha = a + left
	local out = bit32.lshift(floor(alpha * 255 + 0.5), 24)
	for shift = 0, 16, 8 do
		local value = (bit32.extract(front, shift, 8) * a + bit32.extract(back, shift, 8) * left) / alpha
		out += bit32.lshift(floor(value + 0.5), shift)
	end
	return out
end

-- Where a side crosses a row. Two triangles that share the side must get the same number to the bit, so it goes from its
-- lower end up, whichever way they have it.
local function cross(ax: number, ay: number, bx: number, by: number, y: number): number
	if ay > by then
		ax, ay, bx, by = bx, by, ax, ay
	end
	return ax + (bx - ax) * ((y - ay) / (by - ay))
end

-- Fills the pixels whose middles are in a triangle, in an image's pixels with y down.
local function fill(
	pixels: buffer,
	wide: number,
	high: number,
	ax: number,
	ay: number,
	bx: number,
	by: number,
	cx: number,
	cy: number,
	color: number,
	below: boolean
)
	local first = max(0, ceil(min(ay, by, cy) - 0.5))
	local last = min(high, ceil(max(ay, by, cy) - 0.5)) - 1
	local under, mixed = 0, color
	for row = first, last do
		local y = row + 0.5
		local from, to = math.huge, -math.huge
		-- A side has its lower end and not its upper one, so that a corner counts once.
		if (ay <= y) ~= (by <= y) then
			local x = cross(ax, ay, bx, by, y)
			from, to = min(from, x), max(to, x)
		end
		if (by <= y) ~= (cy <= y) then
			local x = cross(bx, by, cx, cy, y)
			from, to = min(from, x), max(to, x)
		end
		if (cy <= y) ~= (ay <= y) then
			local x = cross(cx, cy, ax, ay, y)
			from, to = min(from, x), max(to, x)
		end
		local at = row * wide
		for i = (at + max(0, ceil(from - 0.5))) * 4, (at + min(wide, ceil(to - 0.5)) - 1) * 4, 4 do
			local was = readu32(pixels, i)
			if was == 0 then
				writeu32(pixels, i, color)
			elseif not below then
				if was ~= under then
					under, mixed = was, over(color, was)
				end
				writeu32(pixels, i, mixed)
			end
		end
	end
end

function Fills.finish(self: Fills, left: number, bottom: number, right: number, top: number): Placed?
	local new, count = self.new, self.count
	if count == 0 then
		return nil
	end
	-- As it was?
	local box, same = self.box, self.oldCount == count and self.placed ~= nil
	same = same and box[1] == left and box[2] == bottom and box[3] == right and box[4] == top
	if same then
		local old = self.old
		for n = 1, count * STRIDE do
			if old[n] ~= new[n] then
				same = false
				break
			end
		end
	end
	if same then
		self.shown = true
		return self.placed
	end
	box[1], box[2], box[3], box[4] = left, bottom, right, top

	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for at = 0, (count - 1) * STRIDE, STRIDE do
		minX, maxX = min(minX, new[at + 1], new[at + 3], new[at + 5]), max(maxX, new[at + 1], new[at + 3], new[at + 5])
		minY, maxY = min(minY, new[at + 2], new[at + 4], new[at + 6]), max(maxY, new[at + 2], new[at + 4], new[at + 6])
	end
	-- Whole pixels of the screen.
	minX, maxX = floor(max(minX, left)), ceil(min(maxX, right))
	minY, maxY = floor(max(minY, bottom)), ceil(min(maxY, top))
	if minX >= maxX or minY >= maxY then
		return nil
	end
	local coarse = max(1, ceil(max(maxX - minX, maxY - minY) / LARGEST)) * self.coarser
	local wide = ceil((maxX - minX) / coarse / STEP) * STEP
	local high = ceil((maxY - minY) / coarse / STEP) * STEP

	local placed = self.placed
	if placed == nil or self.wide ~= wide or self.high ~= high then
		if self.failed then
			return nil
		end
		self:free()
		local image = Editable.new(wide, high)
		if image == nil then
			-- Until free: there is no use in asking each frame.
			self.failed = true
			return nil
		end
		placed = { image = image, x = 0, y = 0, width = 0, height = 0 }
		self.placed, self.wide, self.high = placed, wide, high
		self.pixels = buffer.create(wide * high * 4)
	else
		buffer.fill(self.pixels, 0, 0)
	end
	assert(placed, "Fills: no image")
	local pixels = self.pixels
	for at = 0, (count - 1) * STRIDE, STRIDE do
		local color = new[at + 7]
		-- A color as a float has lost the lowest bit of its alpha.
		local alpha = floor(bit32.rshift(color, 24) * (255 / 254) + 0.5)
		if alpha > 0 then
			fill(
				pixels,
				wide,
				high,
				(new[at + 1] - minX) / coarse,
				(maxY - new[at + 2]) / coarse,
				(new[at + 3] - minX) / coarse,
				(maxY - new[at + 4]) / coarse,
				(new[at + 5] - minX) / coarse,
				(maxY - new[at + 6]) / coarse,
				bit32.bor(bit32.band(color, 0xffffff), bit32.lshift(alpha, 24)),
				new[at + 8] == 1
			)
		end
	end
	placed.image:WritePixelsBuffer(Vector2.zero, Vector2.new(wide, high), pixels)
	placed.width, placed.height = wide * coarse, high * coarse
	placed.x, placed.y = minX + placed.width / 2, maxY - placed.height / 2
	self.old, self.new, self.oldCount = new, self.old, count
	self.shown = true
	return placed
end

function Fills.covers(self: Fills, x: number, y: number): boolean
	local placed = self.placed
	if placed == nil or not self.shown then
		return false
	end
	local column = floor((x - placed.x + placed.width / 2) / placed.width * self.wide)
	local row = floor((placed.y + placed.height / 2 - y) / placed.height * self.high)
	return column >= 0
		and row >= 0
		and column < self.wide
		and row < self.high
		and readu32(self.pixels, (row * self.wide + column) * 4) ~= 0
end

return Fills
