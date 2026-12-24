--!strict
-- Rodustry: original file (GPL-3.0).
-- Turns the content dump (data/upstream/content/constructed, tools/extract/ContentDump.java) into Luau data modules,
-- src/core/content/data/<type>.luau, which the port's content loader builds its content from (docs/PLAN.md, M4).
--
-- A module returns the dump's entries as Luau tables, with these changes:
--   - A float is the exact float Java held: the dump's text (Float.toString's shortest) is read and checked against
--     Num.floatToString, Java's own Float.toString, so a number that reads ambiguously can't slip through.
--   - A null field is left out. A null inside an array, where it means something (a unit's targetFlags ends in one),
--     is NULL, the frozen table { ["$null"] = true } the module defines.
--   - An asset ({"$asset": ...}: a texture, a sound) is left out. Rendering state isn't content data.
-- Every other marker ($ref, $color, $enum, $lambda, $effect, $tech, $map, $same, $class, $double, ...) stays as it is,
-- for the loader to read. Keys are sorted, so a regenerated module diffs by field. The layout is this file's own:
-- stylua skips the folder (.styluaignore), and `lune run tools/content check` holds each module to what this writes.

local Num = require("../../src/core/java/Num")
local json = require("../json")

local lib = {}

local NULL = table.freeze({ ["$null"] = true })
lib.NULL = NULL

-- Whether the module being written has a NULL in it, so it defines NULL only then.
local usedNull = false

local scratch = buffer.create(4)

-- The float one ulp above (dir 1) or below (dir -1) x, by its bits.
local function nextFloat(x: number, dir: number): number
	buffer.writef32(scratch, 0, x)
	local bits = buffer.readu32(scratch, 0)
	if x == 0 then
		bits = if dir > 0 then 1 else 0x80000001
	elseif (x > 0) == (dir > 0) then
		bits += 1
	else
		bits -= 1
	end
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

-- A number's text from the dump: an int as it is, a float (it has a '.' or an exponent) as the float whose
-- Float.toString is that text.
function lib.number(text: string): number
	local value = tonumber(text) :: number
	if not string.find(text, "[.eE]") then
		return value
	end
	local float = Num.f32(value)
	for _, candidate in { float, nextFloat(float, 1), nextFloat(float, -1) } do
		if Num.floatToString(candidate) == text then
			return candidate
		end
	end
	error(`content: no float reads as {text}`, 0)
end

local function freeze(value: any): any
	if type(value) == "table" and not table.isfrozen(value) then
		for _, held in value do
			freeze(held)
		end
		table.freeze(value)
	end
	return value
end

-- The dumps decoded so far, by their text: a spec asks for the blocks' 4 MB once a test.
local decoded: { [string]: any } = {}

-- A dump, decoded once and frozen, since everything that asks gets the same one.
function lib.decode(text: string): any
	local dump = decoded[text]
	if dump == nil then
		dump = freeze(json.decode(text, { null = NULL, number = lib.number }))
		decoded[text] = dump
	end
	return dump
end

local KEYWORDS = {}
for _, word in
	string.split(
		"and break continue do else elseif end false for function if in local nil not or repeat return then true until while",
		" "
	)
do
	KEYWORDS[word] = true
end

local function key(name: string): string
	if string.match(name, "^[%a_][%w_]*$") and not KEYWORDS[name] then
		return name
	end
	return "[" .. lib.quote(name) .. "]"
end

-- A Luau string literal for s, its UTF-8 bytes as they are and control bytes escaped.
function lib.quote(s: string): string
	local out = string.gsub(s, '[%c"\\]', function(c: string): string
		if c == "\n" then
			return "\\n"
		elseif c == '"' or c == "\\" then
			return "\\" .. c
		end
		return string.format("\\%03d", string.byte(c))
	end)
	return '"' .. out .. '"'
end

-- The shortest decimal that reads back to x.
local function numberText(x: number): string
	if x == math.floor(x) and math.abs(x) < 2 ^ 53 then
		return if x == 0 and 1 / x < 0 then "-0" else string.format("%d", x)
	end
	for digits = 1, 17 do
		local text = string.format(`%.{digits}g`, x)
		if tonumber(text) == x then
			return text
		end
	end
	error(`content: can't write {x}`, 0)
end

local function isArray(t: { [any]: any }): boolean
	if next(t) == nil then
		return true
	end
	local n = 0
	for k in t do
		if type(k) ~= "number" then
			return false
		end
		n += 1
	end
	return n == #t
end

local function isAsset(v: any): boolean
	return type(v) == "table" and v["$asset"] ~= nil
end

-- v as a Luau expression. A top-level entry (depth 0) puts each field on its own line.
function lib.write(v: any, depth: number): string
	if v == NULL then
		usedNull = true
		return "NULL"
	elseif type(v) == "number" then
		return numberText(v)
	elseif type(v) == "string" then
		return lib.quote(v)
	elseif type(v) == "boolean" then
		return tostring(v)
	end
	assert(type(v) == "table", "content: a value of type " .. type(v))
	if next(v) == nil then
		return "{}"
	elseif isArray(v) then
		local parts = table.create(#v)
		local loose = false
		for i, item in v do
			parts[i] = lib.write(item, depth + 1)
			loose = loose or type(item) == "table" or type(item) ~= type(v[1])
		end
		-- An array of tables or of mixed types is any to the type checker, whose strict mode wants one element type.
		return "{ " .. table.concat(parts, ", ") .. " }" .. (if loose then " :: { any }" else "")
	end
	local names = {}
	for name, value in v do
		if value ~= NULL and not isAsset(value) then
			table.insert(names, name)
		end
	end
	table.sort(names)
	local parts = table.create(#names)
	for i, name in names do
		parts[i] = key(name) .. " = " .. lib.write(v[name], depth + 1)
	end
	if depth == 0 then
		return "{\n\t\t" .. table.concat(parts, ",\n\t\t") .. ",\n\t}"
	end
	return "{ " .. table.concat(parts, ", ") .. " }"
end

-- The data module for one dump file.
function lib.module(file: string, text: string): string
	local dump = lib.decode(text)
	local entries = table.create(#dump.entries)
	usedNull = false
	for i, entry in dump.entries do
		entries[i] = "\t" .. lib.write(entry, 0)
	end
	local body = table.concat(entries, ",\n")
	return table.concat({
		"--!strict",
		"-- Rodustry: original file (GPL-3.0).",
		`-- Generated by \`lune run tools/content generate\` from data/upstream/content/constructed/{file}: Mindustry's own`,
		`-- content (GPL-3.0, Anuke and contributors), as tools/content/lib.luau describes. Don't edit it: regenerate it.`,
		"",
		'local DataType = require("../DataType")'
			.. (if usedNull then '\n\nlocal NULL = table.freeze({ ["$null"] = true })' else ""),
		"",
		`return DataType({lib.quote(dump.type)}, function(): \{ any \}`,
		"\treturn {",
		body .. ",",
		"\t}",
		"end)",
		"",
	}, "\n")
end

return table.freeze(lib)
