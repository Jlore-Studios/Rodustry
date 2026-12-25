--!strict
-- Rodustry: original file (GPL-3.0).
-- Assembles entity classes from their components, as upstream's annotation processor does when Mindustry is built
-- (annotations/src/main/java/mindustry/annotations/entity/EntityProcess.java; docs/ENTITY_COMPONENTS.md has the
-- contract). Java generates a class's source; here define() builds the class table when its module loads, by the same
-- rules, from what each component module declares in its `component` table:
--
--   name        its Java name ("VelComp"), which orders methods that share a priority
--   depends     the components it implements (EntityComp is implied)
--   base        @Component(base = true)
--   nulls       its object fields without an initializer: nil when made, and nil again when a pool resets them
--   fresh       its fields whose initializer runs for each instance: { name, make, primitive }. A class makes all of
--               its components' in the order of their names, as the generated class declares them, so random ones draw so.
--               A pool's reset runs a primitive's again and leaves an object's alone, as Java's reset does
--   sync        its @SyncField fields, each "lerp" or, for an angle, "slerp"
--   syncLocal   its @SyncLocal fields, which a snapshot leaves alone on the player's own entity
--   noSync      its @NoSync fields, which a snapshot leaves out, and noSerialize, its @NoSerialize ones, which a save does
--   replace     its @Replace methods
--   priority    its @MethodPriority values
--   abstract    the methods it leaves to another component
--   empty       its methods with an empty body, which merging skips
--
-- and its `fields`: the defaults that are constants. Every other function in the module is a method, taking the entity
-- first, and the rest of its values are its statics. A field that shares its name with a method takes a Field suffix.
--
-- tests/EntityComps.spec.luau holds each component's declarations to upstream's sources
-- (data/entities/comps.json).
local Groups = require("../gen/Groups")
local EntityIO = require("./EntityIO")
local GroupDefs = require("./GroupDefs")
local Pool = require("../arc/util/pooling/Pool")
local Pools = require("../arc/util/pooling/Pools")

local EntityProcess = {}

export type Fresh = { name: string, make: () -> any, primitive: boolean? }

export type Component = {
	name: string,
	depends: { any }?,
	base: boolean?,
	nulls: { string }?,
	fresh: { Fresh }?,
	sync: { [string]: string }?,
	syncLocal: { [string]: boolean }?,
	noSync: { [string]: boolean }?,
	noSerialize: { [string]: boolean }?,
	replace: { [string]: boolean }?,
	priority: { [string]: number }?,
	abstract: { [string]: boolean }?,
	empty: { [string]: boolean }?,
}

export type EntityDef = {
	-- The generated class's name.
	name: string,
	-- The @EntityDef's components.
	value: { any },
	-- The save id, from upstream's classids.properties.
	classId: number?,
	pooled: boolean?,
	serialize: boolean?,
	-- @EntityDef(genio = false) is false: the entity writes its own state.
	genio: boolean?,
	excludeGroups: { string }?,
	-- The port's: its instances change few of their constant fields. Those stay on the class until an instance writes its own,
	-- which takes less memory, and a little longer to read.
	still: boolean?,
}

-- What a component module holds that isn't a method or a static.
local RESERVED = { component = true, fields = true, instanceOf = true }

-- A list or table that may be nil, to loop over.
local function orEmpty(x: any): any
	return if x ~= nil then x else {}
end

local function component(comp: any): Component
	return comp.component
end

local dependencies: { [any]: { any } } = {}

-- Every component this one depends on, itself excluded.
local function getDependencies(comp: any): { any }
	local known = dependencies[comp]
	if known ~= nil then
		return known
	end
	local result: { any } = {}
	local function add(other: any)
		if other ~= comp and table.find(result, other) == nil then
			table.insert(result, other)
		end
	end
	for _, depended in orEmpty(component(comp).depends) do
		add(depended)
		for _, inner in getDependencies(depended) do
			add(inner)
		end
	end
	local EntityComp = (require :: any)("./comp/EntityComp")
	add(EntityComp)
	dependencies[comp] = result
	return result
end

EntityProcess.getDependencies = getDependencies

-- Every component a definition has.
function EntityProcess.allComponents(value: { any }): { any }
	local out: { any } = {}
	for _, comp in value do
		if table.find(out, comp) == nil then
			table.insert(out, comp)
		end
		for _, depended in getDependencies(comp) do
			if table.find(out, depended) == nil then
				table.insert(out, depended)
			end
		end
	end
	return out
end

local function priorityOf(comp: any, method: string): number
	local priority = component(comp).priority
	return if priority ~= nil and priority[method] ~= nil then priority[method] else 0
end

local function has(set: { [string]: boolean }?, method: string): boolean
	return set ~= nil and set[method] == true
