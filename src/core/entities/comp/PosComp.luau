--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PosComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; floats rounded per step.

-- An entity's position. set(float, float) and set(Position), and trns' two, are one method each, telling a Position
-- (a table with getX) from two numbers as it runs. Position's default methods are copied, as CLAUDE.md rule 3 says.
local Angles = require("../../arc/math/Angles")
local EntityComp = require("./EntityComp")
local Position = require("../../arc/math/geom/Position")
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

-- Vars.tilesize, which Vars defines as this constant.
local tilesize = 8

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

PosComp.dst2 = Position.dst2
PosComp.dst = Position.dst

-- Position's two that are asked most, of an entity whose own place is known without getX() and getY(). A unit that fights asks ten times
-- a tick.
function PosComp.angleTo(entity: any, a: any, b: number?): number
	if b == nil then
		return Angles.angle(entity.x, entity.y, a:getX(), a:getY())
	end
	return Angles.angle(entity.x, entity.y, a, b)
end

function PosComp.within(entity: any, a: any, b: number, c: number?): boolean
	local x, y, range = a, b, c
	if c == nil then
		x, y, range = a:getX(), a:getY(), b
	end
	local xd = f32(x - entity.x)
	local yd = f32(y - entity.y)
	return f32(f32(xd * xd) + f32(yd * yd)) < f32((range :: number) * (range :: number))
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

-- World.toTile, in place: Java's Math.round(coord / tilesize).
local function tileOf(coord: number): number
	local whole = math.floor(f32(coord / tilesize) + 0.5)
	-- toTile, but for what no map reaches
	return if whole > -2147483648 and whole < 2147483647 then whole else toTile(coord)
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
	-- world.tileWorld(x, y), in place: every unit asks for its tile several times a tick
	return world().tiles:get(tileOf(entity.x), tileOf(entity.y))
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
