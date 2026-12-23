--!strict
-- Rodustry: original file (GPL-3.0).
-- What a second reading of arc/struct, arc/math, arc/util and arc/files next to the Java found different, against Java's:
-- data/upstream/vectors/arcreading.json, from tools/extract/VectorsArcReading.java, whose header says what it holds.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Base64Coder = require("../../../src/core/arc/util/serialization/Base64Coder")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Class = require("../../../src/core/java/Class")
local Core = require("../../../src/core/arc/Core")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local Geometry = require("../../../src/core/arc/math/geom/Geometry")
local JavaString = require("../../../src/core/java/JavaString")
local Json = require("../../../src/core/arc/util/serialization/Json")
local JsonReader = require("../../../src/core/arc/util/serialization/JsonReader")
local JsonValue = require("../../../src/core/arc/util/serialization/JsonValue")
local JsonWriter = require("../../../src/core/arc/util/serialization/JsonWriter")
local Log = require("../../../src/core/arc/util/Log")
local Long = require("../../../src/core/java/Long")
local LongMap = require("../../../src/core/arc/struct/LongMap")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local OrderedSet = require("../../../src/core/arc/struct/OrderedSet")
local Pool = require("../../../src/core/arc/util/pooling/Pool")
local PropertiesUtils = require("../../../src/core/arc/util/io/PropertiesUtils")
local Rand = require("../../../src/core/arc/math/Rand")
local Reader = require("../../../src/core/java/Reader")
local Seq = require("../../../src/core/arc/struct/Seq")
local Sort = require("../../../src/core/arc/struct/Sort")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local StringReader = require("../../../src/core/java/StringReader")
local StringWriter = require("../../../src/core/java/StringWriter")
local Strings = require("../../../src/core/arc/util/Strings")
local Threads = require("../../../src/core/arc/util/Threads")
local Throwable = require("../../../src/core/java/Throwable")
local Time = require("../../../src/core/arc/util/Time")
local Timer = require("../../../src/core/arc/util/Timer")
local UBJsonReader = require("../../../src/core/arc/util/serialization/UBJsonReader")
local UBJsonWriter = require("../../../src/core/arc/util/serialization/UBJsonWriter")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/arcreading.json"))

local OutputType = JsonWriter.OutputType
local TYPES = { OutputType.json, OutputType.javascript, OutputType.minimal }
local ValueType = JsonValue.ValueType
local VALUE_TYPES = {
	ValueType.object,
	ValueType.array,
	ValueType.stringValue,
	ValueType.doubleValue,
	ValueType.longValue,
	ValueType.booleanValue,
	ValueType.nullValue,
}

-- An error as the vectors write one.
local function describe(thrown: any): string
	local out = "!"
	local e: any = Throwable.of(thrown)
	for i = 0, 2 do
		if e == nil then
			break
		end
		e = Throwable.of(e)
		if i > 0 then
			out ..= " < "
		end
		out ..= `{Throwable.simpleName(e.className)}: {e:getMessage() or "null"}`
		e = e:getCause()
	end
	return out
end

local function attempt(get: () -> any): string
	local ok, result = pcall(get)
	return if ok then (if result == nil then "null" else tostring(result)) else describe(result)
end

local function bits(x: number): string
	local b = buffer.create(4)
	buffer.writef32(b, 0, x)
	return string.format("%08x", buffer.readu32(b, 0))
end

local function float(hex: string): number
	local b = buffer.create(4)
	buffer.writeu32(b, 0, tonumber(hex, 16) :: number)
	return buffer.readf32(b, 0)
end

local function fromHex(hex: string): string
	return (
		string.gsub(hex, "%x%x", function(two: string): string
			return string.char(tonumber(two, 16) :: number)
		end)
	)
end

local function toHex(bytes: string): string
	return (
		string.gsub(bytes, ".", function(one: string): string
			return string.format("%02x", string.byte(one))
		end)
	)
end

-- Each case's name and what the port gives beside what Java gave: errors with the first that differ.
local function compare(cases: (check: (name: string, got: any, want: any) -> ()) -> ())
	local count, wrong, first = 0, 0, {}
	cases(function(name: string, got: any, want: any)
		count += 1
		if got ~= want then
			wrong += 1
			if #first < 5 then
				table.insert(first, string.format("%s: expected %q, got %q", name, tostring(want), tostring(got)))
			end
		end
	end)
	assert.truthy(count > 0, "nothing compared")
	assert.truthy(wrong == 0, `{wrong} of {count} differ: {table.concat(first, "\n")}`)
