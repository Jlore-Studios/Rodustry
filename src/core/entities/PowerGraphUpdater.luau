--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PowerGraphUpdaterComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the generated entity as an assembly; pooling and groups wait for M9.

-- A power graph's ticker: the @EntityDef-bearing comp is PowerGraphUpdaterComp (serialize = false, genio = false),
-- so this module replaces the generated PowerGraphUpdater class. It assembles EntityComp and
-- PowerGraphUpdaterComp, in dependency order (the Fields type lists them). The tracker records it under
-- PowerGraphUpdaterComp's entry (docs/ENTITY_COMPONENTS.md).
--
-- Upstream's create() takes an instance from the entity pool, and add()/remove() maintain the entity groups;
-- pooling, groups and the update loop are M9, so create() is new() and add/remove keep the added flag only, as
-- Building's do. serialize is false, so there is no save id and no read/write.
local EntityComp = require("./comp/EntityComp")
local PowerGraphUpdaterComp = require("./comp/PowerGraphUpdaterComp")

local PowerGraphUpdater = {}
PowerGraphUpdater.__index = PowerGraphUpdater

export type Fields = EntityComp.Fields & PowerGraphUpdaterComp.Fields

export type PowerGraphUpdater = typeof(setmetatable({} :: Fields, PowerGraphUpdater))

function PowerGraphUpdater.new(): PowerGraphUpdater
	return setmetatable(
		{
			added = EntityComp.fields.added,
			graph = PowerGraphUpdaterComp.fields.graph,
		} :: Fields,
		PowerGraphUpdater
	)
end

-- Java's generated static create(): a pooled instance upstream, a fresh one here (pooling is M9).
function PowerGraphUpdater.create(): PowerGraphUpdater
	return PowerGraphUpdater.new()
end

-- Single-source methods: the one implementation, assigned.
PowerGraphUpdater.add = EntityComp.add
PowerGraphUpdater.remove = EntityComp.remove
PowerGraphUpdater.isAdded = EntityComp.isAdded

-- Merged update: several void implementations, no @Replace, so all run, in @MethodPriority order then comp-name
-- order: EntityComp.update (empty), then PowerGraphUpdaterComp.update (the graph tick).
function PowerGraphUpdater.update(entity: PowerGraphUpdater)
	EntityComp.update(entity)
	PowerGraphUpdaterComp.update(entity)
end

function PowerGraphUpdater.instanceOf(x: any): boolean
	return getmetatable(x) == PowerGraphUpdater
end

return PowerGraphUpdater
