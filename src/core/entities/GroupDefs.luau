--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/GroupDefs.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the @GroupDef annotations as a list.

-- The entity groups, in upstream's order, which is the order entities join them and Groups updates them. Each names
-- the component its entities have (value) and the ones they must not have (exclude).
export type GroupDef = {
	name: string,
	value: string,
	exclude: { string }?,
	-- Whether the group's entities collide with what they hit.
	collide: boolean?,
	-- Whether the group keeps a quadtree.
	spatial: boolean?,
	-- Whether the group finds its entities by id.
	mapping: boolean?,
	-- Whether Groups.update updates the group.
	update: boolean?,
}

local GroupDefs = {}

GroupDefs.groups = table.freeze({
	{
		name = "all",
		value = "EntityComp",
		exclude = { "UnitComp", "PowerGraphUpdaterComp", "BulletComp", "EffectStateComp", "PlayerComp" },
		update = true,
	},
	{ name = "effect", value = "EffectStateComp" },
	{ name = "player", value = "PlayerComp", mapping = true },
	{ name = "bullet", value = "BulletComp", spatial = true, collide = true },
	{ name = "unit", value = "UnitComp", spatial = true, mapping = true },
	{ name = "build", value = "BuildingComp", update = true },
	{ name = "sync", value = "SyncComp", mapping = true },
	{ name = "draw", value = "DrawComp" },
	{ name = "weather", value = "WeatherStateComp" },
	{ name = "powerGraph", value = "PowerGraphUpdaterComp" },
} :: { GroupDef })

return GroupDefs
