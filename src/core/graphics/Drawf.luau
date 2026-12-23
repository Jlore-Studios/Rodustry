--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/Drawf.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are one function each.

-- Drawing helpers the game shares: target markers, dashed lines, lasers, shadows, lights.
--
-- The translation:
--   - The overloads of one name are one function that tells them apart by their arguments, as Draw's are. Each lists
--     its forms.
--   - text() with nothing is the one that sets the text layer.
--   - Vars.renderer is nil in a game without a view, where light does nothing, as it does upstream.
local Align = require("../arc/util/Align")
local Angles = require("../arc/math/Angles")
local Blending = require("../arc/graphics/Blending")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Fill = require("../arc/graphics/g2d/Fill")
local FloatSeq = require("../arc/struct/FloatSeq")
local Fonts = require("../ui/Fonts")
local Geometry = require("../arc/math/geom/Geometry")
local Layer = require("./Layer")
local Lines = require("../arc/graphics/g2d/Lines")
local Lod = require("./Lod")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("./Pal")
local Pixmaps = require("../arc/graphics/Pixmaps")
local Scl = require("../arc/scene/ui/layout/Scl")
local Shaders = require("./Shaders")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Vec2 = require("../arc/math/geom/Vec2")

local Drawf = {}

local vecs = { Vec2.new(), Vec2.new(), Vec2.new(), Vec2.new() }
local points = FloatSeq.new()

local f32 = Num.f32
local tilesize = 8

-- The opacity of a shadow, a float.
local shadowAlpha = f32(0.4)
-- dashLineDst's segments for each tile of its length.
local dashScale = f32(1.6)

-- Vars holds the renderer, and requires modules that draw: so it is required on first use (CLAUDE.md, rule 3).
local vars: any

local function renderer(): any
	if vars == nil then
		vars = (require :: any)("../Vars")
	end
	return vars.renderer
end

local function drawText(text: string, x: number, y: number, rotation: number, color: any, scale: number, align: number)
	local font = Fonts.outline
	local ints = font:usesIntegerPositions()
	font:setUseIntegerPositions(false)
	font:getData():setScale(f32(f32(0.25 / Scl.scl(1)) * scale))
	font:setColor(color)
	font:getCache():clear()
	local layout = font:getCache():addText(text, x, y, 0, align, false)
	if rotation ~= 0 then
		local verticalFraction = if bit32.band(align, Align.bottom) ~= 0
			then 1
			elseif bit32.band(align, Align.top) ~= 0 then 0
			else 0.5
		font:getCache():setRotation(rotation, x, f32(y - f32(layout.height * verticalFraction)))
	end
	if color.a < 1 then
		font:getCache():setAlphas(color.a)
	end
	font:getCache():draw()
	font:getData():setScale(1)
	font:setColor(Color.white)
	font:setUseIntegerPositions(ints)
end

-- text(): sets Draw.z to the text layer, and returns the previous layer.
-- text(text, x, y, color, scale?, align?) and text(text, x, y, rotation, color, scale, align): draws that, and returns
-- the layer it is on.
function Drawf.text(text: string?, x: any, y: any, a: any, b: any, c: any, d: any): number
	if text ~= nil then
		if type(a) == "number" then
			drawText(text, x, y, a, b, c, d)
		else
			drawText(text, x, y, 0, a, b or 1, c or Align.center)
		end
		return Draw.z()
	end
	local z = Draw.z()
	if renderer().pixelate then
		Draw.z(Layer.endPixeled)
	end
	return z
end

-- Bleeds a mod pixmap if linear filtering is enabled.
function Drawf.checkBleed(pixmap: any)
	if Core.settings:getBool("linear", true) then
		Pixmaps.bleed(pixmap)
	end
end

function Drawf.underwater(run: () -> ())
	renderer().blocks.floor:drawUnderwater(run)
end

