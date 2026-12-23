--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.I18NBundle over upstream's own bundles (upstream/mindustry, which tools/fetch-upstream.sh gets), against what
-- Java loads of them: each locale's chain of bundles, the size of each, and a digest of its entries in the order they
-- iterate, then some formatted strings by their hashes (data/upstream/vectors/properties.json). Their text stays
-- upstream's.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local ByteArrayInputStream = require("../../../../src/core/java/ByteArrayInputStream")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local InputStreamReader = require("../../../../src/core/java/InputStreamReader")
local Locale = require("../../../../src/core/java/Locale")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")

local vectors = json.decode(fs.readFile("data/upstream/vectors/properties.json"))
local DIRECTORY = "upstream/mindustry/core/assets/bundles/"

-- The parts of a file handle a bundle uses, over a table of files or, without one, upstream's folder.
local function handle(name: string, files: { [string]: string }?): any
	local self = {}
	local function contents(): string
		local text = if files
			then files[name]
			elseif fs.isFile(DIRECTORY .. name) then fs.readFile(DIRECTORY .. name)
			else nil
		if text == nil then
			error(`File not found: {name}`, 0)
		end
		return text
	end
	function self.name(_: any): string
		return name
	end
	function self.path(_: any): string
		return name
	end
	function self.sibling(_: any, other: string): any
		return handle(other, files)
	end
	function self.read(_: any): any
		return ByteArrayInputStream.new(buffer.fromstring(contents()))
	end
	function self.reader(_: any, charset: string): any
		return InputStreamReader.new(self:read(), charset)
	end
	return self
end

local function digest(map: any): number
	local h = 1
	for _, entry in map do
		h = Num.int32(31 * h + Obj.hashCode(entry.key))
		h = Num.int32(31 * h + Obj.hashCode(entry.value))
	end
	return h
end

local function withDefault(language: string, run: () -> ())
	local before = Locale.getDefault()
	Locale.setDefault(Locale.new(language))
	local ok, e = pcall(run :: () -> any)
	Locale.setDefault(before)
	if not ok then
		error(e, 0)
	end
end

return {
	["upstream's bundles load as Java loads them"] = function()
		for _, case in vectors.bundles do
			withDefault(case.default, function()
				local where = `{table.concat(case.locale, "_")}, default {case.default}`
				local bundle = I18NBundle.createBundle(handle("bundle"), Locale.new(table.unpack(case.locale)))
				local chain: { any } = {}
				local at = bundle :: any
				while at ~= nil do
					table.insert(
						chain,
						{ at:getLocale():toString(), at:getProperties().size, digest(at:getProperties()) } :: { any }
					)
					at = at:getParent()
				end
				assert.equal(chain, case.chain, where)

				local formats: { any } = {}
				for _, key in { "wave", "wave.enemies", "stat.health", "no.such.key", "save.wave", "unit.seconds" } do
					table.insert(formats, Obj.hashCode(bundle:format(key, { 1234567.5, "x" } :: { any })))
					table.insert(formats, Obj.hashCode(bundle:get(key, "?")))
				end
				table.insert(formats, bundle:formatFloat("no.such.key", 1.25, 1))
				table.insert(formats, bundle:formatString("{0} {1}", { 1234567, 0.25 }))
				assert.equal(formats, case.formats, where)
			end)
		end
	end,

	["strings are looked up in the bundle, then its parents"] = function()
		local files = {
			["b.properties"] = "a=base a\nb=base b {0}\nc=base c",
			["b_fr.properties"] = "a=fr a\nb=fr b {0}",
			["b_fr_CA.properties"] = "a=ca a",
		}
		local bundle = I18NBundle.createBundle(handle("b", files), Locale.new("fr", "CA"))
		assert.equal(bundle:get("a"), "ca a")
		assert.equal(bundle:format("b", { "x" }), "fr b x")
		assert.equal(bundle:get("c"), "base c")
		assert.equal(bundle:get("d"), "???d???")
		assert.equal(bundle:get("d", "none"), "none")
		assert.equal(bundle:getOrNull("d"), nil)
		assert.equal(bundle:getNotNull("c"), "base c")
		assert.errors(function()
			bundle:getNotNull("d")
		end, "d")
		assert.truthy(bundle:has("c"))
		assert.truthy(not bundle:has("d"))
		local keys = {}
		for _, key in bundle:getKeys() do
			table.insert(keys, key)
		end
		assert.equal(keys, { "a" })
		bundle:debug("?")
		assert.equal(bundle:get("a"), "?")
		-- its parents keep theirs
		assert.equal(bundle:get("c"), "base c")
	end,

	["no file at all errors, and the empty bundle has nothing"] = function()
		assert.errors(function()
			I18NBundle.createBundle(handle("b", {}), Locale.new("fr"))
		end, "MissingResourceException")
		local empty = I18NBundle.createEmptyBundle()
		assert.equal(empty:get("a"), "???a???")
		assert.truthy(not empty:has("a"))
	end,

	["the simple syntax applies to the bundles made after it's set"] = function()
		local files = { ["b.properties"] = "n={0}" }
		assert.equal(I18NBundle.getSimpleFormatter(), false)
		local full = I18NBundle.createBundle(handle("b", files), Locale.new("en"))
		I18NBundle.setSimpleFormatter(true)
		local simple = I18NBundle.createBundle(handle("b", files), Locale.new("en"))
		I18NBundle.setSimpleFormatter(false)
		assert.equal(full:format("n", { 12345 }), "12,345")
		assert.equal(simple:format("n", { 12345 }), "12345")
	end,
}