end

local function tree(v: any): string
	if v == nil then
		return "none"
	end
	local out = if v:name() ~= nil then v:name() .. "=" else ""
	out ..= v:type().name .. "("
	if v:isValue() then
		out ..= v:asString() or "null"
	else
		local child = v:child()
		while child ~= nil do
			out ..= tree(child) .. ";"
			child = child:next()
		end
	end
	return out .. ")"
end

local function parse(text: any): any
	return JsonReader.new():parse(text)
end

local function joined(list: { any }, n: number, text: ((any) -> string)?): string
	local out = table.create(n)
	for i = 1, n do
		out[i] = if list[i] == nil then "null" elseif text then text(list[i]) else tostring(list[i])
	end
	return table.concat(out, ",")
end

-- What makes a value: Java's set overloads, by the vectors' numbers.
local function make(v: any, how: number)
	if how == 0 then
		v:setString("12")
	elseif how == 1 then
		v:setDouble(2.5, "2.50")
	elseif how == 2 then
		v:setDouble(-7.25)
	elseif how == 3 then
		v:setLong(0, 9, "009")
	elseif how == 4 then
		v:setLong(0xffffffff, 0xfffffffd)
	elseif how == 5 then
		v:setBool(true)
	elseif how == 6 then
		v:setBool(false)
	elseif how == 7 then
		v:setString(nil)
	end
end

local function ubjson(hex: string): any
	local stream = DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring(fromHex(hex))))
	return UBJsonReader.new():parse(stream)
end

-- What run writes, in hex.
local function ubwritten(run: (writer: any) -> ()): string
	local out = ByteArrayOutputStream.new()
	run(UBJsonWriter.new(out))
	return toHex(buffer.tostring(out:toByteArray()))
end

-- Core.app as one whose post is this, while run runs.
local function withPost(post: (run: () -> ()) -> (), run: () -> ())
	local app = Core.app
	Core.app = (
		{
			post = function(_self: any, task: any)
				post(task)
			end,
			addListener = function() end,
			removeListener = function() end,
			isDesktop = function()
				return true
			end,
		} :: any
	) :: any
	local ok, thrown = pcall(run)
	Core.app = app
	if not ok then
		error(thrown, 0)
	end
end

local calls: { [string]: string } = {}
for _, call in vectors.calls do
	calls[call[1]] = call[2]
end

