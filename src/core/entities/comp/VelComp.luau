--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/VelComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step.

-- An entity's velocity. solidity() returns a SolidPred, a function of a tile's x and y, or nil when nothing is solid to
-- it. move(Vec2) and move(cx, cy), and velAddNet's two, are one method each.
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local Squares = require("../Squares")
local Time = require("../../arc/util/Time")
local Vec2 = require("../../arc/math/geom/Vec2")
local lazy = require("../../java/lazy")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local VelComp = {}

export type Fields = {
	vel: any,
	drag: number,
}

VelComp.fields = {
	drag = 0,
}

VelComp.component = {
	name = "VelComp",
	syncLocal = { vel = true },
	depends = { PosComp } :: { any },
	fresh = {
		{
			name = "vel",
			make = function()
				return Vec2.new()
			end,
		},
	},
	-- velocity needs to be called first, as it affects delta and lastPosition
	priority = { update = -1 },
}

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

@native
function VelComp.update(entity: any)
	-- do not update velocity on the client at all, unless it's non-interpolated
	-- velocity conflicts with interpolation.
	if not vars().net:client() or entity:isLocal() then
		local vel = entity.vel
		local px, py = entity.x, entity.y
		entity:move(f32(vel.x * Time.delta), f32(vel.y * Time.delta))
		if Mathf.equal(px, entity.x) then
			vel.x = 0
		end
		if Mathf.equal(py, entity.y) then
			vel.y = 0
		end

		-- vel.scl
		local kept = Num.max(f32(1 - f32(entity.drag * Time.delta)), 0)
		vel.x, vel.y = f32(vel.x * kept), f32(vel.y * kept)
	end
end

-- Function to use for check solid state. if null, no checking is done.
@native
function VelComp.solidity(_entity: any): ((number, number) -> boolean)?
	return nil
end

@native
function VelComp.ignoreSolids(_entity: any): boolean
	return false
end

-- Whether this entity can move through a location.
function VelComp.canPass(entity: any, tileX: number, tileY: number): boolean
	local s = entity:solidity()
	return s == nil or not s(tileX, tileY)
end

-- Whether this entity can exist on its current location.
function VelComp.canPassOn(entity: any): boolean
	return entity:canPass(entity:tileX(), entity:tileY())
end

function VelComp.moving(entity: any): boolean
	return not entity.vel:isZero(f32(0.01))
end

-- move(v) and move(cx, cy).
@native
function VelComp.move(entity: any, cx: any, cy: number?)
	if cy == nil then
		entity:move(cx.x, cx.y)
		return
	end
	local check = entity:solidity()

	if check ~= nil then
		vars().collisions:move(entity, cx, cy, check)
	else
		entity.x = f32(entity.x + cx)
		entity.y = f32(entity.y + cy)
		Squares.moved(entity)
	end
end

-- velAddNet(v) and velAddNet(vx, vy).
function VelComp.velAddNet(entity: any, vx: any, vy: number?)
	if vy == nil then
		vx, vy = vx.x, vx.y
	end
	entity.vel:add(vx, vy)
	if entity:isRemote() then
		entity.x = f32(entity.x + vx)
		entity.y = f32(entity.y + (vy :: number))
		Squares.moved(entity)
	end
end

return VelComp
