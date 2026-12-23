--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/InverseKinematics.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two solve methods are one.

-- Where a leg's joint goes, given its two segments' lengths and where it ends.
--
-- solve(float, float, Vec2, boolean, Vec2) and solve(float, float, Vec2, Vec2, Vec2) are one solve, whose fourth
-- argument is the side or the attractor.
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32

local InverseKinematics = {}

local mat1 = { Vec2.new(), Vec2.new() }
local mat2 = { Vec2.new(), Vec2.new() }
local temp, temp2, at1 = Vec2.new(), Vec2.new(), Vec2.new()

-- inputs:
-- lengthA: first line segment length
-- lengthB: second line segment length
-- target: the endpoint you want to reach
-- side: which of the (usually 2) solutions, by the side of the line to the endpoint; or the attractor, a Vec2 in the
-- direction you want the result to be closer to
--
-- output:
-- result: a point in-between (0, 0) and target such that (0, 0).dst(result) == lengthA and result.dst(target) ==
-- lengthB - or in basic terms, the position of a joint between (0, 0) and target where the two lengths of segments are
-- lengthA and lengthB
-- Returns whether IK succeeded (this can fail if target is too far, for example).
function InverseKinematics.solve(lengthA: number, lengthB: number, target: any, side: any, result: any): boolean
	local attractor = side
	if type(side) == "boolean" then
		attractor = at1:set(target)
			:rotate(if side then 1 else -1)
			:setLength(f32(lengthA + lengthB))
			:add(f32(target.x / 2), f32(target.y / 2))
	end
	local axis = mat2[1]:set(target):nor()
	mat2[2]:set(attractor):sub(temp2:set(axis):scl(attractor:dot(axis))):nor()
	mat1[1]:set(mat2[1].x, mat2[2].x)
	mat1[2]:set(mat2[1].y, mat2[2].y)
	result:set(mat2[1]:dot(target), mat2[2]:dot(target))
	local len = result:len()
	local ratio = f32(f32(f32(lengthA * lengthA) - f32(lengthB * lengthB)) / len)
	local dist = Num.max(0, Num.min(lengthA, f32(f32(len + ratio) / 2)))
	local src = temp:set(dist, Mathf.sqrt(f32(f32(lengthA * lengthA) - f32(dist * dist))))
	result:set(mat1[1]:dot(src), mat1[2]:dot(src))

	return dist > 0 and dist < lengthA
end

return InverseKinematics
