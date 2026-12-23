--!strict
-- Rodustry: original file (GPL-3.0).
-- InverseKinematics (src/core/graphics/InverseKinematics.luau) against upstream's, by inversekinematics.json
-- (tools/extract/VectorsView.java): both ways to choose a side, and ends out of reach.
local assert = require("../../assert")
local drawn = require("../../drawn")
local InverseKinematics = require("../../../src/core/graphics/InverseKinematics")
local json = require("../../../tools/json")
local Num = require("../../../src/core/java/Num")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local f32 = Num.f32

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/inversekinematics.json"))

local function vec(v: { number }): Vec2.Vec2
	return Vec2.new(f32(v[1]), f32(v[2]))
end

return {
	["solves as Java's does"] = function()
		for i, case in vectors do
			local side: any = if type(case.side) == "table" then vec(case.side) else case.side
			local result = Vec2.new()
			local solved = InverseKinematics.solve(f32(case.a), f32(case.b), vec(case["end"]), side, result)
			assert.equal(solved, case.solved, `case {i}`)
			assert.truthy(
				drawn.near(result.x, case.result[1]) and drawn.near(result.y, case.result[2]),
				`case {i}: {result.x}, {result.y}, Java {case.result[1]}, {case.result[2]}`
			)
		end
	end,
}
