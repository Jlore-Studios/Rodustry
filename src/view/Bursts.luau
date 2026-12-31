--!strict
-- Rodustry: original file (GPL-3.0).
-- Effects as one sprite each. Most of what a fight has on the screen are effects of upstream's Fx: a burst of lines, dots and a ring, of
-- 5 to 30 sprites, that lasts half a second and is another picture in every frame. But what one looks like goes by little: how old it
-- is, its id, which its random numbers come from, its rotation and its color. So each kind has a sheet, drawn once by upstream's own
-- renderer: some looks (ids) of it, each at all its ages. The draw list (DrawList.own) then gets the cell of the sheet for how old the effect
-- is, turned as it is and in its color, in place of what it would draw.
--
-- What differs from upstream's picture: two effects of a kind may be the same burst, at another turn, and one that lasts longer than 24
-- ticks has 24 pictures: up to a second it is a tick early or late in them.
--
-- Which kinds have one is KINDS, by what their rotation does. tests/view/Bursts.spec.luau holds each to what that says, and compares what
-- the sheets show with what upstream draws, at several ages. An effect that isn't in it, that reads its data, or that draws an image of its
-- own draws itself as ever, and so does any while its sheet isn't made yet, or once its renderer, its layer or its lifetime is another.
-- Its light, if it has one, is added as it would add it.
--
-- A sheet is made when its kind was drawn some times, a little in each frame (Threads.beside). The host makes the image (make).
local Color = require("../core/arc/graphics/Color") :: any
local Core = require("../core/arc/Core") :: any
local DrawList = require("./DrawList") :: any
local Effect = require("../core/entities/Effect") :: any
local Fx = require("../core/content/Fx") :: any
local Num = require("../core/java/Num")
local Threads = require("../core/arc/util/Threads") :: any
local Time = require("../core/arc/util/Time") :: any
local Vars = require("../core/Vars") :: any

local floor, ceil, sqrt, min, max = math.floor, math.ceil, math.sqrt, math.min, math.max
local readu8, writeu8 = buffer.readu8, buffer.writeu8

local Bursts = {}
Bursts.__index = Bursts

-- What an effect's rotation does: nothing, so that its bursts can be turned by quarters to look like others, turns all of it, or says how
-- strong it is, and then each strength has a sheet of its own.
local STILL, TURNS, STRENGTH = 1, 2, 3

local KINDS: { [string]: number } = {
	absorb = STILL,
	ballfire = STILL,
	blastExplosion = STILL,
	blastsmoke = STILL,
	blockExplosionSmoke = STILL,
	burning = STILL,
	circleColorSpark = STILL,
	coalSmeltsmoke = STILL,
	colorSpark = TURNS,
	coreBurn = STILL,
	corrosionVapor = STILL,
	crawlDust = STILL,
	despawn = TURNS,
	electrified = STILL,
	explosion = STILL,
	fireHit = STILL,
	flakExplosion = STILL,
	flakExplosionBig = STILL,
	formsmoke = STILL,
	freezing = STILL,
	fuelburn = STILL,
	generate = STILL,
	generatespark = STILL,
	hitBeam = STILL,
	hitBulletBig = TURNS,
	hitBulletColor = STILL,
	hitBulletSmall = STILL,
	hitFlameBeam = STILL,
	hitFlamePlasma = TURNS,
	hitFlameSmall = TURNS,
	hitFuse = STILL,
	hitLancer = STILL,
	hitLancerLow = STILL,
	hitLaser = STILL,
	hitLaserBlast = STILL,
	hitLaserColor = STILL,
	hitLiquid = TURNS,
	hitMeltHeal = STILL,
	hitMeltdown = STILL,
	hitSquaresColor = STILL,
	incinerateSlag = STILL,
	lancerLaserCharge = TURNS,
	lava = STILL,
	lightningShoot = TURNS,
	massiveExplosion = STILL,
	melting = STILL,
	mine = STILL,
	mineBig = STILL,
	mineHuge = STILL,
	mineSmall = STILL,
	oily = STILL,
	plasticExplosion = STILL,
	plasticExplosionFlak = STILL,
	plasticburn = STILL,
	pointHit = STILL,
	pulverize = STILL,
	pulverizeMedium = STILL,
	pulverizeRed = STILL,
	pulverizeSmall = STILL,
	reactorsmoke = STILL,
	sapped = STILL,
	shockwave = STILL,
	shockwaveSmaller = STILL,
	shootBig = TURNS,
	shootBig2 = TURNS,
	shootBigColor = TURNS,
	shootBigSmoke = TURNS,
	shootBigSmoke2 = TURNS,
	shootHeal = TURNS,
	shootHealYellow = TURNS,
	shootLiquid = TURNS,
	shootSmall = TURNS,
	shootSmallColor = TURNS,
	shootSmallFlame = TURNS,
	shootSmallSmoke = TURNS,
	shootSmokeDisperse = TURNS,
	shootTitan = TURNS,
	smeltsmoke = STILL,
	smokeCloud = STILL,
	smokePuff = STILL,
	sparkShoot = TURNS,
	steam = STILL,
	thoriumShoot = TURNS,
	unitDrop = STILL,
	unitLand = STILL,
	unitLandSmall = STRENGTH,
	vapor = STILL,
	vaporSmall = STILL,
}
Bursts.KINDS, Bursts.STILL, Bursts.TURNS, Bursts.STRENGTH = KINDS, STILL, TURNS, STRENGTH

