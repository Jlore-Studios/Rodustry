--!strict
-- Rodustry: original file (GPL-3.0).
-- Items that lie one behind the other on a belt as one sprite. What Roblox takes to draw a frame goes by how many parts are on the screen, and from far
-- above more than half of a base's are items on belts. On a full belt they lie Conveyor.itemSpace apart, whether it runs or stands. So two or three
-- that do are one picture: those items in a row, painted into an image with all other rows that are about, across or up, as upstream draws them.
--
--   rows:of(build, layer, len, xs, ys, one, two, three)    what Conveyor.rows answers: the first and the last of its items that were drawn as one, or 0, 0
--   rows:next(pixels, left, bottom, right, top)    begins a picture, in which a unit has so many of the screen's pixels and this box is seen
--   rows:asks()                                whether it has to be asked in this picture at all
--
-- Only from far above, where nobody can tell: an item may be OFF from where a row has it, half that at most by its middle, and a row's image has 16
-- pixels to an item. Nearer, each is drawn as ever.
--
-- Nothing is late: a row that has no image yet, or one that Roblox may still have to load, is drawn item by item. And not all come at once: belts that
-- were in view as the camera went far up become rows over SPREAD pictures, and are items again over BACK. One that comes into view is a row at once,
-- which is fewer parts to find for a zoom out. For that the images are there before: near, each picture in LOOK looks at which rows there would be, and
-- that is all it costs.
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local Threads = require("../core/arc/util/Threads") :: any
local Vars = require("../core/Vars") :: any

local abs, floor = math.abs, math.floor
local readu8, writeu8 = buffer.readu8, buffer.writeu8

local Rows = {}
Rows.__index = Rows

-- Whether there are any, to compare.
Rows.on = true

-- From how many pixels to a unit down there are rows, and from how many up there are none: between them it stays as it was.
local FAR, NEAR = 2.2, 2.6
-- How far items are apart in a row, in tiles (Conveyor.itemSpace), how much that may be off, and how far one may be from the middle of its belt.
local APART, OFF, ASIDE = 0.4, 0.05, 0.02
-- How many pixels of a row's image an item has, how many the next one is on, and how many are clear around all.
local ITEM, STEP, EDGE = 16, 10, 1
-- A cell's length by how many items it has, and how wide it is. An image is so wide, and at most so high.
local LONG = { [2] = STEP + ITEM + 2 * EDGE, [3] = 2 * STEP + ITEM + 2 * EDGE }
local WIDE, SHEET, HIGH = ITEM + 2 * EDGE, 512, 1024
-- Over how many pictures belts become rows, and items again.
local SPREAD, BACK = 60, 20
-- For how many pictures a new image lies under the items it will show, and in how many places.
local WARM, PLACES = 10, 4
-- Every how many pictures it is looked at which rows there are while they aren't drawn.
local LOOK = 32
-- An image is made for so many rows at least, or for one in so many of those there are, so often at most, and so many in all.
local LEAST, SHARE, EVERY, SHEETS = 4, 4, 60, 12
-- What painting may take of each frame, in seconds, where a host has no better measure.
local TIME = 0.001

type Pixels = { data: buffer, width: number, height: number }
export type Read = (region: any, ready: (pixels: Pixels?) -> ()) -> ()
export type Make = (width: number, height: number, pixels: buffer, ready: (object: any) -> ()) -> ()

-- first: the picture in which one of its rows was first on the screen. under: the belts that show it under their items until it is loaded.
type Sheet = { first: number?, under: { [any]: boolean }, places: number }
-- The items by where they are, from the left or from below, and once it is painted what shows it.
type Row = { items: { any }, up: boolean, region: any, sheet: Sheet? }

export type Rows = typeof(setmetatable(
	{} :: {
		read: Read,
		make: Make,
		rows: { [number]: Row },
		-- How many are painted, those that aren't, and how many images there are.
		painted: number,
		wanted: { Row },
		sheets: number,
		-- The items' own pictures, as they were when they were painted.
		icons: { [any]: any },
		busy: boolean,
		baked: number,
		turn: number,
		-- Whether there are rows, since when, and the box that was seen then.
		far: boolean,
		since: number,
		box: { number },
		-- What a layer has more for each unit to the right and up.
		acrossZ: number,
		upZ: number,
	},
	Rows
))

