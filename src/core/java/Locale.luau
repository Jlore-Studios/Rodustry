--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.Locale, for what upstream does with one: new Locale(language, country, variant), whose codes come out as
-- Java 17 and later write them (the language in lower case, the country in upper case, and the languages ISO renamed by
-- their new names, "id" for "in"), getLanguage, getCountry, getVariant, equals, toString, getDisplayName among the game's
-- languages (LocaleNames), and the default locale.
--
-- Java's default is the system's. Here it is English until a host sets the player's with setDefault. A locale has no
-- hashCode: Java's isn't ported, and a map of locales would iterate in another order, so hashing one errors.
local LocaleNames = require("./LocaleNames")

local Locale = {}
Locale.__index = Locale

type Fields = { language: string, country: string, variant: string }
export type Locale = typeof(setmetatable({} :: Fields, Locale))

local RENAMED = table.freeze({ iw = "he", ["in"] = "id", ji = "yi" })

function Locale.new(language: string, country: string?, variant: string?): Locale
	local lower = string.lower(language)
	return setmetatable({
		language = RENAMED[lower] or lower,
		country = string.upper(country or ""),
		variant = variant or "",
	}, Locale)
end

function Locale.getLanguage(self: Locale): string
	return self.language
end

function Locale.getCountry(self: Locale): string
	return self.country
end

function Locale.getVariant(self: Locale): string
	return self.variant
end

function Locale.equals(self: Locale, other: any): boolean
	return type(other) == "table"
		and getmetatable(other) == Locale
		and other.language == self.language
		and other.country == self.country
		and other.variant == self.variant
end

function Locale.hashCode(_self: Locale): number
	error("Not yet ported: Locale.hashCode", 2)
end

-- "en", "pt_BR", "ja__XX", and "" for the root locale, or for one with nothing but a variant.
function Locale.toString(self: Locale): string
	local result = self.language
	local hasLanguage, hasCountry, hasVariant = self.language ~= "", self.country ~= "", self.variant ~= ""
	if hasCountry or (hasLanguage and hasVariant) then
		result ..= "_" .. self.country
	end
	if hasVariant and (hasLanguage or hasCountry) then
		result ..= "_" .. self.variant
	end
	return result
end

-- The names in a language, by the code of each, once they've been asked for.
local namesIn: { [string]: { [string]: string } } = {}

-- What the locale is called in another's language. A language that Java has no names in has English's, and here so has the
-- root, where Java has the names in its default. Both must be the game's: any other's name isn't ported.
function Locale.getDisplayName(self: Locale, inLocale: Locale): string
	local shown, code = inLocale:toString(), self:toString()
	local names = namesIn[shown]
	if names == nil then
		local row = LocaleNames.NAMES[shown]
		if row == nil then
			error(`Not yet ported: Locale.getDisplayName in {shown}`, 2)
		end
		names = {}
		local called = string.split(row, "|")
		for i, locale in string.split(LocaleNames.LOCALES, "|") do
			names[locale] = called[i]
		end
		namesIn[shown] = names
	end
	return names[code] or error(`Not yet ported: Locale.getDisplayName of {code}`, 2)
end

Locale.__tostring = Locale.toString

Locale.ENGLISH = Locale.new("en")
Locale.ROOT = Locale.new("")

local default = Locale.ENGLISH

function Locale.getDefault(): Locale
	return default
end

function Locale.setDefault(newLocale: Locale)
	default = newLocale
end

return Locale
