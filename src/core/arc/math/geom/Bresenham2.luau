--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Bresenham2.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: the static and instance line overloads are one function.

-- Returns a list of points at integer coordinates for a line on a 2D grid, using the Bresenham algorithm.
--
-- Instances of this class own the returned array of points and the points themselves to avoid garbage struct as much
-- as possible. Calling any of the methods will result in the reuse of the previously returned array and vectors.
-- @author badlogic
--
-- The translation: Java's static line(startX, startY, endX, endY, consumer) and its instance line(start, end),
-- line(startX, startY, endX, endY) and line(startX, startY, endX, endY, pool, output) share a name. Here they are one
-- function, Bresenham2.line, which takes the static form when its first argument is a number and an instance's
-- otherwise (bres:line(...)), and tells those apart by their arguments.
local Num = require("../../../java/Num")
local Point2 = require("./Point2")
local Pool = require("../../util/pooling/Pool")
local Pools = require("../../util/pooling/Pools")
local Seq = require("../../struct/Seq")

local int32 = Num.int32

local Bresenham2 = {}
Bresenham2.__index = Bresenham2

type Fields = {
	points: Seq.Seq,
	pool: Pool.Pool,
}
export type Bresenham2 = typeof(setmetatable({} :: Fields, Bresenham2))

-- Java's Math.abs of an int, which leaves MIN_VALUE as it is.
local function absInt(x: number): number
	return if x < 0 then int32(-x) else x
end

function Bresenham2.new(): Bresenham2
	return setmetatable({
		points = Seq.new(),
		pool = Pools.get(Point2, Point2.new),
	}, Bresenham2)
end

-- Iterates through a list of Point2 instances along the given line, at integer coordinates.
local function lineConsumer(
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	consumer: (number, number) -> ()
)
	local dx = absInt(int32(endX - startX))
	local dy = absInt(int32(endY - startY))

	local sx = if startX < endX then 1 else -1
	local sy = if startY < endY then 1 else -1

	local err = int32(dx - dy)
	local e2
	while true do
		consumer(startX, startY)
		if startX == endX and startY == endY then
			break
		end

		e2 = int32(2 * err)
		if e2 > -dy then
			err = int32(err - dy)
			startX = int32(startX + sx)
		end

		if e2 < dx then
			err = int32(err + dx)
			startY = int32(startY + sy)
		end
	end
end

-- Returns a list of Point2 instances along the given line, at integer coordinates, from pool into output.
local function lineInto(
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	pool: Pool.Pool,
	output: Seq.Seq
): Seq.Seq
	local w = int32(endX - startX)
	local h = int32(endY - startY)
	local dx1, dy1, dx2, dy2 = 0, 0, 0, 0
	if w < 0 then
		dx1 = -1
		dx2 = -1
	elseif w > 0 then
		dx1 = 1
		dx2 = 1
	end
	if h < 0 then
		dy1 = -1
	elseif h > 0 then
		dy1 = 1
	end
	local longest = absInt(w)
	local shortest = absInt(h)
	if longest <= shortest then
		longest = absInt(h)
		shortest = absInt(w)
		if h < 0 then
			dy2 = -1
		elseif h > 0 then
			dy2 = 1
		end
		dx2 = 0
	end
	local numerator = bit32.arshift(longest, 1)
	local i = 0
	while i <= longest do
		local point = pool:obtain()
		point:set(startX, startY)
		output:add(point)
		numerator = int32(numerator + shortest)
		if numerator > longest then
			numerator = int32(numerator - longest)
			startX = int32(startX + dx1)
			startY = int32(startY + dy1)
		else
			startX = int32(startX + dx2)
			startY = int32(startY + dy2)
		end
		i = int32(i + 1)
	end
	return output
end

-- Bresenham2.line(startX, startY, endX, endY, consumer): calls consumer with each point along the line, at integer
-- coordinates. bres:line(start, end_) and bres:line(startX, startY, endX, endY): a list of Point2 instances along the
-- given line, at integer coordinates, which the next call reuses. bres:line(startX, startY, endX, endY, pool, output):
-- the points come from pool and are added to output.
function Bresenham2.line(a: any, b: any, c: any?, d: any?, e: any?, f: any?, g: any?): any
	if type(a) == "number" then
		lineConsumer(a, b, c :: number, d :: number, e :: (number, number) -> ())
		return nil
	end
	local self = a :: Bresenham2
	if type(b) == "table" then
		return self:line(b.x, b.y, (c :: any).x, (c :: any).y)
	elseif f ~= nil then
		return lineInto(b, c :: number, d :: number, e :: number, f, g :: Seq.Seq)
	end
	self.pool:freeAll(self.points)
	self.points:clear()
	return lineInto(b, c :: number, d :: number, e :: number, self.pool, self.points)
end

-- Returns a list of Point2 instances along the given line at integer coordinates, with no diagonals.
function Bresenham2.lineNoDiagonal(
	_self: Bresenham2,
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	pool: Pool.Pool,
	output: Seq.Seq
): Seq.Seq
	local xDist = absInt(int32(endX - startX))
	local yDist = int32(-absInt(int32(endY - startY)))
	local xStep = if startX < endX then 1 else -1
	local yStep = if startY < endY then 1 else -1
	local error_ = int32(xDist + yDist)

	output:add(pool:obtain():set(startX, startY))

	while startX ~= endX or startY ~= endY do
		if int32(int32(2 * error_) - yDist) > int32(xDist - int32(2 * error_)) then
			error_ = int32(error_ + yDist)
			startX = int32(startX + xStep)
		else
			error_ = int32(error_ + xDist)
			startY = int32(startY + yStep)
		end

		output:add(pool:obtain():set(startX, startY))
	end
	return output
end

return Bresenham2