function Rows.new(read: Read, make: Make): Rows
	return setmetatable({
		read = read,
		make = make,
		rows = {},
		painted = 0,
		wanted = {},
		sheets = 0,
		icons = {},
		busy = false,
		baked = -EVERY,
		turn = 0,
		far = false,
		since = -SPREAD,
		box = { 0, 0, 0, 0 },
		acrossZ = 0,
		upZ = 0,
	}, Rows)
end

-- Another world, or other sprites: all are painted anew.
function Rows.reset(self: Rows)
	self.rows, self.wanted, self.icons = {}, {}, {}
	self.painted, self.sheets, self.busy, self.baked = 0, 0, false, self.turn - EVERY
end

-- How much of each pixel of a side is in one of its ITEM parts, from 0: the first pixel, and the shares from it on.
local function shares(count: number, part: number): (number, { number })
	local from, to = part * count / ITEM, (part + 1) * count / ITEM
	local first = floor(from)
	local all: { number } = {}
	for at = first, math.min(count, math.ceil(to - 1e-9)) - 1 do
		table.insert(all, math.min(to, at + 1) - math.max(from, at))
	end
	return first, all
end

-- An item's picture with ITEM pixels to a side, each what lies there on average. The packer cuts off what is clear around a sprite, and an item is as
-- large as ever then, so its sides can be of any length.
function Rows.small(from: Pixels): buffer
	local data = buffer.create(ITEM * ITEM * 4)
	for row = 0, ITEM - 1 do
		local top, down = shares(from.height, row)
		for column = 0, ITEM - 1 do
			local left, across = shares(from.width, column)
			local red, green, blue, alpha, area = 0, 0, 0, 0, 0
			for r, tall in down do
				for c, broad in across do
					local at = ((top + r - 1) * from.width + left + c - 1) * 4
					local own = readu8(from.data, at + 3) * tall * broad
					red += readu8(from.data, at) * own
					green += readu8(from.data, at + 1) * own
					blue += readu8(from.data, at + 2) * own
					alpha += own
					area += tall * broad
				end
			end
			if alpha > 0 then
				local to = (row * ITEM + column) * 4
				writeu8(data, to, floor(red / alpha + 0.5))
				writeu8(data, to + 1, floor(green / alpha + 0.5))
				writeu8(data, to + 2, floor(blue / alpha + 0.5))
				writeu8(data, to + 3, floor(alpha / area + 0.5))
			end
		end
	end
	return data
end

-- Paints an item over what is there, its top left at x, y.
local function put(into: buffer, wide: number, x: number, y: number, item: buffer)
	for row = 0, ITEM - 1 do
		local from, to = row * ITEM * 4, ((y + row) * wide + x) * 4
		for _ = 1, ITEM do
			local alpha = readu8(item, from + 3)
			if alpha > 0 then
				local under = readu8(into, to + 3) * (255 - alpha) / 255
				local all = alpha + under
				for channel = 0, 2 do
					local own, other = readu8(item, from + channel), readu8(into, to + channel)
					writeu8(into, to + channel, floor((own * alpha + other * under) / all + 0.5))
				end
				writeu8(into, to + 3, floor(all + 0.5))
			end
			from += 4
			to += 4
		end
	end
end

