--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ctype/ContentType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: contentClass is a java/Class.

-- The kinds of content, each a JavaEnum constant that also carries its folderName. ContentType.all is values(), in
-- ordinal order, as upstream's static field is; iterate that.
--
-- contentClass, each kind's class or nil, is what java/Class says of it: its module loads on first use.
local Class = require("../java/Class")
local JavaEnum = require("../java/JavaEnum")

export type ContentType = JavaEnum.Value & { folderName: string, contentClass: Class.Class? }

-- A constant with upstream's folderName: "unused" for the kinds that have no content.
local function value(name: string, ordinal: number, folderName: string?, class: string?): ContentType
	return table.freeze({
		name = name,
		ordinal = ordinal,
		folderName = folderName or "unused",
		contentClass = if class ~= nil then Class.forName("mindustry." .. class) else nil,
	})
end

local ContentType: { [string]: any } = {
	item = value("item", 0, "items", "type.Item"),
	block = value("block", 1, "blocks", "world.Block"),
	mech_UNUSED = value("mech_UNUSED", 2),
	bullet = value("bullet", 3, "bullets", "entities.bullet.BulletType"),
	liquid = value("liquid", 4, "liquids", "type.Liquid"),
	status = value("status", 5, "statuses", "type.StatusEffect"),
	unit = value("unit", 6, "units", "type.UnitType"),
	weather = value("weather", 7, "weather", "type.Weather"),
	effect_UNUSED = value("effect_UNUSED", 8),
	sector = value("sector", 9, "sectors", "type.SectorPreset"),
	loadout_UNUSED = value("loadout_UNUSED", 10),
	typeid_UNUSED = value("typeid_UNUSED", 11),
	error = value("error", 12),
	planet = value("planet", 13, "planets", "type.Planet"),
	ammo_UNUSED = value("ammo_UNUSED", 14),
	team = value("team", 15, "teams", "type.TeamEntry"),
	unitCommand = value("unitCommand", 16, "unitCommands", "ai.UnitCommand"),
	unitStance = value("unitStance", 17, "unitStances", "ai.UnitStance"),
}

-- values(): use this, not JavaEnum.values, which the all field would trip.
local all = JavaEnum.values(ContentType :: any) :: { ContentType }
ContentType.all = table.freeze(all) :: any

return table.freeze(ContentType)
