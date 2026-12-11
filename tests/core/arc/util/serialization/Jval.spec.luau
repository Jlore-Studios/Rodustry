--!strict
-- Rodustry: original file (GPL-3.0).
-- Jval (src/core/arc/util/serialization/Jval.luau) against Arc's, from data/upstream/vectors/jval.json and
-- jvalvalues.json (tools/extract/Vectors.java): what read makes of text and of bytes, and what it writes back in
-- every format; each conversion and test of values in every box; equals; scripts of edits; and the package-private
-- helpers. A value is compared as the recorder's tree: its Java class, its bits, whether it is Jval's shared NULL,
-- TRUE or FALSE, and the length of an object's or an array's backing arrays.

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local calls = require("../../../../calls")
local json = require("../../../../../tools/json")
local JavaEnum = require("../../../../../src/core/java/JavaEnum")
local Long = require("../../../../../src/core/java/Long")
local Num = require("../../../../../src/core/java/Num")
local Jval = require("../../../../../src/core/arc/util/serialization/Jval")

local vectors = json.decode(fs.readFile("data/upstream/vectors/jval.json"))
local valueVectors = json.decode(fs.readFile("data/upstream/vectors/jvalvalues.json"))

local Jformat = Jval.Jformat
local FORMATS = JavaEnum.values(Jformat)
local scratch = buffer.create(8)

local function double(hex: string): number
	local hi, lo = Long.fromHex(hex)
	buffer.writeu32(scratch, 0, lo)
	buffer.writeu32(scratch, 4, hi)
	return buffer.readf64(scratch, 0)
end

local function doubleHex(x: number): string
	buffer.writef64(scratch, 0, x)
	return Long.toHex(buffer.readu32(scratch, 4), buffer.readu32(scratch, 0))
end

local function floatBits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readu32(scratch, 0)
end

local function quote(s: any): string
	return if type(s) == "string" then string.format("%q", s) else tostring(s)
end

-- A label for an input: quoted, and cut short.
local function label(s: string): string
	local q = quote(s)
	return if #q > 90 then string.sub(q, 1, 87) .. "..." else q
end

-- A Jval as text, in the recorder's terms.
local function treeText(v: any): string
	if v == nil then
		return "null"
	elseif type(v) ~= "table" or getmetatable(v) ~= Jval then
		return `not a Jval: {tostring(v)}`
	end
	local value = v.value
	if value == nil then
		return `nil {v == Jval.NULL}`
	elseif type(value) == "boolean" then
		return `bool {value} {v == Jval.TRUE or v == Jval.FALSE}`
	elseif type(value) == "string" then
		return `str {quote(value)}`
	elseif type(value) == "number" then
		local numberType = v.numberType
		if numberType == "int" then
			return `int {calls.show(value)}`
		elseif numberType == "long" then
			local hex = Long.toHex(v.hi, v.lo)
			if value ~= Long.toNumber(v.hi, v.lo) then
				return `long {hex} holding {calls.show(value)}`
			end
			return `long {hex}`
		elseif numberType == "float" then
			if value ~= value then
				return "float NaN"
			elseif Num.f32(value) ~= value then
				return `float {calls.show(value)}, not a float`
			end
			return `float {floatBits(value)}`
		elseif numberType == "double" then
			return if value ~= value then "double NaN" else `double {doubleHex(value)}`
		end
		return `a number boxed as {tostring(numberType)}`
	elseif getmetatable(value) == Jval.JsonMap then
		local parts = {}
		for i = 1, value.size do
			parts[i] = `{quote(value.keysField[i])}: {treeText(value.valuesField[i])}`
		end
		return `obj {value.capacity} \{{table.concat(parts, ", ")}\}`
	elseif getmetatable(value) == Jval.JsonArray then
		local parts = {}
		for i = 1, value.size do
			parts[i] = treeText(value.items[i])
		end
		return `arr {value.capacity} [{table.concat(parts, ", ")}]`
	end
	return `a value {tostring(value)}`
