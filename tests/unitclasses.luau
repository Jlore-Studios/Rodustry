--!strict
-- Rodustry: original file (GPL-3.0).
-- The unit classes upstream's annotation processor generates, assembled from the ported components by its own
-- declarations (data/entities/comps.json and classes.json), and an EntityMapping over them. src/core/entities will have
-- both (docs/lanes/entities.md, Next); until it does, a spec that makes units installs these.

local fs = require("@lune/fs")
local json = require("../tools/json")
local EntityProcess = require("../src/core/entities/EntityProcess")
local Needs = require("../src/core/entities/units/Needs")
local ObjectMap = require("../src/core/arc/struct/ObjectMap")

local unitclasses = {}

local declared: any = json.decode(fs.readFile("data/entities/comps.json"))
local generated: any = json.decode(fs.readFile("data/entities/classes.json"))

-- Every generated class with units' components, by name.
unitclasses.byName = {} :: { [string]: any }

local mapping = { nameMap = ObjectMap.new() :: any }
local idMap: { [number]: () -> any } = {}

function mapping.map(name: string): (() -> any)?
	return mapping.nameMap:get(name)
end

function mapping.mapInt(id: number): (() -> any)?
	return idMap[id]
end

unitclasses.mapping = mapping

-- The generated name of a definition's class: its components' names, joined.
local function classOf(def: any): string
	local names = table.clone(def.value)
	table.sort(names)
	local name = if #names == 1 then `{names[1]}Entity` else table.concat(names)
	if def.legacy then
		name ..= `Legacy{string.upper(string.sub(def.name, 1, 1))}{string.sub(def.name, 2)}`
	end
	return name
end

-- BuildingTetherComp isn't ported: its fields and no behavior, so its two classes can be made.
local tether = {
	component = {
		name = "BuildingTetherComp",
		depends = { (require :: any)("../src/core/entities/comp/UnitComp") },
		nulls = { "building" },
	},
	fields = {},
}

local ids: { [string]: number } = {}
for _, class in generated do
	ids[class.name] = class.classId
end

for _, def in declared.defs do
	if table.find(def.value, "Unit") == nil then
		continue
	end
	local name = classOf(def)
	local class = unitclasses.byName[name]
	if class == nil then
		local value = {}
		for i, comp in def.value do
			value[i] = if comp == "BuildingTether"
				then tether
				else (require :: any)(`../src/core/entities/comp/{comp}Comp`)
		end
		class = EntityProcess.define({
			name = name,
			value = value,
			classId = ids[name] or error(`{def.name}: no class {name}`),
			excludeGroups = def.excludeGroups,
		})
		unitclasses.byName[name] = class
		idMap[class:classId()] = class.new
		mapping.nameMap:put(name, class.new)
	end
	-- a definition is named for its type's field, and the map has the type's name too
	mapping.nameMap:put(def.name, class.new)
	mapping.nameMap:put((string.gsub(def.name, "%u", function(c: string): string
		return "-" .. string.lower(c)
	end)), class.new)
end

-- Has an id name a constructor, or none, as a mod's class would.
function unitclasses.listed(id: number, constructor: (() -> any)?)
	idMap[id] = constructor :: any
end

-- Has unit types make units, until uninstall().
function unitclasses.install()
	Needs.EntityMapping = mapping
end

function unitclasses.uninstall()
	Needs.EntityMapping = nil
end

return unitclasses
