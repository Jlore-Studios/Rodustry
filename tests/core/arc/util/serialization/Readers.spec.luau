--!strict
-- Rodustry: original file (GPL-3.0).
-- What Arc's JSON is read from and written to, readers, streams, writers and files, and what Double.parseDouble and
-- Float.parseFloat make of text, against Java's: data/upstream/vectors/jsonio.json, from
-- tools/extract/VectorsArcReaders.java, whose header says what it holds.
local fs = require("@lune/fs")
local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local BaseJsonReader = require("../../../../../src/core/arc/util/serialization/BaseJsonReader")
local ByteArrayOutputStream = require("../../../../../src/core/java/ByteArrayOutputStream")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local Fi = require("../../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../../src/core/java/FileSystem")
local FloatingDecimal = require("../../../../../src/core/java/FloatingDecimal")
local InputStream = require("../../../../../src/core/java/InputStream")
local JavaString = require("../../../../../src/core/java/JavaString")
local Json = require("../../../../../src/core/arc/util/serialization/Json")
local JsonReader = require("../../../../../src/core/arc/util/serialization/JsonReader")
local JsonValue = require("../../../../../src/core/arc/util/serialization/JsonValue")
local JsonWriter = require("../../../../../src/core/arc/util/serialization/JsonWriter")
local Jval = require("../../../../../src/core/arc/util/serialization/Jval")
local Num = require("../../../../../src/core/java/Num")
local Reader = require("../../../../../src/core/java/Reader")
local StringReader = require("../../../../../src/core/java/StringReader")
local StringWriter = require("../../../../../src/core/java/StringWriter")
local Throwable = require("../../../../../src/core/java/Throwable")
local UBJsonReader = require("../../../../../src/core/arc/util/serialization/UBJsonReader")
local Writer = require("../../../../../src/core/java/Writer")

local vectors = json.decode(fs.readFile("data/upstream/vectors/jsonio.json"))

local DIR = "/at"
local OutputType = JsonWriter.OutputType
local TYPES = { OutputType.json, OutputType.javascript, OutputType.minimal }
local FORMATS = { Jval.Jformat.plain, Jval.Jformat.minimal, Jval.Jformat.formatted, Jval.Jformat.hjson }

-- An error as the vectors write one.
local function describe(thrown: any): string
	local out = "!"
	local e: any = Throwable.of(thrown)
	for i = 0, 2 do
		if e == nil then
			break
		end
		if i > 0 then
			out ..= " < "
		end
		out ..= `{Throwable.simpleName(e.className)}: {e:getMessage() or "null"}`
		e = e:getCause()
	end
	return (string.gsub(out, DIR .. "/", "@/"))
end

local function attempt(get: () -> any): string
	local ok, result = pcall(get)
	return if ok then tostring(result) else describe(result)
end

local function quote(value: any): string
	return if type(value) == "string" then string.format("%q", value) else tostring(value)
end

-- Without the cause of an ArcRuntimeException, which is a string in the port and has none.
local function causeless(text: any): any
	return if type(text) == "string" and string.sub(text, 1, 1) == "!"
		then (string.gsub(text, "(ArcRuntimeException: .-) < %w+: .*", "%1"))
		else text
end

local function check(failures: { string }, name: string, got: any, want: any)
	got, want = causeless(got), causeless(want)
	if got ~= want then
		table.insert(failures, `{name}: expected {quote(want)}, got {quote(got)}`)
	end
end

local function report(failures: { string })
	if #failures > 0 then
		error(`{#failures} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 8))}`, 0)
	end
end

local scratch = buffer.create(8)

local function doubleBits(x: number): string
	if x ~= x then
		return "7ff8000000000000"
	end
	buffer.writef64(scratch, 0, x)
	local hi, lo = buffer.readu32(scratch, 4), buffer.readu32(scratch, 0)
	return if hi == 0 then string.format("%x", lo) else string.format("%x%08x", hi, lo)
end

local function floatBits(x: number): string
	if x ~= x then
		return "7fc00000"
	end
	buffer.writef32(scratch, 0, x)
	assert.equal(buffer.readf32(scratch, 0), x, "a float")
	return string.format("%x", buffer.readu32(scratch, 0))
end

local function fromHex(hex: string): buffer
	local bytes = string.gsub(hex, "..", function(pair)
		return string.char(tonumber(pair, 16) :: number)
	end)
	return buffer.fromstring(bytes)
end

-- A Reader that gives a few chars at a time, and an IOException after limit of them.
local Slow: any = setmetatable({}, Reader)
Slow.__index = Slow

function Slow.new(text: string, limit: number): any
	local chars, count = JavaString.toChars(text)
	return setmetatable({ chars = chars, count = count, limit = limit, at = 0, closed = false }, Slow)
end

