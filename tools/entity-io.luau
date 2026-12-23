--!strict
-- Rodustry: original file (GPL-3.0).
-- The entity-IO extraction (docs/ENTITY_COMPONENTS.md), run from the repository root:
--
--   lune run tools/entity-io extract   write data/upstream/entity-io.json from upstream's revision files, and what the
--                                      core reads of it, src/core/gen/EntityRevisions.luau
--   lune run tools/entity-io check      fail if either isn't what extract writes (a stale one fails)
--
-- Upstream's annotation processor records every entity's serialized fields in
-- upstream/mindustry/annotations/src/main/resources/revisions/<Entity>/<n>.json (field name, Java type, and, in the
-- oldest revision, each field's size) and the save IDs in classids.properties next to it. The port never guesses
-- those tables: read and write follow this extraction, and tests/EntityIO.spec.luau replays every upstream file
-- against it, so a stale extraction fails.

local fs = require("@lune/fs")
local process = require("@lune/process")

local Jval = require("../src/core/arc/util/serialization/Jval")

local REVISIONS = "upstream/mindustry/annotations/src/main/resources/revisions"
local CLASSIDS = "upstream/mindustry/annotations/src/main/resources/classids.properties"
local TARGET = "data/upstream/entity-io.json"
local MODULE = "src/core/gen/EntityRevisions.luau"

type Field = { name: string, size: number?, type: string }
type Revision = { version: number, fields: { Field } }

-- The extraction's text, with sorted keys throughout so it is stable from run to run. Only the shapes below
-- occur (strings, ints, sequential arrays, string-keyed objects), so the encoder knows each table's shape.
local function str(value: string): string
	local escaped = string.gsub(value, '[%c\\"]', function(char: string): string
		if char == "\\" then
			return "\\\\"
		elseif char == '"' then
			return '\\"'
		elseif char == "\n" then
			return "\\n"
		elseif char == "\r" then
			return "\\r"
		elseif char == "\t" then
			return "\\t"
		else
			return `\\u{string.format("%04x", string.byte(char))}`
		end
	end)
	return `"{escaped}"`
end

local function fieldOf(field: Field): string
	if field.size ~= nil then
		return '{"name":'
			.. str(field.name)
			.. ',"size":'
			.. tostring(field.size)
			.. ',"type":'
			.. str(field.type)
			.. "}"
	end
	return '{"name":' .. str(field.name) .. ',"type":' .. str(field.type) .. "}"
end

local function revisionOf(revision: Revision): string
	local parts = {}
	for _, field in revision.fields do
		table.insert(parts, fieldOf(field))
	end
	return '{"fields":[' .. table.concat(parts, ",") .. '],"version":' .. revision.version .. "}"
end

-- One entity's revisions, oldest first, from its revision files. The files are Hjson (unquoted keys), so they
-- read through Jval, the ported Hjson reader; every number here is an int.
local function revisionsOf(entity: string): { Revision }
	local dir = `{REVISIONS}/{entity}`
	local names = {}
	for _, entry in fs.readDir(dir) do
		if string.match(entry, "%.json$") then
			table.insert(names, entry)
		end
	end
	table.sort(names)
	local out: { Revision } = {}
	for _, name in names do
		local raw = Jval.read(fs.readFile(`{dir}/{name}`))
		local rawFields = (raw:get("fields") :: any):asArray()
		local fields: { Field } = {}
		for i = 0, rawFields.size - 1 do
			local f = rawFields:get(i)
			local field: Field = { name = f:getString("name") :: string, type = f:getString("type") :: string }
			if f:has("size") then
				field.size = f:getInt("size", 0)
			end
			table.insert(fields, field)
		end
		table.insert(out, { version = raw:getInt("version", 0), fields = fields })
	end
	return out
end

local function classIds(): { [string]: number }
	local ids: { [string]: number } = {}
	for _, line in string.split(fs.readFile(CLASSIDS), "\n") do
		local trimmed = string.match(line, "^%s*(.-)%s*$") :: string
		if trimmed ~= "" and not string.find(trimmed, "^#") then
			local name, id = string.match(trimmed, "^([^=]+)=([^=]+)$")
			assert(name ~= nil and id ~= nil, `entity-io: bad classids line: {line}`)
			ids[name] = tonumber(id) :: number
		end
	end
	return ids
end

local function build(): string
	local names = {}
	for _, entry in fs.readDir(REVISIONS) do
		if fs.isDir(`{REVISIONS}/{entry}`) then
			table.insert(names, entry)
		end
	end
	table.sort(names)
	local entityParts = {}
	for _, name in names do
		local revisionParts = {}
		for _, revision in revisionsOf(name) do
			table.insert(revisionParts, revisionOf(revision))
		end
		table.insert(entityParts, str(name) .. ':{"revisions":[' .. table.concat(revisionParts, ",") .. "]}")
	end
	local ids = classIds()
	local idNames = {}
	for name in ids do
		table.insert(idNames, name)
	end
	table.sort(idNames)
	local idParts = {}
	for _, name in idNames do
		table.insert(idParts, str(name) .. ":" .. ids[name])
	end
	return '{"classIds":{' .. table.concat(idParts, ",") .. '},"entities":{' .. table.concat(entityParts, ",") .. "}}\n"
end

-- A Java type without its packages, which no two of the types here share a name without.
local function short(type_: string): string
	return (string.gsub(type_, "[%l%d_]+%.", ""))
end

-- The entities that have a save ID, as a Luau module: the core can't read a file.
local function module(): string
	-- A component's save ID goes by its full name, and its revisions by the last part of that name.
	local ids: { [string]: number } = {}
	for name, id in classIds() do
		ids[string.match(name, "[^.]+$") :: string] = id
	end
	local names = {}
	for _, entry in fs.readDir(REVISIONS) do
		if fs.isDir(`{REVISIONS}/{entry}`) then
			table.insert(names, entry)
		end
	end
	local rows: { { id: number, text: string } } = {}
	for _, name in names do
		local id = ids[name]
		if id == nil then
			continue
		end
		local lines = {}
		for i, revision in revisionsOf(name) do
			assert(revision.version == i - 1, `entity-io: {name}'s revisions skip {i - 1}`)
			local fields = {}
			for _, field in revision.fields do
				table.insert(fields, `{field.name}:{short(field.type)}`)
			end
			table.insert(lines, `			"{table.concat(fields, " ")}",\n`)
		end
		table.insert(rows, {
			id = id,
			text = `	[{id}] = \{\n		name = "{name}",\n		revisions = \{\n{table.concat(lines)}		},\n	},\n`,
		})
	end
	table.sort(rows, function(a, b)
		return a.id < b.id
	end)
	local text = {}
	for _, row in rows do
		table.insert(text, row.text)
	end
	return `--!strict\n-- Rodustry: original file (GPL-3.0).\n`
		.. "-- Written by tools/entity-io.luau from upstream's revision files\n"
		.. "-- (annotations/src/main/resources/revisions): what each entity's saved state holds, by its save id. A revision\n"
		.. "-- is its fields in the order they are written, each with its Java type; the oldest, 0, is first.\n"
		.. "-- stylua: ignore\n"
		.. "local revisions: { [number]: { name: string, revisions: { string } } } = {\n"
		.. table.concat(text)
		.. "}\n\nreturn revisions\n"
end

local command = process.args[1]
if command == "extract" then
	fs.writeFile(TARGET, build())
	fs.writeFile(MODULE, module())
	print(`entity-io: wrote {TARGET} and {MODULE}`)
elseif command == "check" then
	local want, stale = build(), nil :: string?
	if not fs.isFile(TARGET) then
		stale = `{TARGET} is missing: run lune run tools/entity-io extract`
	elseif fs.readFile(TARGET) ~= want then
		stale = `{TARGET} is stale: run lune run tools/entity-io extract`
	elseif not fs.isFile(MODULE) or fs.readFile(MODULE) ~= module() then
		stale = `{MODULE} is stale: run lune run tools/entity-io extract`
	end
	if stale ~= nil then
		print(`entity-io: {stale}`)
		process.exit(1)
	end
	print("entity-io: extraction current")
else
	print("usage: lune run tools/entity-io extract|check")
	process.exit(2)
end
