--!strict
-- Rodustry: original file (GPL-3.0).
-- The vector types tools/extract/Vectors.java's TypedCalls adds for colors: Y a Color ([r, g, b, a] in bits, or null),
-- decoded into a port Color with its fields as they were (unclamped) and checked against one to the bit, and O a
-- Color[] (a Luau array of Y). Color's, Colors' and Strings' specs share them.

local calls = require("./calls")
local Color = require("../src/core/arc/graphics/Color")

local colors = {}

-- A Color with the components the JSON gives, unclamped, as Java's fields held them.
function colors.decode(v: { any }): Color.Color
	local c = Color.new()
	c.r, c.g, c.b, c.a = calls.float(v[1]), calls.float(v[2]), calls.float(v[3]), calls.float(v[4])
	return c
end

local function show(v: { any }?): string
	if v == nil then
		return "null"
	end
	local parts = {}
	for i = 1, 4 do
		parts[i] = calls.show(calls.float(v[i]))
	end
	return `Color({table.concat(parts, ", ")})`
end

colors.types = {
	Y = {
		decode = colors.decode,
		check = function(results: { any }, want: any): (boolean, string)
			local c = results[1]
			if want == nil then
				return c == nil, "null"
			end
			local ok = type(c) == "table"
				and getmetatable(c) == Color
				and calls.same(c.r, calls.float(want[1]))
				and calls.same(c.g, calls.float(want[2]))
				and calls.same(c.b, calls.float(want[3]))
				and calls.same(c.a, calls.float(want[4]))
			return ok, show(want)
		end,
	} :: calls.Type,
	O = {
		decode = function(v: { any }): any
			local out = {}
			for i, c in v do
				out[i] = colors.decode(c)
			end
			return out
		end,
	} :: calls.Type,
}

return colors
