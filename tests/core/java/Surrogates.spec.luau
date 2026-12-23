--!strict
-- Rodustry: original file (GPL-3.0).
-- A surrogate that isn't half of a pair, which a Java String can hold and UTF-8 can't, in Obj, JavaString, Integer and
-- Pattern, against Java's (data/upstream/vectors/surrogates.json, tools/extract/VectorsArcSurrogates.java).

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Integer = require("../../../src/core/java/Integer")
local JavaString = require("../../../src/core/java/JavaString")
local Obj = require("../../../src/core/java/Obj")
local Pattern = require("../../../src/core/java/Pattern")

local vectors = json.decode(fs.readFile("data/upstream/vectors/surrogates.json"))

return {
	["a text's chars, hash, order and case are Java's"] = function()
		local before = ""
		for _, row in vectors.texts do
			local s, name = row[1], string.format("%q", row[1])
			assert.equal(#Obj.utf16(s), row[2], `{name}'s length`)
			assert.equal(JavaString.length(s), row[2], `{name}'s length`)
			assert.equal(Obj.hashCode(s), row[3], `{name}'s hash`)
			assert.equal(JavaString.toLowerCase(s), row[4], `{name} in lower case`)
			assert.equal(JavaString.toUpperCase(s), row[5], `{name} in upper case`)
			assert.equal(Obj.compareTo(s, before), row[6], `{name} next to {string.format("%q", before)}`)
			before = s
		end
	end,

	["Integer.parseInt says what Java's does"] = function()
		for _, row in vectors.texts do
			local ok, value = pcall(Integer.parseInt, row[1])
			if type(row[7]) == "number" then
				assert.equal(value, row[7])
			else
				assert.equal(ok, false)
				assert.truthy(string.find(value :: any, row[7], 1, true), `{value} should say {row[7]}`)
			end
		end
	end,

	["a Pattern finds what Java's does"] = function()
		local halves = 0
		for _, row in vectors.finds do
			local found = {}
			local matcher = Pattern.compile(row[1]):matcher(row[2])
			local ok, thrown = pcall(function()
				while matcher:find() do
					table.insert(found, matcher:group() :: string)
				end
			end)
			if ok then
				assert.equal(found, row[3], string.format("%q in %q", row[1], row[2]))
			else
				-- The one thing Pattern leaves out, and says so.
				assert.equal(thrown, "Pattern: not yet ported (a back reference to half of a surrogate pair)")
				assert.equal(row[1], "(.)\\1")
				halves += 1
			end
		end
		assert.equal(halves, 6)
	end,
}
