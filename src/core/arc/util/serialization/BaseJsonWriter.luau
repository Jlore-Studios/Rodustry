--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/BaseJsonWriter.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: an interface with no default methods, as a type.
--
-- The translation: BaseJsonWriter has no default methods, so its module is its type. A JSON or UBJSON writer
-- (JsonWriter, UBJsonWriter) writes named and unnamed objects, arrays and values, then pops them.
local JsonWriter = require("./JsonWriter")

local BaseJsonWriter = {}

export type BaseJsonWriter = {
	setOutputType: (self: any, outputType: JsonWriter.OutputType) -> (),
	setQuoteLongValues: (self: any, quoteLongValues: boolean) -> (),
	name: (self: any, name: string) -> any,
	object: (self: any, name: string?) -> any,
	array: (self: any, name: string?) -> any,
	value: (self: any, value: any) -> any,
	set: (self: any, name: string, value: any) -> any,
	pop: (self: any) -> any,
}

return table.freeze(BaseJsonWriter)
