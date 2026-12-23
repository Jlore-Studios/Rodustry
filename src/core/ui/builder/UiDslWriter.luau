--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/UiDslWriter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Converts a parsed NodeBuilder tree back into UI DSL source text.
local Character = require("../../java/Character")
local JavaEnum = require("../../java/JavaEnum")
local JavaString = require("../../java/JavaString")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local UiBuilder = require("./UiBuilder")
local UiKey = require("./UiKey")

local NodeBuilder = UiBuilder.NodeBuilder

local UiDslWriter = {}

type Text = { string }

local function indent(sb: Text, depth: number)
	table.insert(sb, string.rep("  ", depth))
end

-- Mirrors UiDslParser's getShorthandType: image uses region, everything else uses text.
local function shorthandType(key: JavaEnum.Value): JavaEnum.Value
	return if key == UiKey.image then UiKey.region else UiKey.text
end

-- (long)f of a float past a long's range is Long.MAX_VALUE, which only 2^63 equals as a float.
local LONG_LIMIT = 9223372036854775808

local function formatFloat(f: number): string
	if f == LONG_LIMIT then
		return "9223372036854775807"
	elseif f >= -LONG_LIMIT and f < LONG_LIMIT and f == math.floor(f) then
		return string.format("%.0f", if f == 0 then 0 else f)
	end
	return Num.floatToString(f)
end

-- A bare token round-trips correctly only if the parser wouldn't reinterpret it as a bool/number/keyword.
local function needsQuotes(s: string): boolean
	if s == "" then
		return true
	end
	if s == "true" or s == "false" then
		return true
	end
	local value = Strings.parseFloat(s, 0 / 0)
	if value == value then
		return true
	end

	local chars, length = JavaString.toChars(s)
	for i = 0, length - 1 do
		local c = buffer.readu16(chars, 2 * i)
		-- { } : " \
		if Character.isWhitespace(c) or c == 123 or c == 125 or c == 58 or c == 34 or c == 92 then
			return true
		end
	end
	-- avoid accidentally starting a line comment
	return string.sub(s, 1, 2) == "//"
end

-- " and \ get a \ before them, and a newline is \n.
local function quote(s: string): string
	local escaped = string.gsub(s, '["\\]', "\\%0")
	return `"{(string.gsub(escaped, "\n", "\\n"))}"`
end

local function formatValue(value: any): string
	if type(value) == "boolean" then
		return if value then "true" else "false"
	elseif type(value) == "number" then
		return formatFloat(value)
	elseif type(value) == "string" then
		return if needsQuotes(value) then quote(value) else value
	end
	error(`Unsupported value type: {Obj.toString(value)}`, 2)
end

local writeChildNode

local function writeEntries(sb: Text, entries: Seq.Seq, depth: number)
	for _, e in entries do
		-- "row" marker
		if e.key == UiKey.row and type(e.value) == "boolean" then
			indent(sb, depth)
			table.insert(sb, "row\n")
			continue
		end

		-- nested node (child added via block, shorthand, or bare)
		if NodeBuilder.instanceOf(e.value) then
			writeChildNode(sb, e.value, depth)
			continue
		end

		-- plain property: key: value
		indent(sb, depth)
		table.insert(sb, `{e.key.name}: {formatValue(e.value)}\n`)
	end
end

function writeChildNode(sb: Text, child: any, depth: number)
	indent(sb, depth)
	table.insert(sb, child.type.name)

	local shorthandKey = shorthandType(child.type)
	local shorthand: any = nil
	for _, e in child.entries do
		if e.key == shorthandKey and type(e.value) == "string" then
			shorthand = e
			break
		end
	end

	local rest = Seq.new()
	for _, e in child.entries do
		if e ~= shorthand then
			rest:add(e)
		end
	end

	if shorthand ~= nil then
		table.insert(sb, `: {formatValue(shorthand.value)}`)
	end

	if rest:isEmpty() then
		table.insert(sb, "\n")
	else
		if shorthand ~= nil then
			table.insert(sb, " ")
		end
		table.insert(sb, "{\n")
		writeEntries(sb, rest, depth + 1)
		indent(sb, depth)
		table.insert(sb, "}\n")
	end
end

-- Writes the root node's entries (no wrapping block, since root is an implicit table body).
function UiDslWriter.write(root: any): string
	local sb: Text = {}
	writeEntries(sb, root.entries, 0)
	return table.concat(sb)
end

return UiDslWriter
