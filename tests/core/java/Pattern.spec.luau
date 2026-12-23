--!strict
-- Rodustry: original file (GPL-3.0).
-- java.util.regex as the port has it, against Java's own (tools/extract/VectorsNet.java): what each regex finds, takes in
-- its groups and matches whole in each text, or the message of what is wrong with it.
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local Pattern = require("../../../src/core/java/Pattern")

-- What a group that took no part gives: the vectors' null.
local NONE = "\0none"

local function text(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for i, item in value do
		parts[i] = text(item)
	end
	return `\{{table.concat(parts, "\1")}}`
end

local function result(regex: string, flags: number, expected: any): any
	local ok, pattern: any = pcall(Pattern.compile, regex, flags)
	if not ok then
		return if type(pattern) == "table" then pattern:getMessage() else pattern
	elseif type(expected) ~= "table" then
		return "compiled"
	end
	local out = {}
	for i, case in expected do
		local matcher = pattern:matcher(case[1])
		local finds = {}
		while matcher:find() do
			local groups = {}
			for group = 0, matcher:groupCount() do
				groups[group + 1] = matcher:group(group) or NONE
			end
			table.insert(finds, groups)
		end
		out[i] = { case[1], pattern:matcher(case[1]):matches(), finds } :: { any }
	end
	return out
end

return {
	["finds, matches and complains as Java does"] = function()
		local cases = json.decode(fs.readFile("data/upstream/vectors/net-regex.json"), { null = NONE })
		local wrong = {}
		for _, case in cases do
			local got, wanted = text(result(case[1], case[2], case[3])), text(case[3])
			if got ~= wanted then
				table.insert(wrong, `{case[1]} ({case[2]})\n  port {got}\n  Java {wanted}`)
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n", 1, math.min(#wrong, 10)))
	end,

	["a group is asked for by number or name, after a match"] = function()
		local matcher = Pattern.compile("(?<first>a)(b)?"):matcher("ca")
		assert.errors(function()
			matcher:group()
		end, "IllegalStateException: No match found")
		assert.truthy(matcher:find())
		assert.equal({ matcher:group(), matcher:group("first") }, { "a", "a" })
		assert.equal(matcher:group(2), nil)
		assert.errors(function()
			matcher:group(3)
		end, "IndexOutOfBoundsException: No group 3")
		assert.errors(function()
			matcher:group("other")
		end, "IllegalArgumentException: No group with name <other>")
	end,

	["what isn't ported says so"] = function()
		for _, regex in { "\\p{L}", "\\p{IsLatin}", "\\X", "\\Ga", "(?u)a", "(?x) a", "\\N{DIGIT ONE}" } do
			assert.errors(function()
				Pattern.compile(regex)
			end, "Pattern: not yet ported", regex)
		end
	end,
}