-- How many looks of a kind there are, by what its rotation does: a burst that can be turned by quarters looks like four. One that has
-- nothing random has one.
local LOOKS = { 3, 4, 3 }
-- A picture for each tick, up to so many: an effect that lasts longer has them further apart.
local AGES = 24
-- Pixels to a unit: as upstream's sprites, or fewer for a kind that would take more pixels than ROOM.
local SHARP, ROOM = 4, 400000
-- What Roblox gives an image at most, to a side.
local SIDE = 1024
-- What all sheets have together, at most: 32 MB, as Roblox holds them.
local ALL = 8000000
-- As long as they have less than this together a sheet's cells are of few sizes (roomy), which takes two fifths more: a fight's twelve take a third of it all.
local EASY = ALL * 3 / 8
-- How often a kind is drawn before it has a sheet, and how many strengths of one have their own.
local WORTH, STRENGTHS = 60, 8
-- How many colors of a kind are known at once.
local COLORS = 64
-- What a sheet may take of each frame while it is made, in seconds, where a host has no better measure (Breaks.PART).
local SHARE = 0.001
-- How many sprites one saves with it, about, for which sheet is made first (Threads.beside).
local SAVES = 8

local WHITE, CLEAR = Color.whiteFloatBits, Color.clearFloatBits

-- A color as a list's records have it, as the float that a batch has, without its alpha.
local bits = buffer.create(4)
local function solid(color: number): number
	buffer.writeu32(bits, 0, bit32.bor(bit32.band(color, 0xffffff), 0xfe000000))
	return buffer.readf32(bits, 0)
end

-- What is drawn of a kind at one age: DrawList's records as numbers. A disc is its color, x, y and radius, and a shape its color
-- and its corners.
type Shape = { number }
-- A light at the effect's place: its radius, its color, or false for the effect's, and its opacity.
type Light = { radius: number, color: any, opacity: number }
type Cell = {
	shapes: { Shape },
	lights: { Light },
	left: number,
	bottom: number,
	right: number,
	top: number,
	z: number,
}

-- A kind's sheet. One is known from the first time that its kind is drawn, and has a texture once it can be shown.
export type Sheet = {
	effect: any,
	rotation: number,
	-- What the effect was then.
	renderer: any,
	layer: number,
	lifetime: number,
	-- The layer that it draws on.
	z: number,
	-- How often it was drawn, and whether it is made, or can't be.
	drawn: number,
	asked: boolean,
	-- The time of the last frame that it was drawn in, how often in that until now, and how often in the one before.
	at: number,
	count: number,
	last: number,
	ages: number,
	looks: number,
	turn: number,
	-- What a draw list has as a region's texture: object is the host's image.
	texture: { name: string, width: number, height: number, object: any }?,
	-- By look, and by age in that: a region, or false for one with nothing to see, and its box around the effect's place.
	regions: { any },
	lefts: { number },
	bottoms: { number },
	widths: { number },
	heights: { number },
	lights: { { Light } },
	-- Whether it is white, to be tinted: all that it draws at one age is one color. And by the effect's color, that color by age.
	white: boolean,
	tints: { [number]: { number } },
	tinted: number,
}

