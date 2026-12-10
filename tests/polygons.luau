--!strict
-- Rodustry: original file (GPL-3.0).
-- The G vector type, a Polygon as tools/extract/Vectors.java's polygonJson() writes it: its private fields, decoded
-- into a port Polygon and checked against one, to the bit. Polygon's spec and Intersector's share it.

local calls = require("./calls")
local Polygon = require("../src/core/arc/math/geom/Polygon")

local polygons = {}

local FLOATS = { "x", "y", "originX", "originY", "rotation", "scaleX", "scaleY" }

local function floats(v: { any }): { number }
	local out = {}
	for i, bits in v do
		out[i] = calls.float(bits)
	end
	return out
end

-- Whether got is the array of floats want gives, to the bit.
local function sameArray(got: any, want: { any }): boolean
	if type(got) ~= "table" or #got ~= #want then
		return false
	end
	for i, bits in want do
		if not calls.same(got[i], calls.float(bits)) then
			return false
		end
	end
	return true
end

polygons.type = {
	decode = function(v: any): any
		local p = Polygon.new() :: any
		p.localVertices = floats(v["local"])
		p.worldVertices = if v.world == nil then nil else floats(v.world)
		for _, name in FLOATS do
			p[name] = calls.float(v[name])
		end
		p.dirtyField = v.dirty
		return p
	end,
	check = function(results: { any }, want: any): (boolean, string)
		local p = results[1]
		local ok = type(p) == "table" and getmetatable(p) == Polygon
		ok = ok and sameArray(p.localVertices, want["local"]) and p.dirtyField == want.dirty
		if want.world == nil then
			ok = ok and p.worldVertices == nil
		else
			ok = ok and sameArray(p.worldVertices, want.world)
		end
		local shown = {}
		for _, name in FLOATS do
			local value = calls.float(want[name])
			ok = ok and calls.same(p[name], value)
			table.insert(shown, `{name} {calls.show(value)}`)
		end
		return ok, `polygon ({table.concat(shown, ", ")}, dirty {want.dirty})`
	end,
} :: calls.Type

return polygons
