--!strict
-- Rodustry: original file (GPL-3.0).
-- What is under a mech's body, as one sprite. A mech has two legs, a base over them and a soft shadow over that, which are four parts for Roblox to
-- move, of which one gets another size and color with each step: in a crowd that is half of all parts there are.
--
-- But what they look like goes by one number, how far it is in its step (MechComp.walkExtend), and turns with baseRotation. So a type
-- has a sheet: upstream's own drawMech and drawUnitSoftShadow draw it at STEPS places of its step, once, and that is painted into an image. The
-- draw list then gets the cell of that image for where the mech is in its step (Pictures).
--
-- A mech that has something else to show draws its legs itself: one that hovers, drowns or stands in what is liquid. Only its hit isn't
-- shown by the legs, which flash white upstream: its body does.
--
-- A type gets its sheet once it was drawn some times, a little of it in each frame (Threads.beside). Until then, and where the pixels of its
-- sprites can't be had, it draws itself. The host gives the pixels and makes the image.
local Color = require("../core/arc/graphics/Color") :: any
local Core = require("../core/arc/Core") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local DrawList = require("./DrawList") :: any
local MechComp = require("../core/entities/comp/MechComp") :: any
local Num = require("../core/java/Num")
local Threads = require("../core/arc/util/Threads") :: any
local UnitType = require("../core/type/UnitType") :: any
local Vec2 = require("../core/arc/math/geom/Vec2") :: any

local floor, ceil, abs, min, max = math.floor, math.ceil, math.abs, math.min, math.max
local readu8, readu32, writeu32 = buffer.readu8, buffer.readu32, buffer.writeu32

local Strides = {}
Strides.__index = Strides

-- How many places of a step have a picture. A dagger's takes some 32 ticks.
local STEPS = 32
Strides.STEPS = STEPS
-- Pixels to a unit, as upstream's sprites have them, and how far a cell goes to each side of the mech at most: a larger one draws itself.
-- A scepter's or a reign's sheet would be 6 to 9 MB, and they never come in crowds.
local SHARP, FURTHEST = 4, 21
-- An image has at most so many pixels to a side in Roblox: six cells of the largest.
local LARGEST = 1024
-- What all sheets have together, at most: 16 MB, as Roblox holds them.
local ALL = 4000000
-- How often a type is drawn before it has a sheet.
local WORTH = 60
-- What a sheet may take of each frame while it is made, in seconds.
local SHARE = 0.001

local WHITE, CLEAR = Color.whiteFloatBits, Color.clearFloatBits

-- The pixels of a part of a sprite, four bytes each from its top left, and how many there are across and down.
export type Pixels = { data: buffer, width: number, height: number }
-- Tells `ready` the pixels of what a region shows, now or later, or nil if they can't be had.
export type Read = (region: any, ready: (Pixels?) -> ()) -> ()
-- Makes an image of pixels, and tells `ready` what a texture's object is then, now or later, or never (Bursts.Make).
export type Make = (width: number, height: number, pixels: buffer, ready: (object: any) -> ()) -> ()

-- What a type's sheet goes by.
type Look = {
	leg: any,
	base: any,
	shade: any,
	body: any,
	stride: number,
	side: number,
	front: number,
	shadeScale: number,
	-- What a sprite's pixel is in the world.
	scale: number,
	color: number,
}
type Sheet = {
	-- How many it has of the pixels that all may have.
	pixels: number,
	look: Look,
	drawn: number,
	asked: boolean,
	-- What a draw list has as a region's texture, once it can be shown.
	texture: { name: string, width: number, height: number, object: any }?,
	-- By the place in the step, from 1.
	regions: { any },
	-- How far a cell goes to each side of the mech.
	reach: number,
}

export type Strides = typeof(setmetatable(
	{} :: { read: Read, make: Make, sheets: { [any]: Sheet }, pixels: number, list: any },
	Strides
))

function Strides.new(read: Read, make: Make): Strides
	return setmetatable({
		read = read,
		make = make,
		sheets = {} :: { [any]: Sheet },
		pixels = 0,
		-- What a type draws into, to be looked at.
		list = DrawList.new(64),
	}, Strides)
end

local function lookOf(kind: any): Look
	return {
		leg = kind.legRegion,
		base = kind.baseRegion,
		shade = kind.softShadowRegion,
		body = kind.region,
		stride = kind.mechStride,
		side = kind.mechSideSway,
		front = kind.mechFrontSway,
		shadeScale = kind.softShadowScl,
		scale = Draw.sclField,
		color = kind.mechLegColor:rgba8888(),
	}
end

-- Whether a sheet is of what the type has now.
local function fresh(look: Look, kind: any): boolean
	return look.leg == kind.legRegion
		and look.base == kind.baseRegion
		and look.shade == kind.softShadowRegion
		and look.body == kind.region
		and look.stride == kind.mechStride
		and look.side == kind.mechSideSway
		and look.front == kind.mechFrontSway
		and look.shadeScale == kind.softShadowScl
		and look.scale == Draw.sclField
		and look.color == kind.mechLegColor:rgba8888()
end