end

-- A recorded tree as text, as treeText writes a Jval.
local function wantText(t: any): string
	if t == nil then
		return "null"
	end
	local kind = t[1]
	if kind == "nil" then
		return `nil {t[2]}`
	elseif kind == "bool" then
		return `bool {t[2]} {t[3]}`
	elseif kind == "str" then
		return `str {quote(t[2])}`
	elseif kind == "int" then
		return `int {calls.show(t[2])}`
	elseif kind == "long" then
		return `long {t[2]}`
	elseif kind == "float" then
		local x = calls.float(t[2])
		return if x ~= x then "float NaN" else `float {t[2]}`
	elseif kind == "double" then
		local x = double(t[2])
		return if x ~= x then "double NaN" else `double {t[2]}`
	elseif kind == "obj" then
		local parts = {}
		for i, entry in t[3] do
			parts[i] = `{quote(entry[1])}: {wantText(entry[2])}`
		end
		return `obj {t[2]} \{{table.concat(parts, ", ")}\}`
	end
	local parts = {}
	for i, item in t[3] do
		parts[i] = wantText(item)
	end
	return `arr {t[2]} [{table.concat(parts, ", ")}]`
end

-- The Jval a recorded tree describes, made as Java made it: objects and arrays as the parser fills them.
local function build(t: any): any
	if t == nil then
		return nil
	end
	local kind = t[1]
	if kind == "nil" then
		return if t[2] then Jval.NULL else Jval.new(nil)
	elseif kind == "bool" then
		return if t[3] then Jval.valueOfBool(t[2]) else Jval.new(t[2])
	elseif kind == "str" then
		return Jval.valueOfString(t[2])
	elseif kind == "int" then
		return Jval.valueOfInt(t[2])
	elseif kind == "long" then
		return Jval.valueOfLong(Long.fromHex(t[2]))
	elseif kind == "float" then
		return Jval.valueOf(calls.float(t[2]))
	elseif kind == "double" then
		return Jval.valueOfDouble(double(t[2]))
	elseif kind == "obj" then
		local object = Jval.newObject()
		local map = object:asObject()
		for _, entry in t[3] do
			map:putAdd(entry[1], build(entry[2]))
		end
		return object
	end
	local array = Jval.newArray()
	for _, item in t[3] do
		array:add(build(item))
	end
	return array
end

-- Java's exception as its toString writes it.
local function errorText(want: any): string
	return if want.message == nil then want.error else `{want.error}: {want.message}`
end

local function isError(want: any): boolean
	return type(want) == "table" and want.error ~= nil
end

-- Whether a Luau error is Java's exception.
local function errorMatches(err: any, want: any): boolean
	return string.find(tostring(err), errorText(want), 1, true) ~= nil
end

