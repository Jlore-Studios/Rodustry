--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/Fill.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads dispatch on arguments; floats aren't rounded.

-- Filled shapes, drawn as quads of the atlas' white pixel. Statics, as upstream's are.
--
-- The translation:
--   - quad's overloads are one method, told apart by how many arguments there are: quad(x1, y1, ... x4, y4) and
--     quad(x1, y1, c1, ... x4, y4, c4) of white, the same two after a region, and quad(texture, x1, y1, c1, u1, v1, ...).
--   - poly(Polygon), poly(FloatSeq), poly(float[], length) and poly(x, y, sides, radius, rotation) are one poly: numbers
--     first are the last, and the rest go by their fields. A float[] is a Luau array.
--   - light(x, y, sides, radius, center, edge) and light(x, y, sides, radius, rotation, center, edge) are one light.
--   - rect(Rect) and circle(Circle) take their object where the others take x.
--   - An angle rounds at each step as Java's does, since the last bit can pick another entry of the sine table. The
--     sums around the sines are doubles (Draw's header says why).
local Angles = require("../../math/Angles")
local Color = require("../Color")
local Core = require("../../Core")
local Draw = require("./Draw")
local FloatSeq = require("../../struct/FloatSeq")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")

local f32 = Num.f32
local max = math.max
local trnsx, trnsy = Angles.trnsx, Angles.trnsy

local Fill = {}

local vertices: { number } = table.create(24, 0)
-- The circle's region, and the atlas it is from.
local circleRegion: any, circleAtlas: any = nil, nil
local polyFloats = FloatSeq.new()

local function quadUV(
	texture: any,
	x1: number,
	y1: number,
	c1: number,
	u1: number,
	v1: number,
	x2: number,
	y2: number,
	c2: number,
	u2: number,
	v2: number,
	x3: number,
	y3: number,
	c3: number,
	u3: number,
	v3: number,
	x4: number,
	y4: number,
	c4: number,
	u4: number,
	v4: number
)
	local batch = Core.batch
	local mcolor = batch.mixColorPacked
	vertices[1], vertices[2], vertices[3], vertices[4], vertices[5], vertices[6] = x1, y1, c1, u1, v1, mcolor
	vertices[7], vertices[8], vertices[9], vertices[10], vertices[11], vertices[12] = x2, y2, c2, u2, v2, mcolor
	vertices[13], vertices[14], vertices[15], vertices[16], vertices[17], vertices[18] = x3, y3, c3, u3, v3, mcolor
	vertices[19], vertices[20], vertices[21], vertices[22], vertices[23], vertices[24] = x4, y4, c4, u4, v4, mcolor

	batch:drawVertices(texture, vertices, 0, 24)
end

-- Java's quad(x1, y1, c1, ...) of the white pixel.
local function quadColors(
	x1: number,
	y1: number,
	c1: number,
	x2: number,
	y2: number,
	c2: number,
	x3: number,
	y3: number,
	c3: number,
	x4: number,
	y4: number,
	c4: number
)
	local region = Core.atlas:white()
	local u, v = region.u, region.v
	quadUV(region.texture, x1, y1, c1, u, v, x2, y2, c2, u, v, x3, y3, c3, u, v, x4, y4, c4, u, v)
end

-- Java's quad(x1, y1, ... x4, y4).
local function quad(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number, x4: number, y4: number)
	-- quadUV of one color and the white pixel.
	local batch, region = Core.batch, Core.atlas:white()
	local color, mcolor, u, v = batch.colorPacked, batch.mixColorPacked, region.u, region.v
	vertices[1], vertices[2], vertices[3], vertices[4], vertices[5], vertices[6] = x1, y1, color, u, v, mcolor
	vertices[7], vertices[8], vertices[9], vertices[10], vertices[11], vertices[12] = x2, y2, color, u, v, mcolor
	vertices[13], vertices[14], vertices[15], vertices[16], vertices[17], vertices[18] = x3, y3, color, u, v, mcolor
	vertices[19], vertices[20], vertices[21], vertices[22], vertices[23], vertices[24] = x4, y4, color, u, v, mcolor

	batch:drawVertices(region.texture, vertices, 0, 24)
end

-- Java's quad(region, x1, y1, c1, ...).
local function quadRegion(
	region: any,
	x1: number,
	y1: number,
	c1: number,
	x2: number,
	y2: number,
	c2: number,
	x3: number,
	y3: number,
	c3: number,
	x4: number,
	y4: number,
	c4: number
)
	local u, v, u2, v2 = region.u, region.v, region.u2, region.v2
	-- quadUV's.
	local batch = Core.batch
	local mcolor = batch.mixColorPacked
	vertices[1], vertices[2], vertices[3], vertices[4], vertices[5], vertices[6] = x1, y1, c1, u, v, mcolor
	vertices[7], vertices[8], vertices[9], vertices[10], vertices[11], vertices[12] = x2, y2, c2, u, v2, mcolor
	vertices[13], vertices[14], vertices[15], vertices[16], vertices[17], vertices[18] = x3, y3, c3, u2, v2, mcolor
	vertices[19], vertices[20], vertices[21], vertices[22], vertices[23], vertices[24] = x4, y4, c4, u2, v, mcolor

	batch:drawVertices(region.texture, vertices, 0, 24)
end

-- Told apart by the last argument there is, which none of them takes as null. Naming them costs less than counting a
-- vararg, and lines are made of these.
function Fill.quad(
	a: any,
	b: any,
	c: any,
	d: any,
	e: any,
	f: any,
	g: any,
	h: any,
	i: any,
	j: any,
	k: any,
	l: any,
	m: any,
	...: any
)
	if i == nil and h ~= nil then
		quad(a, b, c, d, e, f, g, h)
	elseif j == nil and i ~= nil then
		local color = Core.batch.colorPacked
		quadRegion(a, b, c, color, d, e, color, f, g, color, h, i, color)
	elseif m == nil and l ~= nil then
		quadColors(a, b, c, d, e, f, g, h, i, j, k, l)
	else
		local more = select("#", ...)
		if m ~= nil and more == 0 then
			quadRegion(a, b, c, d, e, f, g, h, i, j, k, l, m)
		elseif m ~= nil and more == 8 then
			quadUV(a, b, c, d, e, f, g, h, i, j, k, l, m, ...)
		else
			error("Fill.quad: no overload takes these arguments", 2)
		end
	end
end

function Fill.tri(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number)
	quad(x1, y1, x2, y2, x3, y3, x3, y3)
end

-- Draws an uncentered drop shadow. x and y are the shadow's bottom left.
function Fill.dropShadowRect(x: number, y: number, width: number, height: number, blur: number, opacity: number)
	Fill.dropShadow(x + width / 2, y + height / 2, width, height, blur, opacity)
end

-- Draws a centered drop shadow. blur is the shadow's size in units, opacity its opacity, x and y its center.
function Fill.dropShadow(x: number, y: number, width: number, height: number, blur: number, opacity: number)
	local edge = Color.clearFloatBits
	local center = Color.toFloatBits(0, 0, 0, f32(opacity))
	local inside, outside = blur / 2, blur

	local x1, y1 = x - max(width / 2 - inside, 0), y - max(height / 2 - inside, 0)
	local x2, y2 = x + max(width / 2 - inside, 0), y + max(height / 2 - inside, 0)
	local bx1, by1, bx2, by2 = x1 - outside, y1 - outside, x2 + outside, y2 + outside

	-- center
	quadColors(x1, y1, center, x2, y1, center, x2, y2, center, x1, y2, center)

	-- bottom
	quadColors(x1, y1, center, bx1, by1, edge, bx2, by1, edge, x2, y1, center)

	-- right
	quadColors(x2, y1, center, bx2, by1, edge, bx2, by2, edge, x2, y2, center)

	-- top
	quadColors(x1, y2, center, bx1, by2, edge, bx2, by2, edge, x2, y2, center)

	-- left
	quadColors(x1, y1, center, bx1, by1, edge, bx1, by2, edge, x1, y2, center)
end

function Fill.light(x: number, y: number, sides: number, radius: number, a: any, b: any, c: any)
	local rotation, center, edge = a, b, c
	if c == nil then
		rotation, center, edge = 0, a, b
	end
	local centerf, edgef = center:toFloatBits(), edge:toFloatBits()

	sides = Mathf.ceil(sides / 2) * 2

	local space = f32(360 / sides)

	for i = 0, sides - 1, 2 do
		local px = trnsx(f32(f32(space * i) + rotation), f32(radius))
		local py = trnsy(f32(f32(space * i) + rotation), f32(radius))
		local px2 = trnsx(f32(f32(space * (i + 1)) + rotation), f32(radius))
		local py2 = trnsy(f32(f32(space * (i + 1)) + rotation), f32(radius))
		local px3 = trnsx(f32(f32(space * (i + 2)) + rotation), f32(radius))
		local py3 = trnsy(f32(f32(space * (i + 2)) + rotation), f32(radius))
		quadColors(x, y, centerf, x + px, y + py, edgef, x + px2, y + py2, edgef, x + px3, y + py3, edgef)
	end
end

function Fill.lightInner(
	x: number,
	y: number,
	sides: number,
	innerRadius: number,
	radius: number,
	rotation: number,
	center: any,
	edge: any
)
	local centerf, edgef = center:toFloatBits(), edge:toFloatBits()

	local space = f32(360 / sides)
	local inner, outer = f32(innerRadius), f32(radius)

	for i = 0, sides - 1 do
		local a, a2 = f32(f32(space * i) + rotation), f32(f32(space * (i + 1)) + rotation)
		local px, py = trnsx(a, outer), trnsy(a, outer)
		local px2, py2 = trnsx(a2, outer), trnsy(a2, outer)
		quadColors(
			x + trnsx(a, inner),
			y + trnsy(a, inner),
			centerf,
			x + px,
			y + py,
			edgef,
			x + px2,
			y + py2,
			edgef,
			x + trnsx(a2, inner),
			y + trnsy(a2, inner),
			centerf
		)
	end
end

function Fill.polyBegin()
	polyFloats:clear()
end

function Fill.polyPoint(x: number, y: number)
	polyFloats:add(x, y)
end

function Fill.polyEnd()
	Fill.poly(polyFloats.items, polyFloats.size)
end

local function polyVertices(verts: { number }, length: number)
	if length < 2 * 3 then
		return
	end

	for i = 2, length - 5, 4 do
		quad(verts[1], verts[2], verts[i + 1], verts[i + 2], verts[i + 3], verts[i + 4], verts[i + 5], verts[i + 6])
	end
end

local function polySides(x: number, y: number, sides: number, radius: number, rotation: number)
	radius = f32(radius)
	-- for 3 and 4 sides, a single quad will suffice, so an alternative optimized implementation is used
	if sides == 3 then
		local a, b, c = f32(rotation), f32(120 + rotation), f32(240 + rotation)
		Fill.tri(
			x + trnsx(a, radius),
			y + trnsy(a, radius),
			x + trnsx(b, radius),
			y + trnsy(b, radius),
			x + trnsx(c, radius),
			y + trnsy(c, radius)
		)
	elseif sides == 4 then
		local a, b, c, d = f32(rotation), f32(90 + rotation), f32(180 + rotation), f32(270 + rotation)
		quad(
			x + trnsx(a, radius),
			y + trnsy(a, radius),
			x + trnsx(b, radius),
			y + trnsy(b, radius),
			x + trnsx(c, radius),
			y + trnsy(c, radius),
			x + trnsx(d, radius),
			y + trnsy(d, radius)
		)
	else
		local space = f32(360 / sides)

		for i = 0, sides - 2, 2 do
			local a, b, c =
				f32(f32(space * i) + rotation),
				f32(f32(space * (i + 1)) + rotation),
				f32(f32(space * (i + 2)) + rotation)
			quad(
				x,
				y,
				x + trnsx(a, radius),
				y + trnsy(a, radius),
				x + trnsx(b, radius),
				y + trnsy(b, radius),
				x + trnsx(c, radius),
				y + trnsy(c, radius)
			)
		end

		if sides % 2 == 0 then
			return
		end

		local i = sides - 1
		local a, b = f32(f32(space * i) + rotation), f32(f32(space * (i + 1)) + rotation)
		Fill.tri(x, y, x + trnsx(a, radius), y + trnsy(a, radius), x + trnsx(b, radius), y + trnsy(b, radius))
	end
end

function Fill.poly(a: any, b: number?, sides: number?, radius: number?, rotation: number?)
	if type(a) == "number" then
		polySides(a, b :: number, sides :: number, radius :: number, rotation or 0)
	elseif a.getTransformedVertices ~= nil then
		local verts = a:getTransformedVertices()
		polyVertices(verts, #verts)
	elseif b == nil then
		polyVertices(a.items, a.size)
	else
		polyVertices(a, b)
	end
end

function Fill.arc(x: number, y: number, radius: number, fraction: number, rotation: number?, sides: number?)
	local rot = if rotation == nil then 0 else rotation
	local count = Mathf.ceil(f32((if sides == nil then 50 else sides) * f32(fraction)))
	Fill.polyBegin()
	Fill.polyPoint(x, y)

	for i = 0, count do
		local a = f32(f32(f32(f32(i / count) * fraction) * 360) + rot)
		local x1 = trnsx(a, f32(radius))
		local y1 = trnsy(a, f32(radius))

		Fill.polyPoint(x + x1, y + y1)
	end
	Fill.polyPoint(x, y)

	Fill.polyEnd()
end

function Fill.circle(x: any, y: number?, radius: number?)
	if type(x) ~= "number" then
		x, y, radius = x.x, x.y, x.radius
	end
	local r = radius :: number
	-- Upstream finds it again when its texture is disposed, which is when a new atlas has loaded.
	if circleAtlas ~= Core.atlas then
		circleAtlas = Core.atlas
		circleRegion = circleAtlas:find("circle")
	end

	Draw.rect(circleRegion, x, y, r * 2, r * 2)
end

function Fill.rect(x: any, y: number?, w: number?, h: number?, rot: number?)
	if type(x) ~= "number" then
		Fill.crect(x.x, x.y, x.width, x.height)
		return
	end
	Draw.rect(Core.atlas:white(), x, y, w, h, rot)
end

function Fill.crect(x: number, y: number, w: number, h: number)
	Draw.rect(Core.atlas:white(), x + w / 2, y + h / 2, w, h)
end

function Fill.rects(x: number, y: number, w: number, h: number, skew: number)
	quad(x, y, x + w, y, x + w + skew, y + h, x + skew, y + h)
end

function Fill.square(x: number, y: number, radius: number, rotation: number?)
	Draw.rect(Core.atlas:white(), x, y, radius * 2, radius * 2, rotation)
end

return Fill