-- Makes an image of pixels, four bytes each from its top left, and tells `ready` what a texture's object is then, now or later, or
-- never.
export type Make = (width: number, height: number, pixels: buffer, ready: (object: any) -> ()) -> ()

export type Bursts = typeof(setmetatable(
	{} :: { make: Make, sheets: { [any]: { [number]: Sheet } }, turns: { [any]: number }, pixels: number, list: any },
	Bursts
))

function Bursts.new(make: Make): Bursts
	local turns: { [any]: number } = {}
	for name, turn in KINDS do
		turns[Fx[name]] = turn
	end
	return setmetatable({
		make = make,
		sheets = {} :: { [any]: { [number]: Sheet } },
		turns = turns,
		pixels = 0,
		-- What a kind draws into, to be looked at.
		list = DrawList.new(64),
	}, Bursts)
end

-- What stands in for LightRenderer while a kind is looked at: it keeps what is added. A light of another kind than the plain one, or one that
-- isn't at the effect's place, is one too many.
local Lamps = {}
Lamps.__index = Lamps

function Lamps.add(self: any, x: any, y: any, radius: any, color: any, opacity: any, more: any)
	if type(radius) ~= "number" or x ~= 0 or y ~= 0 or more ~= nil then
		self.odd = true
		return
	end
	local own = rawequal(color, Effect.container.color)
	table.insert(self.lights, { radius = radius, color = if own then false else color:cpy(), opacity = opacity })
end

function Lamps.line(self: any)
	self.odd = true
end

-- Has an effect draw at the middle of the world into the list, and gives that back. lamps is where its light goes.
local function render(self: Bursts, sheet: Sheet, id: number, color: any, age: number, lamps: any): any
	local list, renderer = self.list, Vars.renderer
	list:begin()
	local before, lights = Core.batch, renderer.lights
	Core.batch, renderer.lights = list, lamps
	local ok, fault = pcall(
		sheet.effect.render,
		sheet.effect,
		id,
		color,
		(age + 0.5) * sheet.lifetime / sheet.ages,
		sheet.lifetime,
		sheet.rotation,
		0,
		0,
		nil
	)
	Core.batch, renderer.lights = before, lights
	list:finish()
	if not ok then
		error(fault, 0)
	end
	return list
end

-- What a kind draws at an age, or nil if a sheet can't show it.
local function look(self: Bursts, sheet: Sheet, id: number, age: number): Cell?
	local lamps: any = setmetatable({ lights = {}, odd = false }, Lamps)
	local list = render(self, sheet, id, Color.new(Color.white), age, lamps)
	if lamps.odd then
		return nil
	end
	local white, circle = Core.atlas:white().texture, Core.atlas:find("circle").texture
	local cell: Cell = {
		shapes = {},
		lights = lamps.lights,
		left = math.huge,
		bottom = math.huge,
		right = -math.huge,
		top = -math.huge,
		z = sheet.layer,
	}
	local function reach(x: number, y: number, by: number)
		cell.left, cell.right = min(cell.left, x - by), max(cell.right, x + by)
		cell.bottom, cell.top = min(cell.bottom, y - by), max(cell.top, y + by)
	end
	for i = 0, list.count - 1 do
		local kind, source = list:kind(i), list:source(i)
		local shape: Shape
		if list:mixColor(i) ~= 0 then
			return nil
		elseif kind == list.SPRITE and source == circle then
			local x, y, width, height = list:rect(i)
			if width ~= height then
				return nil
			end
			shape = { list:color(i), x, y, math.abs(width) / 2 }
			reach(x, y, shape[4])
		elseif kind == list.SPRITE and source == white then
			local x, y, width, height, rotation = list:rect(i)
			local cos, sin = math.cos(math.rad(rotation)) / 2, math.sin(math.rad(rotation)) / 2
			local ax, ay, bx, by = width * cos, width * sin, -height * sin, height * cos
			shape = {
				list:color(i),
				x - ax - bx,
				y - ay - by,
				x + ax - bx,
				y + ay - by,
				x + ax + bx,
				y + ay + by,
				x - ax + bx,
				y - ay + by,
			}
		elseif kind == list.QUAD and source == white then
			shape = {}
			for n = 0, 3 do
				local x, y, color = list:corner(i, n)
				if n > 0 and color ~= shape[1] then
					return nil
				end
				shape[1], shape[n * 2 + 2], shape[n * 2 + 3] = color, x, y
			end
		else
			return nil
		end
		for n = 2, if #shape == 4 then 0 else 8, 2 do
			reach(shape[n], shape[n + 1], 0)
		end
		local z = list:layer(i)
		if #cell.shapes > 0 and z ~= cell.z then
			return nil
		end
		cell.z = z
		table.insert(cell.shapes, shape)
	end
	return cell
