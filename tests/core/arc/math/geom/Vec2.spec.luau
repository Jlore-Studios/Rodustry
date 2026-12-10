--!strict
-- Rodustry: original file (GPL-3.0).
-- Vec2 (src/core/arc/math/geom/Vec2.luau), Position's default methods and Mathf.arrive against what Arc answered
-- (data/upstream/vectors/vec2.json, from tools/extract/Vectors.java): every method, with Vec2s, other Positions and
-- numbers, to the bit.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local Position = require("../../../../../src/core/arc/math/geom/Position")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Time = require("../../../../../src/core/arc/util/Time")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/vec2.json"))

-- A Position that isn't a Vec2, as Java's anonymous Positions in the vectors are, and as tiles and entities will be:
-- read only through getX and getY.
local Point = {}
Point.__index = Point
function Point.getX(self: any): number
	return self.px
end
function Point.getY(self: any): number
	return self.py
end
Point.dst = Position.dst
Point.dst2 = Position.dst2
Point.within = Position.within
Point.angleTo = Position.angleTo

local function point(x: number, y: number): any
	return setmetatable({ px = x, py = y }, Point)
end

local types: { [string]: calls.Type } = {
	V = {
		decode = function(v: any): any
			return Vec2.new(calls.float(v[1]), calls.float(v[2]))
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local v = results[1]
			local x, y = calls.float(want[1]), calls.float(want[2])
			local ok = type(v) == "table" and getmetatable(v) == Vec2 and calls.same(v.x, x) and calls.same(v.y, y)
			return ok, `({calls.show(x)}, {calls.show(y)})`
		end,
	},
	P = {
		decode = function(v: any): any
			return point(calls.float(v[1]), calls.float(v[2]))
		end,
	},
	M = {
		decode = function(v: any): any
			local val = {}
			for i, bits in v do
				val[i] = calls.float(bits)
			end
			return { val = val }
		end,
	},
	R = {
		decode = function(seed: any): any
			return Rand.new(seed)
		end,
	},
}

local hooks = {
	["@time"] = function(delta: number, now: number)
		Time.delta = delta
		Time.time = now
	end,
	["@seed"] = function(seed: number)
		Mathf.rand:setSeed(seed)
	end,
}

-- What the vectors don't call, and the test that covers each instead.
local ELSEWHERE = {
	new = "every V the vectors pass is made by it",
	X = "the constants test below",
	Y = "the constants test below",
	ZERO = "the constants test below",
	interpolate = "the Interp test below",
	__index = "the metatable",
	__tostring = "the constants test below",
}

return {
	["every method gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(Vec2, vectors.calls, { types = types, hooks = hooks })
		Time.delta = 1
		Time.time = 0
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Vec2 do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Vec2 names the vectors never call")
	end,

	["Position's default methods give Java's results"] = function()
		local failures = calls.replay(Position, vectors.position, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))
	end,

	["Mathf.arrive gives Java's results"] = function()
		local failures = calls.replay(Mathf, vectors.mathf, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))
	end,

	["a Vec3, which has no getX, is read by its fields"] = function()
		local vec3 = { x = 1.5, y = -2, z = 9 }
		local v = Vec2.new(10, 10)
		assert.equal({ v:set(vec3).x, v.y }, { 1.5, -2 })
		v:set(4, 4):sub(vec3)
		assert.equal({ v.x, v.y }, { 2.5, 6 })
	end,

	["interpolate lerps by what the Interp makes of alpha"] = function()
		local square = {
			apply = function(_: any, a: number): number
				return a * a
			end,
		}
		local v = Vec2.new(0, 0):interpolate(Vec2.new(8, -4), 0.5, square)
		assert.equal({ v.x, v.y }, { 2, -1 })
	end,

	["the constants and tostring"] = function()
		assert.equal({ Vec2.X.x, Vec2.X.y, Vec2.Y.x, Vec2.Y.y, Vec2.ZERO.x, Vec2.ZERO.y }, { 1, 0, 0, 1, 0, 0 })
		assert.equal(tostring(Vec2.new(1, 0.5)), "(1.0,0.5)")
	end,
}
