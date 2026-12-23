--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/MenuResult.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: token is two halves; a getter's default is an optional argument.

-- What a player chose in a menu: the button's result and the values of the menu's named elements.
--
-- The translation:
-- - token, a long, is tokenHi and tokenLo.
-- - A value is a string, a number (Java's Float) or a boolean.
-- - getString(id, default?), getFloat(id, def?) and getBool(id, def?) are Java's pairs of overloads.
local Long = require("../../java/Long")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Structs = require("../../arc/util/Structs")

local MenuResult = {}
MenuResult.__index = MenuResult

-- Maximum length of result string
MenuResult.maxResultLen = 500
-- Maximum length of a single value in chars.
MenuResult.maxValueLen = 1000
-- Maximum total length of all string values in chars. This includes IDs of result values.
MenuResult.maxTotalStringLen = 6000
-- Maximum values count of any type that can be sent.
MenuResult.maxTotalValues = 500

export type MenuResult = typeof(setmetatable(
	{} :: {
		-- Token passed to MenuBuilder.
		tokenHi: number,
		tokenLo: number,
		-- Button that was actually clicked, or null if the dialog was closed (back button).
		result: string?,
		-- Maps ID to element value (slider: value, text field: text, checkbox: checked)
		values: ObjectMap.ObjectMap,
	},
	MenuResult
))

-- new() implies cancelled results.
function MenuResult.new(result: string?): MenuResult
	return setmetatable({
		tokenHi = 0,
		tokenLo = 0,
		result = result,
		values = ObjectMap.new(),
	}, MenuResult)
end

-- Returns if the dialog was closed with no choice being made.
function MenuResult.wasCancelled(self: MenuResult): boolean
	return self.result == nil
end

-- Returns whether the result ID matches the specified parameter.
function MenuResult.is(self: MenuResult, text: string?): boolean
	return Structs.eq(text, self.result)
end

function MenuResult.getString(self: MenuResult, id: string, defaultValue: string?): string?
	local value = self.values:get(id)
	return if type(value) == "string" then value else defaultValue
end

function MenuResult.getFloat(self: MenuResult, id: string, def: number?): number
	local value = self.values:get(id)
	return if type(value) == "number" then value elseif def == nil then 0 else def
end

function MenuResult.getBool(self: MenuResult, id: string, def: boolean?): boolean
	local value = self.values:get(id)
	return if type(value) == "boolean" then value elseif def == nil then false else def
end

function MenuResult.toString(self: MenuResult): string
	-- The map's text, with its numbers as Java's Floats: a copy has the same slots, so the same order.
	local values = ObjectMap.new(self.values)
	for _, entry in self.values do
		if type(entry.value) == "number" then
			values:put(entry.key, Num.floatToString(entry.value))
		end
	end
	local token = Long.toDecimal(self.tokenHi, self.tokenLo)
	return `MenuResult\{token={token}, result='{Obj.toString(self.result)}', values={values:toString()}}`
end

MenuResult.__tostring = MenuResult.toString

return MenuResult
