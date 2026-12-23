--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/filters/MirrorFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but drawing the mirror line.

-- Partial (port/status.json): draw (the guide line) needs the renderer and getDrawRect needs Arc's Scaling; both
-- error "not yet ported".
local FilterOption = require("./FilterOption")
local GenerateFilter = require("./GenerateFilter")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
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

function MirrorFilter.draw(_self: any, _image: any)
	error("MirrorFilter: not yet ported (rendering)", 2)
end

function MirrorFilter.getDrawRect(_image: any, _out: any)
	error("MirrorFilter: not yet ported (Scaling)", 2)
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
