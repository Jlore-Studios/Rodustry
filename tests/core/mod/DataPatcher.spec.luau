--!strict
-- Rodustry: original file (GPL-3.0).
-- DataPatcher on patches and packs of content (data/upstream/vectors/mod-patches.json, tools/extract/VectorsMod.java):
-- the warnings, what each changes in the base game, and what is still changed once it is unapplied, against Java's.
local assert = require("../../assert")
local json = require("../../../tools/json")
local lib = require("../../../tools/content/lib")
local parity = require("../../../tools/content/parity")
local patches = require("../../patches")
local fs = require("@lune/fs")
local Attribute = require("../../../src/core/world/meta/Attribute")
local ContentAsset = require("../../../src/core/mod/data/ContentAsset")
local ContentType = require("../../../src/core/ctype/ContentType") :: any
local DataPatcher = require("../../../src/core/mod/DataPatcher")
local Log = require("../../../src/core/arc/util/Log")
local PatchAsset = require("../../../src/core/mod/data/PatchAsset")
local Planets = require("../../../src/core/content/Planets") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars") :: any

local PATH = "data/upstream/vectors/mod-patches.json"

local function refOf(content: any): string
	local kind = content:getContentType().name
	return if content.name ~= nil and kind ~= "bullet" then `{kind}/{content.name}` else `{kind}#{content.id}`
end

local function find(ref: string): any
	local id = string.match(ref, "^bullet#(%d+)$")
	if id ~= nil then
		return Vars.content:getByID(ContentType.bullet, tonumber(id) :: number)
	end
	local at = string.split(ref, "/")
	return Vars.content:getByName(ContentType[at[1]], at[2])
end

-- A warning as the vectors have it: without hashes, and only the first line of a failed assignment, whose rest is a stack trace.
local function plain(text: string): string
	local line = string.gsub(text, "@%x+", "@")
	if string.find(line, "^Failed to assign") or string.find(line, "^%[ContentPatcher%] Failed to assign") then
		line = string.split(line, "\n")[1]
	end
	-- A map by content is in the order of the content's identity hashes, which the vectors sort.
	return (
		string.gsub(line, "%b{}", function(map: string): string?
			local entries = string.split(string.sub(map, 2, -2), ", ")
			for _, entry in entries do
				if not string.find(entry, "^[%w-]+=bullet#%d+$") and not string.find(entry, "^[%w-]+=[%d.]+$") then
					return nil
				end
			end
			table.sort(entries)
			return "{" .. table.concat(entries, ", ") .. "}"
		end)
	)
end

-- A patch that was never read keeps the random name it was made with.
local function unnamed(name: string): string
	return if string.find(name, "^patch%-%x+%-%x+%-%x+%-%x+%-%x+$") then "patch-?" else name
end

local function plainAll(warnings: any): { string }
	local out = {}
	for _, text in warnings do
		table.insert(out, plain(text))
	end
	return out
end

-- The logic variables named for the content.
local function varsOf(all: any): { string }
	local out = {}
	for _, content in all do
		for _, name in { "@" .. content.name, "@status-" .. content.name } do
			if Vars.logicVars:get(name) ~= nil then
				table.insert(out, name)
			end
		end
	end
	return out
end

-- What a value holds, down to other content, as text: two of these differ if a patch changed the value.
local function describe(x: any, depth: number): string
	if type(x) ~= "table" then
		return tostring(x)
	elseif depth > 0 and type(x.getContentType) == "function" and x.name ~= nil then
		return x.name
	elseif depth > 8 then
		return "..."
	end
	-- A map or a set says how to iterate it, and has no order.
	local meta = getmetatable(x)
	local unordered = type(meta) == "table" and meta.__iter ~= nil and not Seq.instanceOf(x)
	local parts = {}
	for key, value in x do
		table.insert(parts, `{if unordered then "" else describe(key, depth + 1)}={describe(value, depth + 1)}`)
	end
	table.sort(parts)
	return "{" .. table.concat(parts, ",") .. "}"
end

-- Not fields of Java's, or not the patcher's work: the port's own stand-ins and caches, and what the vectors leave out.
local SKIPPED: { [string]: boolean } = { minfo = true, techNode = true, techNodes = true, id = true }

-- What afterPatch works out, which UnitType.init doesn't yet: the path types have a test of their own below.
for _, key in { "flowfieldPathType", "pathCost", "pathCostId" } do
	SKIPPED[key] = true
end

local function held(content: any): { [string]: string }
	local out = {}
	for key, value in content do
		if key == "barMap" then
			-- afterPatch makes every bar anew, as Java's does, so what a patch can change is which there are.
			local names = {}
			for name in value:keys() do
				table.insert(names, name)
			end
			out[key] = table.concat(names, ",")
		elseif not SKIPPED[key] then
			out[key] = describe(value, 1)
		end
	end
	return out
end