-- A mech that stands where a sheet has it: at the middle of the world, turned upward so that its sprites are upright.
local function standIn(kind: any, step: number): any
	local mech = {
		type = kind,
		x = 0,
		y = 0,
		elevation = 0,
		hitTime = 0,
		healTime = 0,
		drownTime = 0,
		baseRotation = 90,
		rotation = 90,
		walkTime = Num.f32((step + 0.5) / STEPS * kind.mechStride * 4),
		walkExtend = MechComp.walkExtend,
	}
	function mech.isFlying(): boolean
		return false
	end
	function mech.getX(): number
		return 0
	end
	mech.getY = mech.getX
	function mech.floorOn(): any
		return { isLiquid = false }
	end
	return mech
end

local sway = Vec2.new()

-- A sprite of a cell: what it is of, its box around the mech, its color, and the one it is mixed with.
type Piece = {
	region: { texture: any, u: number, v: number, u2: number, v2: number },
	x: number,
	y: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	mix: number,
}

-- What a type draws at a place of its step, the first the furthest below, or nil if a sheet can't have it.
local function piecesOf(self: Strides, kind: any, step: number): { Piece }?
	local list, mech = self.list, standIn(kind, step)
	list:begin()
	local before = Core.batch
	Core.batch = list
	local ok, fault = pcall(function()
		kind:drawMech(mech)
		kind:sway(mech, sway)
		kind:drawUnitSoftShadow(sway.x, sway.y, 90, 1)
	end)
	Core.batch = before
	list:finish()
	if not ok then
		error(fault, 0)
	end
	local pieces: { Piece } = {}
	for i = 0, list.count - 1 do
		if list:kind(i) ~= list.SPRITE or list:source(i) == nil then
			return nil
		end
		local x, y, width, height, rotation = list:rect(i)
		if rotation % 360 ~= 0 then
			return nil
		end
		local u, v, u2, v2 = list:uv(i)
		table.insert(pieces, {
			region = { texture = list:source(i), u = u, v = v, u2 = u2, v2 = v2 },
			x = x,
			y = y,
			width = abs(width),
			height = abs(height),
			flipX = width < 0,
			flipY = height < 0,
			color = list:color(i),
			mix = list:mixColor(i),
		})
	end
	return pieces
end

-- Puts a sprite under what a cell has already, whose middle is at middleX, middleY of the image.
local function paint(into: buffer, wide: number, middleX: number, middleY: number, piece: Piece, pixels: Pixels)
	local data, across, down = pixels.data, pixels.width, pixels.height
	local width, height = piece.width * SHARP, piece.height * SHARP
	if width < 0.01 or height < 0.01 then
		return
	end
	local left, top = middleX + piece.x * SHARP - width / 2, middleY - piece.y * SHARP - height / 2
	local color, mix = piece.color, piece.mix
	local colorR, colorG = bit32.band(color, 0xff) / 255, bit32.extract(color, 8, 8) / 255
	local colorB, colorA = bit32.extract(color, 16, 8) / 255, min(1, bit32.rshift(color, 24) / 254) / 255
	local mixed = min(1, bit32.rshift(mix, 24) / 254)
	local mixR, mixG = bit32.band(mix, 0xff) * mixed, bit32.extract(mix, 8, 8) * mixed
	local mixB, rest = bit32.extract(mix, 16, 8) * mixed, 1 - mixed
	for y = ceil(top - 0.5), ceil(top + height - 0.5) - 1 do
		local row = min(down - 1, max(0, floor((y + 0.5 - top) / height * down)))
		row = (if piece.flipY then down - 1 - row else row) * across
		for x = ceil(left - 0.5), ceil(left + width - 0.5) - 1 do
			local at = (y * wide + x) * 4
			local has = readu8(into, at + 3)
			if has == 255 then
				continue
			end
			local column = min(across - 1, max(0, floor((x + 0.5 - left) / width * across)))
			local pixel = readu32(data, (row + if piece.flipX then across - 1 - column else column) * 4)
			local alpha = bit32.rshift(pixel, 24) * colorA
			if alpha <= 0 then
				continue
			end
			local r = bit32.band(pixel, 0xff) * colorR * rest + mixR
			local g = bit32.extract(pixel, 8, 8) * colorG * rest + mixG
			local b = bit32.extract(pixel, 16, 8) * colorB * rest + mixB
			if has > 0 then
				-- What is over it hides a part of it.
				local over = has / 255
				local under = alpha * (1 - over)
				alpha = over + under
				local old, part = readu32(into, at), under / alpha
				r = bit32.band(old, 0xff) * (1 - part) + r * part
				g = bit32.extract(old, 8, 8) * (1 - part) + g * part
				b = bit32.extract(old, 16, 8) * (1 - part) + b * part
			end
			writeu32(
				into,
				at,
				bit32.bor(
					floor(r + 0.5),
					bit32.lshift(floor(g + 0.5), 8),
					bit32.lshift(floor(b + 0.5), 16),
					bit32.lshift(floor(alpha * 255 + 0.5), 24)
				)
			)
		end
	end
end