function Slow.read(self: any, cbuf: buffer?, off: number?, len: number?): number
	if cbuf == nil or off == nil or len == nil then
		return Reader.read(self, cbuf, off, len)
	end
	if self.limit >= 0 and self.at >= self.limit then
		error("IOException: broken", 0)
	elseif self.at >= self.count then
		return -1
	end
	local n = math.min(7, len, self.count - self.at)
	buffer.copy(cbuf, 2 * off, self.chars, 2 * self.at, 2 * n)
	self.at += n
	return n
end

function Slow.close(self: any)
	self.closed = true
end

-- A stream that gives an EOFException after limit bytes.
local Bytes: any = setmetatable({}, InputStream)
Bytes.__index = Bytes

function Bytes.new(bytes: buffer, limit: number): any
	return setmetatable({ bytes = bytes, limit = limit, at = 0, closed = false }, Bytes)
end

function Bytes.read(self: any, b: buffer?, off: number?, len: number?): number
	if self.limit >= 0 and self.at >= self.limit then
		error(if self.limit % 2 == 0 then "EOFException" else "EOFException: cut", 0)
	end
	local left = buffer.len(self.bytes) - self.at
	if b == nil then
		if left == 0 then
			return -1
		end
		self.at += 1
		return buffer.readu8(self.bytes, self.at - 1)
	end
	local from = off or 0
	local n = math.min(len or buffer.len(b), left)
	if self.limit >= 0 then
		n = math.min(n, self.limit - self.at)
	end
	if left == 0 then
		return -1
	end
	buffer.copy(b, from, self.bytes, self.at, n)
	self.at += n
	return n
end

function Bytes.available(self: any): number
	return buffer.len(self.bytes) - self.at
end

function Bytes.close(self: any)
	self.closed = true
end

-- A Writer that keeps what it's told, and an IOException at the write after limit chars.
local Log: any = setmetatable({}, Writer)
Log.__index = Log

function Log.new(limit: number?): any
	return setmetatable({ log = "", limit = limit or -1, count = 0 }, Log)
end

function Log.writeString(self: any, s: string)
	if self.limit >= 0 and self.count >= self.limit then
		error("IOException: full", 0)
	end
	self.count += select(2, JavaString.toChars(s))
	self.log ..= s
end

function Log.flush(self: any)
	self.log ..= "<flush>"
end

function Log.close(self: any)
	self.log ..= "<close>"
end

local Thing: any = {}
Thing.__index = Thing

-- What each op does, from op 0 on.
local OPS: { (any) -> () } = {
	function(j)
		j:writeObjectStart()
	end,
	function(j)
		j:writeObjectStart("o")
	end,
	function(j)
		j:writeArrayStart()
	end,
	function(j)
		j:writeArrayStart("a")
	end,
	function(j)
		j:writeObjectEnd()
	end,
	function(j)
		j:writeArrayEnd()
	end,
	function(j)
		j:writeValueNamed("n", 7, "int")
	end,
	function(j)
		j:writeValue(`some {utf8.char(0xe9)} "text"`, "string")
	end,
	function(_j)
		error("IllegalArgumentException: stop", 0)
	end,
	function(j)
		j:getWriter():write(" raw ")
	end,
	function(j)
		j:getWriter():flush()
	end,
	function(j)
		j:getWriter():name("named")
	end,
}

local last = ""

local function newJson(outputType: any): any
	local j = Json.new(outputType)
	j:setSerializer(Thing, {
		write = function(self: any, thing: any, _known: any)
			for _, op in thing.ops do
				local ok, thrown = pcall(OPS[op + 1], self)
				if not ok then
					-- Java's vectors rethrow a writer's own IOException as a RuntimeException.
					if op >= 9 and Throwable.isIOException(thrown) then
						local cause = Throwable.of(thrown)
						error(Throwable.new("java.lang.RuntimeException", cause:toString(), cause), 0)
					end
					error(thrown, 0)
				end
			end
		end,
		read = function(_self: any, data: any, _type: any): any
			if data:isString() then
				error("IllegalArgumentException: a string", 0)
			end
			last = data:toJson(OutputType.json) or "null"
			return nil
		end,
	})
	return j
end

local function thing(get: () -> any): string
	last = ""
	return attempt(function()
		get()
		return last
	end)
end

local function valueText(v: any): string
	return if v == nil then "none" else `{v:toJson(OutputType.json) or "null"}|{v:toString()}`
end

local function units(text: string): { number }
	local chars, count = JavaString.toChars(text)
	local out = {}
	for i = 0, count - 1 do
		table.insert(out, buffer.readu16(chars, 2 * i))
	end
	return out
end

local function withFiles(run: () -> ())
	local system = FileSystem.current
	FileSystem.current = FileSystem.memory()
	local ok, thrown = pcall(run)
	FileSystem.current = system
	if not ok then
		error(thrown, 0)
	end