end

-- The components whose implementations of a method an entity runs, in order: one, or every void one. Java also picks one
-- of several that return a value when none has @Replace. No upstream class has such a method (tests/EntityComps.spec.luau
-- checks), and a module can't say that a function returns a value, so a component that made one would need @Replace here.
function EntityProcess.resolve(components: { any }, method: string): { any }
	local found: { any } = {}
	local replaced = false
	for _, comp in components do
		if type(comp[method]) == "function" and not has(component(comp).abstract, method) then
			table.insert(found, comp)
			replaced = replaced or has(component(comp).replace, method)
		end
	end
	if replaced and #found > 1 then
		-- highest priority first; replacement means priority; otherwise, the component with the most dependencies
		local function compare(a: any, b: any): number
			local byPriority = priorityOf(a, method) - priorityOf(b, method)
			if byPriority ~= 0 then
				return byPriority
			end
			local ra, rb = has(component(a).replace, method), has(component(b).replace, method)
			if ra ~= rb then
				return if ra then 1 else -1
			end
			return #getDependencies(a) - #getDependencies(b)
		end
		local best = found[1]
		for _, comp in found do
			if compare(comp, best) > 0 then
				best = comp
			end
		end
		for _, comp in found do
			if comp ~= best and compare(comp, best) == 0 then
				error(
					`EntityProcess: {component(best).name} and {component(comp).name} both implement {method}; `
						.. "use priority to say which one is used"
				)
			end
		end
		return { best }
	end
	table.sort(found, function(a, b)
		local pa, pb = priorityOf(a, method), priorityOf(b, method)
		if pa ~= pb then
			return pa < pb
		end
		return component(a).name < component(b).name
	end)
	return found
end

-- One function that runs them all in order. Only void methods are ever chained.
local function chain(functions: { (...any) -> ...any }, method: string): (...any) -> ...any
	local count = #functions
	if count == 1 then
		return functions[1]
	elseif method == "update" then
		-- it has no arguments, and a unit's twenty run in every tick
		return @native function(self: any)
			for i = 1, count do
				functions[i](self)
			end
		end
	elseif count == 2 then
		local a, b = functions[1], functions[2]
		return function(...: any)
			a(...)
			b(...)
		end
	elseif count == 3 then
		local a, b, c = functions[1], functions[2], functions[3]
		return function(...: any)
			a(...)
			b(...)
			c(...)
		end
	end
	return function(...: any)
		for i = 1, count do
			functions[i](...)
		end
	end
end

local function sortedMethods(components: { any }): { string }
	local names: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, comp in components do
		for name, value in comp do
			if type(value) == "function" and not RESERVED[name] and not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	return names
end

-- Whether an entity has a component: Java's `x instanceof Velc`, by the component's name.
@native
function EntityProcess.is(x: any, name: string): boolean
	if type(x) ~= "table" then
		return false
	end
	local components = x.components
	return type(components) == "table" and components[name] == true
end

-- The groups an entity with these components is in, in upstream's order.
function EntityProcess.groupsOf(components: { any }, excludeGroups: { string }?): { string }
	local names: { [string]: boolean } = {}
	for _, comp in components do
		names[component(comp).name] = true
	end
	local out: { string } = {}
	for _, group in GroupDefs.groups do
		if not names[group.value] or (excludeGroups ~= nil and table.find(excludeGroups, group.name) ~= nil) then
			continue
		end
		local excluded = false
		for _, name in orEmpty(group.exclude) do
			excluded = excluded or names[name] == true
		end
		if not excluded then
			table.insert(out, group.name)
		end
	end
	return out
end

