--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/Trail.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step where the points are kept.

-- A fading trail behind something that moves: a list of points, each with a width, drawn as a strip of quads.
--
-- width() and size() are methods alone: the last width is lastW, and the points are in points. update(x, y) and
-- update(x, y, width) are one method.
local Angles = require("../arc/math/Angles")
local Draw = require("../arc/graphics/g2d/Draw")
local Fill = require("../arc/graphics/g2d/Fill")
local FloatSeq = require("../arc/struct/FloatSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")

local f32, idiv = Num.f32, Num.idiv

local Trail = {}
Trail.__index = Trail

export type Trail = typeof(setmetatable(
	{} :: {
		length: number,
		points: any,
		lastX: number,
		lastY: number,
		lastAngle: number,
		counter: number,
		lastW: number,
	},
	Trail
))

function Trail.new(length: number): Trail
	return setmetatable({
		length = length,
		points = FloatSeq.new(length * 3),
		lastX = -1,
		lastY = -1,
		lastAngle = -1,
		counter = 0,
		lastW = 0,
	}, Trail)
end

function Trail.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == Trail
end

function Trail.copy(self: Trail): Trail
	local out = Trail.new(self.length)
	out.points:addAll(self.points)
	out.lastX = self.lastX
	out.lastY = self.lastY
	out.lastAngle = self.lastAngle
	return out
end

function Trail.width(self: Trail): number
	return self.lastW
end

function Trail.clear(self: Trail)
	self.points:clear()
end

function Trail.size(self: Trail): number
	return idiv(self.points.size, 3)
end

function Trail.drawCap(self: Trail, color: any, width: number)
	local points = self.points
	if points.size > 0 then
		Draw.color(color)
		local items = points.items
		local i = points.size - 3
		local x1, y1, w1 = items[i + 1], items[i + 2], items[i + 3]
		local w = w1 * width / idiv(points.size, 3) * i / 3 * 2
		if w1 <= f32(0.001) then
			return
		end
		Draw.rect("hcircle", x1, y1, w, w, -Mathf.radDeg * self.lastAngle + 180)
		Draw.reset()
	end
end

function Trail.draw(self: Trail, color: any, width: number)
	Draw.color(color)
	local points = self.points
	local items = points.items
	local lastAngle = self.lastAngle
	local size = width / idiv(points.size, 3)

	for i = 0, points.size - 1, 3 do
		local x1, y1, w1 = items[i + 1], items[i + 2], items[i + 3]
		local x2: number, y2: number, w2: number

		-- last position is always lastX/Y/W
		if i < points.size - 3 then
			x2 = items[i + 4]
			y2 = items[i + 5]
			w2 = items[i + 6]

			if i == 0 and points.size >= (self.length - 1) * 3 then
				x1 = Mathf.lerp(x1, x2, self.counter)
				y1 = Mathf.lerp(y1, y2, self.counter)
				w1 = Mathf.lerp(w1, w2, self.counter)
			end
		else
			x2 = self.lastX
			y2 = self.lastY
			w2 = self.lastW
		end

		local z2 = -Angles.angleRad(x1, y1, x2, y2)
		-- end of the trail (i = 0) has the same angle as the next.
		local z1 = if i == 0 then z2 else lastAngle
		if w1 <= f32(0.001) or w2 <= f32(0.001) then
			continue
		end

		local cx = Mathf.sin(z1) * i / 3 * size * w1
		local cy = Mathf.cos(z1) * i / 3 * size * w1
		local nx = Mathf.sin(z2) * (i / 3 + 1) * size * w2
		local ny = Mathf.cos(z2) * (i / 3 + 1) * size * w2

		Fill.quad(x1 - cx, y1 - cy, x1 + cx, y1 + cy, x2 + nx, y2 + ny, x2 - nx, y2 - ny)

		lastAngle = z2
	end

	Draw.reset()
end

-- (int)(counter += Time.delta), which counter then loses.
local function count(self: Trail): number
	self.counter = f32(self.counter + Time.delta)
	local whole = Num.toInt(self.counter)
	self.counter = f32(self.counter - whole)
	return whole
end

-- Removes the last point from the trail at intervals.
function Trail.shorten(self: Trail)
	local n = count(self)

	if n > 0 and self.points.size > 0 then
		self.points:removeRange(0, math.min(n * 3 - 1, self.points.size - 1))
	end
end

-- Adds a new point to the trail at intervals. Without a width, it is 1.
function Trail.update(self: Trail, x: number, y: number, widthArg: number?)
	local width = widthArg or 1
	local points = self.points
	local n = count(self)

	if n > 0 then
		local toRemove = points.size + (n - 1 - self.length) * 3
		if toRemove > 0 and points.size > 0 then
			points:removeRange(0, math.min(toRemove - 1, points.size - 1))
		end

		-- if lastX is -1, this trail has never updated, so only add one point - there is nothing to interpolate with
		if n == 1 or self.lastX == -1 then
			points:add(x, y, width)
		else
			for i = 0, n - 1 do
				local f = f32((i + 1) / n)
				points:add(Mathf.lerp(self.lastX, x, f), Mathf.lerp(self.lastY, y, f), Mathf.lerp(self.lastW, width, f))
			end
		end
	end

	-- update last position regardless, so it joins at the origin
	self.lastAngle = -Angles.angleRad(x, y, self.lastX, self.lastY)
	self.lastX = x
	self.lastY = y
	self.lastW = width
end

return Trail
