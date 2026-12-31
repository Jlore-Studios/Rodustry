--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/JsonWriter.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: the writer can be a sink function, and raw writes a value that is JSON already.
--
-- valueLong writes a long, hi and lo; valueFloat writes a float; valueDouble a double; valueChar writes a code. value
-- takes a whole number for an int, and any other for a double.
--
-- Builder style API for emitting JSON. It writes to a java.io Writer, or to a sink, a function that
-- takes each piece of text in one call. It is a Writer too: what it's given goes to its own as it is. A Java char is a character code here: valueChar takes one. OutputType is Java's nested enum: json,
-- javascript and minimal, with quoteName and quoteValue as functions of the type.
local JavaEnum = require("../../../java/JavaEnum")
local Long = require("../../../java/Long")
local Num = require("../../../java/Num")
local Seq = require("../../struct/Seq")
local Writer = require("../../../java/Writer")

local JsonWriter = {}
JsonWriter.__index = JsonWriter

export type OutputType = JavaEnum.Value

local OutputType = {
	json = JavaEnum.value("json", 0),
	javascript = JavaEnum.value("javascript", 1),
	minimal = JavaEnum.value("minimal", 2),
}
JsonWriter.OutputType = OutputType

export type Sink = (text: string) -> ()

export type JsonWriter = typeof(setmetatable(
	{} :: {
		sink: Sink,
		writer: any,
		stack: Seq.Seq,
		current: JsonObject?,
		named: boolean,
		outputType: OutputType,
		quoteLongValues: boolean,
	},
	JsonWriter
))

type JsonObject = {
	array: boolean,
	needsComma: boolean,
}

-- The first character may start an unquoted name (javascript), and the rest may continue one.
local function isJavascriptStart(code: number): boolean
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95 or code == 36
end

local function isJavascriptPart(code: number): boolean
	return isJavascriptStart(code) or (code >= 48 and code <= 57)
end

local function isJavascriptName(s: string): boolean
	if #s == 0 then
		return false
	end
	if not isJavascriptStart(string.byte(s, 1)) then
		return false
	end
	for i = 2, #s do
		if not isJavascriptPart(string.byte(s, i)) then
			return false
		end
	end
	return true
end

-- The first character may start an unquoted minimal name, and no later character may be a colon.
local function isMinimalName(s: string): boolean
	if #s == 0 then
		return false
	end
	local first = string.byte(s, 1)
	if first == 34 or first == 58 or first == 44 or first == 125 or first == 47 or first == 32 then
		return false
	end
	for i = 2, #s do
		if string.byte(s, i) == 58 then
			return false
		end
	end
	return true
end

