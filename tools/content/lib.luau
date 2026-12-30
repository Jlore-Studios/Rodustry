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
-- A type of more than 100 kB has its entries in modules of at most that, src/core/content/parts/<type><number>.luau, without the fields that
-- they share with most others, which the data module has (DataType). A list of one entry that is longer than that itself, a planet's sectors,
-- is split in the same way.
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

-- A module with more text than this is split: a client's frame can go by between two of them.
local PART = 100000

local function header(file: string): { string }
	return {
		"--!strict",
		"-- Rodustry: original file (GPL-3.0).",
		`-- Generated by \`lune run tools/content generate\` from data/upstream/content/constructed/{file}: Mindustry's own`,
		`-- content (GPL-3.0, Anuke and contributors), as tools/content/lib.luau describes. Don't edit it: regenerate it.`,
		"",
	}
end

local NULL_LINE = '\n\nlocal NULL = table.freeze({ ["$null"] = true })'

type Written = { names: { string }, texts: { [string]: string } }

-- The fields of a table, each as its text.
local function fieldsOf(v: { [string]: any }): Written
	local names, texts = {}, {}
	for name, value in v do
		if value ~= NULL and not isAsset(value) then
			table.insert(names, name)
			texts[name] = lib.write(value, 1)
		end
	end
	table.sort(names)
	return { names = names, texts = texts }
end

-- The fields that more than half of them have with the same text.
local function baseOf(all: { Written }): Written
	local counts: { [string]: { [string]: number } } = {}
	local base: Written = { names = {}, texts = {} }
	for _, one in all do
		for name, text in one.texts do
			local of = counts[name] or {}
			counts[name] = of
			of[text] = (of[text] or 0) + 1
			if of[text] > #all / 2 and base.texts[name] == nil then
				base.texts[name] = text
				table.insert(base.names, name)
			end
		end
	end
	table.sort(base.names)
	return base
end

local function writeFields(one: Written, base: Written?): string
	local lines = {}
	for _, name in one.names do
		if base == nil or base.texts[name] ~= one.texts[name] then
			table.insert(lines, `\t\t{key(name)} = {one.texts[name]},`)
		end
	end
	local without = {}
	for _, name in if base ~= nil then base.names else {} do
		if one.texts[name] == nil then
			table.insert(without, lib.quote(name))
		end
	end
	if #without > 0 then
		table.insert(lines, `\t\t["$without"] = \{ {table.concat(without, ", ")} },`)
	end
	return if #lines == 0 then "{}" else `\{\n{table.concat(lines, "\n")}\n\t}`
end

-- The data module for one dump file, and the modules in PARTS that it takes its entries from, by name: none for a small one.
function lib.modules(file: string, text: string): (string, { [string]: string })
	local dump = lib.decode(text)
	local whole = table.create(#dump.entries)
	usedNull = false
	for i, entry in dump.entries do
		whole[i] = "\t" .. lib.write(entry, 0)
	end
	local body = table.concat(whole, ",\n")
	local out = header(file)
	local modules: { [string]: string } = {}
	if #body <= PART then
		table.insert(out, 'local DataType = require("../DataType")' .. (if usedNull then NULL_LINE else ""))
		table.insert(out, "")
		table.insert(out, `return DataType({lib.quote(dump.type)}, function(): \{ any }`)
		table.insert(out, "\treturn {")
		table.insert(out, body .. ",")
		table.insert(out, "\t}\nend)\n")
		return table.concat(out, "\n"), modules
	end

	local groups, count = {}, 0
	-- Writes these, and what says of which entry's field they are.
	local function group(of: string, all: { Written })
		usedNull = false
		local base = baseOf(all)
		local parts, held, size = {}, {}, 0
		local function finish()
			count += 1
			local name = string.format("%s%02d", dump.type, count)
			local lines = header(file)
			local list = table.concat(held, ",\n\t")
			if string.find(list, "%f[%w]NULL%f[%W]") ~= nil then
				table.insert(lines, `{string.sub(NULL_LINE, 3)}\n`)
			end
			table.insert(lines, `return function(): \{ any }\n\treturn \{\n\t{list},\n\t}\nend\n`)
			modules[name] = table.concat(lines, "\n")
			table.insert(
				parts,
				`\t\t\tfunction(): () -> \{ any }\n\t\t\t\treturn require("../parts/{name}")\n\t\t\tend,`
			)
			held, size = {}, 0
		end
		for _, one in all do
			local own = writeFields(one, base)
			if size > 0 and size + #own > PART then
				finish()
			end
			table.insert(held, own)
			size += #own
		end
		finish()
		table.insert(
			groups,
			`\t\{\n{of}\t\tbase = function(): \{ [string]: any }\n\t\t\treturn {writeFields(base)}\n\t\tend,\n\t\tparts = \{\n{table.concat(
				parts,
				"\n"
			)}\n\t\t},\n\t},`
		)
	end

	local all, lists = {}, {}
	for i, entry in dump.entries do
		local one = fieldsOf(entry)
		for _, name in one.names do
			-- A list that is too long for a module itself has its own.
			if #one.texts[name] > PART and isArray(entry[name]) then
				one.texts[name] = "{} :: { any }"
				table.insert(lists, { entry = i, field = name })
			end
		end
		all[i] = one
	end
	group("", all)
	for _, list in lists do
		local items = {}
		for i, item in dump.entries[list.entry][list.field] do
			items[i] = fieldsOf(item)
		end
		group(`\t\tentry = {list.entry},\n\t\tfield = {lib.quote(list.field)},\n`, items)
	end
	local made = table.concat(groups, "\n")
	table.insert(
		out,
		'local DataType = require("../DataType")'
			.. (if string.find(made, "%f[%w]NULL%f[%W]") ~= nil then NULL_LINE else "")
	)
	table.insert(out, "")
	table.insert(out, `return DataType({lib.quote(dump.type)}, \{\n{made}\n} :: \{ any })\n`)
	return table.concat(out, "\n"), modules
end

-- The data module for one dump file.
function lib.module(file: string, text: string): string
	return (lib.modules(file, text))
end

return table.freeze(lib)
