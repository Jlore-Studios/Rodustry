--!strict
-- Rodustry: original file (GPL-3.0).
-- The entity-IO extraction (tools/entity-io.luau, data/upstream/entity-io.json): every upstream revision file and
-- classids.properties replay against the committed extraction, so a stale extraction fails. Versions start at 0 and
-- rise by 1 per revision, and each revision's fields are in name order, as EntityIO writes them.

local fs = require("@lune/fs")
local assert = require("./assert")

local json = require("../tools/json")
local EntityRevisions = require("../src/core/gen/EntityRevisions")
local Jval = require("../src/core/arc/util/serialization/Jval")

local REVISIONS = "upstream/mindustry/annotations/src/main/resources/revisions"
local CLASSIDS = "upstream/mindustry/annotations/src/main/resources/classids.properties"
local TARGET = "data/upstream/entity-io.json"

type Field = { name: string, size: number?, type: string }

local function extraction(): any
	return json.decode(fs.readFile(TARGET))
end

local function entities(): { string }
	local names = {}
	for _, entry in fs.readDir(REVISIONS) do
		if fs.isDir(`{REVISIONS}/{entry}`) then
			table.insert(names, entry)
		end
	end
	table.sort(names)
	return names
end

local function upstreamFields(entity: string, file: string): (number, { Field })
	local raw = Jval.read(fs.readFile(`{REVISIONS}/{entity}/{file}`))
	local found: { Field } = {}
	local fields = (raw:get("fields") :: any):asArray()
	for i = 0, fields.size - 1 do
		local f = fields:get(i)
		local field: Field = { name = f:getString("name") :: string, type = f:getString("type") :: string }
		if f:has("size") then
			field.size = f:getInt("size", 0)
		end
		table.insert(found, field)
	end
	return raw:getInt("version", 0), found
end

local function fieldText(field: Field): string
	if field.size ~= nil then
		return `{field.name}: {field.type} (size {field.size})`
	end
	return `{field.name}: {field.type}`
end

local function checkEntity(entity: string, revisions: { any }, failures: { string })
	local files = {}
	for _, entry in fs.readDir(`{REVISIONS}/{entity}`) do
		if string.match(entry, "%.json$") then
			table.insert(files, entry)
		end
	end
	table.sort(files)
	if #files ~= #revisions then
		table.insert(failures, `{entity}: upstream has {#files} revision files but the extraction has {#revisions}`)
		return
	end
	for i, file in files do
		local revision = revisions[i]
		local version, want = upstreamFields(entity, file)
		if version ~= i - 1 then
			table.insert(failures, `{entity}/{file}: version is {version}, want {i - 1}`)
		end
		if revision.version ~= version then
			table.insert(failures, `{entity}/{file}: extraction says version {revision.version}`)
		end
		local names = {}
		for _, field in revision.fields do
			table.insert(names, fieldText(field))
		end
		local wantNames = {}
		for _, field in want do
			table.insert(wantNames, fieldText(field))
		end
		if table.concat(names, "\n") ~= table.concat(wantNames, "\n") then
			table.insert(
				failures,
				`{entity}/{file}: extraction fields differ:\n  got: {table.concat(names, ", ")}\n  want: {table.concat(
					wantNames,
					", "
				)}`
			)
		end
		local sorted = table.clone(wantNames)
		table.sort(sorted)
		if table.concat(sorted, "\n") ~= table.concat(wantNames, "\n") then
			table.insert(failures, `{entity}/{file}: fields are not in name order`)
		end
	end
end

return {
	["every upstream revision file replays against the extraction"] = function()
		local data = extraction()
		local failures: { string } = {}
		for _, entity in entities() do
			local extracted = data.entities[entity]
			if extracted == nil then
				table.insert(failures, `{entity}: no extraction entry`)
			else
				checkEntity(entity, extracted.revisions, failures)
			end
		end
		for entity in data.entities do
			if not fs.isDir(`{REVISIONS}/{entity}`) then
				table.insert(failures, `{entity}: extraction entry but no upstream revision dir`)
			end
		end
		assert.none(failures, "stale entity-io extraction")
	end,

	["the core's module has the extraction's revisions, by save id"] = function()
		local data = extraction()
		local held = 0
		-- A component's class can be in any package, and the revisions say only its own name.
		local ids: { [string]: number } = {}
		for class, id in data.classIds do
			local name = string.match(class, "[^%.]+$") :: string
			assert.equal(ids[name], nil, `two classes called {name}`)
			ids[name] = id
		end
		for name, entity in data.entities do
			local id = ids[name]
			if id == nil then
				continue
			end
			held += 1
			local entry = EntityRevisions[id]
			assert.equal(entry.name, name)
			assert.equal(#entry.revisions, #entity.revisions, `{name}'s revisions`)
			for i, revision in entity.revisions do
				local fields = {}
				for _, field in revision.fields do
					-- without its packages
					table.insert(fields, `{field.name}:{(string.gsub(field.type, "[%l%d_]+%.", ""))}`)
				end
				assert.equal(entry.revisions[i], table.concat(fields, " "), `{name}, revision {i - 1}`)
			end
		end
		local count = 0
		for _ in EntityRevisions do
			count += 1
		end
		assert.equal(count, held)
	end,

	["classids.properties replays against the extraction"] = function()
		local data = extraction()
		local want: { [string]: number } = {}
		local count = 0
		for _, line in string.split(fs.readFile(CLASSIDS), "\n") do
			local trimmed = string.match(line, "^%s*(.-)%s*$") :: string
			if trimmed ~= "" and not string.find(trimmed, "^#") then
				local name, id = string.match(trimmed, "^([^=]+)=([^=]+)$")
				assert.truthy(name ~= nil and id ~= nil, `bad classids line: {line}`)
				want[name :: string] = tonumber(id) :: number
				count += 1
			end
		end
		local failures: { string } = {}
		for name, id in want do
			if data.classIds[name] ~= id then
				table.insert(failures, `{name}: extraction says {tostring(data.classIds[name])}, want {id}`)
			end
		end
		for name, id in data.classIds :: { [string]: number } do
			if want[name] ~= id then
				table.insert(failures, `{name}: extraction id {id} but no classids line`)
			end
		end
		assert.none(failures, "stale entity-io class ids")
		assert.truthy(count > 0, "classids.properties holds no ids")
	end,
}
