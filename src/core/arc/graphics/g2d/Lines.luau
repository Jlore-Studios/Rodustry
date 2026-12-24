--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/Lines.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads dispatch on arguments; floats aren't rounded, but in curve.

-- Lines and outlines, drawn as quads of the atlas' white pixel. Statics, as upstream's are.
--
-- The translation:
--   - lineAngle(x, y, angle, length, boolean cap) keeps its name, and lineAngle(x, y, angle, length, float offset) is it
--     too: the fifth argument's type tells them apart.
--   - line's overloads are one method: (x, y, x2, y2) with an optional cap, (x, y, Color, x2, y2, Color), and after a
--     region (x, y, x2, y2, cap) and (x, y, color, x2, y2, color, cap), whose colors are Colors or packed floats.
--   - poly's are one: (x, y, sides, radius) with an optional angle, or a start and an end angle, and (Vec2[], offsetx,
--     offsety, scl), whose Vec2[] is a Luau array.
--   - ellipse(x, y, rad, width, height, rot) and ellipse(int sides, x, y, width, height, rot) differ only by types, so
--     the second is ellipseInt.
--   - polyline takes a FloatSeq and wrap, or a float[] (a Luau array), its length, wrap and flatEnd.
--   - stroke(thick) and stroke(thick, color) are one, beside the private field stroke.
--   - A whole circle's sides are kept by how many there are (ring): each hit and each blast draws one in every frame.
--   - The joins of polyline go through Vec2, which rounds as Java does, and so do angles, since the last bit can pick
--     another entry of the sine table. The rest is doubles (Draw's header says why).
local Color = require("../Color")
local Core = require("../../Core")
local Draw = require("./Draw")
local Fill = require("./Fill")
local FloatSeq = require("../../struct/FloatSeq")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Vec2 = require("../../math/geom/Vec2")

local f32 = Num.f32
local abs, sqrt = math.abs, math.sqrt

local Lines = {}

Lines.useLegacyLine = false

local stroke = 1
local vector, u, v = Vec2.new(), Vec2.new(), Vec2.new()
local floats = FloatSeq.new(20)
local floatBuilder = FloatSeq.new(20)
local building = false
local circlePrecision = f32(0.4)

-- Of a polygon that isn't turned, by its sides: each one's cosine and sine where it starts, and those where it ends.
local MOST_SIDES = 100
local rings: { [number]: { number } } = {}

-- Set the vertices used for drawing a line circle.
function Lines.setCirclePrecision(amount: number)
	circlePrecision = amount
end

function Lines.circleVertices(rad: number): number
	return 11 + Num.toInt(f32(f32(rad) * circlePrecision))
end

-- Java's line(TextureRegion, x, y, float color1, x2, y2, float color2, cap), which every other line ends in.
local function lineRegion(
	region: any,
	x: number,
	y: number,
	color1: number,
	x2: number,
	y2: number,
	color2: number,
	cap: boolean
)
	if Lines.useLegacyLine then
		local length = Mathf.dst(f32(x), f32(y), f32(x2), f32(y2)) + (if not cap then 0 else stroke)
		local angle = Mathf.atan2(f32(x2 - x), f32(y2 - y)) * Mathf.radDeg

		if cap then
			Draw.rect(region, x - stroke / 2 + length / 2, y, length, stroke, stroke / 2, stroke / 2, angle)
		else
			Draw.rect(region, x + length / 2, y, length, stroke, 0, stroke / 2, angle)
		end
		return
	end

	local hstroke = stroke / 2
	local len = sqrt((x2 - x) * (x2 - x) + (y2 - y) * (y2 - y))
	local diffx, diffy = (x2 - x) / len * hstroke, (y2 - y) / len * hstroke

	if cap then
		Fill.quad(
			region,
			x - diffx - diffy,
			y - diffy + diffx,
			color1,
			x - diffx + diffy,
			y - diffy - diffx,
			color1,
			x2 + diffx + diffy,
			y2 + diffy - diffx,
			color2,
			x2 + diffx - diffy,
			y2 + diffy + diffx,
			color2
		)
	else
		-- As upstream's: without a cap, both ends are the color that is set.
		Fill.quad(region, x - diffy, y + diffx, x + diffy, y - diffx, x2 + diffy, y2 - diffx, x2 - diffy, y2 + diffx)
	end
end

local function packed(color: any): number
	return if type(color) == "number" then color else color:toFloatBits()
end

function Lines.line(a: any, b: any, c: any, d: any, e: any, f: any, g: any, h: any)
	if type(a) == "number" then
		if type(c) == "number" then
			-- (x, y, x2, y2) and (x, y, x2, y2, cap).
			local color = Core.batch.colorPacked
			lineRegion(Core.atlas:white(), a, b, color, c, d, color, e ~= false)
		else
			-- (x, y, Color, x2, y2, Color).
			lineRegion(Core.atlas:white(), a, b, c:toFloatBits(), d, e, (f :: any):toFloatBits(), true)
		end
	elseif g == nil then
		-- (region, x, y, x2, y2, cap).
		local color = Core.batch.colorPacked
		lineRegion(a, b, c, color, d, e, color, f)
	else
		-- (region, x, y, color1, x2, y2, color2, cap).
		lineRegion(a, b, c, packed(d), e, f, packed(g), h)
	end
end

local line = Lines.line

function Lines.lineAngle(x: number, y: number, angle: number, length: number, a: any)
	if type(a) == "number" then
		-- a is the offset.
		vector:trns(f32(angle), 1)

		line(x + vector.x * a, y + vector.y * a, x + vector.x * (length + a), y + vector.y * (length + a))
		return
	end
	vector:trns(f32(angle), f32(length))

	line(x, y, x + vector.x, y + vector.y, a)
end

function Lines.lineAngleCenter(x: number, y: number, angle: number, length: number, cap: boolean?)
	vector:trns(f32(angle), f32(length))

	line(x - vector.x / 2, y - vector.y / 2, x + vector.x / 2, y + vector.y / 2, cap)
end

function Lines.linePoint(x: any, y: number?)
	if y == nil then
		x, y = x:getX(), x:getY()
	end
	if not building then
		error("IllegalStateException: Not building", 2)
	end
	floatBuilder:add(x, y)
end

function Lines.beginLine()
	if building then
		error("IllegalStateException: Already building", 2)
	end
	floatBuilder:clear()
	building = true
end

function Lines.endLine(wrap: boolean?, flatEnd: boolean?)
	if not building then
		error("IllegalStateException: Not building", 2)
	end
	Lines.polyline(floatBuilder.items, floatBuilder.size, wrap == true, flatEnd)
	building = false
end

local AB, BC = Vec2.new(), Vec2.new()
local A, B, C, E, D, vec1 = Vec2.new(), Vec2.new(), Vec2.new(), Vec2.new(), Vec2.new(), Vec2.new()
local D0, E0, q1, q2, q3, q4 = Vec2.new(), Vec2.new(), Vec2.new(), Vec2.new(), Vec2.new(), Vec2.new()
local D2, E2, D02, E02 = Vec2.new(), Vec2.new(), Vec2.new(), Vec2.new()
local miterLimit = 4

local function pushQuad()
	Fill.quad(q1.x, q1.y, q2.x, q2.y, q3.x, q3.y, q4.x, q4.y)
end

local function pushBevelFill(p1: Vec2.Vec2, p2: Vec2.Vec2, apex: Vec2.Vec2)
	Fill.quad(p1.x, p1.y, apex.x, apex.y, apex.x, apex.y, p2.x, p2.y)
end

local function prepareFlatEndpoint(
	pathPointX: number,
	pathPointY: number,
	endPointX: number,
	endPointY: number,
	outD: Vec2.Vec2,
	outE: Vec2.Vec2,
	halfLineWidth: number
)
	v:set(endPointX, endPointY):sub(pathPointX, pathPointY):setLength(halfLineWidth)
	outD:set(v.y, -v.x):add(endPointX, endPointY)
	outE:set(-v.y, v.x):add(endPointX, endPointY)
end

local function angleRad(a: Vec2.Vec2, reference: Vec2.Vec2): number
	return f32(
		math.atan2(
			f32(f32(reference.x * a.y) - f32(reference.y * a.x)),
			f32(f32(a.x * reference.x) + f32(a.y * reference.y))
		)
	)
end

local function prepareStraightJoin(b: Vec2.Vec2, outD: Vec2.Vec2, outE: Vec2.Vec2, halfLineWidth: number)
	AB:setLength(halfLineWidth)
	outD:set(-AB.y, AB.x):add(b)
	outE:set(AB.y, -AB.x):add(b)
end

local function preparePointyJoin(
	a: Vec2.Vec2,
	b: Vec2.Vec2,
	c: Vec2.Vec2,
	outD: Vec2.Vec2,
	outE: Vec2.Vec2,
	outD2: Vec2.Vec2,
	outE2: Vec2.Vec2,
	halfLineWidth: number,
	flatEnd: boolean
)
	AB:set(b):sub(a)
	BC:set(c):sub(b)
	local angle = angleRad(AB, BC)

	if Mathf.equal(angle, 0) or Mathf.equal(angle, Mathf.PI2) then
		prepareStraightJoin(b, outD, outE, halfLineWidth)
		outD2:set(outD)
		outE2:set(outE)
		return
	end

	local bendsLeft = angle < 0
	local sin = f32(math.sin(angle))

	if not flatEnd and f32(1 / abs(sin)) <= miterLimit then
		local len = f32(halfLineWidth / sin)
		AB:setLength(len)
		BC:setLength(len)

		local insidePoint = if bendsLeft then outD else outE
		local outsidePoint = if bendsLeft then outE else outD
		insidePoint:set(b):sub(AB):add(BC)
		outsidePoint:set(b):add(AB):sub(BC)

		outD2:set(outD)
		outE2:set(outE)
	else
		AB:setLength(halfLineWidth)
		outD:set(-AB.y, AB.x):add(b)
		outE:set(AB.y, -AB.x):add(b)

		BC:setLength(halfLineWidth)
		outD2:set(-BC.y, BC.x):add(b)
		outE2:set(BC.y, -BC.x):add(b)

		local outsideAB = if bendsLeft then outE else outD
		local outsideBC = if bendsLeft then outE2 else outD2
		pushBevelFill(outsideAB, outsideBC, b)
	end
end

-- Implementation taken from https://github.com/earlygrey/shapedrawer/blob/master/drawer/src/space/earlygrey/shapedrawer/ShapeDrawer.java
function Lines.polyline(a: any, b: any, c: any, d: any)
	local points: { number }, length: number, wrap: boolean, flatEnd: boolean
	if type(b) == "boolean" then
		-- polyline(FloatSeq, wrap).
		points, length, wrap, flatEnd = a.items, a.size, b, false
	else
		points, length, wrap, flatEnd = a, b, c, d == true
	end
	if length < 4 then
		return
	end

	local halfWidth = f32(0.5 * stroke)

	-- Java's points[i] is points[i + 1].
	for i = 2, length - 3, 2 do
		A:set(points[i - 1], points[i])
		B:set(points[i + 1], points[i + 2])
		C:set(points[i + 3], points[i + 4])

		preparePointyJoin(A, B, C, D, E, D2, E2, halfWidth, flatEnd)

		-- D2/E2 are the points to be reused as the start of the NEXT quad (may differ from D/E if beveled)
		local x3, y3 = D2.x, D2.y
		local x4, y4 = E2.x, E2.y

		q3:set(D)
		q4:set(E)

		if i == 2 then
			if not wrap then
				prepareFlatEndpoint(points[3], points[4], points[1], points[2], D, E, halfWidth)
				q1:set(E)
				q2:set(D)
			else
				vec1:set(points[length - 1], points[length])
				preparePointyJoin(vec1, A, B, D0, E0, D02, E02, halfWidth, flatEnd)

				q1:set(E02)
				q2:set(D02)
			end
		end

		pushQuad()
		q1:set(x4, y4)
		q2:set(x3, y3)
	end

	if not wrap then
		-- draw last link on path
		prepareFlatEndpoint(B.x, B.y, C.x, C.y, D, E, halfWidth)
		q3:set(E)
		q4:set(D)
		pushQuad()
	else
		-- draw last link on path
		A:set(points[1], points[2])
		preparePointyJoin(B, C, A, D, E, D2, E2, halfWidth, flatEnd)
		q3:set(D)
		q4:set(E)
		pushQuad()

		-- draw connection back to first vertex
		q1:set(D2)
		q2:set(E2)
		q3:set(E0)
		q4:set(D0)
		pushQuad()
	end
end

function Lines.dashLine(x1: number, y1: number, x2: number, y2: number, divisions: number)
	local dx, dy = x2 - x1, y2 - y1

	for i = 0, divisions - 1, 2 do
		line(
			x1 + (i / divisions) * dx,
			y1 + (i / divisions) * dy,
			x1 + ((i + 1) / divisions) * dx,
			y1 + ((i + 1) / divisions) * dy
		)
	end
end

function Lines.circle(x: number, y: number, rad: number)
	Lines.poly(x, y, Lines.circleVertices(rad), rad)
end

function Lines.ellipse(x: number, y: number, rad: number, width: number, height: number, rot: number)
	Lines.ellipseInt(Lines.circleVertices(rad), x, y, width * rad, height * rad, rot)

	Lines.beginLine()
	local sides = Lines.circleVertices(rad)
	local space = f32(360 / sides)
	for i = 0, sides - 1 do
		local a = f32(space * i)
		u:trns(f32(rot), f32(rad * width * Mathf.cosDeg(a)), f32(rad * height * Mathf.sinDeg(a)))
		Lines.linePoint(x + u.x, y + u.y)
	end
	Lines.endLine(true)
end

-- Java's ellipse(int sides, ...).
function Lines.ellipseInt(sides: number, x: number, y: number, width: number, height: number, rot: number)
	Lines.beginLine()
	local space = f32(360 / sides)
	for i = 0, sides - 1 do
		local a = f32(space * i)
		u:trns(f32(rot), f32(width * Mathf.cosDeg(a)), f32(height * Mathf.sinDeg(a)))
		Lines.linePoint(x + u.x, y + u.y)
	end
	Lines.endLine(true)
end

function Lines.dashCircle(x: number, y: number, radius: number)
	local scaleFactor = f32(0.6)
	local sides = 10 + Num.toInt(f32(f32(radius) * scaleFactor))
	if sides % 2 == 1 then
		sides += 1
	end

	vector:set(0, 0)

	for i = 0, sides - 1, 2 do
		vector:set(f32(radius), 0):rotate(f32(f32(f32(360 / sides) * i) + 90))
		local x1 = vector.x
		local y1 = vector.y

		vector:set(f32(radius), 0):rotate(f32(f32(f32(360 / sides) * (i + 1)) + 90))

		line(x1 + x, y1 + y, vector.x + x, vector.y + y)
	end
end

function Lines.spikes(x: number, y: number, radius: number, length: number, spikes: number, rot: number?)
	local r = if rot == nil then 0 else rot
	vector:set(0, 1)
	local step = f32(360 / spikes)

	for i = 0, spikes - 1 do
		vector:trns(f32(f32(i * step) + r), f32(radius))
		local x1, y1 = vector.x, vector.y
		vector:setLength(f32(radius + length))

		line(x + x1, y + y1, x + vector.x, y + vector.y)
	end
end

function Lines.quad(x1: number, y1: number, x2: number, y2: number, x3: number, y3: number, x4: number, y4: number)
	floatBuilder:clear()

	floatBuilder:add(x1, y1, x2, y2)
	floatBuilder:add(x3, y3, x4, y4)

	Lines.polyline(floatBuilder, true)
end

local function ring(sides: number): { number }
	local turns = {}
	local space = f32(360 / sides)
	for i = 0, sides - 1 do
		local a1 = f32(space * i)
		local a2 = f32(a1 + space)
		local at = i * 4
		turns[at + 1], turns[at + 2] = Mathf.cosDeg(a1), Mathf.sinDeg(a1)
		turns[at + 3], turns[at + 4] = Mathf.cosDeg(a2), Mathf.sinDeg(a2)
	end
	rings[sides] = turns
	return turns
end

function Lines.poly(a: any, y: number, sides: number, radius: number, startAngle: number?, endAngle: number?)
	if type(a) ~= "number" then
		-- poly(Vec2[], offsetx, offsety, scl).
		local offsetx, offsety, scl = y, sides, radius
		for i, current in a do
			local after = if i == #a then a[1] else a[i + 1]
			line(current.x * scl + offsetx, current.y * scl + offsety, after.x * scl + offsetx, after.y * scl + offsety)
		end
		return
	end
	local x: number = a
	local first = if startAngle == nil then 0 else f32(startAngle)
	local last = if endAngle == nil then f32(first + 360) else f32(endAngle)
	local space = f32(f32(last - first) / sides)
	local hstep = stroke / 2 / Mathf.cosDeg(f32(space / 2))
	local r1, r2 = radius - hstep, radius + hstep

	if first == 0 and last == 360 and sides <= MOST_SIDES then
		local turns = rings[sides] or ring(sides)
		for at = 1, #turns, 4 do
			local cos, sin, cos2, sin2 = turns[at], turns[at + 1], turns[at + 2], turns[at + 3]
			Fill.quad(
				x + r1 * cos,
				y + r1 * sin,
				x + r1 * cos2,
				y + r1 * sin2,
				x + r2 * cos2,
				y + r2 * sin2,
				x + r2 * cos,
				y + r2 * sin
			)
		end
		return
	end

	local a2: number, cos2: number, sin2: number = math.huge, 0, 0
	for i = 0, sides - 1 do
		local a1 = f32(f32(space * i) + first)
		-- A side starts at the angle the one before it ended at, but for a float's rounding.
		local cos, sin = cos2, sin2
		if a1 ~= a2 then
			cos, sin = Mathf.cosDeg(a1), Mathf.sinDeg(a1)
		end
		a2 = f32(a1 + space)
		cos2, sin2 = Mathf.cosDeg(a2), Mathf.sinDeg(a2)
		Fill.quad(
			x + r1 * cos,
			y + r1 * sin,
			x + r1 * cos2,
			y + r1 * sin2,
			x + r2 * cos2,
			y + r2 * sin2,
			x + r2 * cos,
			y + r2 * sin
		)
	end
end

function Lines.curve(
	x1: number,
	y1: number,
	cx1: number,
	cy1: number,
	cx2: number,
	cy2: number,
	x2: number,
	y2: number,
	segments: number
)
	-- Algorithm shamelessly stolen from shaperenderer class. Each sum is rounded, as the floats of a long curve drift.
	local subdiv_step = f32(1 / segments)
	local subdiv_step2 = f32(subdiv_step * subdiv_step)
	local subdiv_step3 = f32(subdiv_step2 * subdiv_step)

	local pre1 = f32(3 * subdiv_step)
	local pre2 = f32(3 * subdiv_step2)
	local pre4 = f32(6 * subdiv_step2)
	local pre5 = f32(6 * subdiv_step3)

	local tmp1x = f32(f32(x1 - f32(cx1 * 2)) + cx2)
	local tmp1y = f32(f32(y1 - f32(cy1 * 2)) + cy2)

	local tmp2x = f32(f32(f32(f32(cx1 - cx2) * 3) - x1) + x2)
	local tmp2y = f32(f32(f32(f32(cy1 - cy2) * 3) - y1) + y2)

	local fx = x1
	local fy = y1

	local dfx = f32(f32(f32(f32(cx1 - x1) * pre1) + f32(tmp1x * pre2)) + f32(tmp2x * subdiv_step3))
	local dfy = f32(f32(f32(f32(cy1 - y1) * pre1) + f32(tmp1y * pre2)) + f32(tmp2y * subdiv_step3))

	local ddfx = f32(f32(tmp1x * pre4) + f32(tmp2x * pre5))
	local ddfy = f32(f32(tmp1y * pre4) + f32(tmp2y * pre5))

	local dddfx = f32(tmp2x * pre5)
	local dddfy = f32(tmp2y * pre5)

	Lines.beginLine()

	while segments > 0 do
		segments -= 1
		Lines.linePoint(fx, fy)

		fx = f32(fx + dfx)
		fy = f32(fy + dfy)
		dfx = f32(dfx + ddfx)
		dfy = f32(dfy + ddfy)
		ddfx = f32(ddfx + dddfx)
		ddfy = f32(ddfy + dddfy)
	end

	Lines.linePoint(x2, y2)

	Lines.endLine()
end

function Lines.arc(x: number, y: number, radius: number, fraction: number, rotation: number?, sides: number?)
	local rot = if rotation == nil then 0 else rotation
	local count = Mathf.ceil(f32((if sides == nil then 50 else sides) * f32(fraction)))
	floats:clear()

	for i = 0, count do
		vector:trns(f32(f32(f32(f32(i / count) * fraction) * 360) + rot), f32(radius))
		local x1 = vector.x
		local y1 = vector.y

		floats:add(x1 + x, y1 + y)
	end

	Lines.polyline(floats, false)
end

function Lines.square(x: number, y: number, rad: number, rot: number?)
	if rot == nil then
		Lines.rect(x - rad, y - rad, rad * 2, rad * 2)
	else
		Lines.poly(x, y, 4, rad, rot - 45)
	end
end

-- rect(Rect), or rect(x, y, width, height) with an optional space, or a space for x and one for y.
function Lines.rect(a: any, y: number?, width: number?, height: number?, xspace: number?, yspace: number?)
	if type(a) ~= "number" then
		a, y, width, height = a.x, a.y, a.width, a.height
	end
	local xs = if xspace == nil then 0 else xspace
	local ys = if yspace == nil then xs else yspace
	local x0, y0 = a - xs, (y :: number) - ys
	local w, h = (width :: number) + xs * 2, (height :: number) + ys * 2

	Fill.crect(x0, y0, w, stroke)
	Fill.crect(x0, y0 + h, w, -stroke)

	Fill.crect(x0 + w, y0, -stroke, h)
	Fill.crect(x0, y0, stroke, h)
end

function Lines.stroke(thick: number, color: Color.Color?)
	stroke = thick
	if color ~= nil then
		Draw.color(color)
	end
end

function Lines.getStroke(): number
	return stroke
end

return Lines