local function point(x: number, y: number, baseX: number, baseY: number, rotation: number)
	-- TODO test exact and non-exact
	Tmp.v1:set(x, y):rotateRadExact(rotation * Mathf.degRad)
	points:add(Tmp.v1.x + baseX, Tmp.v1.y + baseY)
end

-- TODO offset unused
function Drawf.flame(
	x: number,
	y: number,
	divisions: number,
	rotation: number,
	length: number,
	width: number,
	pan: number
)
	local len1 = length * pan
	local len2 = length * (1 - pan)
	points:clear()
	-- left side; half arc beginning at 90 degrees and ending at 270
	for i = 0, divisions - 1 do
		local rot = 90 + 180 * i / divisions
		Tmp.v1:trnsExact(rot, width)
		point((Tmp.v1.x + width) / width * len1, Tmp.v1.y, x, y, rotation)
	end
	-- right side; half arc beginning at -90 (270) and ending at 90
	for i = 0, divisions - 1 do
		local rot = -90 + 180 * i / divisions
		Tmp.v1:trnsExact(rot, width)
		point(len1 + Tmp.v1.x / width * len2, Tmp.v1.y, x, y, rotation)
	end
	Fill.poly(points)
end

function Drawf.flameFront(x: number, y: number, divisions: number, rotation: number, length: number, width: number)
	-- TODO I don't know why this is necessary yet. Does FIll.poly screw up with triangles?
	divisions = Mathf.roundInt(divisions, 2) + 1
	points:clear()
	-- right side; half arc beginning at -90 (270) and ending at 90
	for i = 0, divisions do
		local rot = -90 + 180 * i / divisions
		Tmp.v1:trnsExact(rot, width)
		point(Tmp.v1.x / width * length, Tmp.v1.y, x, y, rotation)
	end
	Fill.poly(points)
end

function Drawf.buildBeam(x: number, y: number, tx: number, ty: number, radius: number)
	local ang = Angles.angle(x, y, tx, ty)
	vecs[1]:set(tx - radius, ty - radius)
	vecs[2]:set(tx + radius, ty - radius)
	vecs[3]:set(tx - radius, ty + radius)
	vecs[4]:set(tx + radius, ty + radius)
	-- Arrays.sort: a stable sort, the farthest angle from the beam's first.
	for i = 2, 4 do
		local v = vecs[i]
		local dist = Angles.angleDist(Angles.angle(x, y, v.x, v.y), ang)
		local j = i - 1
		while j >= 1 and Angles.angleDist(Angles.angle(x, y, vecs[j].x, vecs[j].y), ang) < dist do
			vecs[j + 1] = vecs[j]
			j -= 1
		end
		vecs[j + 1] = v
	end
	local close = Geometry.findClosest(x, y, vecs)
	local x1, y1 = vecs[1].x, vecs[1].y
	local x2, y2 = close.x, close.y
	local x3, y3 = vecs[2].x, vecs[2].y
	if renderer().animateShields then
		if close ~= vecs[1] and close ~= vecs[2] then
			Fill.tri(x, y, x1, y1, x2, y2)
			Fill.tri(x, y, x3, y3, x2, y2)
		else
			Fill.tri(x, y, x1, y1, x3, y3)
		end
	else
		Lines.line(x, y, x1, y1)
		Lines.line(x, y, x3, y3)
	end
end

-- additive(region, color, x, y, rotation?, layer?),
-- additive(region, color, alpha, x, y, rotation, layer),
-- additive(region, color, alpha, x, y, width, height, layer) and
-- additive(region, color, alpha, x, y, rotation, layer, originX, originY).
function Drawf.additive(
	region: any,
	color: any,
	a: number,
	b: number,
	c: number?,
	d: number?,
	e: number?,
	f: number?,
	g: number?
)
	local alpha, x, y, rotation, layer = 1, a, b, c or 0, d or Layer.blockAdditive
	if e ~= nil then
		alpha, x, y, rotation, layer = a, b, c :: number, d :: number, e
	end
	if g == nil and f ~= nil then
		layer = f
	end
	local pz = Draw.z()
	Draw.z(layer)
	Draw.color(color, alpha * color.a)
	Draw.blend(Blending.additive)
	if g ~= nil then
		local originX, originY = f :: number, g
		local scl = region:scl()
		local w = region.width * scl * Draw.xscl
		local h = region.height * scl * Draw.yscl
		Draw.rect(region, x, y, w, h, w / 2 + originX * scl * Draw.xscl, h / 2 + originY * scl * Draw.yscl, rotation)
	elseif f ~= nil then
		Draw.rect(region, x, y, d :: number, e :: number, 0)
	else
		Draw.rect(region, x, y, rotation)
	end
	Draw.blend()
	Draw.color()
	Draw.z(pz)
