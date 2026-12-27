--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.io.PropertiesUtils against Java's (data/upstream/vectors/properties.json): what load reads of 1500-odd texts,
-- entries in the map's order and errors included, and what store writes.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local ObjectMap = require("../../../../../src/core/arc/struct/ObjectMap")
local PropertiesUtils = require("../../../../../src/core/arc/util/io/PropertiesUtils")
local StringReader = require("../../../../../src/core/java/StringReader")
local StringWriter = require("../../../../../src/core/java/StringWriter")

local vectors = json.decode(fs.readFile("data/upstream/vectors/properties.json"))

local function entries(map: any): string
	local out = {}
	for _, entry in map do
		table.insert(out, `{entry.key}\0{entry.value}`)
	end
	return table.concat(out, "\1")
end

local function wanted(case: any): string
	if case.error then
		return `{string.match(case.error, "[^.]+$")}: {case.message}`
	elseif type(case.out) == "string" then
		return case.out
	end
	local out = {}
	for i, pair in case.out do
		out[i] = `{pair[1]}\0{pair[2]}`
	end
	return table.concat(out, "\1")
end

return {
	["load reads what Java reads"] = function()
		local failures = {}
		for _, case in vectors.load do
			local ok, got = pcall(function()
				local map = ObjectMap.new()
				PropertiesUtils.load(map, StringReader.new(case.text))
				return entries(map)
			end)
			if ok ~= (case.error == nil) or got ~= wanted(case) then
				table.insert(failures, string.format("%q: got %q, Java %q", case.text, tostring(got), wanted(case)))
			end
		end
		assert.none(failures, "texts")
	end,

	-- With "\r\n" each char is looked at, with "\n" most lines are taken as they are.
	["the game's own texts are the same however they are read"] = function()
		-- A checkout on Windows has "\r\n" already.
		local text = string.gsub(fs.readFile("upstream/mindustry/core/assets/bundles/bundle.properties"), "\r\n", "\n")
		local function read(from: string): string
			local map = ObjectMap.new()
			PropertiesUtils.load(map, StringReader.new(from))
			assert.truthy(map.size > 2000)
			return entries(map)
		end
		assert.truthy(read(text) == read((string.gsub(text, "\n", "\r\n"))))
	end,

	["store writes what Java writes"] = function()
		local failures = {}
		for _, case in vectors.store do
			local map = ObjectMap.new()
			for _, pair in case.map do
				map:put(pair[1], pair[2])
			end
			local writer = StringWriter.new()
			PropertiesUtils.store(map, writer, case.comment, case.date)
			if writer:toString() ~= wanted(case) then
				table.insert(failures, string.format("got %q, Java %q", writer:toString(), wanted(case)))
			end
		end
		assert.none(failures, "maps")
	end,

	["neither takes nothing"] = function()
		assert.errors(function()
			PropertiesUtils.load(nil :: any, StringReader.new(""))
		end, "ObjectMap cannot be null")
		assert.errors(function()
			PropertiesUtils.load(ObjectMap.new(), nil)
		end, "Reader cannot be null")
	end,
}
