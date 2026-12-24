--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/InverseKinematics.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two solve methods are one, and solveAt() is solve() without vectors.

-- Where a leg's joint goes, given its two segments' lengths and where it ends.
--
-- solve(float, float, Vec2, boolean, Vec2) and solve(float, float, Vec2, Vec2, Vec2) are one solve, whose fourth
-- argument is the side or the attractor.
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local InverseKinematics = {}

-- Java's works on vectors: at1, the attractor, mat2, the two axes, and mat1, their transpose. Every leg asks this in each update, so here they
-- are numbers, rounded where Java's methods round.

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
	local solved: boolean
	result.x, result.y, solved = InverseKinematics.solveAt(lengthA, lengthB, target.x, target.y, side)
	return solved
end

-- The cosine and the sine of a degree and of minus one, by which the attractor of a side is turned. The sines' table isn't even.
local ONE = f32(Mathf.degreesToRadians)
local COS, SIN, BACK_COS, BACK_SIN = Mathf.cos(ONE), Mathf.sin(ONE), Mathf.cos(-ONE), Mathf.sin(-ONE)

-- solve() of a target at (x, y): where the joint is, and whether it succeeded.
function InverseKinematics.solveAt(
	lengthA: number,
	lengthB: number,
	x: number,
	y: number,
	side: any
): (number, number, boolean)
	-- with their type, or native code takes them for vectors, which f32 makes, and leaves for the interpreter here at each call
	local atX: number, atY: number
	if type(side) == "boolean" then
		-- at1.set(target).rotate(side ? 1 : -1).setLength(lengthA + lengthB).add(target.x / 2, target.y / 2)
		local cos, sin = if side then COS else BACK_COS, if side then SIN else BACK_SIN
		atX, atY = f32(f32(x * cos) - f32(y * sin)), f32(f32(x * sin) + f32(y * cos))
		local long = f32(lengthA + lengthB)
		local len2, old = f32(long * long), f32(f32(atX * atX) + f32(atY * atY))
		if old ~= 0 and old ~= len2 then
			local scale = f32(math.sqrt(f32(len2 / old)))
			atX, atY = f32(atX * scale), f32(atY * scale)
		end
		atX, atY = f32(atX + f32(x / 2)), f32(atY + f32(y / 2))
	else
		atX, atY = side.x, side.y
	end

	-- mat2[0].set(target).nor()
	local axisX, axisY = x, y
	local long = f32(math.sqrt(f32(f32(x * x) + f32(y * y))))
	if long ~= 0 then
		axisX, axisY = f32(x / long), f32(y / long)
	end
	-- mat2[1].set(attractor).sub(temp2.set(mat2[0]).scl(attractor.dot(mat2[0]))).nor()
	local dot = f32(f32(atX * axisX) + f32(atY * axisY))
	local upX, upY = f32(atX - f32(axisX * dot)), f32(atY - f32(axisY * dot))
	long = f32(math.sqrt(f32(f32(upX * upX) + f32(upY * upY))))
	if long ~= 0 then
		upX, upY = f32(upX / long), f32(upY / long)
	end

	-- result.set(mat2[0].dot(target), mat2[1].dot(target))
	local alongX = f32(f32(axisX * x) + f32(axisY * y))
	local alongY = f32(f32(upX * x) + f32(upY * y))
	local len = f32(math.sqrt(f32(f32(alongX * alongX) + f32(alongY * alongY))))
	local ratio = f32(f32(f32(lengthA * lengthA) - f32(lengthB * lengthB)) / len)
	local dist = Num.max(0, Num.min(lengthA, f32(f32(len + ratio) / 2)))
	local high = Mathf.sqrt(f32(f32(lengthA * lengthA) - f32(dist * dist)))
	-- result.set(mat1[0].dot(src), mat1[1].dot(src))
	return f32(f32(axisX * dist) + f32(upX * high)),
		f32(f32(axisY * dist) + f32(upY * high)),
		dist > 0 and dist < lengthA
end

return InverseKinematics