end

function Drawf.limitLine(start: any, dest: any, len1: number, len2: number, color: any?)
	if start:within(dest, f32(len1 + len2)) then
		return
	end
	Tmp.v1:set(dest):sub(start):setLength(len1)
	Tmp.v2:set(Tmp.v1):scl(-1):setLength(len2)
	Drawf.line(
		if color == nil then Pal.accent else color,
		start:getX() + Tmp.v1.x,
		start:getY() + Tmp.v1.y,
		dest:getX() + Tmp.v2.x,
		dest:getY() + Tmp.v2.y
	)
end

-- How many dashes and gaps a line has: a float, rounded at each step as Java's is, since the cast shows the last place.
local function dashes(x: number, y: number, x2: number, y2: number): number
	x, y, x2, y2 = f32(x), f32(y), f32(x2), f32(y2)
	return Num.toInt(Num.max(math.abs(f32(x - x2)), math.abs(f32(y - y2))) / tilesize * 2)
end

function Drawf.dashLineDst(color: any, x: number, y: number, x2: number, y2: number)
	Drawf.dashLine(color, x, y, x2, y2, Num.toInt(f32(Mathf.dst(x, y, x2, y2) / tilesize * dashScale)))
end

function Drawf.dashLine(color: any, x: number, y: number, x2: number, y2: number, segments: number?)
	local count = segments or dashes(x, y, x2, y2)
	Lines.stroke(3)
	Draw.color(Pal.gray, color.a)
	Lines.dashLine(x, y, x2, y2, count)
	Lines.stroke(1, color)
	Lines.dashLine(x, y, x2, y2, count)
	Draw.reset()
end

function Drawf.line(color: any, x: number, y: number, x2: number, y2: number)
	Lines.stroke(3)
	Draw.color(Pal.gray, color.a)
	Lines.line(x, y, x2, y2)
	Lines.stroke(1, color)
	Lines.line(x, y, x2, y2)
	Draw.reset()
end

function Drawf.dashLineBasic(x: number, y: number, x2: number, y2: number)
	Lines.dashLine(x, y, x2, y2, dashes(x, y, x2, y2))
end

function Drawf.dashSquare(color: any, x: number, y: number, size: number)
	Drawf.dashRect(color, f32(x - size / 2), f32(y - size / 2), size, size)
end

-- dashRect(color, rect) and dashRect(color, x, y, width, height).
function Drawf.dashRect(color: any, a: any, b: number?, c: number?, d: number?)
	local x: number, y: number, width: number, height: number = a, b :: any, c :: any, d :: any
	if b == nil then
		x, y, width, height = a.x, a.y, a.width, a.height
	end
	Drawf.dashLine(color, x, y, x + width, y)
	Drawf.dashLine(color, x + width, y, x + width, y + height)
	Drawf.dashLine(color, x + width, y + height, x, y + height)
	Drawf.dashLine(color, x, y + height, x, y)
end

function Drawf.dashSquareBasic(x: number, y: number, size: number)
	Drawf.dashRectBasic(f32(x - size / 2), f32(y - size / 2), size, size)
end

