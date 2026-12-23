--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/MirrorFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: draw takes any image with Arc's Image methods.

-- draw and getDrawRect ask the image for getDrawable, getWidth and getHeight, and its x and y.
local Draw = require("../../arc/graphics/g2d/Draw")
local Fill = require("../../arc/graphics/g2d/Fill")
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Tmp = require("../../arc/util/Tmp")
local Vec2 = require("../../arc/math/geom/Vec2")

local f32 = Num.f32

local MirrorFilter = setmetatable({}, GenerateFilter)
MirrorFilter.__index = MirrorFilter
MirrorFilter.className = "MirrorFilter"

function MirrorFilter.construct(self: any)
	GenerateFilter.construct(self)
	self.angle = 45
	self.rotate = false
	self.axisX = 0.5
	self.axisY = 0.5
end

function MirrorFilter.new(): any
	local self = setmetatable({}, MirrorFilter)
	MirrorFilter.construct(self)
	return self
end

local v1, v2, v3 = Vec2.new(), Vec2.new(), Vec2.new()

function MirrorFilter.options(self: any): { any }
	return {
		FilterOption.SliderOption.new("angle", function(): number
			return self.angle
		end, function(f: number)
			self.angle = Num.toInt(f)
		end, 0, 360, 15),
		FilterOption.ToggleOption.new("rotate", function(): boolean
			return self.rotate
		end, function(f: boolean)
			self.rotate = f
		end),
	}
end

-- Iconc.blockMetalFloor5.
function MirrorFilter.icon(_self: any): string
	return utf8.char(63694)
end

function MirrorFilter.applyGenerateInput(self: any, input: any)
	v1:trnsExact(self.angle - 90, 1)
	v2:set(v1):scl(-1)

	-- place the mirror line at the configured normalized pivot
	local px, py = self:coord(self.axisX, input.width), self:coord(self.axisY, input.height)
	v1:add(px, py)
	v2:add(px, py)

	v3:set(input.x, input.y)

	if not self:left(v1, v2, v3) then
		self:mirror(input.width, input.height, v3, v1.x, v1.y, v2.x, v2.y)
		local tile = input:tile(v3.x, v3.y)
		input.floor = tile:floor()
		if not tile:block():synthetic() then
			input.block = tile:block()
		end
		input.overlay = tile:overlay()
		input.packedHi, input.packedLo = tile:getPackedData()
	end
end

function MirrorFilter.draw(self: any, image: any)
	GenerateFilter.draw(self, image)
	local r1 = Tmp.r1
	MirrorFilter.getDrawRect(image, r1)
	if r1.width <= 0 or r1.height <= 0 then
		return
	end

	local px = f32(r1.x + f32(Mathf.clamp(self.axisX, 0, 1) * r1.width))
	local py = f32(r1.y + f32(Mathf.clamp(self.axisY, 0, 1) * r1.height))
	local left, bottom = f32(r1.x - px), f32(r1.y - py)
	local right, top = f32(f32(r1.x + r1.width) - px), f32(f32(r1.y + r1.height) - py)

	Tmp.v1:trns(self.angle - 90, 99999)
	self:clipHalfLine(Tmp.v1, left, bottom, right, top)
	Tmp.v2:set(Tmp.v1):scl(-1) --opposite of v1
	self:clipHalfLine(Tmp.v2, left, bottom, right, top)

	local x, y = f32(px + image.x), f32(py + image.y)
	Tmp.v1:add(x, y)
	Tmp.v2:add(x, y)

	Lines.stroke(Scl.scl(8), Pal.darkerGray)
	Lines.line(Tmp.v1.x, Tmp.v1.y, Tmp.v2.x, Tmp.v2.y)
	Lines.stroke(Scl.scl(3), Pal.accent)
	Lines.line(Tmp.v1.x, Tmp.v1.y, Tmp.v2.x, Tmp.v2.y)

	Draw.color(Pal.accent)
	Fill.circle(x, y, Scl.scl(6))
	Draw.color(Pal.darkerGray)
	Fill.circle(x, y, Scl.scl(4))
	Draw.reset()
end

function MirrorFilter.getDrawRect(image: any, out: any)
	if image == nil or image:getDrawable() == nil or out == nil then
		if out ~= nil then
			out:set(0, 0, 0, 0)
		end
		return
	end

	local drawable = image:getDrawable()
	local width, height = image:getWidth(), image:getHeight()
	local size = Scaling.fit:apply(drawable:getMinWidth(), drawable:getMinHeight(), width, height)
	--account for fit scaling so handles stay on the actual map area
	out:set(f32(f32(width - size.x) / 2), f32(f32(height - size.y) / 2), size.x, size.y)
end

function MirrorFilter.coord(_self: any, axis: number, size: number): number
	if size <= 1 then
		return 0
	end
	return f32(Mathf.clamp(axis, 0, 1) * (size - 1))
end

function MirrorFilter.mirror(
	self: any,
	width: number,
	height: number,
	p: any,
	x0: number,
	y0: number,
	x1: number,
	y1: number
)
	-- special case: uneven map mirrored at 45 degree angle (or someone might just want rotational symmetry)
	if (width ~= height and Num.imod(self.angle, 90) ~= 0) or self.rotate then
		p.x = f32(f32(width - p.x) - 1)
		p.y = f32(f32(height - p.y) - 1)
	else
		local dx = f32(x1 - x0)
		local dy = f32(y1 - y0)
		local dx2, dy2 = f32(dx * dx), f32(dy * dy)

		local a = f32(f32(dx2 - dy2) / f32(dx2 + dy2))
		local b = f32(f32(f32(2 * dx) * dy) / f32(dx2 + dy2))

		local ox, oy = f32(p.x - x0), f32(p.y - y0)
		p:set(f32(f32(f32(a * ox) + f32(b * oy)) + x0), f32(f32(f32(b * ox) - f32(a * oy)) + y0))
	end
end

function MirrorFilter.left(_self: any, a: any, b: any, c: any): boolean
	return f32(f32(b.x - a.x) * f32(c.y - a.y)) > f32(f32(b.y - a.y) * f32(c.x - a.x))
end

function MirrorFilter.clipHalfLine(_self: any, v: any, xmin: number, ymin: number, xmax: number, ymax: number)
	-- finds the coordinates of the intersection of the half line created by the vector at (0,0) with the clipping
	-- rectangle
	v:scl(
		f32(
			1
				/ Num.max(
					math.abs(if v.x < 0 then f32(v.x / xmin) else f32(v.x / xmax)),
					math.abs(if v.y < 0 then f32(v.y / ymin) else f32(v.y / ymax))
				)
		)
	)
end

return MirrorFilter
