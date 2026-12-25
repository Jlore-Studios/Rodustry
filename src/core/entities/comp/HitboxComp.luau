--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/HitboxComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step.

-- An entity with a square hitbox, and how far it moved since the last frame. Java's hitSize() returns the field it
-- shares its name with, so an entity has the field alone (entities/Sized reads either).
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local QuadTree: any = require("../../arc/math/geom/QuadTree")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local HitboxComp = {}

export type Fields = {
	lastX: number,
	lastY: number,
	deltaX: number,
	deltaY: number,
	hitSize: number,
}

HitboxComp.fields = {
	lastX = 0,
	lastY = 0,
	deltaX = 0,
	deltaY = 0,
	hitSize = 0,
} :: Fields

HitboxComp.component = {
	name = "HitboxComp",
	depends = { PosComp } :: { any },
	empty = { update = true, getCollisions = true, collision = true },
}

function HitboxComp.update(_entity: any) end

function HitboxComp.add(entity: any)
	entity:updateLastPosition()
end

function HitboxComp.afterRead(entity: any)
	entity:updateLastPosition()
end

-- Passes the quadtrees of what this entity can hit to the consumer.
function HitboxComp.getCollisions(_entity: any, _consumer: (any) -> ()) end

function HitboxComp.updateLastPosition(entity: any)
	entity.deltaX = f32(entity.x - entity.lastX)
	entity.deltaY = f32(entity.y - entity.lastY)
	entity.lastX = entity.x
	entity.lastY = entity.y
end

function HitboxComp.collision(_entity: any, _other: any, _x: number, _y: number) end

function HitboxComp.deltaLen(entity: any): number
	return Mathf.len(entity.deltaX, entity.deltaY)
end

@native
function HitboxComp.deltaAngle(entity: any): number
	return Mathf.angle(entity.deltaX, entity.deltaY)
end

function HitboxComp.collides(_entity: any, _other: any): boolean
	return true
end

@native
function HitboxComp.hitbox(entity: any, rect: any)
	-- rect.setCentered, in place: a quadtree's query asks every entity it meets
	local size = entity.hitSize
	local half = f32(size / 2)
	rect.x = f32(entity.x - half)
	rect.y = f32(entity.y - half)
	rect.width = size
	rect.height = size
end
-- Trees work it out themselves from the same three fields.
QuadTree.sized.hitbox = HitboxComp.hitbox

@native
function HitboxComp.hitboxTile(entity: any, rect: any)
	-- tile hitboxes are never bigger than a tile, otherwise units get stuck
	local size = Num.min(f32(entity.hitSize * f32(0.66)), f32(7.8))
	rect:setCentered(entity.x, entity.y, size, size)
end

return HitboxComp