function Drawf.dashRectBasic(x: number, y: number, width: number, height: number)
	Drawf.dashLineBasic(x, y, x + width, y)
	Drawf.dashLineBasic(x + width, y, x + width, y + height)
	Drawf.dashLineBasic(x + width, y + height, x, y + height)
	Drawf.dashLineBasic(x, y + height, x, y)
end

-- target(x, y, rad, color) and target(x, y, rad, alpha, color).
function Drawf.target(x: number, y: number, rad: number, a: any, b: any?)
	local alpha: number, color = 1, a
	if b ~= nil then
		alpha, color = a, b
	end
	Lines.stroke(3)
	Draw.color(Pal.gray, alpha)
	Lines.poly(x, y, 4, rad, Time.time * 1.5)
	Lines.spikes(x, y, 3 / 7 * rad, 6 / 7 * rad, 4, Time.time * 1.5)
	Lines.stroke(1)
	Draw.color(color, alpha)
	Lines.poly(x, y, 4, rad, Time.time * 1.5)
	Lines.spikes(x, y, 3 / 7 * rad, 6 / 7 * rad, 4, Time.time * 1.5)
	Draw.reset()
end

-- light(x, y, radius, color, opacity), light(pos, radius, color, opacity),
-- light(x, y, region, color, opacity), light(x, y, region, rotation, color, opacity),
-- light(x, y, x2, y2) and light(x, y, x2, y2, stroke, tint, alpha).
function Drawf.light(a: any, b: number, c: any, d: any?, e: any?, f: any?, g: number?)
	local r = renderer()
	if r == nil then
		return
	end
	if type(a) == "table" then
		r.lights:add(a:getX(), a:getY(), b, c, d)
	elseif g ~= nil then
		r.lights:line(a, b, c, d, e, f, g)
	elseif type(c) ~= "number" then
		if f ~= nil then
			r.lights:add(a, b, c, d, e, f)
		else
			r.lights:add(a, b, c, 0, d, e)
		end
	elseif e == nil then
		r.lights:line(a, b, c, d, 30, Color.orange, 0.3)
	else
		r.lights:add(a, b, c, d, e)
	end
end

-- selected(tile, color), for a building or a tile, and selected(x, y, block, color).
function Drawf.selected(a: any, b: any, c: any?, d: any?)
	if type(a) == "table" then
		local tile = if a.tile ~= nil then a.tile else a
		Drawf.selected(tile.x, tile.y, tile:block(), b)
		return
	end
	local x, y, block, color = a, b, c, d
	Draw.color(color)
	for i = 0, 3 do
		local p = Geometry.d8edge(i)
		local offset = -math.max(block.size - 1, 0) / 2 * tilesize
		Draw.rect(
			"block-select",
			x * tilesize + block.offset + offset * p.x,
			y * tilesize + block.offset + offset * p.y,
			i * 90
		)
	end
	Draw.reset()
end

function Drawf.squareShadow(x: number, y: number, rad: number, alpha: number)
	Draw.color(0, 0, 0, shadowAlpha * alpha)
	Draw.rect("square-shadow", x, y, rad * Draw.xscl, rad * Draw.yscl)
	Draw.color()
end

-- shadow(x, y, rad, alpha?), shadow(region, x, y, rotation?) and shadow(region, x, y, width, height, rotation).
function Drawf.shadow(a: any, b: number, c: number, d: number?, e: number?, f: number?)
	if type(a) == "number" then
		local x, y, rad, alpha = a, b, c, d or 1
		Draw.color(0, 0, 0, shadowAlpha * alpha)
		Draw.rect("circle-shadow", x, y, rad * Draw.xscl, rad * Draw.yscl)
	else
		Draw.color(Pal.shadow)
		Draw.rect(a, b, c, d, e, f)
	end
	Draw.color()
end

function Drawf.liquid(region: any, x: number, y: number, alpha: number, color: any, rotation: number?)
	if alpha < 1 / 255 then
		return
	end
	Draw.color(color, alpha * color.a)
	Draw.rect(region, x, y, rotation)
	Draw.color()
end

