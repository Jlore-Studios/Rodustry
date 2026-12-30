--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Predict.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: one intercept for the overloads, one interceptHitbox; floats rounded per step; during is a host's.

-- Class for predicting shoot angles based on velocities of targets.
--
-- The translation:
--   - intercept is one method for (srcx, srcy, dstx, dsty, dstvx, dstvy, v), (src, dst, v), (src, dst, bullet),
--     (src, dst, offsetx, offsety, v) and (src, dst, offsetx, offsety, useSrcVelocity, v).
--   - intercept(Hitboxc, Hitboxc, float) is interceptHitbox: Java picks it over the Position one by the arguments'
--     declared types, which Luau doesn't have. Nothing upstream calls it.
--   - Two of upstream's oddities are kept: interceptHitbox takes src.deltaX() from both axes, and quad returns null when
--     the target moves exactly as fast as the bullet, though it has solved that case.
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Time = require("../arc/util/Time")
local Vec2 = require("../arc/math/geom/Vec2")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local Predict = {}

local vresult = Vec2.new()
local NAN = 0 / 0

-- The two solutions, or nil. Java's returns them as a vector.
local function quad(a: number, b: number, c: number): (number?, number)
	if math.abs(a) < 1e-6 then
		if math.abs(b) < 1e-6 and math.abs(c) < 1e-6 then
			return 0, 0
		end
		-- also where b isn't 0, as the header says
		return nil, 0
	end
	local disc = f32(f32(b * b) - f32(f32(4 * a) * c))
	if disc >= 0 then
		disc = Mathf.sqrt(disc)
		a = f32(2 * a)
		return f32(f32(-b - disc) / a), f32(f32(-b + disc) / a)
	end
	return nil, 0
end

-- A unit's two weapons ask for the same as each other, and so does the unit that turns to its target. What the last one asked with and
-- what came of it are numbers alone, so they can't be out of date.
local lastSrcx, lastSrcy, lastDstx, lastDsty, lastDstvx, lastDstvy, lastV, lastDelta = NAN, 0, 0, 0, 0, 0, 0, 0
local lastX, lastY = 0, 0

-- How long the tick was in which the targets moved as far as they say, if that isn't Time.delta.
local ticks: number? = nil

-- Not upstream's: for who aims with another Time.delta than the tick has (Ranks.crowd). Nil afterwards.
function Predict.during(delta: number?)
	ticks = delta
end

-- Calculates the intercept of a stationary and moving target: the source, the target, the target's velocity (with the
-- source's subtracted if needed) and the bullet's speed. The result is reused by the next call.
local function solve(
	srcx: number,
	srcy: number,
	dstx: number,
	dsty: number,
	dstvx: number,
	dstvy: number,
	v: number
): Vec2.Vec2
	local delta = ticks or Time.delta
	if
		srcx == lastSrcx
		and srcy == lastSrcy
		and dstx == lastDstx
		and dsty == lastDsty
		and dstvx == lastDstvx
		and dstvy == lastDstvy
		and v == lastV
		and delta == lastDelta
	then
		vresult.x, vresult.y = lastX, lastY
		return vresult
	end
	lastSrcx, lastSrcy, lastDstx, lastDsty, lastDstvx, lastDstvy, lastV, lastDelta =
		srcx, srcy, dstx, dsty, dstvx, dstvy, v, delta
	dstvx = f32(dstvx / delta)
	dstvy = f32(dstvy / delta)
	local tx, ty = f32(dstx - srcx), f32(dsty - srcy)

	-- Get quadratic equation components
	local a = f32(f32(f32(dstvx * dstvx) + f32(dstvy * dstvy)) - f32(v * v))
	local b = f32(2 * f32(f32(dstvx * tx) + f32(dstvy * ty)))
	local c = f32(f32(tx * tx) + f32(ty * ty))

	-- Solve quadratic, and find smallest positive solution
	local t = 0
	local disc = f32(f32(b * b) - f32(f32(4 * a) * c))
	if math.abs(a) >= 1e-6 and disc >= 0 and disc < math.huge then
		-- quad, in place: a is no 0 and nothing infinite
		disc = f32(math.sqrt(disc))
		a = f32(2 * a)
		local t0, t1 = f32(f32(-b - disc) / a), f32(f32(-b + disc) / a)
		if t0 > t1 then
			t0, t1 = t1, t0
		end
		t = if t0 < 0 then t1 else t0
	else
		local t0, t1 = quad(a, b, c)
		if t0 ~= nil then
			t = Num.min(t0, t1)
			if t < 0 then
				t = Num.max(t0, t1)
			end
		end
	end
	if t > 0 then
		dstx, dsty = f32(dstx + f32(dstvx * t)), f32(dsty + f32(dstvy * t))
	end

	lastX, lastY = dstx, dsty
	vresult.x, vresult.y = dstx, dsty
	return vresult
end

function Predict.intercept(a: any, b: any, c: any, d: any, e: any, f: any, g: number?): Vec2.Vec2
	if type(a) == "number" then
		return solve(a, b, c, d, e, f, g :: number)
	end
	local src, dst = a, b
	local offsetx, offsety, useSrcVelocity, v = 0, 0, true, c
	if d == nil then
		if type(c) == "table" then
			useSrcVelocity, v = c.keepVelocity, c.speed
		end
	elseif f == nil then
		offsetx, offsety, v = c, d, e
	else
		offsetx, offsety, useSrcVelocity, v = c, d, e, f
	end

	local ddx, ddy = 0, 0
	local srcx, srcy, dstx, dsty
	-- what has a hitbox (EntityProcess.is, in place) is an entity, whose getX() and getY() are fields
	local components = dst.components
	if type(components) == "table" and components.HitboxComp == true then
		dstx, dsty = dst.x, dst.y
		ddx = f32(ddx + dst.deltaX)
		ddy = f32(ddy + dst.deltaY)
	else
		dstx, dsty = dst:getX(), dst:getY()
	end
	components = src.components
	if type(components) == "table" and components.HitboxComp == true then
		srcx, srcy = src.x, src.y
		if useSrcVelocity then
			ddx = f32(ddx - src.deltaX)
			ddy = f32(ddy - src.deltaY)
		end
	else
		srcx, srcy = src:getX(), src:getY()
	end
	return solve(srcx, srcy, f32(dstx + offsetx), f32(dsty + offsety), ddx, ddy, v)
end

function Predict.interceptHitbox(src: any, dst: any, v: number): Vec2.Vec2
	local own = f32(src.deltaX / f32(2 * Time.delta))
	return solve(src:getX(), src:getY(), dst:getX(), dst:getY(), f32(dst.deltaX - own), f32(dst.deltaY - own), v)
end

return Predict
