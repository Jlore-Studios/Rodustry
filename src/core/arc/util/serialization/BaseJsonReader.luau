--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/BaseJsonReader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: an interface with no default methods, as a type.
--
-- The translation: BaseJsonReader has no default methods, so its module is its type. A JSON reader parses text
-- into JsonValues (src/core/arc/util/serialization/JsonValue.luau). File input waits for Fi.
local JsonValue = require("./JsonValue")

local BaseJsonReader = {}

export type BaseJsonReader = {
	-- Parses the text into its value.
	parse: (self: any, text: string) -> JsonValue.JsonValue?,
}

return table.freeze(BaseJsonReader)