-- Builds a definition's class: its instances' metatable, with every merged method, new() (Java's constructor) and
-- create().
function EntityProcess.define(def: EntityDef): any
	local components = EntityProcess.allComponents(def.value)
	local class: any = {}
	class.__index = class

	-- What each instance starts as: the constant fields. The rest are made in name order.
	local template: { [string]: any } = {}
	local owners: { [string]: string } = {}
	local fresh: { Fresh } = {}
	-- What a pool's reset does to each field, by name.
	local resets: { { name: string, value: any, make: (() -> any)? } } = {}
	local function claim(name: string, comp: any)
		if owners[name] ~= nil then
			error(`EntityProcess: {def.name}: {component(comp).name} redefines {owners[name]}'s field {name}`)
		end
		owners[name] = component(comp).name
	end

	local names: { [string]: boolean } = {}
	local synced: { EntityIO.SyncField } = {}
	local io: EntityIO.Fields =
		{ classId = def.classId, synced = synced, syncLocal = {}, noSync = {}, noSerialize = {} }
	for _, comp in components do
		local meta = component(comp)
		names[meta.name] = true
		for name, move in orEmpty(meta.sync) do
			table.insert(synced, { name = name, angle = move == "slerp" })
		end
		for _, kind in { "syncLocal", "noSync", "noSerialize" } do
			for name in orEmpty((meta :: any)[kind]) do
				(io :: any)[kind][name] = true
			end
		end
		for name, value in orEmpty(comp.fields) do
			claim(name, comp)
			template[name] = value
			if type(value) ~= "table" and type(value) ~= "string" then
				table.insert(resets, { name = name, value = value })
			end
		end
		for _, name in orEmpty(meta.nulls) do
			claim(name, comp)
			table.insert(resets, { name = name, value = nil })
		end
		for _, field in orEmpty(meta.fresh) do
			claim(field.name, comp)
			table.insert(fresh, field)
			if field.primitive then
				table.insert(resets, { name = field.name, value = nil, make = field.make })
			end
		end
		for name, value in comp do
			if type(value) ~= "function" and not RESERVED[name] then
				class[name] = value
			end
		end
	end
	-- Java makes and resets fields in name order, which decides the order the initializers that draw random numbers run in.
	local function byName(a: { name: string }, b: { name: string }): boolean
		return a.name < b.name
	end
	table.sort(resets, byName :: any)
	table.sort(fresh, byName :: any)

	local groups = EntityProcess.groupsOf(components, def.excludeGroups)
	local indices: { string } = {}
	for i, group in groups do
		indices[i] = `index__{group}`
		template[indices[i]] = -1
	end

	for _, method in sortedMethods(components) do
		if owners[method] ~= nil then
			error(`EntityProcess: {def.name}: {method} is both a method and {owners[method]}'s field`)
		end
		local functions: { (...any) -> ...any } = {}
		local last: ((...any) -> ...any)? = nil
		for _, comp in EntityProcess.resolve(components, method) do
			last = comp[method]
			if not has(component(comp).empty, method) then
				table.insert(functions, comp[method])
			end
		end
		if last == nil then
			error(`EntityProcess: {def.name}: {method} is abstract and must be implemented in some component`)
		end
		class[method] = if #functions == 0 then last else chain(functions, method)
	end

	table.sort(synced, function(a, b)
		return a.name < b.name
	end)
	if def.genio ~= false and (names.SyncComp or def.serialize ~= false) then
		if names.SyncComp then
			for _, field in synced do
				template[`{field.name}_TARGET_`] = 0
				template[`{field.name}_LAST_`] = 0
			end
		end
		io.owned = owners
		EntityIO.define(class, io)
	end

	-- add and remove also keep the entity's place in its groups.
	local add, remove = class.add, class.remove
	function class.add(self: any)
		if self.added then
			return
		end
		for i, group in groups do
			self[indices[i]] = (Groups :: any)[group]:addIndex(self)
		end
		add(self)
	end
	function class.remove(self: any)
		if not self.added then
			return
		end
		for i, group in groups do
			(Groups :: any)[group]:removeIndex(self, self[indices[i]])
			self[indices[i]] = -1
		end
		remove(self)
		if def.pooled then
			-- this only gets called next frame
			Groups.queueFree(self)
		end
	end

	-- Java gives every public field a setter, and a component may have one of its own. Code sets a field as it is, except
	-- the team, which some entities' own setters pass on (a player's to the unit, a block's unit's to the block).
	if names.TeamComp and class.setTeam == nil then
		function class.setTeam(self: any, team: any)
			self.team = team
		end
	end

	class.className = def.name
	class.components = table.freeze(names)
	class.groups = table.freeze(groups)

	if class.toString == nil then
		function class.toString(self: any): string
			return `{def.name}#{self.id}`
		end
	end

	function class.serialize(_self: any): boolean
		return def.serialize ~= false
	end

	function class.classId(_self: any): number
		return def.classId or error(`EntityProcess: {def.name} has no class id`)
	end

	if def.still then
		for name, value in template do
			class[name] = value
		end
		template = {}
	end
	function class.new(): any
		local self = setmetatable(table.clone(template), class) :: any
		for _, field in fresh do
			self[field.name] = field.make()
		end
		return self
	end

	if def.pooled then
		class[Pool.Poolable] = true
		function class.reset(self: any)
			for _, field in resets do
				if field.make ~= nil then
					self[field.name] = field.make()
				else
					self[field.name] = field.value
				end
			end
		end
		function class.create(): any
			return Pools.obtain(class, class.new)
		end
	else
		class.create = class.new
	end

	function class.instanceOf(x: any): boolean
		local mt = getmetatable(x)
		while mt ~= nil do
			if mt == class then
				return true
			end
			mt = getmetatable(mt)
		end
		return false
	end

	return class
end

return EntityProcess
