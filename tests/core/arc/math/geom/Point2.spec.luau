--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Point2 (src/core/arc/math/geom/Point2.luau). Arc has no test of its own for it, so: the calls Arc's Point2
-- answered (data/upstream/vectors/point2.json, from tools/extract/Vectors.java), replayed against the port, each
-- result the same int, float bits, boolean or point. Their ints reach both ends of the int range, so add, sub and
-- the distances wrap, and of the short range, so pack truncates. Then the constructors and what the calls don't reach.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/point2.json"))

-- What the calls don't cover: the constructor and the metamethods, tested below.
local ELSEWHERE = { new = true, __index = true, __tostring = true }

local function isInt(x: any, want: number): boolean
	return x == want and (x ~= 0 or 1 / x > 0)
end

local types: { [string]: calls.Type } = {
	Q = {
		decode = function(v: any): any
			return Point2.new(v[1], v[2])
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local p = results[1]
			local ok = type(p) == "table" and getmetatable(p) == Point2 and isInt(p.x, want[1]) and isInt(p.y, want[2])
			return ok, `({want[1]}, {want[2]})`
		end,
	},
}

return {
	["every method gives Java's result"] = function()
		local failures, covered = calls.replay(Point2, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name in Point2 do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Point2 names the vectors never call")
	end,

	["new, its copies, and the fields beside the statics x and y"] = function()
		local origin = Point2.new()
		assert.truthy(origin.x == 0 and origin.y == 0)
		local p = Point2.new(3, -4)
		local q = Point2.new(p)
		assert.truthy(q.x == 3 and q.y == -4 and not rawequal(p, q))
		assert.truthy(p:equals(q) and not p:equals(nil) and not p:equals({ x = 3, y = -4 }), "only another Point2")
		assert.equal(tostring(p), "(3, -4)")
		assert.truthy(Point2.x(Point2.pack(3, -4)) == 3 and Point2.y(Point2.pack(3, -4)) == -4 and p.x == 3)
		assert.equal(p:dst(0, 0), 5)
		assert.truthy(Point2.equals(1, 2, 1, 2) and not Point2.equals(1, 2, 1, 3) and not Point2.equals(1, 2, 0, 2))
	end,
}
