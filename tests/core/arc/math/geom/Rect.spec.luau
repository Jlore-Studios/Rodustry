--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Rect (src/core/arc/math/geom/Rect.luau), past the two cases Arc's RectangleTest and Shape2DTest check: the
-- calls Arc's Rect answered (data/upstream/vectors/rect.json, from tools/extract/Vectors.java), replayed against the
-- port, each result the same float bits, int, boolean, string, rectangle or vector. Their rectangles have awkward
-- floats (-0, the float limits, infinity, NaN) and edges that meet exactly, for every < and <=. Then fromString on
-- each rectangle's toString and on malformed strings, and what the calls don't reach.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Circle = require("../../../../../src/core/arc/math/geom/Circle")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/rect.json"))

-- What the calls don't cover: the constructor, the temporaries and the metamethods, tested below. fromString has its
-- own list.
local ELSEWHERE = { new = true, tmp = true, tmp2 = true, __index = true, __tostring = true, fromString = true }

local float, same, show = calls.float, calls.same, calls.show

local function vec(v: any): any
	return Vec2.new(float(v[1]), float(v[2]))
end

-- Whether r is a Rect whose values are the bits in want, and want shown.
local function isRect(r: any, want: { number }): (boolean, string)
	local ok = type(r) == "table" and getmetatable(r) == Rect
	local shown = {}
	for i, key in { "x", "y", "width", "height" } do
		local value = float(want[i])
		shown[i] = show(value)
		ok = ok and same(r[key], value)
	end
	return ok, `[{table.concat(shown, ", ")}]`
end

local types: { [string]: calls.Type } = {
	B = {
		decode = function(v: any): any
			return Rect.new(float(v[1]), float(v[2]), float(v[3]), float(v[4]))
		end,
		check = function(results: { any }, want: any): (boolean, string)
			return isRect(results[1], want)
		end,
	},
	C = {
		decode = function(v: any): any
			return Circle.new(float(v[1]), float(v[2]), float(v[3]))
		end,
	},
	V = {
		decode = vec,
		check = function(results: { any }, want: any): (boolean, string)
			local v = results[1]
			local x, y = float(want[1]), float(want[2])
			local ok = type(v) == "table" and getmetatable(v) == Vec2 and same(v.x, x) and same(v.y, y)
			return ok, `({show(x)}, {show(y)})`
		end,
	},
	W = {
		decode = function(v: any): any
			local list = {}
			for i, p in v do
				list[i] = vec(p)
			end
			return list
		end,
	},
}

return {
	["every method gives Java's result"] = function()
		local failures, covered = calls.replay(Rect, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name in Rect do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Rect names the vectors never call")
	end,

	["fromString reads what Java reads and errors where Java throws"] = function()
		local failures = {}
		for _, case in vectors.fromString do
			local v = case["in"] :: string
			local r = Rect.new(9, 9, 9, 9)
			local ok, result = pcall(r.fromString, r, v)
			if case.out == nil then
				if ok then
					table.insert(failures, `{v}: read {result}, Java threw`)
				elseif not string.find(tostring(result), `Malformed Rectangle: {v}`, 1, true) then
					table.insert(failures, `{v}: errored {result}`)
				end
			else
				local matches, want = isRect(if ok then result else nil, case.out)
				if not matches or not rawequal(result, r) then
					table.insert(failures, `{v}: gave {if ok then tostring(result) else result}, Java {want}`)
				end
			end
		end
		assert.none(failures, "fromString")
		assert.truthy(#vectors.fromString > 50)
	end,

	["new, the temporaries, and what returns itself"] = function()
		local zero = Rect.new()
		assert.truthy(zero.x == 0 and zero.y == 0 and zero.width == 0 and zero.height == 0)
		local r = Rect.new(1, 2, 3, 4)
		local copy = Rect.new(r)
		assert.truthy(copy:equals(r) and not rawequal(copy, r), "new(rect) copies")
		assert.equal(tostring(r), "[1.0,2.0,3.0,4.0]")
		assert.truthy(getmetatable(Rect.tmp) == Rect and getmetatable(Rect.tmp2) == Rect)
		assert.truthy(not rawequal(Rect.tmp, Rect.tmp2) and Rect.tmp:equals(zero))
		for _, call in
			{
				function(q: any)
					return q:set(5, 6, 7, 8)
				end,
				function(q: any)
					return q:set(r)
				end,
				function(q: any)
					return q:setCentered(0, 0, 2)
				end,
				function(q: any)
					return q:merge({ Vec2.new(9, 9) })
				end,
				function(q: any)
					return q:grow(1)
				end,
				function(q: any)
					return q:normalize()
				end,
				function(q: any)
					return q:fitInside(r)
				end,
				function(q: any)
					return q:setCenter(Vec2.new(1, 1))
				end,
			}
		do
			local q = Rect.new(r)
			assert.truthy(rawequal(call(q), q), "returns the rectangle itself")
		end
		local out = Vec2.new()
		assert.truthy(
			rawequal(r:getCenter(out), out) and rawequal(r:getSize(out), out),
			"returns the vector it was given"
		)
	end,

	["equals takes only another Rect"] = function()
		local r = Rect.new(1, 2, 3, 4)
		assert.truthy(r:equals(r))
		assert.truthy(not r:equals(nil), "nil")
		assert.truthy(not r:equals({ x = 1, y = 2, width = 3, height = 4 }), "a table with a Rect's fields")
		assert.truthy(not r:equals(Circle.new(1, 2, 3)), "a Circle")
		assert.truthy(not Rect.new(0, 0, 0, 0):equals(Rect.new(-0.0, 0, 0, 0)), "-0 by its bits")
		assert.truthy(Rect.new(0 / 0, 0, 0, 0):equals(Rect.new(0 / 0, 0, 0, 0)), "the same NaN")
	end,

	["merge with an empty array keeps the rectangle"] = function()
		local r = Rect.new(-1, -2, 3, 4)
		r:merge({})
		assert.truthy(r:equals(Rect.new(-1, -2, 3, 4)))
	end,
}
