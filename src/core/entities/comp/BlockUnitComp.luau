--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BlockUnitComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; tile(Building) is setTile, team(Team) setTeam, dead() isDead.

-- The unit a turret or another controllable block lends its controller. It is never in the game's groups.
--
-- Three methods share a name with a field: tile(Building) is setTile, team(Team) is setTeam, and dead(), which is
-- whether the building is, is isDead. Java's `unit.dead()` on any unit reaches this one, but `unit.dead` is the
-- field, which stays false here, as Java's does.
local Num = require("../../java/Num")
local UnitComp = require("./UnitComp")

local f32 = Num.f32

local BlockUnitComp = {}

export type Fields = {
	tile: any,
	ammo: number,
}

BlockUnitComp.fields = {
	ammo = 0,
}

BlockUnitComp.component = {
	name = "BlockUnitComp",
	depends = { UnitComp } :: { any },
	nulls = { "tile" },
	replace = {
		icon = true,
		ammof = true,
		damage = true,
		isDead = true,
		isValid = true,
		isAdded = true,
		setTeam = true,
	},
}

function BlockUnitComp.setTile(entity: any, tile: any)
	entity.tile = tile

	--sets up block stats
	entity.maxHealth = tile.block.health
	entity.health = tile.health
	entity.hitSize = f32(tile.block.size * 8 * f32(0.7))
	entity:set(tile)
end

function BlockUnitComp.add(entity: any)
	if entity.tile == nil then
		error("Do not add BlockUnit entities to the game, they will simply crash. Internal use only.", 2)
	end
end

function BlockUnitComp.update(entity: any)
	if entity.tile ~= nil then
		entity.team = entity.tile.team
	end
end

function BlockUnitComp.icon(entity: any): any
	return entity.tile.block.uiIcon
end

function BlockUnitComp.ammof(entity: any): number
	return entity.ammo
end

function BlockUnitComp.killed(entity: any)
	entity.tile:kill()
end
