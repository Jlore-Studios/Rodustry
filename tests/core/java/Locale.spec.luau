--!strict
-- Rodustry: original file (GPL-3.0).
-- What Locale calls the game's languages, held to Java's: data/upstream/vectors/locale-names.json, which
-- tools/extract/VectorsEditorLocales.java writes.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Locale = require("../../../src/core/java/Locale")
local localeData = require("../../../tools/locale-data")

local data = json.decode(fs.readFile("data/upstream/vectors/locale-names.json"))

local function locale(code: string): Locale.Locale
	local parts = string.split(code, "_")
	return Locale.new(parts[1], parts[2])
end

return {
	["each of the game's languages has Java's name in each of them"] = function()
		local n = 0
		for shown, names in data.names do
			for i, name in names do
				assert.equal(
					locale(data.locales[i]):getDisplayName(locale(shown)),
					name,
					`{data.locales[i]} in {shown}`
				)
				n += 1
			end
		end
		assert.equal(n, 36 * 37)
	end,

	["any other language errors, as it isn't ported"] = function()
		assert.errors(function()
			Locale.new("la"):getDisplayName(Locale.ENGLISH)
		end, "Not yet ported")
		assert.errors(function()
			Locale.ENGLISH:getDisplayName(Locale.new("la"))
		end, "Not yet ported")
	end,

	["LocaleNames is what the generator makes"] = function()
		assert.equal(fs.readFile(localeData.NAMES), localeData.generate())
	end,
}