-- The failures, the first few and how many, for an assertion.
local function none(failures: { string }, what: string)
	local shown = {}
	for i = 1, math.min(#failures, 15) do
		shown[i] = failures[i]
	end
	assert.none(shown, `{#failures} {what}`)
end

-- Checks a read of input against a recorded result: its tree and its text in each format, or its exception.
local function checkRead(name: string, input: string | buffer, entry: any, failures: { string })
	local ok, v = pcall(Jval.read, input)
	if entry.error ~= nil then
		if ok then
			table.insert(failures, `{name}: reads {treeText(v)}, Java throws {errorText(entry)}`)
		elseif entry.error == "JsonParseException" then
			local pos = entry.pos
			if getmetatable(v) ~= Jval.JsonParseException then
				table.insert(failures, `{name}: throws {tostring(v)}, Java {errorText(entry)}`)
			elseif v:getMessage() ~= entry.message or v.offset ~= pos[1] or v.line ~= pos[2] or v.column ~= pos[3] then
				table.insert(
					failures,
					`{name}: {quote(v:getMessage())} at offset {v.offset}, line {v.line}, column {v.column}; `
						.. `Java {quote(entry.message)} at {pos[1]}, {pos[2]}, {pos[3]}`
				)
			end
		elseif not errorMatches(v, entry) then
			table.insert(failures, `{name}: throws {tostring(v)}, Java {errorText(entry)}`)
		end
		return
	elseif not ok then
		table.insert(failures, `{name}: throws {tostring(v)}, Java reads {wantText(entry.tree)}`)
		return
	end
	local got, want = treeText(v), wantText(entry.tree)
	if got ~= want then
		table.insert(failures, `{name}: reads {got}, Java {want}`)
		return
	end
	for i, out in entry.out do
		local format = if i == 1 then nil else FORMATS[i - 1]
		local formatName = if format then format.name else "toString()"
		local okText, text = pcall(v.toString, v, format)
		if isError(out) then
			if okText then
				table.insert(failures, `{name} as {formatName}: {quote(text)}, Java throws {errorText(out)}`)
			elseif not errorMatches(text, out) then
				table.insert(failures, `{name} as {formatName}: throws {tostring(text)}, Java {errorText(out)}`)
			end
		elseif not okText then
			table.insert(failures, `{name} as {formatName}: throws {tostring(text)}, Java writes {quote(out)}`)
		elseif text ~= out then
			table.insert(failures, `{name} as {formatName}: {quote(text)}, Java {quote(out)}`)
		end
	end
end

-- A string's UTF-16 units: the strings tools/json.luau decodes are UTF-8, a lone surrogate written as utf8.char does.
local function unitsOf(s: string): { number }
	local units = {}
	local i = 1
	while i <= #s do
		local c = string.byte(s, i)
		local cp, n
		if c < 0x80 then
			cp, n = c, 1
		elseif c < 0xe0 then
			cp, n = bit32.band(c, 0x1f), 2
		elseif c < 0xf0 then
			cp, n = bit32.band(c, 0x0f), 3
		else
			cp, n = bit32.band(c, 0x07), 4
		end
		for k = 1, n - 1 do
			cp = cp * 64 + bit32.band(string.byte(s, i + k), 0x3f)
		end
		if cp >= 0x10000 then
			table.insert(units, 0xd800 + (cp - 0x10000) // 1024)
			table.insert(units, 0xdc00 + (cp - 0x10000) % 1024)
		else
			table.insert(units, cp)
		end
		i += n
	end
	return units
end

local VALUE_NAMES = {
	"getType",
	"isObject",
	"isArray",
	"isNumber",
	"isString",
	"isBoolean",
	"isTrue",
	"isFalse",
	"isNull",
	"asByte",
	"asShort",
	"asInt",
	"asLong",
	"asFloat",
	"asDouble",
	"asString",
	"asBool",
	"toString",
	"plain",
	"minimal",
	"formatted",
	"hjson",
	"asObject",
	"asArray",
}

-- A conversion of v, as the recorder writes it: a long as hex, a float or a double as a number.
local function convert(name: string, v: any): any
	if name == "getType" then
		return v:getType().name
	elseif name == "asLong" then
		return Long.toHex(v:asLong())
	elseif name == "toString" then
		return v:toString()
	elseif Jformat[name] then
		return v:toString(Jformat[name])
	elseif name == "asObject" then
		return v:asObject().size
	elseif name == "asArray" then
		return v:asArray().size
	end
	return v[name](v)
end

-- Whether got, a result of name, is Java's want.
local function matches(name: string, got: any, want: any): boolean
	if name == "asFloat" or name == "getFloat" then
		return calls.same(got, calls.float(want)) and (got ~= got or Num.f32(got) == got)
	elseif name == "asDouble" or name == "getDouble" then
		return calls.same(got, double(want))
	elseif name == "asByte" or name == "asShort" or name == "asInt" or name == "getInt" then
		return calls.same(got, want) and (want ~= 0 or 1 / got > 0)
	end
	return got == want
end

-- Checks f's result against want, Java's result of name or its exception.
local function checkCall(what: string, name: string, want: any, failures: { string }, f: () -> any)
	local ok, got = pcall(f)
	if isError(want) then
		if ok then
			table.insert(failures, `{what}: {quote(got)}, Java throws {errorText(want)}`)
		elseif not errorMatches(got, want) then
			table.insert(failures, `{what}: throws {tostring(got)}, Java {errorText(want)}`)
		end
	elseif not ok then
		table.insert(failures, `{what}: throws {tostring(got)}, Java gives {quote(want)}`)
	elseif not matches(name, got, want) then
		table.insert(failures, `{what}: {quote(got)}, Java {quote(want)}`)
	end
end

-- The values of jvalvalues.json, made once, so that equals sees the same objects Java's did.
local values: { any } = {}
for i, entry in valueVectors.values do
	values[i] = build(entry.v)
end

-- What the replays below call, by name, and the test that covers each other name.
local REPLAYED = {
	read = true,
	decodeUtf8 = true,
	new = true,
	newObject = true,
	newArray = true,
	valueOf = true,
	valueOfInt = true,
	valueOfLong = true,
	valueOfDouble = true,
	valueOfString = true,
	valueOfBool = true,
	getType = true,
	isObject = true,
	isArray = true,
	isNumber = true,
	isString = true,
	isBoolean = true,
	isTrue = true,
	isFalse = true,
	isNull = true,
	asByte = true,
	asShort = true,
	asInt = true,
	asLong = true,
	asFloat = true,
	asDouble = true,
	asString = true,
	asBool = true,
	asObject = true,
	asArray = true,
	toString = true,
	equals = true,
	get = true,
	add = true,
	addInt = true,
	addLong = true,
	addDouble = true,
	put = true,
	putInt = true,
	putLong = true,
	putDouble = true,
	remove = true,
	has = true,
	getInt = true,
	getLong = true,
	getFloat = true,
	getDouble = true,
	getBool = true,
	getString = true,
	TRUE = true,
	FALSE = true,
	NULL = true,
	Jformat = true,
	Jtype = true,
	JsonMap = true,
	JsonArray = true,
	JsonParseException = true,
	Hparser = true,
	Hwriter = true,
	Jwriter = true,
}
local ELSEWHERE = {
	__index = "the class's own table",
	__tostring = "tostring is toString(), below",
	writeTo = "below",
}

return {
	["read makes Java's values of text, and writes them back as Java does in every format"] = function()
		local failures = {}
		for _, entry in vectors.reads do
			checkRead(label(entry["in"]), entry["in"], entry, failures)
		end
		none(failures, "reads differ from Java's")
	end,

	["read decodes bytes as Java's UTF-8 decoder does, malformed ones included"] = function()
		assert.equal(vectors.charset, "UTF-8", "the charset Java's read(byte[]) decoded with")
		local failures = {}
		for i, entry in vectors.bytes do
			local bytes = buffer.create(#entry.bytes)
			for k, byte in entry.bytes do
				buffer.writeu8(bytes, k - 1, byte)
			end
			local name = `bytes {i} \{{table.concat(entry.bytes, ", ")}\}`
			local got, want = Jval.decodeUtf8(bytes), unitsOf(entry.chars)
			if table.concat(got, ",") ~= table.concat(want, ",") then
				table.insert(failures, `{name}: units {table.concat(got, ",")}, Java {table.concat(want, ",")}`)
			end
			checkRead(name, bytes, entry, failures)
		end
		none(failures, "byte reads differ from Java's")
	end,

	["values convert, test and write themselves as Java's do"] = function()
		local failures = {}
		for i, entry in valueVectors.values do
			local v = values[i]
			local got, want = treeText(v), wantText(entry.v)
			if got ~= want then
				table.insert(failures, `value {i} is made as {got}, Java's is {want}`)
			else
				for _, name in VALUE_NAMES do
					checkCall(`{label(got)} {name}`, name, entry.r[name], failures, function()
						return convert(name, v)
					end)
				end
			end
		end
		none(failures, "conversions differ from Java's")
	end,

	["equals compares as Java's does: the same box and value, or equal containers"] = function()
		local failures = {}
		local count = #valueVectors.equals
		for i, row in valueVectors.equals do
			for j = 1, count + 2 do
				local other = if j <= count then values[j] elseif j == count + 1 then nil else "1"
				local want = string.sub(row, j, j) == "1"
				local ok, got = pcall(values[i].equals, values[i], other)
				if not ok or got ~= want then
					local otherName = if j <= count then treeText(other) else quote(other)
					table.insert(
						failures,
						`{treeText(values[i])} equals {otherName}: {tostring(got)}, Java {tostring(want)}`
					)
				end
			end
		end
		none(failures, "equals differ from Java's")
	end,

	["edits and getters change and read objects and arrays as Java's do"] = function()
		local failures = {}
		for s, script in valueVectors.scripts do
			local target = if script.start == "read"
				then Jval.read(script.text)
				elseif script.start == "array" then Jval.newArray()
				else Jval.newObject()
			for k, op in script.ops do
				local args, n = {}, 0
				for _, arg in op.args do
					local kind, value = arg[1], arg[2]
					n += 1
					if kind == "j" then
						args[n] = build(value)
					elseif kind == "f" then
						args[n] = calls.float(value)
					elseif kind == "d" then
						args[n] = double(value)
					elseif kind == "l" then
						args[n], args[n + 1] = Long.fromHex(value)
						n += 1
					else
						args[n] = value
					end
				end
				local name = op.op
				local shown = {}
				for i = 1, n do
					shown[i] = if type(args[i]) == "table" then treeText(args[i]) else quote(args[i])
				end
				local what = `script {s} op {k}: {name}({table.concat(shown, ", ")})`
				-- get and remove give a Jval, compared as its tree.
				local tree = name == "get" or name == "remove"
				local want = if tree and not isError(op.out) then wantText(op.out) else op.out
				local before = #failures
				checkCall(what, name, want, failures, function()
					local result = table.pack(target[name](target, table.unpack(args, 1, n)))
					if tree then
						return treeText(result[1])
					elseif name == "getLong" then
						return Long.toHex(result[1], result[2])
					elseif want == "self" or want == "other" then
						return if rawequal(result[1], target) then "self" else "other"
					end
					return result[1]
				end)
				local after, wantAfter = treeText(target), wantText(op.after)
				if #failures == before and after ~= wantAfter then
					table.insert(failures, `{what}: leaves {after}, Java {wantAfter}`)
				end
				if #failures > before then
					break
				end
			end
		end
		none(failures, "edits differ from Java's")
	end,

	["the parser's and writers' helpers answer as Java's do"] = function()
		local failures = {}
		for _, entry in vectors.helpers do
			local s = entry[1]
			local ok, got = pcall(Jval.Hparser.tryParseNumberString, s)
			if isError(entry[2]) then
				if ok then
					table.insert(failures, `tryParseNumber({label(s)}): {treeText(got)}, Java throws`)
				elseif not errorMatches(got, entry[2]) then
					table.insert(failures, `tryParseNumber({label(s)}): {tostring(got)}, Java {errorText(entry[2])}`)
				end
			elseif not ok then
				table.insert(failures, `tryParseNumber({label(s)}): throws {tostring(got)}`)
			elseif treeText(got) ~= wantText(entry[2]) then
				table.insert(failures, `tryParseNumber({label(s)}): {treeText(got)}, Java {wantText(entry[2])}`)
			end
			local results = {
				Jval.Hwriter.escapeName(s),
				Jval.Hwriter.needsEscapeName(s),
				Jval.Hwriter.startsWithKeyword(s),
				Jval.Hwriter.containsQuoteChar(s),
				Jval.Jwriter.escapeString(s),
			}
			local names = { "escapeName", "needsEscapeName", "startsWithKeyword", "containsQuoteChar", "escapeString" }
			for i, name in names do
				if results[i] ~= entry[i + 2] then
					table.insert(failures, `{name}({label(s)}): {quote(results[i])}, Java {quote(entry[i + 2])}`)
				end
			end
		end
		local tests = {
			isWhiteSpace = Jval.Hparser.isWhiteSpace,
			isPunctuatorChar = Jval.Hwriter.isPunctuatorChar,
			needsQuotes = Jval.Hwriter.needsQuotes,
			needsEscape = Jval.Hwriter.needsEscape,
			needsEscapeML = Jval.Hwriter.needsEscapeML,
		}
		for _, name in { "isWhiteSpace", "isPunctuatorChar", "needsQuotes", "needsEscape", "needsEscapeML" } do
			local yes = {}
			for _, c in vectors.chars[name] do
				yes[c] = true
			end
			-- isWhiteSpace and isPunctuatorChar take an int, read's -1 at the end of the text included.
			local from = if name == "isWhiteSpace" or name == "isPunctuatorChar" then -1 else 0
			for c = from, 0xffff do
				if tests[name](c) ~= (yes[c] == true) then
					table.insert(failures, `{name}({c}): {tostring(tests[name](c))}, Java {tostring(yes[c] == true)}`)
				end
			end
		end
		none(failures, "helper results differ from Java's")
	end,

	["every name the module exports is replayed above or tested below"] = function()
		local missing = {}
		for name in Jval do
			if not REPLAYED[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Jval names no test covers")
	end,

	["writeTo hands the text to the writer, and tostring is toString()"] = function()
		local v = Jval.read("{a: [1, 2.5, x], b: {c: null}}")
		local pieces = {}
		v:writeTo(function(s: string)
			table.insert(pieces, s)
		end)
		assert.equal(table.concat(pieces), v:toString(Jformat.plain), "writeTo writes plain JSON by default")
		for _, format in FORMATS do
			pieces = {}
			v:writeTo(function(s: string)
				table.insert(pieces, s)
			end, format)
			assert.equal(table.concat(pieces), v:toString(format), format.name)
		end
		assert.equal(tostring(v), v:toString())
		assert.equal(tostring(Jval.valueOf(1.5)), "1.5")
		assert.equal(tostring(Jval.valueOfDouble(1e-4)), "1.0e-4", "toString() writes Java's E as e")
	end,

	["a JsonParseException carries Java's message and where the text went wrong"] = function()
		local ok, err = pcall(Jval.read, "{a: 1\n  b c}")
		assert.equal(ok, false)
		assert.truthy(getmetatable(err) == Jval.JsonParseException, "a JsonParseException")
		assert.equal(err.line, 2)
		assert.equal(tostring(err), `JsonParseException: {err:getMessage()}`)
		assert.equal(err:toString(), tostring(err))
		local made = Jval.JsonParseException.new("Bad", 3, 1, 4)
		assert.equal(made:getMessage(), "Bad at 1:4")
		assert.equal(made.offset, 3)
	end,

	["JsonMap and JsonArray are an ArrayMap and a Seq"] = function()
		local object, array = Jval.newObject(), Jval.newArray()
		object:put("k", "v")
		assert.equal(object:asObject():get("k"):asString(), "v")
		assert.equal(object:asObject():containsKey("k"), true)
		array:add("x")
		assert.equal(array:asArray():get(0):asString(), "x")
		assert.equal(array:asArray():first():asString(), "x")
		assert.truthy(getmetatable(Jval.JsonMap.new()) == Jval.JsonMap)
		assert.truthy(getmetatable(Jval.JsonArray.new()) == Jval.JsonArray)
		assert.equal(Jval.Jtype.nil_.name, "nil")
		assert.equal(Jval.NULL:getType(), Jval.Jtype.nil_)
	end,
}
