--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Bresenham2 (src/core/arc/math/geom/Bresenham2.luau). Arc has no test of its own for it, so: the lines Java
-- drew (data/upstream/vectors/bresenham2.json, from tools/extract/Vectors.java), replayed against the port, each point
-- the same, in the same order. Then an instance's reuse of its list and points.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Bresenham2 = require("../../../../../src/core/arc/math/geom/Bresenham2")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")
local Pools = require("../../../../../src/core/arc/util/pooling/Pools")
local Seq = require("../../../../../src/core/arc/struct/Seq")

local vectors = json.decode(fs.readFile("data/upstream/vectors/bresenham2.json"))

-- A Seq of Point2 as x and y in turn, as Vectors.java's flat() writes it.
local function flat(points: Seq.Seq): { number }
	local out = {}
	for i = 0, points.size - 1 do
		local p = points:get(i)
		table.insert(out, p.x)
		table.insert(out, p.y)
	end
	return out
end

local bres = Bresenham2.new()

local module = {
	lineConsumer = function(x0: number, y0: number, x1: number, y1: number): { number }
		local got = {}
		Bresenham2.line(x0, y0, x1, y1, function(x: number, y: number)
			table.insert(got, x)
			table.insert(got, y)
		end)
		return got
	end,
	line = function(x0: number, y0: number, x1: number, y1: number): { number }
		return flat(bres:line(x0, y0, x1, y1))
	end,
	linePoints = function(start: any, end_: any): { number }
		return flat(bres:line(start, end_))
	end,
	lineOnto = function(x0: number, y0: number, x1: number, y1: number): { number }
		return flat(bres:line(x0, y0, x1, y1, Pools.get(Point2, Point2.new), Seq.with(Point2.new(7, 7))))
	end,
	lineNoDiagonal = function(x0: number, y0: number, x1: number, y1: number): { number }
		return flat(bres:lineNoDiagonal(x0, y0, x1, y1, Pools.get(Point2, Point2.new), Seq.new()))
	end,
}

local types: { [string]: calls.Type } = {
	Q = {
		decode = function(v: any): any
			return Point2.new(v[1], v[2])
		end,
	},
}

return {
	["every line is Java's"] = function()
		local failures, covered = calls.replay(module, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))
		for name in module do
			assert.truthy(covered[name], `{name} is never called`)
		end
	end,

	["an instance reuses its list, and its points through the pool"] = function()
		local b = Bresenham2.new()
		local first = b:line(0, 0, 3, 0)
		local points = {}
		for i = 0, first.size - 1 do
			points[i + 1] = first:get(i)
		end
		local second = b:line(0, 0, 0, -3)
		assert.truthy(first == second, "the same Seq")
		assert.equal(second.size, 4)
		-- The pool hands back the freed points last in, first out.
		for i = 0, 3 do
			assert.truthy(second:get(i) == points[4 - i], `point {i} is reused`)
		end
		assert.equal(second:get(3).y, -3)
	end,
}
