--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PosComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: position storage, set/trns/getX/getY; the World reads wait for M4.

-- An entity's position (docs/ENTITY_COMPONENTS.md): x and y with set/trns/getX/getY. The overloads by class
-- (set(float, float)/set(Position), trns(float, float)/trns(Position)) are one method each, telling a Position (a
-- table with getX) from two numbers as it runs. tileX/tileY lose Building's merge to BuildingComp (tile.x).
--
-- The World reads (tileX, tileY, tileOn, buildOn, blockOn, floorOn, onSolid) wait for M4's World and error meanwhile.
local PosComp = {}

export type Fields = {
	x: number,
	y: number,
}

PosComp.fields = {
	x = 0,
	y = 0,
} :: Fields

local function notPorted(what: string): never
	error(`PosComp: not yet ported ({what})`, 3)
end

-- set(x, y) and set(pos) are one method.
function PosComp.set(entity: any, x: any, y: number?)
	if type(x) == "number" then
		entity.x = x
		entity.y = y
	else
		PosComp.set(entity, x:getX(), x:getY())
	end
end

-- trns(x, y) and trns(pos) are one method.
function PosComp.trns(entity: any, x: any, y: number?)
	if type(x) == "number" then
		PosComp.set(entity, entity.x + x, entity.y + (y :: number))
	else
		PosComp.trns(entity, x:getX(), x:getY())
	end
end

function PosComp.tileX(_entity: any): number
	return notPorted("World.toTile")
end

function PosComp.tileY(_entity: any): number
	return notPorted("World.toTile")
end

function PosComp.floorOn(_entity: any): any
	return notPorted("World.tileOn")
end

function PosComp.blockOn(_entity: any): any
	return notPorted("World.tileOn")
end

function PosComp.buildOn(_entity: any): any
	return notPorted("World.buildWorld")
end

function PosComp.tileOn(_entity: any): any
	return notPorted("World.tileWorld")
end

function PosComp.onSolid(_entity: any): boolean
	return notPorted("World.tileOn")
end

function PosComp.getX(entity: any): number
	return entity.x
end

function PosComp.getY(entity: any): number
	return entity.y
end

return PosComp
