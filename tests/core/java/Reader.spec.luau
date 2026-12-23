--!strict
-- Rodustry: original file (GPL-3.0).
-- java.io's readers and writers (src/core/java): scripts of reads and readLines over texts through a StringReader and a
-- BufferedReader, and bytes decoded by an InputStreamReader, against Java's (data/upstream/vectors/readers.json). A
-- writer's and a closed reader's behavior is tested here.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local BufferedReader = require("../../../src/core/java/BufferedReader")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local InputStreamReader = require("../../../src/core/java/InputStreamReader")
local JavaString = require("../../../src/core/java/JavaString")
local Reader = require("../../../src/core/java/Reader")
local StringReader = require("../../../src/core/java/StringReader")
local StringWriter = require("../../../src/core/java/StringWriter")

local vectors = json.decode(fs.readFile("data/upstream/vectors/readers.json"))

local function bytesOf(text: string): any
	return ByteArrayInputStream.new(buffer.fromstring(text))
end

local function open(case: any): any
	if case.kind == "string" then
		return StringReader.new(case.text)
	elseif case.kind == "buffered" then
		return BufferedReader.new(StringReader.new(case.text), case.size)
	end
	return BufferedReader.new(InputStreamReader.new(bytesOf(case.text), "UTF-8"), case.size)
end

return {
	["reads and lines are Java's"] = function()
		local failures = {}
		for c, case in vectors.scripts do
			local reader = open(case)
			for s, step in case.steps do
				local got: any
				local want: any
				if step[1] == "read" then
					got, want = reader:read(), step[2]
				elseif step[1] == "line" then
					got, want = reader:readLine(), step[2]
				else
					local into = buffer.create(10)
					local count = reader:read(into, step[2], step[3])
					got = `{count} {JavaString.fromChars(into, step[2], math.max(count, 0))}`
					want = `{step[4]} {step[5]}`
				end
				if got ~= want then
					table.insert(
						failures,
						string.format(
							"%d (%s), step %d, %s: got %q, Java %q",
							c,
							case.kind,
							s,
							step[1],
							`{got}`,
							`{want}`
						)
					)
					break
				end
			end
		end
		assert.none(failures, "scripts")
	end,

	["bytes decode as Java's do"] = function()
		local bytes = "a\195\169\128\255\n\228\184\173\228"
		for _, case in vectors.decoded do
			local ok, got = pcall(function()
				return InputStreamReader.new(bytesOf(bytes), case.charset):readAll()
			end)
			if case.error then
				assert.equal(got, `{string.match(case.error, "[^.]+$")}: {case.message}`)
			else
				assert.truthy(ok, `{case.charset}: {got}`)
				assert.equal(got, case.out, case.charset)
			end
		end
	end,

	["a charset Java has and the port hasn't errors"] = function()
		assert.errors(function()
			InputStreamReader.new(bytesOf(""), "UTF-16")
		end, "ot yet ported")
	end,

	["a closed reader can't be read"] = function()
		for _, reader: any in { StringReader.new("a"), BufferedReader.new(StringReader.new("a")) } do
			assert.equal(reader:read(), 97)
			reader:close()
			assert.errors(function()
				reader:read()
			end, "IOException")
		end
	end,

	["instanceOf follows the classes"] = function()
		local reader = BufferedReader.new(StringReader.new(""))
		assert.truthy(Reader.instanceOf(reader))
		assert.truthy(Reader.instanceOf(reader, BufferedReader))
		assert.truthy(not Reader.instanceOf(reader, StringReader))
		assert.truthy(not Reader.instanceOf({}))
		assert.truthy(not Reader.instanceOf("a"))
	end,

	["a string writer collects chars, strings and parts of them"] = function()
		local writer: any = StringWriter.new()
		writer:write(97)
		writer:write("bc")
		writer:write("xdéy", 1, 2)
		local chars = JavaString.toChars("12345")
		writer:write(chars, 1, 3)
		assert.truthy(writer:append("!") == writer)
		writer:flush()
		writer:close()
		assert.equal(writer:toString(), "abcdé234!")
	end,
}
