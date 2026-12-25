--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BlockUnitComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; tile(Building) is setTile, team(Team) setTeam, dead() isDead.

-- The unit a turret or another controllable block lends its controller. It is never in the game's groups.
--
-- Three methods share a name with a field: tile(Building) is setTile, team(Team) is setTeam, and dead(), which is
-- whether the building is, is isDead. Java's `unit.dead()` on any unit reaches this one, but `unit.dead` is the
-- field, which stays false here, as Java's does. damage(amount) alone is ShieldComp's still.
local ShieldComp = require("./ShieldComp")
local UnitComp = require("./UnitComp")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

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
	if entity.x ~= tile.x or entity.y ~= tile.y then
		entity:set(tile)
	end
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

function BlockUnitComp.damage(entity: any, v: number, b: boolean?)
	if b == nil then
		ShieldComp.damage(entity, v)
		return
	end
	entity.tile:damage(v, b)
end

function BlockUnitComp.isDead(entity: any): boolean
	return entity.tile == nil or entity.tile.dead
end

function BlockUnitComp.isValid(entity: any): boolean
	return entity.tile ~= nil and entity.tile:isValid()
end

function BlockUnitComp.isAdded(entity: any): boolean
	return entity.tile ~= nil and entity.tile:isValid()
end

function BlockUnitComp.setTeam(entity: any, team: any)
	local tile = entity.tile
	if tile ~= nil and entity.team ~= team then
		entity.team = team
		if tile.team ~= team then
			tile:changeTeam(team)
		end
	end
end

return BlockUnitComp
