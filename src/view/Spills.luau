--!strict
-- Rodustry: original file (GPL-3.0).
-- A puddle as one sprite. Upstream draws each as four circles of one color (Liquid.drawPuddle), whose places come from random numbers that begin with
-- the liquid's own id. So all puddles of a liquid have the same shape, larger or smaller by how full they are, and it is painted once. In a
-- fight of 300 units puddles were a fifth of all sprites on the screen, and in one of 600 a third (docs/lanes/units.md).
--
-- The draw list (DrawList.own) gets it in place of the four circles, for a renderer that keeps a sprite for each thing (DrawList.File's `flat`): so a
-- puddle that stands there is told nothing, whatever others come or go.
--
-- What differs from upstream's picture:
--
--   its size          goes in SIZES steps, about a third of a unit of its radius each
--   who lies on whom  of two liquids that meet, the one with the higher number is on top, where upstream has the one that came later. Two of one
--                     liquid can't be told apart
--
-- Whatever this can't show draws itself as ever: one on a floor that is liquid, whose circles sway each by itself, a liquid with a drawing of its own
-- (CellLiquid, a pack's), one that is seen through, and any while its image isn't there, or where a host can make none.
local Color = require("../core/arc/graphics/Color") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local DrawList = require("./DrawList") :: any
local Drawf = require("../core/graphics/Drawf") :: any
local Layer = require("../core/graphics/Layer") :: any
local Liquid = require("../core/type/Liquid") :: any
local Mathf = require("../core/arc/math/Mathf")
local Num = require("../core/java/Num")
local Puddles = require("../core/entities/Puddles") :: any
local Threads = require("../core/arc/util/Threads") :: any

local ceil, floor, min, sqrt = math.ceil, math.floor, math.min, math.sqrt
local f32 = Num.f32

local Spills = {}
Spills.__index = Spills

-- Whether there are any, to compare.
Spills.on = true

-- How many sizes a puddle has.
local SIZES = 32
Spills.SIZES = SIZES
-- Pixels to a unit, as upstream's sprites, and how far a full puddle reaches from its middle: its small circles are at most 6 units off and have a
-- radius of 5. A clear pixel around it, for its edge to be mixed with.
local SHARP, REACH = 4, 11.5
Spills.SHARP, Spills.REACH = SHARP, REACH
local SIDE = REACH * 2 * SHARP
-- How often a liquid's puddles are drawn before it is painted, and what that may take of each frame, in seconds, where a host has no better measure.
local WORTH, SHARE = 40, 0.001
-- How full a puddle is that is as large as it gets, as Liquid.drawPuddle has it.
local FULL = Puddles.maxLiquid / 1.5
Spills.FULL = FULL
-- How much higher one liquid is than the one of the number before, in levels: as sprites on the ground are (Levels.FINE). Numbers go around after so many.
local FINE, MOST = 1 / 32, 32

-- Makes an image of pixels, as Bursts.Make.
export type Make = (width: number, height: number, pixels: buffer, ready: (object: any) -> ()) -> ()

type Shape = {
	-- What it was painted from.
	draws: any,
	drawn: number,
	asked: boolean,
	-- What a file has of a cell, once there is an image.
	region: any,
	-- The color that it is shown in, and what of the liquid's that comes from.
	from: number,
	packed: number,
}

export type Spills = typeof(setmetatable({} :: { make: Make, shapes: { [any]: Shape } }, Spills))

local Z = f32(Layer.debris - 1)

function Spills.new(make: Make): Spills
	return setmetatable({ make = make, shapes = {} }, Spills)
end

-- The circles of a full puddle of a liquid: the middle and the radius of each, from its place, as Liquid.drawPuddle draws them.
function Spills.circles(liquid: any): { { number } }
	local list = DrawList.new(16)
	local Core = require("../core/arc/Core") :: any
	local before = Core.batch
	Core.batch = list
	list:begin()
	local lit = liquid.lightColor
	-- Without its light, which isn't a sprite.
	liquid.lightColor = Color.clear
	local ok, fault = pcall(Liquid.drawPuddle, liquid, {
		x = 0,
		y = 0,
		amount = FULL,
		tile = {
			floor = function(): any
				return { isLiquid = false }
			end,
		},
	})
	liquid.lightColor = lit
	list:finish()
	Core.batch = before
	if not ok then
		error(fault, 0)
	end
	local circles = {}
	for i = 0, list.count - 1 do
		local x, y, width = list:rect(i)
		circles[i + 1] = { x, y, math.abs(width) / 2 }
	end
	return circles
end

-- Paints circles white on clear, to be tinted.
function Spills.paint(circles: { { number } }): buffer
	local pixels = buffer.create(SIDE * SIDE * 4)
	buffer.fill(pixels, 0, 255)
	for row = 0, SIDE - 1 do
		local y = REACH - (row + 0.5) / SHARP
		for column = 0, SIDE - 1 do
			local x, clear = (column + 0.5) / SHARP - REACH, 1
			for _, circle in circles do
				local dx, dy = x - circle[1], y - circle[2]
				local cover = (circle[3] - sqrt(dx * dx + dy * dy)) * SHARP + 0.5
				if cover > 0 then
					clear *= 1 - min(cover, 1)
				end
			end
			buffer.writeu8(pixels, (row * SIDE + column) * 4 + 3, floor((1 - clear) * 255 + 0.5))
		end
		Threads.rest()
	end
	return pixels
end

local function ask(self: Spills, liquid: any, shape: Shape)
	shape.asked = true
	Threads.beside(
		function()
			local texture = { name = "\0spill", width = SIDE, height = SIDE, object = nil :: any }
			self.make(SIDE, SIDE, Spills.paint(Spills.circles(liquid)), function(object: any)
				texture.object = object
				shape.region = { texture = texture, u = 0, v = 0, u2 = 1, v2 = 1, lift = liquid.id % MOST * FINE }
			end)
		end,
		SHARE,
		function(): number
			-- Three sprites for each of them, of which there are some.
			return WORTH
		end
	)
end

local bits = buffer.create(4)

-- Draws a puddle. False if it has to draw itself.
function Spills.again(self: Spills, list: any, puddle: any): boolean
	local liquid, tile = puddle.liquid, puddle.tile
	if not Spills.on or liquid == nil or tile == nil or not list.filed or DrawList.who ~= nil then
		return false
	end
	local shape = self.shapes[liquid]
	if shape == nil or shape.draws ~= liquid.drawPuddle then
		shape = { draws = liquid.drawPuddle, drawn = 0, asked = false, region = nil, from = -1, packed = 0 }
		self.shapes[liquid] = shape
	end
	local color = liquid.color
	if shape.draws ~= Liquid.drawPuddle or color.a < 1 or tile:floor().isLiquid then
		return false
	end
	local region = shape.region
	if region == nil then
		shape.drawn += 1
		if shape.drawn >= WORTH and not shape.asked then
			ask(self, liquid, shape)
		end
		return false
	end
	local own = color:toFloatBits()
	if shape.from ~= own then
		buffer.writef32(bits, 0, color:cpy():shiftValue(f32(-0.05)):toFloatBits())
		shape.from, shape.packed = own, buffer.readu32(bits, 0)
	end
	local x, y, full = puddle.x, puddle.y, Mathf.clamp(puddle.amount / FULL)
	if liquid.lightColor.a > f32(0.001) and full > 0 then
		Draw.z(Z)
		Drawf.light(x, y, 30 * full, liquid.lightColor, liquid.color.a * full * f32(0.8))
	end
	if full <= 0 or full ~= full then
		return true
	end
	local reach = ceil(full * SIZES) / SIZES * REACH
	local file = list:file(Z, list.wholeOf)
	file.whole, file.flat = true, true
	DrawList.run(file, region.texture, reach * 2, reach * 2, reach)
	local n = file.count + 1
	file.count = n
	file.regions[n], file.xs[n], file.ys[n], file.turns[n] = region, x, y, 0
	file.colors[n], file.owners[n] = shape.packed, list.owner
	return true
end

return Spills