function Drawf.dashCircle(x: number, y: number, rad: number, color: any)
	Lines.stroke(3, Pal.gray)
	Lines.dashCircle(x, y, rad)
	Lines.stroke(1, color)
	Lines.dashCircle(x, y, rad)
	Draw.reset()
end

function Drawf.circles(x: number, y: number, rad: number, color: any?)
	Lines.stroke(3, Pal.gray)
	Lines.circle(x, y, rad)
	Lines.stroke(1, if color == nil then Pal.accent else color)
	Lines.circle(x, y, rad)
	Draw.reset()
end

function Drawf.select(x: number, y: number, radius: number, color: any)
	Lines.stroke(3, Pal.gray)
	Lines.square(x, y, radius + 1)
	Lines.stroke(1, color)
	Lines.square(x, y, radius)
	Draw.reset()
end

-- square(x, y, radius, rotation?, color?, bgColor?, scaling?) and square(x, y, radius, color).
function Drawf.square(x: number, y: number, radius: number, a: any?, b: any?, bgColor: any?, scaling: number?)
	local rotation: number, color: any = 45, Pal.accent
	if type(a) == "number" then
		rotation = a
		if b ~= nil then
			color = b
		end
	elseif a ~= nil then
		color = a
	end
	local background = if bgColor == nil then Pal.gray:write(Tmp.c3):aFloat(color.a) else bgColor
	local scl = scaling or 1
	Lines.stroke(3 * scl, background)
	Lines.square(x, y, radius + 1 * scl, rotation)
	Lines.stroke(1 * scl, color)
	Lines.square(x, y, radius + 1 * scl, rotation)
	Draw.reset()
end

function Drawf.cross(x: number, y: number, radius: number, color: any)
	Lines.stroke(3, Pal.gray:write(Tmp.c3):aFloat(color.a))
	Lines.lineAngleCenter(x, y, 45, radius + 1)
	Lines.lineAngleCenter(x, y, 135, radius + 1)
	Lines.stroke(1, color)
	Lines.lineAngleCenter(x, y, 45, radius + 1)
	Lines.lineAngleCenter(x, y, 135, radius + 1)
	Draw.reset()
end

function Drawf.poly(x: number, y: number, sides: number, radius: number, rotation: number, color: any)
	Lines.stroke(3, Pal.gray)
	Lines.poly(x, y, sides, radius + 1, rotation)
	Lines.stroke(1, color)
	Lines.poly(x, y, sides, radius + 1, rotation)
	Draw.reset()
end

function Drawf.fillPoly(
	x: number,
	y: number,
	sides: number,
	radius: number,
	rotation: number,
	color: any,
	bgColor: any?,
	scl: number?
)
	Draw.color(if bgColor == nil then Pal.gray else bgColor, color.a)
	Fill.poly(x, y, sides, radius + 2 * (scl or 1), rotation)
	Draw.color(color)
	Fill.poly(x, y, sides, radius, rotation)
	Draw.reset()
end

function Drawf.arrow(x: number, y: number, x2: number, y2: number, length: number, radius: number, color: any?)
	local angle = Angles.angle(x, y, x2, y2)
	local space = 2
	Tmp.v1:set(x2, y2):sub(x, y):limit(length)
	local vx = Tmp.v1.x + x
	local vy = Tmp.v1.y + y
	Draw.color(Pal.gray)
	Fill.poly(vx, vy, 3, radius + space, angle)
	Draw.color(if color == nil then Pal.accent else color)
	Fill.poly(vx, vy, 3, radius, angle)
	Draw.color()
end