end

-- Gives what is clear beside something the color of that, which it is mixed with when it is shown at another size.
local function hem(pixels: buffer, at: number, color: number)
	if buffer.readu32(pixels, at) == 0 then
		buffer.writeu32(pixels, at, color)
	end
end

-- Puts one color over a pixel, that covers so much of it. `whole`: the same thing goes on beside this, so that where two of its pieces share
-- a pixel, each has its own part of that.
local function dab(pixels: buffer, at: number, r: number, g: number, b: number, cover: number, whole: boolean)
	local had = readu8(pixels, at + 3) / 255
	local has = if whole then min(1, had + cover) else had + cover - had * cover
	if had == 0 then
		writeu8(pixels, at, r)
		writeu8(pixels, at + 1, g)
		writeu8(pixels, at + 2, b)
	else
		local part = cover / (had + cover - had * cover)
		writeu8(pixels, at, floor(r * part + readu8(pixels, at) * (1 - part) + 0.5))
		writeu8(pixels, at + 1, floor(g * part + readu8(pixels, at + 1) * (1 - part) + 0.5))
		writeu8(pixels, at + 2, floor(b * part + readu8(pixels, at + 2) * (1 - part) + 0.5))
	end
	writeu8(pixels, at + 3, floor(has * 255 + 0.5))
end

