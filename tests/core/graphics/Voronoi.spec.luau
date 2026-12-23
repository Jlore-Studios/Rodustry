--!strict
-- Rodustry: original file (GPL-3.0).
-- Voronoi (src/core/graphics/Voronoi.luau) against Java's by voronoi.json (tools/extract/VectorsRenderers.java): the
-- borders between points in all kinds of places, bit for bit.
local assert = require("../../assert")
local json = require("../../../tools/json")
local Num = require("../../../src/core/java/Num")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Voronoi = require("../../../src/core/graphics/Voronoi")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/voronoi.json"))

return {
	["the borders between points are Java's, in Java's order"] = function()
		local most = 0
		for number, case in vectors do
			local points = {}
			for i = 1, #case.points, 2 do
				table.insert(points, Vec2.new(f32(case.points[i]), f32(case.points[i + 1])))
			end
			local box = case.box
			local edges = Voronoi.generate(points, f32(box[1]), f32(box[2]), f32(box[3]), f32(box[4]))
			assert.equal(edges.size, #case.edges // 6, `case {number}`)
			for i = 0, edges.size - 1 do
				local e = edges:get(i)
				local got = { e.x1, e.y1, e.x2, e.y2, e.site1, e.site2 }
				for k = 1, 6 do
					local want = case.edges[i * 6 + k]
					if type(want) == "string" then
						want = tonumber((want:gsub("NaN", "nan"):gsub("Infinity", "inf")))
					end
					want = f32(want)
					if got[k] ~= want and not (got[k] ~= got[k] and want ~= want) then
						error(`case {number}, edge {i}, value {k}: got {got[k]}, Java {want}`)
					end
				end
			end
			most = math.max(most, edges.size)
		end
		assert.equal(#vectors, 90)
		assert.equal(most > 100, true, "a large one is among them")
	end,
}
