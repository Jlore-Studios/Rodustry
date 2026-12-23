--!strict
-- Rodustry: original file (GPL-3.0).
-- MapLocales against Java's (data/upstream/vectors/mod-locales.json, tools/extract/VectorsMod.java), and each content
-- type's class.
local assert = require("../../assert")
local json = require("../../../tools/json")
local fs = require("@lune/fs")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Json = require("../../../src/core/arc/util/serialization/Json")
local Jval = require("../../../src/core/arc/util/serialization/Jval") :: any
local Locale = require("../../../src/core/java/Locale")
local MapLocales = require("../../../src/core/type/MapLocales")

local vectors = json.decode(fs.readFile("data/upstream/vectors/mod-locales.json"))

local function read(): any
	return Json.new():fromJson(MapLocales, Jval.read(vectors.text):toString(Jval.Jformat.plain))
end

return {
	["it reads and writes as Java's, and a copy is its own"] = function()
		local map = read()
		assert.equal(getmetatable(map), MapLocales :: any)
		assert.equal(Json.new():toJson(map), vectors.json)
		local copy = map:copy()
		copy:get("en"):put("a", "changed")
		copy:remove("fr")
		assert.equal(Json.new():toJson(copy), vectors.copy)
		assert.equal(Json.new():toJson(map), vectors.json)
	end,

	["a property comes from the locale, then from English, then from the game"] = function()
		local map = read()
		local settings, bundle, default = Core.settings, Core.bundle, Locale.getDefault()
		local current = ""
		Core.settings = {
			getString = function(_self: any, _name: string): string
				return current
			end,
		}
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:getProperties():put("game", "the game's")
		Locale.setDefault(Locale.new("fr"))
		local ok, thrown = pcall(function()
			assert.equal(#vectors.reads, 48)
			for _, case in vectors.reads do
				current = case[1]
				local key, where = case[2], `{case[1]}, {case[2]}`
				assert.equal(MapLocales.currentLocale(), case[3], where)
				assert.equal(map:containsProperty(key), case[4], where)
				assert.equal(map:getProperty(key), case[5], where)
				assert.equal(map:getFormatted(key, {}), case[6], where)
				assert.equal(map:getFormatted(key, { "x@", 2 }), case[7], where)
			end
		end)
		Core.settings, Core.bundle = settings, bundle
		Locale.setDefault(default)
		if not ok then
			error(thrown, 0)
		end
	end,

	["each content type has Java's class"] = function()
		for i, type in ContentType.all do
			local class = type.contentClass
			assert.equal(if class ~= nil then class.name else nil, vectors.contentClasses[i], type.name)
		end
	end,
}