-- Draws a shape with straight sides into a cell, its corners in pixels, y down. How much of a pixel is inside goes by how far its middle is
-- from each side.
local function fill(
	pixels: buffer,
	stride: number,
	corners: { number },
	left: number,
	top: number,
	right: number,
	bottom: number,
	r: number,
	g: number,
	b: number,
	alpha: number
)
	local count = #corners / 2
	local lowX, lowY, highX, highY, area = math.huge, math.huge, -math.huge, -math.huge, 0
	for n = 0, count - 1 do
		local x, y = corners[n * 2 + 1], corners[n * 2 + 2]
		local next = (n + 1) % count
		area += x * corners[next * 2 + 2] - corners[next * 2 + 1] * y
		lowX, highX, lowY, highY = min(lowX, x), max(highX, x), min(lowY, y), max(highY, y)
	end
	if math.abs(area) < 1e-6 then
		return
	end
	local side = if area > 0 then 1 else -1
	-- Of each side: how far from it a point is, as a * x + b * y + c. All are inside of one without a length.
	local sides = {}
	for n = 0, count - 1 do
		local x, y = corners[n * 2 + 1], corners[n * 2 + 2]
		local next = (n + 1) % count
		local dx, dy = corners[next * 2 + 1] - x, corners[next * 2 + 2] - y
		local long = sqrt(dx * dx + dy * dy)
		if long > 1e-6 then
			local across, down = -dy / long * side, dx / long * side
			table.insert(sides, across)
			table.insert(sides, down)
			table.insert(sides, 0.5 - across * x - down * y)
		else
			table.move({ 0, 0, 1 }, 1, 3, #sides + 1, sides)
		end
	end
	local whole, color = alpha > 0.98, bit32.bor(r, bit32.lshift(g, 8), bit32.lshift(b, 16))
	for y = max(top, floor(lowY - 1.5)), min(bottom, ceil(highY + 1.5)) - 1 do
		local at = y * stride
		for x = max(left, floor(lowX - 1.5)), min(right, ceil(highX + 1.5)) - 1 do
			-- What is between two sides across from each other, and between the others.
			local one, other = 1, 1
			for n = 1, #sides, 3 do
				local inside = sides[n] * (x + 0.5) + sides[n + 1] * (y + 0.5) + sides[n + 2]
				if inside < 1 then
					local less = if inside > 0 then 1 - inside else 1
					if n % 2 == 1 then
						one -= less
					else
						other -= less
					end
					if one <= 0 or other <= 0 then
						break
					end
				end
			end
			if one > 0 and other > 0 then
				dab(pixels, at + x * 4, r, g, b, one * other * alpha, whole)
			else
				hem(pixels, at + x * 4, color)
			end
		end
	end
end

-- Draws a disc.
local function dot(
	pixels: buffer,
	stride: number,
	x: number,
	y: number,
	radius: number,
	left: number,
	top: number,
	right: number,
	bottom: number,
	r: number,
	g: number,
	b: number,
	alpha: number
)
	-- One smaller than a pixel covers less of it.
	local most, color = min(1, radius * 2) * alpha, bit32.bor(r, bit32.lshift(g, 8), bit32.lshift(b, 16))
	for atY = max(top, floor(y - radius - 1.5)), min(bottom, ceil(y + radius + 1.5)) - 1 do
		for atX = max(left, floor(x - radius - 1.5)), min(right, ceil(x + radius + 1.5)) - 1 do
			local dx, dy = atX + 0.5 - x, atY + 0.5 - y
			local cover = radius + 0.5 - sqrt(dx * dx + dy * dy)
			if cover > 0 then
				dab(pixels, atY * stride + atX * 4, r, g, b, min(1, cover) * most, false)
			else
				hem(pixels, atY * stride + atX * 4, color)
			end
		end
	end
end

-- Whether four corners go around in one direction.
local function convex(c: { number }): boolean
	local before = 0
	for n = 0, 3 do
		local a, b, d = n * 2, (n + 1) % 4 * 2, (n + 2) % 4 * 2
		local cross = (c[b + 1] - c[a + 1]) * (c[d + 2] - c[b + 2]) - (c[b + 2] - c[a + 2]) * (c[d + 1] - c[b + 1])
		if cross * before < 0 then
			return false
		elseif cross ~= 0 then
			before = cross
		end
	end
	return true
end

-- Draws a cell into a sheet, its box from left, top to right, bottom, with sharp pixels to a unit.
local function paint(
	pixels: buffer,
	stride: number,
	cell: Cell,
	left: number,
	top: number,
	right: number,
	bottom: number,
	sharp: number,
	white: boolean
)
	local offX, offY = left + 1 - cell.left * sharp, top + 1 + cell.top * sharp
	for _, shape in cell.shapes do
		local color = shape[1]
		local r, g, b = bit32.band(color, 0xff), bit32.extract(color, 8, 8), bit32.extract(color, 16, 8)
		local alpha = min(1, bit32.rshift(color, 24) / 254)
		if white then
			r, g, b = 255, 255, 255
		end
		if #shape == 4 then
			local x, y, radius = shape[2] * sharp + offX, offY - shape[3] * sharp, shape[4] * sharp
			dot(pixels, stride, x, y, radius, left, top, right, bottom, r, g, b, alpha)
			continue
		end
		local corners = table.create(8)
		for n = 2, 8, 2 do
			corners[n - 1], corners[n] = shape[n] * sharp + offX, offY - shape[n + 1] * sharp
		end
		if convex(corners) then
			fill(pixels, stride, corners, left, top, right, bottom, r, g, b, alpha)
		else
			-- One that crosses itself is the two triangles that a GPU draws.
			local x1, y1, x3, y3 = corners[1], corners[2], corners[5], corners[6]
			local one, other = { x1, y1, corners[3], corners[4], x3, y3 }, { x3, y3, corners[7], corners[8], x1, y1 }
			fill(pixels, stride, one, left, top, right, bottom, r, g, b, alpha)
			fill(pixels, stride, other, left, top, right, bottom, r, g, b, alpha)
		end
	end
end

-- Whether two cells are the same.
local function alike(a: Cell, b: Cell): boolean
	if #a.shapes ~= #b.shapes then
		return false
	end
	for n, shape in a.shapes do
		for i, value in shape do
			if b.shapes[n][i] ~= value then
				return false
			end
		end
	end
	return true
end

-- What a kind draws, of all looks at all ages, or nil if a sheet can't have it.
local function cellsOf(self: Bursts, sheet: Sheet): { Cell }?
	local cells: { Cell } = {}
	sheet.looks, sheet.white = LOOKS[sheet.turn], true
	for id = 0, sheet.looks - 1 do
		local same = id == 1
		for age = 0, sheet.ages - 1 do
			local cell = look(self, sheet, id, age)
			if cell == nil then
				return nil
			end
			same = same and alike(cell, cells[age + 1])
			table.insert(cells, cell)
			local first = cell.shapes[1]
			for _, shape in cell.shapes do
				sheet.white = sheet.white and bit32.band(shape[1], 0xffffff) == bit32.band(first[1], 0xffffff)
			end
			Threads.rest()
		end
		if same then
			-- Nothing of it is random.
			sheet.looks = 1
			for n = #cells, sheet.ages + 1, -1 do
				cells[n] = nil
			end
			break
		end
	end
	return cells
end

-- How wide or high a cell is that takes so many pixels: one of few sizes, so that most of a burst's pictures are as large as the one
-- before, and a host has only another part of the sheet to show.
local function roomy(pixels: number): number
	local step = 2 ^ max(2, floor(math.log(pixels, 2)) - 1)
	return ceil(pixels / step) * step
end

-- Puts boxes, by their widths and heights, on rows of an image so wide, the tallest first. Returns how high it is.
local function pack(
	order: { number },
	widths: { number },
	heights: { number },
	wide: number,
	xs: { number },
	ys: { number }
): number
	local x, y, row = 0, 0, 0
	for _, n in order do
		if x + widths[n] > wide then
			x, y, row = 0, y + row, 0
		end
		xs[n], ys[n] = x, y
		x += widths[n]
		row = max(row, heights[n])
	end
	return y + row
end

-- Makes a kind's sheet.
local function bake(self: Bursts, sheet: Sheet)
	local cells = cellsOf(self, sheet)
	if cells == nil then
		return
	end
	local area = 0
	for _, cell in cells do
		if #cell.shapes > 0 then
			area += (cell.right - cell.left) * (cell.top - cell.bottom)
		end
	end
	local sharp = min(SHARP, sqrt(ROOM / max(1, area)))
	local widths, heights, xs, ys, order = {}, {}, {}, {}, {}
	-- How much of a cell is left of its burst and over it, which is in its middle.
	local besides, overs = {}, {}
	local easy = self.pixels < EASY
	local wide, high = 0, math.huge
	while true do
		local all, widest = 0, 0
		table.clear(order)
		for n, cell in cells do
			widths[n], heights[n] = 0, 0
			if #cell.shapes > 0 then
				-- A clear pixel around it, for its edge to be mixed with.
				local across = ceil((cell.right - cell.left) * sharp) + 2
				local down = ceil((cell.top - cell.bottom) * sharp) + 2
				widths[n] = if easy then roomy(across) else across
				heights[n] = if easy then roomy(down) else down
				besides[n], overs[n] = (widths[n] - across) // 2, (heights[n] - down) // 2
				all += widths[n] * heights[n]
				widest = max(widest, widths[n])
				table.insert(order, n)
			end
		end
		table.sort(order, function(a, b)
			return if heights[a] ~= heights[b] then heights[a] > heights[b] else a < b
		end)
		wide = max(widest, min(SIDE, ceil(sqrt(all) * 1.05)))
		high = if widest <= SIDE then pack(order, widths, heights, wide, xs, ys) else math.huge
		if high <= SIDE then
			break
		end
		sharp *= 0.9
	end
	if #order == 0 or self.pixels + wide * high > ALL then
		return
	end
	self.pixels += wide * high

	local pixels, stride = buffer.create(wide * high * 4), wide * 4
	local texture = { name = "\0burst", width = wide, height = high, object = nil :: any }
	for n, cell in cells do
		sheet.regions[n], sheet.lights[n] = false, cell.lights
		if #cell.shapes > 0 then
			local x, y, width, height = xs[n], ys[n], widths[n], heights[n]
			local beside, over = besides[n], overs[n]
			paint(pixels, stride, cell, x + beside, y + over, x + width - beside, y + height - over, sharp, sheet.white)
			sheet.regions[n] = {
				texture = texture,
				u = Num.f32(x / wide),
				v = Num.f32(y / high),
				u2 = Num.f32((x + width) / wide),
				v2 = Num.f32((y + height) / high),
			}
			sheet.lefts[n] = cell.left - (1 + beside) / sharp
			sheet.widths[n], sheet.heights[n] = width / sharp, height / sharp
			sheet.bottoms[n] = cell.top + (1 + over) / sharp - height / sharp
			sheet.z = cell.z
			Threads.rest()
		end
	end
	self.make(wide, high, pixels, function(object: any)
		texture.object = object
		sheet.texture = texture
	end)
end

-- The effect's own fields, as a sheet has them.
local function stale(sheet: Sheet, effect: any): boolean
	return sheet.renderer ~= effect.renderer or sheet.lifetime ~= effect.lifetime or sheet.layer ~= effect.layer
end

local function newSheet(effect: any, turn: number, rotation: number): Sheet
	local lifetime = effect.lifetime
	return {
		effect = effect,
		rotation = rotation,
		renderer = effect.renderer,
		layer = effect.layer,
		lifetime = lifetime,
		z = effect.layer,
		drawn = 0,
		asked = false,
		at = -1,
		count = 0,
		last = 0,
		ages = min(AGES, ceil(lifetime)),
		looks = 0,
		turn = turn,
		texture = nil,
		regions = {},
		lefts = {},
		bottoms = {},
		widths = {},
		heights = {},
		lights = {},
		white = true,
		tints = {},
		tinted = 0,
	}
end

-- The color of a white sheet's cell for an effect's color.
local function tintOf(self: Bursts, sheet: Sheet, color: any, age: number): number
	local key = color:toFloatBits()
	local known = sheet.tints[key]
	if known == nil then
		if sheet.tinted >= COLORS then
			table.clear(sheet.tints)
			sheet.tinted = 0
		end
		known = {}
		sheet.tints[key] = known
		sheet.tinted += 1
	end
	local tint = known[age + 1]
	if tint == nil then
		-- Its alpha is in the sheet.
		local drawn = render(self, sheet, 0, color, age, setmetatable({ lights = {} }, Lamps))
		tint = if drawn.count > 0
			then solid(if drawn:kind(0) == drawn.QUAD then select(3, drawn:corner(0, 0)) else drawn:color(0))
			else WHITE
		known[age + 1] = tint
	end
	return tint
end

-- Draws an effect (EffectState) as the cell of its sheet. False if it has to draw itself.
function Bursts.again(self: Bursts, list: any, entity: any): boolean
	local effect = entity.effect
	local turn = self.turns[effect]
	if turn == nil then
		return false
	end
	local rotation = entity.rotation
	local strength = if turn == STRENGTH then rotation else 0
	local sheets = self.sheets[effect]
	if sheets == nil then
		sheets = {}
		self.sheets[effect] = sheets
	end
	local sheet = sheets[strength]
	if sheet == nil or stale(sheet, effect) then
		local count = 0
		for _ in sheets do
			count += 1
		end
		if count >= STRENGTHS and sheet == nil then
			return false
		end
		sheet = newSheet(effect, turn, strength)
		sheets[strength] = sheet
	end
	assert(sheet, "Bursts: no sheet")
	local texture = sheet.texture
	if texture == nil then
		sheet.drawn += 1
		if sheet.at ~= Time.time then
			sheet.at, sheet.last, sheet.count = Time.time, sheet.count, 0
		end
		sheet.count += 1
		if sheet.drawn >= WORTH and not sheet.asked then
			sheet.asked = true
			Threads.beside(
				function()
					bake(self, sheet :: Sheet)
				end,
				SHARE,
				function(): number
					return (sheet :: Sheet).last * SAVES
				end
			)
		end
		return false
	end
	local lifetime = sheet.lifetime
	if entity.lifetime ~= lifetime then
		return false
	end
	local ages, id = sheet.ages, entity.id
	local age = floor(entity.time / lifetime * ages)
	age = if age < 0 then 0 elseif age >= ages then ages - 1 else age
	local n = id % sheet.looks * ages + age + 1
	for _, light in sheet.lights[n] do
		Vars.renderer.lights:add(entity.x, entity.y, light.radius, light.color or entity.color, light.opacity)
	end
	local region = sheet.regions[n]
	if not region then
		return true
	end
	local color = if sheet.white then tintOf(self, sheet, entity.color, age) else WHITE
	list:z(sheet.z)
	list.colorPacked, list.mixColorPacked = color, CLEAR
	local left, bottom = sheet.lefts[n], sheet.bottoms[n]
	local turned = if turn == TURNS then rotation else id // sheet.looks % 4 * 90
	list:draw(region, entity.x + left, entity.y + bottom, -left, -bottom, sheet.widths[n], sheet.heights[n], turned)
	list.colorPacked = WHITE
	return true
end

return Bursts
