--!strict
-- Rodustry: original file (GPL-3.0).
-- Polygon (src/core/arc/math/geom/Polygon.luau). Arc has no test of its own for it, so: every method on a set of
-- polygons, plain, transformed, cached and dirty (data/upstream/vectors/polygon.json, from
-- tools/extract/Vectors.java), replayed against the port with its private fields checked after each call, to the bit.
-- Then what the vectors can't show: the arrays and the Rect it hands out are its own, kept until it is dirty, and the
-- errors' messages.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local polygons = require("../../../../polygons")
local Polygon = require("../../../../../src/core/arc/math/geom/Polygon")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local Vec2 = require("../../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/polygon.json"))

local function floats(v: { any }): { number }
	local out = {}
	for i, bits in v do
		out[i] = calls.float(bits)
	end
	return out
end

local types: { [string]: calls.Type } = {
	G = polygons.type,
	B = {
		decode = function(v: any): any
			return Rect.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]), calls.float(v[4]))
		end,
		check = function(results: { any }, want: any): (boolean, string)
			local got = results[1]
			local values = floats(want)
			local ok = type(got) == "table"
				and getmetatable(got) == Rect
				and calls.same(got.x, values[1])
				and calls.same(got.y, values[2])
				and calls.same(got.width, values[3])
				and calls.same(got.height, values[4])
			return ok,
				`rect ({calls.show(values[1])}, {calls.show(values[2])}, {calls.show(values[3])}, {calls.show(values[4])})`
		end,
	},
	V = {
		decode = function(v: any): any
			return Vec2.new(calls.float(v[1]), calls.float(v[2]))
		end,
	},
}

-- Polygon, with each method that returns nothing returning its polygon, as Vectors.java records it.
local module = setmetatable({}, {
	__index = function(_: any, name: string): any
		local f = (Polygon :: any)[name]
		if type(f) ~= "function" then
			return f
		end
		return function(...: any): any
			local result = f(...)
			if result == nil then
				return (...)
			end
			return result
		end
	end,
})

-- What the vectors don't call, and the test that covers each instead.
local ELSEWHERE = {
	__index = "the metatable",
}

return {
	["every method gives Java's result and leaves Java's fields, bit for bit"] = function()
		local failures, covered = calls.replay(module :: any, vectors.calls, { types = types })
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Polygon do
			if not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Polygon names the vectors never call")
	end,

	["it keeps its arrays and its Rect, and its transformed vertices until it is dirty"] = function()
		local vertices = { 0, 0, 4, 0, 0, 3 }
		local p = Polygon.new(vertices)
		assert.truthy(rawequal(p:getVertices(), vertices))
		p:setPosition(1, 1)
		local world = p:getTransformedVertices()
		assert.equal(world, { 1, 1, 5, 1, 1, 4 })
		assert.truthy(rawequal(p:getTransformedVertices(), world))
		vertices[1] = 10
		assert.equal(p:getTransformedVertices(), { 1, 1, 5, 1, 1, 4 })
		p:dirty()
		assert.equal(p:getTransformedVertices(), { 11, 1, 5, 1, 1, 4 })
		assert.truthy(rawequal(p:getTransformedVertices(), world))
		assert.truthy(rawequal(p:getBoundingRectangle(), p:getBoundingRectangle()))
	end,

	["the errors"] = function()
		assert.errors(function()
			Polygon.new({ 1, 2, 3, 4, 5 })
		end, "polygons must contain at least 3 points.")
		assert.errors(function()
			Polygon.new({ 1, 2, 3, 4, 5, 6 }):setVertices({ 1, 2 })
		end, "polygons must contain at least 3 points.")
		assert.errors(function()
			Polygon.new():getBoundingRectangle()
		end, "Index 0 out of bounds for length 0")
		assert.errors(function()
			Polygon.new({ 0, 0, 4, 0, 0, 3, 1 }):getTransformedVertices()
		end, "Index 7 out of bounds for length 7")
	end,
}
