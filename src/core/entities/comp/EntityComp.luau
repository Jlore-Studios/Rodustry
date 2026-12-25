--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/EntityComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin (docs/ENTITY_COMPONENTS.md).

-- The base component of every entity: its id, whether it is in the world, and empty hooks the others fill in.
--
-- The translation: self() and as() cast in Java, so there is nothing to call. classId() and serialize() come from the
-- definition (EntityProcess). `player == nil` is a server's, as it is upstream: nothing is local there.
local EntityGroup = require("../EntityGroup")
local lazy = require("../../java/lazy")

local EntityComp = {}

export type Fields = {
	added: boolean,
	id: number,
}

EntityComp.fields = {
	added = false,
}

EntityComp.component = {
	name = "EntityComp",
	fresh = { { name = "id", make = EntityGroup.nextId, primitive = true } },
	priority = { read = 1 },
	empty = { update = true, write = true, beforeWrite = true, afterRead = true, afterReadAll = true },
}

-- Vars, on first use: requiring it at load would run before the game state exists.
local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

local function isUnit(entity: any): boolean
	return entity.components ~= nil and entity.components.UnitComp == true
end

@native
function EntityComp.isAdded(entity: any): boolean
	return entity.added
end

function EntityComp.update(_entity: any) end

function EntityComp.remove(entity: any)
	entity.added = false
end

function EntityComp.add(entity: any)
	entity.added = true
end

function EntityComp.isLocal(entity: any): boolean
	local player = vars().player
	-- what it is last: nearly no unit is the player's
	return entity == player or (entity.controller == player and isUnit(entity))
end

@native
function EntityComp.isRemote(entity: any): boolean
	return isUnit(entity) and entity:isPlayer() and not entity:isLocal()
end

function EntityComp.read(entity: any, _read: any)
	entity:afterRead()
end

function EntityComp.write(_entity: any, _write: any) end

function EntityComp.beforeWrite(_entity: any) end

function EntityComp.afterRead(_entity: any) end

-- called after all entities have been read (useful for ID resolution)
function EntityComp.afterReadAll(_entity: any) end

return EntityComp
