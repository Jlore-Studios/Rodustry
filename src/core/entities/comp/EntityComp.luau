--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/EntityComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: added and add/remove/isAdded; id and the rest wait for M9.

-- The base component of every entity (docs/ENTITY_COMPONENTS.md): the added flag with add/remove/isAdded, and the
-- empty update hook the update loop calls (that loop is M9).
--
-- What it leaves out, and why:
-- - id (transient int = EntityGroup.nextId()): pooling and groups are M9, so there is no id yet.
-- - self()/as(): Luau methods take the entity first, so there is no such call.
-- - isLocal()/isRemote(): they read Vars.player and Unitc, which aren't ported.
-- - classId()/serialize(): @InternalImpl; Building's serialize is false and its save id (6) lives in the extraction.
-- - read/write/beforeWrite/afterRead/afterReadAll: every body is empty; Building's merged read/write chain them and
--   stay empty too (see Building.read/write).
local EntityComp = {}

export type Fields = {
	added: boolean,
}

EntityComp.fields = {
	added = false,
} :: Fields

local function notPorted(what: string): never
	error(`EntityComp: not yet ported ({what})`, 3)
end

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

function EntityComp.isLocal(_entity: any): boolean
	return notPorted("Vars.player, Unitc")
end

function EntityComp.isRemote(_entity: any): boolean
	return notPorted("Unitc")
end

return EntityComp