-- The first character may start an unquoted minimal value, the last may end one, and no middle character may be
-- one of '}', ']' or ','.
local function isMinimalValue(s: string): boolean
	if #s == 0 then
		return false
	end
	local first = string.byte(s, 1)
	if
		first == 34
		or first == 58
		or first == 44
		or first == 123
		or first == 91
		or first == 93
		or first == 47
		or first == 32
	then
		return false
	end
	if string.byte(s, #s) == 32 then
		return false
	end
	for i = 2, #s do
		local code = string.byte(s, i)
		if code == 125 or code == 93 or code == 44 then
			return false
		end
	end
	return true
end

local function escapeInto(pieces: { string }, s: string)
	for i = 1, #s do
		local code = string.byte(s, i)
		if code == 92 then
			table.insert(pieces, "\\\\")
		elseif code == 13 then
			table.insert(pieces, "\\r")
		elseif code == 10 then
			table.insert(pieces, "\\n")
		elseif code == 9 then
			table.insert(pieces, "\\t")
		else
			table.insert(pieces, string.char(code))
		end
	end
end

-- A number as Java's value(Object) writes a Number: an integral one as its long, anything else as its double.
-- Longs are hi and lo here (src/core/java/Long.luau), so valueLong writes those.
local function numberText(n: number): string
	if n % 1 == 0 and n >= -9223372036854775808 and n < 9223372036854775808 then
		if n >= -2147483648 and n <= 2147483647 and n == Num.int32(n) then
			return tostring(Num.int32(n))
		end
		return string.format("%.0f", n)
	end
	if n == 9223372036854775808 then
		return "9223372036854775807" -- Java's cast to a long stops at the largest, which is this double again
	end
	return Num.doubleToString(n)
end

-- Java's OutputType.quoteValue. A number writes raw: integral as its long, anything else as its double, as
-- value's normalization does.
function OutputType.quoteValue(outputType: OutputType, value: any): string
	if value == nil then
		return "null"
	end
	if type(value) == "number" then
		return numberText(value)
	end
	if type(value) == "boolean" then
		return tostring(value)
	end
	local s = tostring(value)
	local pieces = {}
	escapeInto(pieces, s)
	if outputType == OutputType.minimal and s ~= "true" and s ~= "false" and s ~= "null" then
		local escaped = table.concat(pieces)
		if not string.find(escaped, "//", 1, true) and not string.find(escaped, "/*", 1, true) then
			if isMinimalValue(escaped) then
				return escaped
			end
		end
	end
	for i = 1, #pieces do
		if pieces[i] == '"' then
			pieces[i] = '\\"'
		end
	end
	return `"{table.concat(pieces)}"`
end

-- Java's OutputType.quoteName.
function OutputType.quoteName(outputType: OutputType, value: string): string
	local pieces = {}
	escapeInto(pieces, value)
	local escaped = table.concat(pieces)
	if outputType == OutputType.minimal then
		if not string.find(escaped, "//", 1, true) and not string.find(escaped, "/*", 1, true) then
			if isMinimalName(escaped) then
				return escaped
			end
		end
	elseif outputType == OutputType.javascript then
		if isJavascriptName(escaped) then
			return escaped
		end
	end
	local out = {}
	for i = 1, #escaped do
		local c = string.sub(escaped, i, i)
		table.insert(out, if c == '"' then '\\"' else c)
	end
	return `"{table.concat(out)}"`
end

function JsonWriter.new(writer: any): JsonWriter
	return setmetatable({
		sink = if type(writer) == "function"
			then writer
			else function(text: string)
				writer:write(text)
			end,
		writer = writer,
		stack = Seq.new(),
		current = nil,
		named = false,
		outputType = OutputType.json,
		quoteLongValues = false,
	}, JsonWriter)
end

-- The Writer, or the sink, this writes to.
function JsonWriter.getWriter(self: JsonWriter): any
	return self.writer
end

function JsonWriter.setOutputType(self: JsonWriter, outputType: OutputType)
	self.outputType = outputType
end

function JsonWriter.setQuoteLongValues(self: JsonWriter, quoteLongValues: boolean)
	self.quoteLongValues = quoteLongValues
end

function JsonWriter.name(self: JsonWriter, name: string): JsonWriter
	local current = self.current
	if current == nil then
		error("IllegalStateException: Current item must be an object.", 0)
	end
	if current.array then
		error("IllegalStateException: Current item must be an object.", 0)
	end
	if not current.needsComma then
		current.needsComma = true
	else
		self.sink(",")
	end
	self.sink(OutputType.quoteName(self.outputType, name))
	self.sink(":")
	self.named = true
	return self
end

local function requireCommaOrName(self: JsonWriter)
	local current = self.current
	if current == nil then
		return
	end
	if current.array then
		if not current.needsComma then
			current.needsComma = true
		else
			self.sink(",")
		end
	else
		if not self.named then
			error("IllegalStateException: Name must be set.", 0)
		end
		self.named = false
	end
end

function JsonWriter.object(self: JsonWriter, name: string?): JsonWriter
	if name ~= nil then
		self:name(name)
	end
	requireCommaOrName(self)
	local current: JsonObject = { array = false, needsComma = false }
	self.sink("{")
	self.stack:add(current)
	self.current = current
	return self
end

function JsonWriter.array(self: JsonWriter, name: string?): JsonWriter
	if name ~= nil then
		self:name(name)
	end
	requireCommaOrName(self)
	local current: JsonObject = { array = true, needsComma = false }
	self.sink("[")
	self.stack:add(current)
	self.current = current
	return self
end

-- Java's value(Object): everything writes through quoteValue, which writes numbers and booleans raw. The flag makes a
-- Long or a Double its text first, which is then written as any text is.
function JsonWriter.value(self: JsonWriter, value: any): JsonWriter
	if self.quoteLongValues and type(value) == "number" and value % 1 ~= 0 then
		value = Num.doubleToString(value)
	end
	requireCommaOrName(self)
	self.sink(OutputType.quoteValue(self.outputType, value))
	return self
end

-- Not Java's: a value whose JSON is there already.
function JsonWriter.raw(self: JsonWriter, text: string): JsonWriter
	requireCommaOrName(self)
	self.sink(text)
	return self
end

-- Java's value(long): the long hi and lo make, quoted through value when the flag is set, raw otherwise (a Long
-- writes as its toString, whatever the output type).
function JsonWriter.valueLong(self: JsonWriter, hi: number, lo: number): JsonWriter
	if self.quoteLongValues then
		return self:value(Long.toDecimal(hi, lo))
	end
	requireCommaOrName(self)
	self.sink(Long.toDecimal(hi, lo))
	return self
end

-- Java's value(Object) of a Double, whole or not.
function JsonWriter.valueDouble(self: JsonWriter, value: number): JsonWriter
	return self:value(if self.quoteLongValues then Num.doubleToString(value) else value)
end

-- Java's value(Object) of a Float: one a long holds as that long, as value does, anything else as the float's own
-- (shortest) text, where value takes the number for a double.
function JsonWriter.valueFloat(self: JsonWriter, value: number): JsonWriter
	value = Num.f32(value)
	if value % 1 == 0 and math.abs(value) <= 9223372036854775808 then
		return self:value(value)
	end
	requireCommaOrName(self)
	self.sink(Num.floatToString(value))
	return self
end

-- Java's value(char): the character code writes as its char.
function JsonWriter.valueChar(self: JsonWriter, code: number): JsonWriter
	return self:value(utf8.char(code))
end

function JsonWriter.set(self: JsonWriter, name: string, value: any): JsonWriter
	self:name(name)
	return self:value(value)
end

function JsonWriter.pop(self: JsonWriter): JsonWriter
	if self.named then
		error("IllegalStateException: Expected an object, array, or value since a name was set.", 0)
	end
	local current = self.stack:pop() :: JsonObject
	self.sink(if current.array then "]" else "}")
	self.current = if self.stack.size == 0 then nil else self.stack:peek()
	return self
end

-- write(char[], int, int), and what the other forms of write come to.
function JsonWriter.writeString(self: JsonWriter, text: string)
	self.sink(text)
end

function JsonWriter.flush(self: JsonWriter)
	if type(self.writer) ~= "function" then
		self.writer:flush()
	end
end

function JsonWriter.close(self: JsonWriter)
	while self.stack.size > 0 do
		self:pop()
	end
	if type(self.writer) ~= "function" then
		self.writer:close()
	end
end

JsonWriter.write = Writer.write
JsonWriter.append = Writer.append

setmetatable(JsonWriter :: any, Writer)

return table.freeze(JsonWriter)
