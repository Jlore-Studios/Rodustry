--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/I18NBundle.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: arguments are a Luau array; the default locale is a host's.

-- Text for a locale, loaded from .properties files: named strings, each looked up in the bundle and then in its parents. For
-- a file handle "bundle" and the locale pt_BR the chain is bundle_pt_BR, bundle_pt and bundle, each if its file exists.
-- When only the base bundle fits, the default locale's chain is tried before it.
-- @author davebaol
--
-- The translation:
-- - A Locale is src/core/java/Locale.luau's, whose default is English until a host sets it.
-- - createBundle(file, locale?, encoding?) is Java's four: createBundle(file, encoding) too, told apart by its type.
-- - get(key) gives "???key???" for a missing key and get(key, def) gives def, told apart by how many arguments there are.
-- - format(key, args) and formatString(string, args) take their arguments as a Luau array: Java's format("wave", 5) is
--   format("wave", { 5 }).
local Locale = require("../../java/Locale")
local ObjectMap = require("../struct/ObjectMap")
local PropertiesUtils = require("./io/PropertiesUtils")
local Seq = require("../struct/Seq")
local Streams = require("./io/Streams")
local Strings = require("./Strings")
local TextFormatter = require("./TextFormatter")

local I18NBundle = {}
I18NBundle.__index = I18NBundle

type Fields = {
	parent: any, -- another I18NBundle, or nil
	locale: Locale.Locale,
	properties: ObjectMap.ObjectMap,
	formatter: TextFormatter.TextFormatter,
}
export type I18NBundle = typeof(setmetatable({} :: Fields, I18NBundle))

local DEFAULT_ENCODING = "UTF-8"
local ROOT_LOCALE = Locale.new("", "", "")
local simpleFormatter = false