return {
	["text parses to Java's values and errors, from a string and from a Reader"] = function()
		compare(function(check)
			for _, case in vectors.texts do
				local text, want, read = case[1], case[2], case[3]
				check(
					string.format("%q", text),
					attempt(function()
						return tree(parse(text))
					end),
					want
				)
				check(
					string.format("a Reader of %q", text),
					attempt(function()
						return tree(parse(StringReader.new(text)))
					end),
					read or want
				)
			end
		end)
	end,

	["arrays of each type convert as Java's"] = function()
		compare(function(check)
			local shape: { { any } } = {
				{ "asStringArray" },
				{ "asFloatArray", bits },
				{ "asDoubleArray", Num.doubleToString },
				{ "asLongArray" },
				{ "asIntArray" },
				{ "asBooleanArray" },
				{ "asByteArray" },
				{ "asShortArray" },
				{ "asCharArray" },
			}
			for _, case in vectors.arrays do
				local v = parse(case[1])
				for i, how in shape do
					check(
						`{how[1]} of {case[1]}`,
						attempt(function()
							local got = (v :: any)[how[1]](v)
							if how[1] == "asLongArray" then
								for k = 1, v.size do
									got[k] = Long.toDecimal(got[2 * k - 1], got[2 * k])
								end
							end
							return joined(got, v.size, how[2])
						end),
						case[1 + i]
					)
				end
			end
		end)
	end,

	["a value set again, and said to be of another type, keeps what Java keeps"] = function()
		compare(function(check)
			for _, case in vectors.typed do
				local v: any = JsonValue.new(ValueType.object)
				make(v, case[1])
				make(v, case[2])
				for i, t in VALUE_TYPES do
					v:setType(t)
					local got = {}
					local function add(get: () -> any)
						table.insert(got, attempt(get))
					end
					add(function()
						return v:asString()
					end)
					if not (t == ValueType.stringValue and v:asString() == nil) then
						add(function()
							return bits(v:asFloat())
						end)
						add(function()
							return Num.doubleToString(v:asDouble())
						end)
						for _, name in { "asLong", "asInt", "asBoolean", "asByte", "asShort", "asChar" } do
							add(function()
								return v[name](v)
							end)
						end
					end
					add(function()
						return v:toJson(OutputType.json)
					end)
					check(`{case[1]}, {case[2]} as {t.name}`, table.concat(got, "|"), case[3][i])
				end
			end
		end)
	end,

	["an array made with addChild alone converts to no Java array"] = function()
		local made = JsonValue.new(ValueType.array)
		made:addChild(JsonValue.newString("1"))
		local got = attempt(function()
			return #made:asIntArray()
		end)
		assert.equal(`{made.size} {got}`, calls.addChild)
	end,

	["require names the index Java names"] = function()
		compare(function(check)
			for _, case in vectors.requires do
				check(
					`{case[1]} {case[2]}`,
					attempt(function()
						return tree(parse(case[1]):require(case[2]))
					end),
					case[3]
				)
			end
		end)
	end,

	["prettyPrint counts columns in Java's chars"] = function()
		compare(function(check)
			for i, case in vectors.pretty do
				local t = TYPES[(i - 1) % 3 + 1]
				check(`{case[1]} {case[2]}`, parse(case[1]):prettyPrint(t, case[2]), case[3])
				local writer = StringWriter.new()
				parse(case[1]):prettyPrint(t, writer)
				check(`{case[1]} to a Writer`, writer:toString(), case[4])
			end
		end)
	end,

	["a child is found by the names Java finds it by"] = function()
		compare(function(check)
			for _, case in vectors.names do
				local v = JsonValue.new(ValueType.object)
				v:addChild(case[1], JsonValue.newString("x"))
				check(string.format("%q by %q", case[1], case[2]), v:has(case[2]), case[3])
				check(
					string.format("%q is %q", case[1], case[2]),
					JavaString.equalsIgnoreCase(case[1], case[2]),
					case[3]
				)
				local order = JavaString.compareToIgnoreCase(case[1], case[2])
				check(string.format("%q to %q", case[1], case[2]), order, case[4])
			end
		end)
	end,

	["a long rounds to a float once"] = function()
		compare(function(check)
			for _, case in vectors.longs do
				local hi, lo = JsonValue.newString(case[1]):longHalves()
				check(case[1], bits(JsonValue.newLong(hi, lo):asFloat()), case[2])
			end
		end)
	end,

	["names and values are quoted where Java quotes them"] = function()
		compare(function(check)
			for _, case in vectors.quotes do
				for i, t in TYPES do
					check(string.format("name %q %s", case[1], t.name), OutputType.quoteName(t, case[1]), case[2 * i])
					check(
						string.format("value %q %s", case[1], t.name),
						OutputType.quoteValue(t, case[1]),
						case[2 * i + 1]
					)
				end
			end
		end)
	end,

	["numbers write as Java's, with quoteLongValues and without"] = function()
		local doubles = { 0, -0, 1, 1.5, 0.1, -2.25, 1e21, 1e-7, 9.2e18, 0 / 0, math.huge, 2 ^ 32, 2 ^ 63, -2 ^ 63 }
		compare(function(check)
			for i, case in vectors.numbers do
				local t, quote = TYPES[(i - 1) // 2 + 1], i % 2 == 0
				for k, d in doubles do
					local values: { { any } } = {
						{ d, "double" },
						{ Num.f32(d), "float" },
						{ Long.toNumber(Long.fromDouble(d)), "long" },
						{ Num.toInt(d), "int" },
					}
					for kind, value in values do
						local j = Json.new(t)
						j:setQuoteLongValues(quote)
						local got = j:toJson(value[1], Class.forName(value[2]))
						check(`{case[1]} {value[2]} {d}`, got, case[1 + 4 * (k - 1) + kind])
						if value[2] == "double" and d % 1 ~= 0 then
							-- a JsonWriter takes a fraction for a double
							local pieces = {}
							local writer = JsonWriter.new(function(text: string)
								table.insert(pieces, text)
							end)
							writer:setOutputType(t)
							writer:setQuoteLongValues(quote)
							writer:value(d)
							check(`{case[1]} value({d})`, table.concat(pieces), case[1 + 4 * (k - 1) + kind])
						end
					end
				end
			end
		end)
	end,

	["Json's chars"] = function()
		compare(function(check)
			for _, case in vectors.chars do
				for i, name in { "char", "java.lang.Character" } do
					local class = Class.forName(name)
					if case[1] == "write" then
						check(`{case[3]} as {name}`, Json.new(TYPES[case[2] + 1]):toJson(case[3], class), case[3 + i])
					else
						check(
							`{case[3]} as {name}`,
							attempt(function()
								return Json.new():fromJson(class, case[3])
							end),
							case[3 + i]
						)
					end
				end
			end
		end)
	end,

	["Json compares a field's array with its default's by the length its nulls count in"] = function()
		local Thing: any = {}
		Thing.__index = Thing
		function Thing.new(): any
			return setmetatable({ list = { "a" } }, Thing)
		end
		Class.define(Thing, {
			name = "rodustry.SecondReading$Thing",
			kind = "class",
			make = "0",
			fields = { "list:[Ljava.lang.String;" },
		})
		local thing = Thing.new()
		assert.equal(Json.new():toJson(thing), "{}")
		-- Arrays.deepEquals: ["a", null] isn't ["a"]
		thing.list = table.pack("a", nil)
		assert.equal(Json.new():toJson(thing), "{list:[a,null]}")
	end,

	["Rand's ints wrap as Java's"] = function()
		compare(function(check)
			for _, case in vectors.rand do
				local how, a, b = case[1], case[2], case[3]
				check(
					`{how} {a} {b}`,
					attempt(function()
						if how == "random" then
							return Rand.new(7):randomInt(a)
						elseif how == "range" then
							return Rand.new(7):rangeInt(a)
						end
						return Rand.new(9):randomInt(a, b)
					end),
					case[4]
				)
			end
		end)
	end,

	["fromBarycoord into its own coordinates"] = function()
		compare(function(check)
			for _, case in vectors.bary do
				local f = {}
				for i = 1, 8 do
					f[i] = float(string.sub(case[1], 8 * i - 7, 8 * i))
				end
				local at = Vec2.new(f[1], f[2])
				Geometry.fromBarycoord(at, Vec2.new(f[3], f[4]), Vec2.new(f[5], f[6]), Vec2.new(f[7], f[8]), at)
				check(case[1], `{bits(at.x)} {bits(at.y)}`, `{case[2]} {case[3]}`)
			end
		end)
	end,

	["UBJSON's negative numbers and its sizes"] = function()
		compare(function(check)
			for _, case in vectors.ubjson do
				check(
					case[1],
					attempt(function()
						return tree(ubjson(case[1]))
					end),
					case[2]
				)
			end
		end)
	end,

	["UBJSON writes a lone surrogate as Java's getBytes does"] = function()
		compare(function(check)
			for _, case in vectors.ubwritten do
				local s = case[1]
				local name = string.format("%q", s)
				check(
					name,
					ubwritten(function(w)
						w:value(s)
					end),
					case[2]
				)
				check(
					`{name}, a name`,
					ubwritten(function(w)
						w:object():set(s, 1):pop()
					end),
					case[3]
				)
				check(
					`{name}, in an array`,
					ubwritten(function(w)
						w:valueStrings({ s, "x" })
					end),
					case[4]
				)
			end
		end)
	end,

	["malformed UTF-8 has as many U+FFFD as Java's"] = function()
		compare(function(check)
			for _, case in vectors.utf8 do
				local raw = fromHex(case[1])
				check(case[1], Base64Coder.decodeString(Base64Coder.encode(buffer.fromstring(raw))), case[2])
				check(`{case[1]} in UBJSON`, ubjson(string.format("73%02x%s", #raw, case[1])):asString(), case[2])
			end
		end)
	end,

	["Base64 text decodes, or errors, as Java's"] = function()
		compare(function(check)
			for _, case in vectors.base64 do
				local s = case[1]
				local name = string.format("%q", s)
				check(
					name,
					attempt(function()
						return toHex(buffer.tostring(Base64Coder.decode(s)))
					end),
					case[2]
				)
				check(
					`{name}, with a map's table`,
					attempt(function()
						return toHex(buffer.tostring(Base64Coder.decode(s, Base64Coder.regularMap:getDecodingMap())))
					end),
					case[3]
				)
				check(
					`{name}, in lines`,
					attempt(function()
						return toHex(buffer.tostring(Base64Coder.decodeLines(` {s}\n`)))
					end),
					case[4]
				)
			end
		end)
	end,

	["structs of arrays with nils, past an array's end, and changed while they are read"] = function()
		-- The structs' oldest checks raise Java's text for the caller's line, without the class: only the text is compared.
		local function plain(text: any): any
			if type(text) ~= "string" then
				return text
			end
			local got = string.gsub(text, "^!RuntimeException: [^\n]-:%d+: ", "!")
			return (string.gsub(got, "^!IllegalArgumentException: ", "!"))
		end
		compare(function(checkPlain)
			local function check(name: string, got: any, want: any)
				checkPlain(name, plain(got), plain(want))
			end
			for _, case in vectors.structs do
				local kind, a, b = case[1], case[2], case[3]
				if kind == "eachValue" then
					local map = LongMap.new()
					for i = 0, 20 do
						map:put(0, i, `v{i}`)
					end
					if a < 2 then
						for i = 6, 20 do
							map:remove(0, i)
						end
					end
					local seen = {}
					map:eachValue(function(v: string)
						table.insert(seen, v)
						if v == "v0" then
							if a == 0 then
								map:shrink(0)
							elseif a == 3 then
								map:put(0, 100, "new")
							else
								map:clear(1)
							end
						end
					end)
					check(`eachValue {a}`, table.concat(seen, " "), b)
				elseif kind == "arrays" then
					local array: any = { n = a }
					local at = 0
					if a > 0 then
						for key in string.gmatch(b .. ",", "([^,]*),") do
							at += 1
							array[at] = if key == "" then nil else key
						end
					end
					check(`with({b})`, Obj.toString(ObjectSet.with(table.unpack(array, 1, a))), case[4])
					check(`OrderedSet.with({b})`, Obj.toString(OrderedSet.with(table.unpack(array, 1, a))), case[5])
					local set = ObjectSet.new()
					local added = set:addAll(array)
					check(`addAll({b})`, `{added} {Obj.toString(set)}`, case[6])
					check(
						`putAll({b})`,
						attempt(function()
							local map = StringMap.new()
							map:putAll(array)
							return Obj.toString(map)
						end),
						case[7]
					)
					Sort.instance():sort(array, function(x: string?, y: string?): number
						if x == nil or y == nil then
							return if x == y then 0 elseif x == nil then 1 else -1
						end
						return Obj.compareTo(x, y)
					end)
					local sorted = {}
					for i = 1, a do
						sorted[i] = array[i] or "null"
					end
					check(`sort({b})`, `[{table.concat(sorted, ", ")}]`, case[8])
				elseif kind == "ranges" then
					local x, y = ObjectSet.new(), ObjectSet.new()
					local gotX = attempt(function()
						return x:addAll({ "a", "b" }, a, b)
					end)
					local gotY = attempt(function()
						y:addAll(Seq.with("a", "b"), a, b)
						return "ok"
					end)
					check(`addAll(array, {a}, {b})`, `{gotX} {Obj.toString(x)}`, case[4])
					check(`addAll(Seq, {a}, {b})`, `{gotY} {Obj.toString(y)}`, case[5])
				elseif kind == "getBool" then
					local map = StringMap.new()
					map:put("k", nil)
					map:put("t", "true")
					local ok, got = pcall(map.getBool, map, a)
					check(`getBool {a}`, if ok then tostring(got) else "null", b)
				else
					check(
						`tableSize {a}`,
						attempt(function()
							return string.format("%d", ObjectSet.tableSize(a, Num.f32(0.8)))
						end),
						b
					)
				end
			end
		end)
	end,

	["Pool.freeAll goes by the list as reset leaves it"] = function()
		for how = 0, 1 do
			local list = Seq.new()
			local pool: any = Pool.new(function()
				return {}
			end)
			pool.reset = function(_self: any, _object: any)
				if how == 1 then
					list:clear()
				elseif list.size < 4 then
					list:add({})
				end
			end
			list:add({})
			list:add({})
			local got = attempt(function()
				pool:freeAll(list)
				return `{pool:getFree()} {pool.peak} {list.size}`
			end)
			assert.equal(got, calls[`freeAll{how}`])
		end
	end,

	["a task that sets other runs leaves the ones being run to finish"] = function()
		local before, delta, internal = Time.getRuns(), Time.delta, Time.getInternalTime()
		local first, second = {}, {}
		local log = ""
		Time.setRuns(first)
		Time.delta = 1
		Time.run(1, function()
			log ..= "a"
			Time.setRuns(second)
			Time.run(3, function()
				log ..= "c"
			end)
		end)
		Time.run(1, function()
			log ..= "b"
		end)
		local ok, thrown = pcall(function()
			for _ = 1, 4 do
				Time.update()
				log ..= `,{#first}{#second}`
			end
		end)
		Time.setRuns(before)
		Time.delta = delta
		Time.setInternalTime(internal)
		assert.truthy(ok, tostring(thrown))
		assert.equal(log, calls.setRuns)
	end,

	["a task's time is a long, which an endless delay wraps"] = function()
		local delays: { { any } } = {
			{ "0.0", 0 },
			{ "1.5", 1.5 },
			{ "-2.0", -2 },
			{ "NaN", 0 / 0 },
			{ "Infinity", math.huge },
			{ "-Infinity", -math.huge },
			{ "1.0E30", 1e30 },
		}
		withPost(function() end, function()
			local timer = Timer.new()
			compare(function(check)
				for _, delay in delays do
					local task = Timer.Task.new(function() end)
					timer:scheduleTask(task, delay[2])
					local due = task:getExecuteTimeMillis() <= Time.nanos() // Time.nanosPerMilli
					check(delay[1], tostring(due), calls[`due {delay[1]}`])
				end
			end)
			timer:clear()
			timer:stop()
		end)
	end,

	["Timer.post takes a function"] = function()
		withPost(function() end, function()
			local task = Timer.post(function() end)
			assert.truthy(task:isScheduled())
			task:cancel()
		end)
	end,

	["Log.infoList writes nils"] = function()
		local logger, level = Log.logger, Log.level
		local log = ""
		Log.logger = function(l: any, text: string)
			log ..= `{l.name}:{text}|`
		end
		Log.level = Log.LogLevel.debug
		local ok, thrown = pcall(function()
			Log.infoList(table.pack("a", nil))
			Log.infoList(table.pack("a", nil, "b"))
			Log.infoList(table.pack(nil, nil))
			Log.infoList({})
		end)
		Log.logger, Log.level = logger, level
		assert.truthy(ok, tostring(thrown))
		assert.equal(log, calls.infoList)
	end,

	["errors have Java's texts and causes"] = function()
		local join = {
			attempt(function()
				return Strings.join(", ", {})
			end),
			attempt(function()
				return Strings.join("", {})
			end),
			attempt(function()
				return Strings.join("😀", Seq.new())
			end),
		}
		assert.equal(table.concat(join, "|"), calls.join)

		local Broken = setmetatable({}, Reader) :: any
		Broken.__index = Broken
		Broken.readChars = function()
			error(Throwable.new("java.io.IOException", "disk gone"), 0)
		end
		Broken.read = Broken.readChars
		Broken.readAll = Broken.readChars
		assert.equal(
			attempt(function()
				PropertiesUtils.load(ObjectMap.new(), setmetatable({}, Broken) :: any)
			end),
			calls.properties
		)

		withPost(function(run)
			run()
		end, function()
			local got = {}
			for _, e in
				{
					{ "java.io.IOException", "disk gone" },
					{ "java.lang.IllegalStateException", "bad" },
					{ "java.lang.StackOverflowError", "deep" },
				}
			do
				table.insert(
					got,
					attempt(function()
						Threads.throwAppException(Throwable.new(e[1], e[2]))
					end)
				)
			end
			assert.equal(table.concat(got, "|"), calls.throwAppException)
		end)
	end,
}
