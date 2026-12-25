--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PhysicsComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step; turrets that aim at who is pulled are told (Marks.lost).

-- Affected by physics. Will bounce off of other objects that are at similar elevations. Has mass. impulse(x, y) and
-- impulse(v) are one method.
local HitboxComp = require("./HitboxComp")
local Marks = require("../Marks")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local VelComp = require("./VelComp")

local f32 = Num.f32

local PhysicsComp = {}

export type Fields = {
	hasPhysicsRef: boolean,
}

PhysicsComp.fields = {
	hasPhysicsRef = false,
} :: Fields

PhysicsComp.component = {
	name = "PhysicsComp",
	depends = { VelComp, HitboxComp } :: { any },
}

-- mass is simply the area of this object
function PhysicsComp.mass(entity: any): number
	return f32(f32(entity.hitSize * entity.hitSize) * Mathf.pi)
end

function PhysicsComp.impulse(entity: any, x: any, y: number?)
	if y == nil then
		entity:impulse(x.x, x.y)
		return
	end
	local mass = entity:mass()
	entity.vel:add(f32(x / mass), f32(y / mass))
end

function PhysicsComp.impulseNet(entity: any, v: any)
	entity:impulse(v.x, v.y)

	-- manually move units to simulate velocity for remote players
	if entity:isRemote() then
		local mass = entity:mass()
		local dx, dy = f32(v.x / mass), f32(v.y / mass)
		-- turrets that rest while they aim at it take it for where it was before the buildings' updates, and a tractor beam pulls in its own
		-- (they aim with Tmp.v1, which may be v)
		Marks.lost(entity)
		entity:move(dx, dy)
	end
end

return PhysicsComp