-- Gives the clear pixels of a cell that are beside others the color of those, still clear: Roblox mixes it into the edge.
local function rim(into: buffer, wide: number, x: number, y: number, width: number, height: number)
	for row = y, y + height - 1 do
		for column = x, x + width - 1 do
			local at = (row * wide + column) * 4
			if readu8(into, at + 3) > 0 then
				continue
			end
			local red, green, blue, count = 0, 0, 0, 0
			for side = 1, 4 do
				local c = column + (if side == 1 then -1 elseif side == 2 then 1 else 0)
				local r = row + (if side == 3 then -1 elseif side == 4 then 1 else 0)
				local from = (r * wide + c) * 4
				if c >= x and c < x + width and r >= y and r < y + height and readu8(into, from + 3) > 0 then
					red += readu8(into, from)
					green += readu8(into, from + 1)
					blue += readu8(into, from + 2)
					count += 1
				end
			end
			if count > 0 then
				writeu8(into, at, red // count)
				writeu8(into, at + 1, green // count)
				writeu8(into, at + 2, blue // count)
			end
		end
	end
end

type Place = { row: Row, x: number, y: number, width: number, height: number }

-- Where each goes in an image, those across first, and how high that is. What finds no room is left out.
local function layout(rows: { Row }): ({ Place }, number)
	local places: { Place } = {}
	local x, y, high = 0, 0, 0
	for _, up in { false, true } do
		x, y, high = 0, y + high, 0
		for _, row in rows do
			if row.up ~= up then
				continue
			end
			local long = LONG[#row.items]
			local width, height = if up then WIDE else long, if up then long else WIDE
			if x + width > SHEET then
				x, y, high = 0, y + high, 0
			end
			if y + height > HIGH then
				break
			end
			table.insert(places, { row = row, x = x, y = y, width = width, height = height })
			x, high = x + width, math.max(high, height)
		end
	end
	return places, y + high
end

local function paint(self: Rows, rows: { Row }, small: { [any]: buffer })
	local known = self.rows
	local places, high = layout(rows)
	local data = buffer.create(SHEET * high * 4)
	for _, place in places do
		for n, item in place.row.items do
			local on = (n - 1) * STEP + EDGE
			if place.row.up then
				-- An image's rows go down.
				put(data, SHEET, place.x + EDGE, place.y + place.height - on - ITEM, small[item])
			else
				put(data, SHEET, place.x + on, place.y + EDGE, small[item])
			end
		end
		rim(data, SHEET, place.x, place.y, place.width, place.height)
		Threads.rest()
	end
	if self.rows ~= known then
		return
	end
	local texture = { name = "\0rows", single = true, width = SHEET, height = high, object = nil :: any }
	self.make(SHEET, high, data, function(object: any)
		if self.rows ~= known then
			return
		end
		texture.object = object
		local sheet: Sheet = { first = nil, under = setmetatable({}, { __mode = "k" }) :: any, places = 0 }
		for _, place in places do
			place.row.sheet = sheet
			place.row.region = {
				texture = texture,
				u = place.x / SHEET,
				v = place.y / high,
				u2 = (place.x + place.width) / SHEET,
				v2 = (place.y + place.height) / high,
			}
		end
		self.painted += #places
		self.busy = false
	end)
end

-- Gets the pictures of what is in some rows, and paints those of which all are there. Where a host can't make an image, there never are more.
local function bake(self: Rows, rows: { Row })
	local known = self.rows
	self.busy, self.baked = true, self.turn
	self.sheets += 1
	local small: { [any]: buffer }, asked: { [any]: boolean }, left = {}, {}, 1
	local function done()
		left -= 1
		if left > 0 or self.rows ~= known then
			return
		end
		local whole: { Row } = {}
		for _, row in rows do
			local all = true
			for _, item in row.items do
				all = all and small[item] ~= nil
			end
			if all then
				table.insert(whole, row)
			end
		end
		if #whole == 0 then
			self.busy = false
			return
		end
		Threads.beside(
			function()
				paint(self, whole, small)
			end,
			TIME,
			function(): number
				return #whole
			end
		)
	end
	for _, row in rows do
		for _, item in row.items do
			if asked[item] then
				continue
			end
			asked[item] = true
			left += 1
			self.icons[item] = item.fullIcon
			self.read(item.fullIcon, function(pixels: Pixels?)
				small[item] = if pixels ~= nil and pixels.width > 0 then Rows.small(pixels) else nil :: any
				done()
			end)
		end
	end
	done()
end

function Rows.next(self: Rows, pixels: number, left: number, bottom: number, right: number, top: number)
	self.turn += 1
	local turn, box = self.turn, self.box
	local far = Rows.on and pixels < (if self.far then NEAR else FAR)
	if far ~= self.far then
		self.far, self.since = far, turn
	elseif not far then
		-- What is seen last before they come.
		box[1], box[2], box[3], box[4] = left, bottom, right, top
	end
	local world = Vars.world
	if world ~= nil then
		self.acrossZ, self.upZ = 0.01 / world:unitWidth(), 0.01 / world:unitHeight()
	end
	if turn % LOOK ~= 0 then
		return
	end
	for item, icon in self.icons do
		if item.fullIcon ~= icon then
			self:reset()
			return
		end
	end
	local wanted = self.wanted
	if
		not self.busy
		and self.sheets < SHEETS
		and turn - self.baked >= EVERY
		and #wanted >= math.max(LEAST, self.painted // SHARE)
	then
		self.wanted = {}
		bake(self, wanted)
	end
end

function Rows.asks(self: Rows): boolean
	return self.far or self.turn - self.since < BACK or Rows.on and self.turn % LOOK == 0
end

function Rows.of(
	self: Rows,
	build: any,
	layer: number,
	len: number,
	xs: vector,
	ys: vector,
	a: any,
	b: any,
	c: any
): (number, number)
	local turn = self.turn
	local passed = turn - self.since
	local far = self.far
	-- A belt has three at most, so one row.
	local first, last = 0, 0
	if len > 1 and abs(xs.y) < ASIDE then
		if abs(ys.y - ys.x - APART) < OFF and abs(xs.x) < ASIDE then
			first, last = 1, 2
		end
		if len > 2 and abs(ys.z - ys.y - APART) < OFF and abs(xs.z) < ASIDE then
			first, last = if first == 0 then 2 else 1, 3
		end
	end
	if first == 0 then
		return 0, 0
	end
	local rotation = build.rotation
	-- From the left, or from below: so upstream has them over each other.
	local back = rotation >= 2
	local up = rotation % 2 == 1
	local on = if back then -1 else 1
	local one, two, three = a, b, if last - first == 2 then c else nil
	if first == 2 then
		one, two = b, c
	end
	if three ~= nil then
		if back then
			one, three = three, one
		end
	elseif back then
		one, two = two, one
	end
	local key = ((one.id * 4096 + two.id) * 4096 + (if three ~= nil then three.id + 1 else 0)) * 2
		+ (if up then 1 else 0)
	local row = self.rows[key]
	if row == nil then
		row = { items = { one, two, three }, up = up, region = nil, sheet = nil }
		self.rows[key] = row
		table.insert(self.wanted, row)
	end
	local sheet = row.sheet
	if sheet == nil then
		return 0, 0
	end

	local x, y = build.x, build.y
	local start = sheet.first
	local lies = false
	if start == nil then
		sheet.first, start = turn, turn
	end
	local loaded = turn - (start :: number) - WARM
	if loaded < 0 then
		lies = sheet.under[build]
		if not lies and sheet.places < PLACES then
			sheet.under[build], sheet.places, lies = true, sheet.places + 1, true
		end
		if not lies then
			return 0, 0
		end
	else
		-- When its turn is, of all that change.
		local turns = (x // 8 * 7 + y // 8 * 13) % SPREAD
		if loaded < turns then
			return 0, 0
		elseif far then
			local box = self.box
			if passed < turns and x > box[1] and x < box[3] and y > box[2] and y < box[4] then
				return 0, 0
			end
		elseif passed >= turns * BACK // SPREAD then
			return 0, 0
		end
	end
	-- Its middle, of the two at its ends.
	local along = (((if first == 1 then ys.x else ys.y) + (if last == 3 then ys.z else ys.y)) / 2 - 0.5) * 8 * on
	if up then
		y += along
	else
		x += along
	end
	local size = Vars.itemSize / ITEM
	local long, wide = LONG[last - first + 1] * size, WIDE * size
	Draw.rectAt(
		layer + x * self.acrossZ + y * self.upZ - (if lies then 0.05 else 0),
		row.region,
		x,
		y,
		if up then wide else long,
		if up then long else wide
	)
	if lies then
		return 0, 0
	end
	return first, last
end

return Rows