-- laser(line, edge, x, y, x2, y2, scale?), with one region for both ends, and
-- laser(line, start, end, x, y, x2, y2, scale?, light?, useLod?). Light and useLod are true by default.
function Drawf.laser(
	line: any,
	start: any,
	a: any,
	b: number,
	c: number,
	d: number,
	e: number?,
	f: number?,
	lightArg: boolean?,
	useLodArg: boolean?
)
	local edge, x, y, x2, y2, scale = a, b, c, d, e :: number, f or 1
	if type(a) == "number" then
		edge, x, y, x2, y2, scale = start, a, b, c, d, e or 1
	end
	local light = lightArg ~= false
	local useLod = useLodArg ~= false
	local scl = 8 * scale * Draw.sclField
	local rot = Mathf.angle(x2 - x, y2 - y)
	local vx = Mathf.cosDeg(rot) * scl
	local vy = Mathf.sinDeg(rot) * scl
	local lod = if useLod then (if start.width * scale * start:scl() < 10 then Lod.alpha1 else Lod.alpha2) else 1
	local alpha = Draw.getColorAlpha()
	if alpha >= 1 / 255 then
		if lod > 0.0001 then
			Draw.alpha(lod * alpha)
			Draw.rect(start, x, y, start.width * scale * start:scl(), start.height * scale * start:scl(), rot + 180)
			Draw.rect(edge, x2, y2, edge.width * scale * edge:scl(), edge.height * scale * edge:scl(), rot)
			Draw.alpha(alpha)
		end
		Lines.stroke(12 * scale)
		Lines.line(line, x + vx, y + vy, x2 - vx, y2 - vy, false)
		Lines.stroke(1)
	end
	if light then
		Drawf.light(x, y, x2, y2)
	end
end

function Drawf.tri(x: number, y: number, width: number, length: number, rotation: number)
	local fx = Angles.trnsx(rotation, length)
	local fy = Angles.trnsy(rotation, length)
	local rx = Angles.trnsx(rotation - 90, width / 2)
	local ry = Angles.trnsy(rotation - 90, width / 2)
	Fill.tri(x + rx, y + ry, x + fx, y + fy, x - rx, y - ry)
end

local function buildShader(region: any, color: any, progress: number, alpha: number, timeOffset: number)
	local shader = Shaders.build
	shader.region = region
	shader.progress = progress
	shader.color:set(color)
	shader.color.a = Num.f32(alpha)
	shader.time = -timeOffset / 20
	Draw.shader(shader)
end

-- Draws something being made, as far as its progress, in the build shader's outline:
-- construct(x, y, region, color?, rotation, progress, alpha, time), or with a scanning line over it,
-- construct(building, content, rotation, progress, alpha, time) and
-- construct(building, region, color?, rotation, progress, alpha, time, size?). color is Pal.accent when left out.
function Drawf.construct(a: any, b: any, c: any, d: any, ...: any)
	if type(a) == "number" then
		if type(d) == "number" then
			Drawf.construct(a, b, c, Pal.accent, d, ...)
			return
		end
		local rotation, progress, alpha, timeOffset = ...
		buildShader(c, d, progress, alpha, timeOffset)
		Draw.rect(c, a, b, rotation)
		Draw.shader()

		Draw.reset()
		return
	end
	if type(c) == "number" then
		Drawf.construct(a, b.fullIcon or b, Pal.accent, c, d, ...)
		return
	end
	local progress, alpha, timeOffset, given = ...
	local size = given or a.block.size * tilesize - 4
	buildShader(b, c, progress, alpha, timeOffset)
	Draw.rect(b, a.x, a.y, d)
	Draw.shader()

	Draw.color(Pal.accent)
	Draw.alpha(alpha)

	Lines.lineAngleCenter(a.x + Mathf.sin(timeOffset, 20, size / 2), a.y, 90, size)

	Draw.reset()
end

-- Draws a sprite that should be light-wise correct, when rotated. Provided sprite must be symmetrical in shape.
function Drawf.spinSprite(region: any, x: number, y: number, rotation: number)
	local a = Draw.getColorAlpha()
	local r = Mathf.mod(rotation, 90)
	Draw.rect(region, x, y, r)
	Draw.alpha(f32(r / 90) * a)
	Draw.rect(region, x, y, r - 90)
	Draw.alpha(a)
end

return Drawf
