--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/BaseJsonReader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: parse(InputStream) and parse(Fi) are one method in its classes.
--
-- What reads JSON into JsonValues (JsonReader, UBJsonReader). parse(InputStream) is the class's own. parse(Fi) has a
-- default, parseFi here, for a class that has none.
local JsonValue = require("./JsonValue")

local BaseJsonReader = {}

export type BaseJsonReader = {
	-- Parses the input, a string, a stream or a file, into its value.
	parse: (self: any, input: any) -> JsonValue.JsonValue?,
}

function BaseJsonReader.parseFi(self: any, file: any): JsonValue.JsonValue?
	return self:parse(file:read())
end

return table.freeze(BaseJsonReader)
