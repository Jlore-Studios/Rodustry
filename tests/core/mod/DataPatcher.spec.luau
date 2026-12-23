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
local Blocks = require("../../../src/core/content/Blocks") :: any
local Events = require("../../../src/core/arc/Events") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local Items = require("../../../src/core/content/Items") :: any
local Team = require("../../../src/core/game/Team") :: any
local Tile = require("../../../src/core/world/Tile") :: any
local World = require("../../../src/core/core/World") :: any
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

-- Each unit's path type after a patch that changes nothing, against what Java's init gives it.
tests["a patched unit's path type is Java's"] = function()
	local restore = patches.launch()
	Vars.content:init()
	local failures = {}
	local seen: { [string]: boolean } = {}
	for _, unit in json.decode(fs.readFile("data/upstream/content/initialized/unit.json")).entries do
		local type = find("unit/" .. unit.name)
		local patcher = DataPatcher.new()
		patcher:apply(Seq.with(PatchAsset.new(`unit.{unit.name}.health: 1`)), Seq.new())
		if type.flowfieldPathType ~= unit.flowfieldPathType or type.pathCostId ~= unit.pathCostId then
			table.insert(failures, `{unit.name}: {type.flowfieldPathType}, {type.pathCostId}`)
		end
		patcher:unapply()
		seen[unit.name] = true
	end
	for _, type in Vars.content:units() do
		if not seen[type.name] then
			table.insert(failures, `{type.name}: not in the dump`)
		end
	end
	restore()
	assert.equal(table.concat(failures, "\n"), "")
end

-- A block's name as the vectors have it: "!" is content that is gone, "?" isn't the content now of that name.
local function marked(block: any): string
	local mark = if block.removed then "!" elseif Vars.content:block(block.name) ~= block then "?" else ""
	return mark .. block.name
end

local function contentOf(list: { any }): any
	local out = Seq.new()
	for _, one in list do
		out:add(ContentAsset.new(one[2] .. ".json", ContentType[one[1]], one[3]))
	end
	return out
end

-- One case of mod-editor.json: the map's tiles once the content they were made of is replaced.
local function edit(before: { any }, case: any): ({ any }, any)
	local patcher, nextOne = DataPatcher.new(), DataPatcher.new()
	-- Without reloadContentWorld, the arrays are left to the fixContentArrays() below.
	patcher:apply(Seq.new(), contentOf(before), false)
	local world = Vars.world
	world:setGenerating(true)
	world:resize(8, 8)
	for i, tile in case.tiles do
		local x, y = (i - 1) % 8, (i - 1) // 8
		world.tiles:seti(i - 1, Tile.new(x, y, Vars.content:block(tile[1]), Vars.content:block(tile[2]), Blocks.air))
	end
	world:tile(6, 6):setBlock(Vars.content:block("dp-big"), Team.derelict)
	for i, names in case.tiles do
		local tile = world.tiles:geti(i - 1)
		if tile:block() == Blocks.air then
			tile:setBlock(Vars.content:block(names[3]), Team.derelict)
		end
		if tile.build ~= nil and tile.build.items ~= nil then
			for _, item in Vars.content:items() do
				tile.build.items:add(item, item.id + 1)
			end
		end
		if tile.build ~= nil and tile.build.liquids ~= nil then
			for _, liquid in Vars.content:liquids() do
				tile.build.liquids:add(liquid, liquid.id + 0.5)
			end
		end
		assert.equal(tile:block().name, names[3], `the map's tile {i - 1}`)
	end
	Blocks.sorter.lastConfig = Vars.content:item("dp-tin")
	Blocks.unloader.lastConfig = Items.lead
	patcher:unapply(false)
	nextOne:apply(Seq.new(), contentOf(case.after), false)

	local shown = case.shown
	Vars.ui = {
		editor = {
			isShown = function()
				return shown
			end,
		},
	}
	Vars.renderer = { blocks = { recacheBuilding = function() end } }
	Vars.headless = false
	DataPatcher.fixContentArrays()
	Vars.headless = true
	Vars.ui, Vars.renderer = nil, nil

	local after = {}
	for i = 0, 63 do
		local tile = world.tiles:geti(i)
		local b = tile.build
		table.insert(
			after,
			{
				marked(tile:floor()),
				marked(tile:overlay()),
				marked(tile:block()),
				if b ~= nil then marked(b.block) else false,
				if b ~= nil and b.items ~= nil then b.items.items else false,
				if b ~= nil and b.liquids ~= nil then b.liquids.liquids else false,
			} :: { any }
		)
	end
	local rest = {
		last = { Blocks.sorter.lastConfig ~= nil, Blocks.unloader.lastConfig ~= nil },
		filters = { #Blocks.sorter.itemFilter, #Blocks.sorter.liquidFilter },
	}
	Blocks.sorter.lastConfig, Blocks.unloader.lastConfig = nil, nil
	nextOne:unapply()
	world:setGenerating(false)
	return after, rest
end

tests["a map open in the editor has its content replaced, or taken off it, as Java does"] = function()
	local vectors = json.decode(fs.readFile("data/upstream/vectors/mod-editor.json"), { null = false } :: any)
	local restore = patches.launch()
	Vars.content:init()
	local kept = { Vars.world, Vars.ui, Vars.renderer }
	local drop = Events.collect(function()
		Vars.world = World.new()
	end)
	local results = {}
	local ok, thrown = pcall(function()
		for i, case in vectors.cases do
			results[i] = { edit(vectors.before, case) }
		end
	end)
	Vars.world, Vars.ui, Vars.renderer = kept[1], kept[2], kept[3]
	drop()
	Groups.clear()
	restore()
	assert.truthy(ok, tostring(thrown))
	for i, case in vectors.cases do
		local after, rest = results[i][1], results[i][2]
		for j, expected in case["then"] do
			assert.equal(after[j], expected, `{case.name}: tile {j - 1}`)
		end
		assert.equal(rest.last, case.last, `{case.name}: what sorter and unloader were last set to`)
		assert.equal(rest.filters, case.filters, `{case.name}: the filters' lengths`)
	end
end

return tests