end

return {
	-- A platform's own may round otherwise: Windows' gave the double beside Java's.
	["text is read without the platform's functions for it"] = function()
		for line in string.gmatch(fs.readFile("src/core/java/FloatingDecimal.luau"), "[^\n]+") do
			local code = string.gsub(line, "%-%-.*$", "")
			for _, name in
				{ "tonumber", "math%.frexp", "math%.ldexp", "math%.log", "math%.exp", "math%.pow", "%w %^ %w" }
			do
				assert.equal(string.find(code, name), nil, line)
			end
		end
	end,
	["a power of ten is the double nearest it"] = function()
		for n = -340, 320 do
			assert.equal(FloatingDecimal.pow10(n), FloatingDecimal.parseDouble(`1e{n}`), tostring(n))
		end
		assert.equal(FloatingDecimal.pow10(23), 1e23)
		assert.equal(FloatingDecimal.pow10(-1), 0.1)
	end,
	["text is the double and the float Java's parsers give, or their error"] = function()
		assert.equal(#vectors.numbers, 4000)
		local failures: { string } = {}
		for _, case in vectors.numbers do
			local text, double, float = case[1], case[2], case[3]
			check(
				failures,
				`double {quote(text)}`,
				attempt(function()
					return doubleBits(FloatingDecimal.parseDouble(text))
				end),
				double
			)
			check(
				failures,
				`float {quote(text)}`,
				attempt(function()
					return floatBits(FloatingDecimal.parseFloat(text))
				end),
				float
			)
			local f = Num.parseFloat(text)
			check(
				failures,
				`Num {quote(text)}`,
				if f == nil then "!" else floatBits(f),
				if string.sub(float, 1, 1) == "!" then "!" else float
			)
			local value = JsonValue.newString(text)
			check(
				failures,
				`asDouble {quote(text)}`,
				attempt(function()
					return doubleBits(value:asDouble())
				end),
				double
			)
			check(
				failures,
				`asFloat {quote(text)}`,
				attempt(function()
					return floatBits(value:asFloat())
				end),
				float
			)
		end
		report(failures)
	end,

	["JSON reads from readers, streams and files as Java's does, and fails as it does"] = function()
		assert.equal(#vectors.reads, 500)
		local failures: { string } = {}
		withFiles(function()
			for n, case in vectors.reads do
				local data, limit, from, want = fromHex(case[1]), case[2], case[3], case[4]
				local text = JavaString.fromBytes(buffer.tostring(data))
				local j = newJson(OutputType.json)
				local file = Fi.new(`{DIR}/f{n - 1}.json`)
				if (from == 2 or from == 4) and limit < 0 then
					file:writeBytes(data, false)
				end
				local got = {}
				-- Reads the source, and adds whether it was closed.
				local function read(make: (any, number) -> any, input: any, how: (any) -> any, asThing: boolean?)
					local source = make(input, limit)
					local result = (if asThing then thing else attempt)(function()
						return how(source)
					end)
					table.insert(got, result)
					table.insert(got, tostring(source.closed))
				end
				local function jsonValue(source: any): string
					return valueText(JsonReader.new():parse(source))
				end
				local function ubjsonValue(source: any): string
					return valueText(UBJsonReader.new():parse(source))
				end
				if from == 0 then
					read(Slow.new, text, jsonValue)
					read(Slow.new, text, function(source)
						j:fromJson(Thing, source)
					end, true)
					read(Slow.new, text, function(source)
						return Jval.read(source):toString()
					end)
					table.insert(
						got,
						thing(function()
							j:fromJson(Thing, text)
						end)
					)
					table.insert(
						got,
						thing(function()
							j:fromJsonUnits(Thing, Thing, units(`[{text}]`), 1, #units(text))
						end)
					)
				elseif from == 1 then
					read(Bytes.new, data, jsonValue)
					read(Bytes.new, data, function(source)
						j:fromJson(Thing, nil, source)
					end, true)
				elseif from == 2 then
					table.insert(
						got,
						attempt(function()
							return jsonValue(file)
						end)
					)
					table.insert(
						got,
						thing(function()
							j:fromJson(Thing, file)
						end)
					)
					table.insert(
						got,
						thing(function()
							j:fromJson(Thing, nil, file)
						end)
					)
				elseif from == 3 then
					read(Bytes.new, data, ubjsonValue)
					read(Bytes.new, data, function(source)
						return ubjsonValue(DataInputStream.new(source))
					end)
					read(Bytes.new, data, function(source)
						return valueText(UBJsonReader.new():parseWihoutClosing(DataInputStream.new(source)))
					end)
				else
					table.insert(
						got,
						attempt(function()
							return ubjsonValue(file)
						end)
					)
				end
				assert.equal(#got, #want)
				for i, result in got do
					check(failures, `read {n - 1}.{i} {quote(text)} {limit}`, result, want[i])
				end
			end
		end)
		report(failures)
	end,

	["JSON writes to strings, writers and files as Java's does, and leaves what it does when it fails"] = function()
		assert.equal(#vectors.writes, 660)
		local failures: { string } = {}
		withFiles(function()
			for n, case in vectors.writes do
				if case[3] == 6 then
					local text, k = case[1], case[2]
					local a, b = Log.new(), Log.new()
					local jval = attempt(function()
						local v = Jval.read(text)
						if k % 5 == 4 then
							v:writeTo(a)
						else
							v:writeTo(a, FORMATS[k % 5 + 1])
						end
						return "ok"
					end)
					local value = attempt(function()
						local v: any = JsonReader.new():parse(text)
						v:prettyPrint(TYPES[k % 3 + 1], b)
						return "ok"
					end)
					check(failures, `Jval {text}`, jval, case[4])
					check(failures, `Jval {text} wrote`, a.log, case[5])
					check(failures, `JsonValue {text}`, value, case[6])
					check(failures, `JsonValue {text} wrote`, b.log, case[7])
					continue
				end
				local how, limit = case[3], case[4]
				local object = setmetatable({ ops = case[1] }, Thing)
				local j = newJson(TYPES[case[2] + 1])
				local log = Log.new(limit)
				local file = Fi.new((string.gsub(case[5], "^@", DIR)))
				local wrote = ""
				local got = attempt(function(): any
					if how == 0 then
						return j:toJson(object)
					elseif how == 1 then
						j:toJson(object, log)
					elseif how == 2 then
						j:toJson(object, Thing, log)
					elseif how == 3 then
						j:toJson(object, file)
					elseif how == 4 then
						j:toJson(object, Thing, nil, file)
					else
						local bytes = ByteArrayOutputStream.new()
						local ok, thrown = pcall(j.toUBJson, j, object, Thing, bytes)
						wrote = string.rep("?", bytes:size())
						if not ok then
							error(thrown, 0)
						end
					end
					return "ok"
				end)
				if how == 1 or how == 2 then
					wrote = log.log
				elseif how == 3 or how == 4 then
					wrote = if file:exists() and not file:isDirectory() then file:readString("UTF-8") else "none"
				end
				local name = `write {n - 1} {table.concat(case[1], " ")} {how} {limit}`
				check(failures, name, got, case[6])
				check(failures, `{name} wrote`, wrote, case[7])
				check(failures, `{name} writer`, j:getWriter() == nil, case[8])
			end
		end)
		report(failures)
	end,

	["a JsonWriter is a Writer, over a Writer or a function"] = function()
		local out = StringWriter.new()
		local w = JsonWriter.new(out)
		assert.equal(Writer.instanceOf(w), true)
		assert.equal(w:getWriter(), out)
		w:array()
		w:append("x"):write("y")
		w:close()
		assert.equal(out:toString(), "[xy]")

		local pieces = {}
		local function sink(text: string)
			table.insert(pieces, text)
		end
		w = JsonWriter.new(sink)
		assert.equal(w:getWriter(), sink)
		w:object()
		w:close()
		assert.equal(table.concat(pieces), "{}")
	end,

	["a reader's parse(Fi) reads the file's stream by default"] = function()
		withFiles(function()
			local file = Fi.new(`{DIR}/x.json`)
			file:writeString("[1, 2]")
			local value: any = BaseJsonReader.parseFi(JsonReader.new(), file)
			assert.equal(value:asIntArray(), { 1, 2 })
		end)
	end,

	["a file that's there is written over"] = function()
		withFiles(function()
			local file = Fi.new(`{DIR}/y.json`)
			file:writeString("something longer than what follows")
			Json.new(OutputType.json):toJson("x", "string", file)
			assert.equal(file:readString(), '"x"')
		end)
	end,

	["IOException's subclasses are IOExceptions, and the rest aren't"] = function()
		for _, name in { "IO", "EOF", "FileNotFound", "UTFDataFormat", "UnsupportedEncoding" } do
			assert.equal(Throwable.isIOException(`{name}Exception: x`), true, name)
			assert.equal(Throwable.isIOException(`{name}Exception`), true, name)
		end
		assert.equal(Throwable.isIOException("IllegalStateException: IOException"), false)
		assert.equal(Throwable.isIOException("x:1: attempt to index nil"), false)
	end,

	["an error that isn't an IOException passes through as it is"] = function()
		local reader = StringReader.new("{}")
		reader.read = function()
			error("IllegalStateException: no", 0)
		end
		for _, read in
			{
				Jval.read,
				function(source: any)
					JsonReader.new():parse(source)
				end,
			} :: { any }
		do
			assert.errors(function()
				read(reader)
			end, "IllegalStateException: no")
		end
	end,
}