-- Whether bundles use the simple message syntax (TextFormatter's). False by default.
function I18NBundle.getSimpleFormatter(): boolean
	return simpleFormatter
end

-- Takes effect for the bundles created after it.
function I18NBundle.setSimpleFormatter(enabled: boolean)
	simpleFormatter = enabled
end

-- An empty bundle with no keys.
function I18NBundle.createEmptyBundle(): I18NBundle
	return setmetatable({
		parent = nil,
		locale = ROOT_LOCALE,
		formatter = TextFormatter.new(Locale.ROOT, false),
		properties = ObjectMap.new(),
	}, I18NBundle)
end

local function getCandidateLocales(locale: Locale.Locale): Seq.Seq
	local language, country, variant = locale:getLanguage(), locale:getCountry(), locale:getVariant()
	local locales = Seq.new(4)
	if #variant > 0 then
		locales:add(locale)
	end
	if #country > 0 then
		locales:add(if locales:isEmpty() then locale else Locale.new(language, country))
	end
	if #language > 0 then
		locales:add(if locales:isEmpty() then locale else Locale.new(language))
	end
	locales:add(ROOT_LOCALE)
	return locales
end

local function getFallbackLocale(locale: Locale.Locale): Locale.Locale?
	local defaultLocale = Locale.getDefault()
	return if locale:equals(defaultLocale) then nil else defaultLocale
end

-- Whether the file can be opened. (Upstream found exists() unreliable.)
local function checkFileExistence(fh: any): boolean
	return (pcall(function()
		fh:read():close()
	end))
end

-- The base file's sibling for a locale: its name, "_" and the locale's parts, and ".properties".
local function toFileHandle(baseFileHandle: any, locale: Locale.Locale): any
	local name = baseFileHandle:name()
	if not locale:equals(ROOT_LOCALE) then
		local language = string.gsub(locale:getLanguage(), "in", "id")
		local country, variant = locale:getCountry(), locale:getVariant()
		if not (language == "" and country == "" and variant == "") then
			name ..= "_"
			if variant ~= "" then
				name ..= `{language}_{country}_{variant}`
			elseif country ~= "" then
				name ..= `{language}_{country}`
			else
				name ..= language
			end
		end
	end
	return baseFileHandle:sibling(name .. ".properties")
end

-- The bundle for exactly this locale, or nil if it has no file.
local function loadBundle(baseFileHandle: any, encoding: string, targetLocale: Locale.Locale): I18NBundle?
	local fileHandle = toFileHandle(baseFileHandle, targetLocale)
	if not checkFileExistence(fileHandle) then
		return nil
	end
	local properties = ObjectMap.new()
	local reader = fileHandle:reader(encoding)
	local ok, err = pcall(PropertiesUtils.load :: (...any) -> any, properties, reader)
	Streams.close(reader)
	if not ok then
		error(err, 0)
	end
	return setmetatable({
		parent = nil,
		locale = targetLocale,
		properties = properties,
		formatter = TextFormatter.new(targetLocale, not simpleFormatter),
	}, I18NBundle)
end

local function loadBundleChain(
	baseFileHandle: any,
	encoding: string,
	candidateLocales: Seq.Seq,
	candidateIndex: number,
	baseBundle: I18NBundle?
): I18NBundle?
	local targetLocale = candidateLocales:get(candidateIndex)
	local parent: I18NBundle? = nil
	if candidateIndex ~= candidateLocales.size - 1 then
		-- Load recursively the parent having the next candidate locale
		parent = loadBundleChain(baseFileHandle, encoding, candidateLocales, candidateIndex + 1, baseBundle)
	elseif baseBundle ~= nil and targetLocale:equals(ROOT_LOCALE) then
		return baseBundle
	end

	local bundle = loadBundle(baseFileHandle, encoding, targetLocale)
	if bundle ~= nil then
		bundle.parent = parent
		return bundle
	end
	return parent
end

-- Creates a bundle from a file handle, for a locale (the default one if not given) and an encoding (UTF-8). Errors if
-- there is no bundle for the handle at all.
function I18NBundle.createBundle(
	baseFileHandle: any,
	localeOrEncoding: (Locale.Locale | string)?,
	encodingOrNil: string?
): I18NBundle
	local locale: Locale.Locale
	local encoding = encodingOrNil or DEFAULT_ENCODING
	if type(localeOrEncoding) == "string" then
		locale = Locale.getDefault()
		encoding = localeOrEncoding
	else
		locale = localeOrEncoding or Locale.getDefault()
	end
	if baseFileHandle == nil then
		error("NullPointerException", 0)
	end

	local bundle: I18NBundle?
	local baseBundle: I18NBundle? = nil
	local targetLocale: Locale.Locale? = locale
	while targetLocale ~= nil do
		-- Create the candidate locales
		local candidateLocales = getCandidateLocales(targetLocale)

		-- Load the bundle and its parents recursively
		bundle = loadBundleChain(baseFileHandle, encoding, candidateLocales, 0, baseBundle)

		-- Check the loaded bundle (if any)
		if bundle ~= nil then
			local bundleLocale = bundle.locale
			local isBaseBundle = bundleLocale:equals(ROOT_LOCALE)
			if not isBaseBundle or bundleLocale:equals(locale) then
				-- Found the bundle for the requested locale
				break
			end
			if candidateLocales.size == 1 and bundleLocale:equals(candidateLocales:get(0)) then
				-- Found the bundle for the only candidate locale
				break
			end
			if baseBundle == nil then
				-- Store the base bundle and keep on processing the remaining fallback locales
				baseBundle = bundle
			end
		end

		-- Set next fallback locale
		targetLocale = getFallbackLocale(targetLocale)
	end

	if bundle == nil then
		if baseBundle == nil then
			-- No bundle found
			error(
				`MissingResourceException: Can't find bundle for base file handle {baseFileHandle:path()}, locale {locale:toString()}`,
				0
			)
		end
		-- Set the base bundle to be returned
		bundle = baseBundle
	end
	return bundle :: I18NBundle
end

-- The locale the bundle is really for, which may be a fallback from the one asked for.
function I18NBundle.getLocale(self: I18NBundle): Locale.Locale
	return self.locale
end

-- The string for the key, from this bundle or one of its parents. Without one, "???key???", or def if it is given (nil
-- counts).
function I18NBundle.get(self: I18NBundle, key: string, ...: string?): string
	if select("#", ...) > 0 then
		-- Java's get(String, String), which may return null.
		return if self:has(key) then self:get(key) else (...) :: any
	end
	local result = self.properties:get(key)
	if result == nil then
		if self.parent ~= nil then
			result = self.parent:get(key)
		end
		if result == nil then
			return "???" .. key .. "???"
		end
	end
	return result
end

function I18NBundle.getOrNull(self: I18NBundle, key: string): string?
	return if self:has(key) then self:get(key) else nil
end

function I18NBundle.getNotNull(self: I18NBundle, key: string): string
	local s = self:getOrNull(key)
	if s == nil then
		error(`MissingResourceException: No key with name "{key}" found!`, 0)
	end
	return s
end

-- The keys of this bundle, not of its parents.
function I18NBundle.getKeys(self: I18NBundle): any
	return self.properties:keys()
end

-- The bundle's own map, which may be changed.
function I18NBundle.getProperties(self: I18NBundle): ObjectMap.ObjectMap
	return self.properties
end

function I18NBundle.setProperties(self: I18NBundle, properties: ObjectMap.ObjectMap)
	self.properties = properties
end

-- Whether this bundle or one of its parents has the key.
function I18NBundle.has(self: I18NBundle, key: string): boolean
	if self.properties:containsKey(key) then
		return true
	end
	return self.parent ~= nil and self.parent:has(key)
end

-- The string for the key, with the arguments in its placeholders.
function I18NBundle.format(self: I18NBundle, key: string, args: { any }): string
	return self.formatter:format(self:get(key), args)
end

function I18NBundle.formatString(self: I18NBundle, text: string, args: { any }): string
	return self.formatter:format(text, args)
end

-- Format, but with a number with fixed decimal places.
function I18NBundle.formatFloat(self: I18NBundle, key: string, value: number, places: number): string
	return self.formatter:format(self:get(key), { Strings.fixed(value, places) })
end

-- Sets every string to the placeholder, so text that isn't localized stands out. For testing: nothing sets them back.
function I18NBundle.debug(self: I18NBundle, placeholder: string)
	for _, key in self.properties:keys() do
		self.properties:put(key, placeholder)
	end
end

function I18NBundle.getParent(self: I18NBundle): I18NBundle?
	return self.parent
end

return I18NBundle