-- A name for the pixels of a region.
local function keyOf(region: any): string
	return `{region.texture.name}\0{region.u}\0{region.v}\0{region.u2}\0{region.v2}`
end

-- How many cells of so many pixels to a side are in a row, and how large the image is.
local function layout(side: number): (number, number, number)
	local across = min(8, LARGEST // side)
	return across, side * across, side * ceil(STEPS / across)
end

-- Paints the cells, once the pixels of all their sprites are here.
local function bake(self: Strides, sheet: Sheet, cells: { { Piece } }, known: { [string]: Pixels })
	local side = ceil(sheet.reach * SHARP) * 2
	local across, wide, high = layout(side)
	local pixels = buffer.create(wide * high * 4)
	local texture = { name = "\0stride", width = wide, height = high, object = nil :: any }
	for n, pieces in cells do
		local x, y = (n - 1) % across * side, (n - 1) // across * side
		for i = #pieces, 1, -1 do
			paint(pixels, wide, x + side / 2, y + side / 2, pieces[i], known[keyOf(pieces[i].region)])
			Threads.rest()
		end
		sheet.regions[n] = {
			texture = texture,
			u = Num.f32(x / wide),
			v = Num.f32(y / high),
			u2 = Num.f32((x + side) / wide),
			v2 = Num.f32((y + side) / high),
		}
	end
	sheet.reach = side / 2 / SHARP
	self.make(wide, high, pixels, function(object: any)
		texture.object = object
		sheet.texture = texture
	end)
end

-- Has a type's sheet made, if it can have one. It takes some hundredths of a second, so it runs beside the frames.
local function ask(self: Strides, sheet: Sheet, kind: any)
	local cells: { { Piece } } = {}
	local reach = 0
	for step = 0, STEPS - 1 do
		local pieces = piecesOf(self, kind, step)
		if pieces == nil then
			return
		end
		for _, piece in pieces do
			reach = max(reach, abs(piece.x) + piece.width / 2, abs(piece.y) + piece.height / 2)
		end
		cells[step + 1] = pieces
		Threads.rest()
	end
	-- A clear pixel around it, for its edge to be mixed with.
	reach += 1 / SHARP
	if reach > FURTHEST then
		return
	end
	local _, wide, high = layout(ceil(reach * SHARP) * 2)
	local count = wide * high
	if self.pixels + count > ALL then
		return
	end
	self.pixels += count
	sheet.pixels = count
	sheet.reach = reach

	local known: { [string]: Pixels }, wanted, list = {}, 0, {}
	local seen: { [string]: boolean } = {}
	for _, pieces in cells do
		for _, piece in pieces do
			local key = keyOf(piece.region)
			if not seen[key] then
				seen[key] = true
				wanted += 1
				table.insert(list, { key = key, region = piece.region })
			end
		end
	end
	for _, one in list do
		self.read(one.region, function(pixels: Pixels?)
			if pixels == nil then
				-- It draws itself for good.
				return
			end
			known[one.key] = pixels
			wanted -= 1
			if wanted == 0 then
				Threads.beside(function()
					bake(self, sheet, cells, known)
				end, SHARE)
			end
		end)
	end
end

-- Whether a type's mechs can have a sheet at all.
local function able(kind: any): boolean
	return kind.drawMech == UnitType.drawMech
		and kind.sway == UnitType.sway
		and kind.drawUnitSoftShadow == UnitType.drawUnitSoftShadow
		and kind.drawSoftShadow
		and not kind.squareShape
		and kind.mechStride > 0
		and kind.legRegion:found()
		and kind.baseRegion:found()
end

-- Draws what is under a mech's body, its soft shadow too, as one sprite on the list's layer. False if it has to draw that itself.
function Strides.again(self: Strides, list: any, mech: any): boolean
	if mech.elevation ~= 0 or mech.drownTime > 0 or mech:floorOn().isLiquid then
		return false
	end
	local kind = mech.type
	local sheet = self.sheets[kind]
	if sheet == nil or not fresh(sheet.look, kind) then
		if not able(kind) then
			return false
		end
		if sheet ~= nil then
			self.pixels -= sheet.pixels
		end
		sheet = { pixels = 0, look = lookOf(kind), drawn = 0, asked = false, texture = nil, regions = {}, reach = 0 }
		self.sheets[kind] = sheet
	end
	assert(sheet, "Strides: no sheet")
	if sheet.texture == nil then
		sheet.drawn += 1
		if sheet.drawn >= WORTH and not sheet.asked then
			sheet.asked = true
			Threads.beside(function()
				ask(self, sheet, kind)
			end, SHARE)
		end
		return false
	end
	local period = kind.mechStride * 4
	local step = floor(mech.walkTime % period / period * STEPS)
	local reach = sheet.reach
	list.colorPacked, list.mixColorPacked = WHITE, CLEAR
	list:draw(
		sheet.regions[min(step, STEPS - 1) + 1],
		mech.x - reach,
		mech.y - reach,
		reach,
		reach,
		reach * 2,
		reach * 2,
		mech.baseRotation - 90
	)
	return true
end

return Strides
