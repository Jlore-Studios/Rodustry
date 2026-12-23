--!strict
-- Rodustry: original file (GPL-3.0).
-- java.text.NumberFormat and java.util.Locale (src/core/java): numbers in the locale of each of upstream's bundles, large
-- ones in English, and locales' codes and names, against Java's (data/upstream/vectors/numberformat.json).

local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local Locale = require("../../../src/core/java/Locale")
local Long = require("../../../src/core/java/Long")
local NumberFormat = require("../../../src/core/java/NumberFormat")

local vectors = json.decode(fs.readFile("data/upstream/vectors/numberformat.json"))

local scratch = buffer.create(8)
local function double(hex: string): number
	local hi, lo = Long.fromHex(hex)
	buffer.writeu32(scratch, 0, lo)
	buffer.writeu32(scratch, 4, hi)
	return buffer.readf64(scratch, 0)
end

return {
	["each bundle's locale writes numbers as Java does"] = function()
		local failures = {}
		for _, locale in vectors.locales do
			local format = NumberFormat.getInstance(Locale.new(locale.language, locale.country))
			for i, want in locale.results do
				local x = double(vectors.values[i])
				local got = format:format(x)
				if got ~= want then
					table.insert(failures, `{locale.locale} {calls.show(x)}: got {got}, Java {want}`)
				end
			end
		end
		assert.none(failures, "numbers")
	end,

	["large numbers have Java's digits"] = function()
		local failures = {}
		local format = NumberFormat.getInstance(Locale.ENGLISH)
		for _, case in vectors.large do
			local x = double(case[1])
			local got = format:format(x)
			if got ~= case[2] then
				table.insert(failures, `{calls.show(x)}: got {got}, Java {case[2]}`)
			end
		end
		assert.none(failures, "numbers")
	end,

	["a locale without its symbols errors"] = function()
		assert.errors(function()
			NumberFormat.getInstance(Locale.new("ar"))
		end, "Not yet ported")
	end,

	["locales' codes and names are Java's"] = function()
		for _, case in vectors.names do
			local locale = Locale.new(table.unpack(case.args))
			assert.equal(locale:getLanguage(), case.language)
			assert.equal(locale:getCountry(), case.country)
			assert.equal(locale:getVariant(), case.variant)
			assert.equal(locale:toString(), case.string)
			assert.truthy(locale:equals(Locale.new(case.language, case.country, case.variant)))
		end
		assert.truthy(not Locale.new("en"):equals(Locale.new("en", "US")))
		assert.truthy(not Locale.new("en"):equals(Locale.new("fr")))
		assert.truthy(not Locale.new("en"):equals(Locale.new("en", "", "x")))
		assert.truthy(not Locale.new("en"):equals("en"))
	end,

	["the default locale is a host's to set, and hashing one errors"] = function()
		assert.equal(Locale.getDefault():toString(), "en")
		Locale.setDefault(Locale.new("fr"))
		assert.equal(Locale.getDefault():toString(), "fr")
		Locale.setDefault(Locale.ENGLISH)
		assert.errors(function()
			Locale.ENGLISH:hashCode()
		end, "Not yet ported")
	end,
}
