--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PosComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step.

-- An entity's position. set(float, float) and set(Position), and trns' two, are one method each, telling a Position
-- (a table with getX) from two numbers as it runs. Position's default methods are copied, as CLAUDE.md rule 3 says.
local EntityComp = require("./EntityComp")
local Angles = require("../../arc/math/Angles")
local lazy = require("../../java/lazy")

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)
local worldClass = lazy(function(): any
	return (require :: any)("../../core/World")
end)
local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local PosComp = {}

export type Fields = {
	x: number,
	y: number,
}

PosComp.fields = {
	x = 0,
	y = 0,
} :: Fields

PosComp.component = {
	name = "PosComp",
	depends = { EntityComp } :: { any },
	sync = { x = "lerp", y = "lerp" },
	syncLocal = { x = true, y = true },
}

-- Position's, with an entity's fields for its own getX and getY.
function PosComp.angleTo(entity: any, a: any, b: number?): number
	if b == nil then
		return Angles.angle(entity.x, entity.y, a:getX(), a:getY())
	end
	return Angles.angle(entity.x, entity.y, a, b)
end

local function dst2(entity: any, a: any, b: number?): number
	local x, y = a, b
	if y == nil then
		x, y = a:getX(), a:getY()
	end
	local xd = f32(entity.x - x)
	local yd = f32(entity.y - y :: number)
	return f32(f32(xd * xd) + f32(yd * yd))
end

PosComp.dst2 = dst2

function PosComp.dst(entity: any, a: any, b: number?): number
	return f32(math.sqrt(dst2(entity, a, b)))
end

function PosComp.within(entity: any, a: any, b: number, c: number?): boolean
	if c == nil then
		return dst2(entity, a) < f32(b * b)
	end
	return dst2(entity, a, b) < f32(c * c)
end

-- Vars, World and the air block, on first use: they load the game state and the content.
local function world(): any
	return vars().world
end

local function toTile(coord: number): number
	return worldClass().toTile(coord)
end

local function air(): any
	return blocks().air
end

function PosComp.set(entity: any, x: any, y: number?)
	if y ~= nil then
		entity.x = x
		entity.y = y
	else
		entity:set(x:getX(), x:getY())
	end
end

function PosComp.trns(entity: any, x: any, y: number?)
	if y ~= nil then
		entity:set(f32(entity.x + x), f32(entity.y + y))
	else
		entity:trns(x:getX(), x:getY())
	end
end

function PosComp.tileX(entity: any): number
	return toTile(entity.x)
end

function PosComp.tileY(entity: any): number
	return toTile(entity.y)
end

-- Returns air if this unit is on a non-air top block.
function PosComp.floorOn(entity: any): any
	local tile = entity:tileOn()
	local none = air()
	return if tile == nil or tile:block() ~= none then none else tile:floor()
end

function PosComp.blockOn(entity: any): any
	local tile = entity:tileOn()
	return if tile == nil then air() else tile:block()
end

function PosComp.buildOn(entity: any): any
	return world():buildWorld(entity.x, entity.y)
end

function PosComp.tileOn(entity: any): any
	return world():tileWorld(entity.x, entity.y)
end

function PosComp.onSolid(entity: any): boolean
	local tile = entity:tileOn()
	return tile == nil or tile:solid()
end

function PosComp.getX(entity: any): number
	return entity.x
end

function PosComp.getY(entity: any): number
	return entity.y
end

return PosComp
