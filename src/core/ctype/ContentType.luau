--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ctype/ContentType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no contentClass.

-- The kinds of content, each a JavaEnum constant that also carries its folderName. ContentType.all is values(), in
-- ordinal order, as upstream's static field is; iterate that.
--
-- Partial (port/status.json): contentClass, each kind's Java class, is the mod parser's; it comes with that parser,
-- since most of the classes it names aren't ported yet.
local JavaEnum = require("../java/JavaEnum")

export type ContentType = JavaEnum.Value & { folderName: string }

-- A constant with upstream's folderName: "unused" for the kinds that have no content.
local function value(name: string, ordinal: number, folderName: string?): ContentType
	return table.freeze({ name = name, ordinal = ordinal, folderName = folderName or "unused" })
end

local ContentType: { [string]: any } = {
	item = value("item", 0, "items"),
	block = value("block", 1, "blocks"),
	mech_UNUSED = value("mech_UNUSED", 2),
	bullet = value("bullet", 3, "bullets"),
	liquid = value("liquid", 4, "liquids"),
	status = value("status", 5, "statuses"),
	unit = value("unit", 6, "units"),
	weather = value("weather", 7, "weather"),
	effect_UNUSED = value("effect_UNUSED", 8),
	sector = value("sector", 9, "sectors"),
	loadout_UNUSED = value("loadout_UNUSED", 10),
	typeid_UNUSED = value("typeid_UNUSED", 11),
	error = value("error", 12),
	planet = value("planet", 13, "planets"),
	ammo_UNUSED = value("ammo_UNUSED", 14),
	team = value("team", 15, "teams"),
	unitCommand = value("unitCommand", 16, "unitCommands"),
	unitStance = value("unitStance", 17, "unitStances"),
}

-- values(): use this, not JavaEnum.values, which the all field would trip.
local all = JavaEnum.values(ContentType :: any) :: { ContentType }
ContentType.all = table.freeze(all) :: any

return table.freeze(ContentType)
