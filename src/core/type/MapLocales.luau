--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/MapLocales.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the private overloads that take a locale are getPropertyIn and containsPropertyIn; args are an array.

-- Class for storing map-specific locale bundles: an ObjectMap of locale names to StringMaps.
local Core = require("../arc/Core")
local Json = require("../arc/util/serialization/Json")
local Locale = require("../java/Locale")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local StringMap = require("../arc/struct/StringMap")

local MapLocales = setmetatable({}, ObjectMap) :: any
MapLocales.__index = MapLocales
MapLocales[Json.JsonSerializable] = true

export type MapLocales = any

function MapLocales.new(): MapLocales
	return setmetatable(ObjectMap.new() :: any, MapLocales)
end

function MapLocales.write(self: MapLocales, json: any)
	for _, entry in self:entries() do
		json:writeValueNamed(entry.key, entry.value, StringMap, "java.lang.String")
	end
end

function MapLocales.read(self: MapLocales, json: any, jsonData: any)
	local value = jsonData:child()
	while value ~= nil do
		local map = StringMap.new()
		local child = value:child()
		while child ~= nil do
			map:put(child:name(), json:readValueElement("java.lang.String", nil, child))
			child = child:next()
		end
		self:put(value:name(), map)
		value = value:next()
	end
end

function MapLocales.copy(self: MapLocales): MapLocales
	local out = MapLocales.new()
	for _, entry in self:entries() do
		local map = StringMap.new()
		map:putAll(entry.value)
		out:put(entry.key, map)
	end
	return out
end

local function containsPropertyIn(self: MapLocales, locale: string, key: string): boolean
	if not self:containsKey(locale) then
		return false
	end
	return self:get(locale):containsKey(key)
end

local function getPropertyIn(self: MapLocales, locale: string, key: string): string
	if not containsPropertyIn(self, locale, key) then
		if containsPropertyIn(self, "en", key) then
			return self:get("en"):get(key)
		end
		return `???{key}???`
	end
	return self:get(locale):get(key)
end

-- To handle default locale properly
function MapLocales.currentLocale(): string
	local locale = Core.settings:getString("locale")
	if locale == "default" then
		locale = Locale.getDefault():getLanguage()
	end
	return locale
end

function MapLocales.getProperty(self: MapLocales, key: string): string
	local locale = MapLocales.currentLocale()
	if not containsPropertyIn(self, locale, key) then
		if containsPropertyIn(self, "en", key) then
			return self:get("en"):get(key)
		end
		if Core.bundle:has(key) then
			return Core.bundle:get(key)
		end
		return `???{key}???`
	end
	return self:get(locale):get(key)
end

function MapLocales.containsProperty(self: MapLocales, key: string): boolean
	return containsPropertyIn(self, MapLocales.currentLocale(), key) or containsPropertyIn(self, "en", key)
end

function MapLocales.getFormatted(self: MapLocales, key: string, args: { any }): string
	local result: string
	if not containsPropertyIn(self, MapLocales.currentLocale(), key) then
		if not containsPropertyIn(self, "en", key) then
			return `???{key}???`
		end
		result = Obj.toString(getPropertyIn(self, "en", key))
	else
		-- A StringBuilder appends a null value as "null".
		result = Obj.toString(getPropertyIn(self, MapLocales.currentLocale(), key))
	end

	for _, arg in args do
		local placeholder = string.find(result, "@", 1, true)
		if placeholder == nil then
			break
		end
		result = string.sub(result, 1, placeholder - 1) .. Obj.toString(arg) .. string.sub(result, placeholder + 1)
	end
	return result
end

return MapLocales