local function run(case: any, decoded: any, problems: { string })
	local function same(actual: any, expected: any, what: string)
		local ok, why = pcall(assert.equal, actual, expected, what)
		if not ok then
			table.insert(problems, tostring(why))
		end
	end
	local log = {}
	Log.logger = function(level: any, text: string)
		if level == Log.LogLevel.warn then
			table.insert(log, plain(text))
		end
	end
	local watched, before = {}, {}
	for _, ref in case.watch do
		watched[ref] = find(ref)
		if watched[ref] ~= nil then
			before[ref] = held(watched[ref])
		end
	end
	local assets, patchList, contentList = {}, Seq.new(), Seq.new()
	for i, input in case.assets do
		if input.type == "patch" then
			assets[i] = PatchAsset.new(input.text)
			patchList:add(assets[i])
		else
			assets[i] = ContentAsset.new(input.name .. ".json", ContentType[input.type], input.text)
			contentList:add(assets[i])
		end
	end
	local sizes = {}
	for _, type in ContentType.all do
		sizes[type.name] = Vars.content:getBy(type).size
	end
	local attributes = #Attribute.all

	-- Every field that differs from Java's, and every one that the patch changed only here.
	local function check(expected: any, decodedFields: any, what: string)
		for ref, content in watched do
			local fields = decodedFields[ref] or {}
			for key, value in fields do
				local why = parity.compare(value, content[key])
				if why ~= nil then
					table.insert(problems, `{what}: {ref}.{key}{why}`)
				end
			end
			if before[ref] ~= nil then
				local now = held(content)
				for key, text in now do
					if text ~= before[ref][key] and fields[key] == nil then
						table.insert(problems, `{what}: only the port changed {ref}.{key}`)
					end
				end
				for key in before[ref] do
					if now[key] == nil and fields[key] == nil then
						table.insert(problems, `{what}: only the port lost {ref}.{key}`)
					end
				end
			end
		end
		for ref in expected do
			assert.truthy(watched[ref], `{what}: {ref} is made`)
		end
	end

	local patcher = DataPatcher.new()
	local ok, thrown = pcall(patcher.apply, patcher, patchList, contentList)
	local made = patcher:getAddedContent():copy()
	same((DataPatcher.parser :: any).listeners.size, 0, "the parser's listeners")
	if ok then
		for i, input in case.assets do
			local asset = assets[i]
			local name = `{input.type} {i} ({input.name})`
			same(plainAll(asset.warnings), input.warnings, `{name}'s warnings`)
			same(unnamed(asset.name), input.name, `{name}'s name`)
			same(if input.type == "patch" then asset.error else asset.errored, input.error, `{name} fails`)
			if input.type ~= "patch" then
				same(if asset.content ~= nil then refOf(asset.content) else nil, input.made, `{name}'s content`)
			end
		end
		same(log, case.log, "the warnings logged")
		local left, added, grown, names = {}, {}, {}, {}
		for _, asset in patchList do
			table.insert(left, unnamed(asset.name))
		end
		for _, content in patcher:getAddedContent() do
			table.insert(added, refOf(content))
		end
		for _, type in ContentType.all do
			local more = Vars.content:getBy(type).size - sizes[type.name]
			if more ~= 0 then
				grown[type.name] = more
			end
		end
		for i = attributes + 1, #Attribute.all do
			table.insert(names, Attribute.all[i].name)
		end
		same(left, case.left, "the patches left")
		same(added, case.added, "the content added")
		same(grown, case.sizes, "how much content there is")
		same(names, case.attributes, "the attributes added")
		same(varsOf(made), case.vars, "the logic variables")
		local errored = {}
		for _, content in DataPatcher.dpMod.erroredContent do
			table.insert(errored, refOf(content))
		end
		table.sort(errored)
		same(errored, case.errored, "the content that failed")
		for _, ref in case.watch do
			watched[ref] = watched[ref] or find(ref)
		end
		-- The bullets a patch made.
		for ref in case.changed do
			watched[ref] = watched[ref] or find(ref)
		end
		check(case.changed, decoded.changed, "applied")
	else
		table.insert(problems, `apply: {tostring(thrown)}`)
	end
	patcher:unapply()
	same(varsOf(made), case.varsAfter, "the logic variables left")
	for ref in watched do
		if before[ref] == nil then
			watched[ref] = nil
		end
	end
	check(case.after, decoded.after, "unapplied")
end

local tests: { [string]: () -> () } = {}

tests["patches and packs do what Java's patcher does, and are undone as it undoes them"] = function()
	local text = fs.readFile(PATH)
	local cases, decoded = json.decode(text), lib.decode(text)
	local restore = patches.launch()
	Vars.content:init()
	Vars.state.rules.planet = Planets.serpulo
	Log.useColors = false
	local failures = {}
	for i, case in cases do
		local problems = {}
		local ok, thrown = pcall(run, case, decoded[i], problems)
		if not ok then
			table.insert(problems, tostring(thrown))
		end
		for _, problem in problems do
			table.insert(failures, `{case.name}: {problem}`)
		end
	end
	restore()
	assert.equal(table.concat(failures, "\n"), "")
end

-- Each unit's path type after a patch that changes nothing, against what Java's init gives it. A unit whose path type
-- needs the example unit errors instead, before it is touched.
tests["a patched unit's path type is Java's, or waits for its example unit"] = function()
	local restore = patches.launch()
	Vars.content:init()
	local failures = {}
	for _, unit in json.decode(fs.readFile("data/upstream/content/initialized/unit.json")).entries do
		local type = find("unit/" .. unit.name)
		if type == nil then
			continue
		end
		local patcher = DataPatcher.new()
		local ok, thrown = pcall(function()
			patcher:apply(Seq.with(PatchAsset.new(`unit.{unit.name}.health: 1`)), Seq.new())
		end)
		if ok then
			if type.flowfieldPathType ~= unit.flowfieldPathType or type.pathCostId ~= unit.pathCostId then
				table.insert(failures, `{unit.name}: {type.flowfieldPathType}, {type.pathCostId}`)
			end
		elseif
			not string.find(tostring(thrown), "not yet ported", 1, true)
			or not (unit.naval or unit.allowLegStep)
			or type.sample ~= nil
		then
			table.insert(failures, `{unit.name}: {tostring(thrown)}`)
		end
		patcher:unapply()
	end
	restore()
	assert.equal(table.concat(failures, "\n"), "")
end

return tests
