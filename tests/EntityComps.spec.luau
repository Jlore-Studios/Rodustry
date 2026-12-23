--!strict
-- Rodustry: original file (GPL-3.0).
-- The entity assembler (src/core/entities/EntityProcess.luau) against upstream's annotation processor. Two extractions
-- hold it (tools/entity-comps.luau): data/entities/comps.json, what upstream's component sources declare, and
-- data/entities/classes.json, what the processor generated from them.
--
--   - Every ported component's module declares what its Java class does: dependencies, fields, sync fields, @Replace,
--     @MethodPriority, abstract and empty methods, and it has every method.
--   - The assembler's rules, run on every upstream definition with components made from the declarations alone, give
--     the order the generated classes run each merged method in, and the groups they join.
--   - Every class assembled so far has its generated twin's save id, groups and reset order.

local fs = require("@lune/fs")
local assert = require("./assert")
local json = require("../tools/json")
local source = require("./source")
local EntityProcess = require("../src/core/entities/EntityProcess")
local Pool = require("../src/core/arc/util/pooling/Pool")
local Position = require("../src/core/arc/math/geom/Position")
local Scaled = require("../src/core/arc/math/Scaled")
local UnitController = require("../src/core/entities/units/UnitController")

local COMPS = "src/core/entities/comp"
local declared = json.decode(fs.readFile("data/entities/comps.json"))
local generated = json.decode(fs.readFile("data/entities/classes.json"))

local PRIMITIVES = {
	boolean = true,
	byte = true,
	double = true,
	float = true,
	int = true,
	long = true,
	short = true,
}

-- What a module leaves out on purpose.
--   EntityComp: self() and as() cast, and the definition gives classId() and serialize().
local LEFT_OUT: { [string]: { [string]: boolean } } = {
	EntityComp = { self = true, as = true, classId = true, serialize = true },
}

-- Upstream's methods that have another name here, because a field, or a method of another component, has theirs
-- (docs/ENTITY_COMPONENTS.md; each component's header says so too). A method that keeps its name for some of its
-- overloads isn't here: UnitComp has both sense and senseContent.
local RENAMED: { [string]: { [string]: string } } = {
	BlockUnitComp = { dead = "isDead", team = "setTeam", tile = "setTile" },
	PlayerComp = { team = "setTeam", unit = "setUnit" },
	UnitComp = { controller = "setController", set = "setUnitType" },
}

-- The names here of an upstream method's other overloads, when they differ only in their arguments' types
-- (CLAUDE.md, rule 3), and the method each is one of.
local OVERLOADS: { [string]: { [string]: string } } = {
	BulletComp = { setPropContent = "setProp", setPropObject = "setProp" },
	UnitComp = { senseContent = "sense", setPropContent = "setProp", setPropObject = "setProp" },
}

local function sorted(set: { [string]: any }): { string }
	local out: { string } = {}
	for name in set do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

-- "Posc" as "PosComp", when it is a component.
local function compName(interface: string): string?
	local base = string.match(interface, "^(%w+)c$")
	local name = if base ~= nil then `{base}Comp` else nil
	return if name ~= nil and declared.comps[name] ~= nil then name else nil
end

local function modules(): { [string]: any }
	local out: { [string]: any } = {}
	for _, entry in fs.readDir(COMPS) do
		local name = string.match(entry, "^(%w+Comp)%.luau$")
		if name ~= nil then
			local module: any = (require :: any)(`../src/core/entities/comp/{name}`)
			out[name] = module
		end
	end
	return out
end

-- The class the processor names for a definition: its component's name, or its components' names joined.
local function classOf(def: any): string
	local own = string.match(def.name, "^(%w+)Comp$")
	if own ~= nil then
		return own
	elseif def.name == "PosTeamDef" then
		return "PosTeam"
	end
	local names = table.clone(def.value)
	table.sort(names)
	return if #names == 1 then `{names[1]}Entity` else table.concat(names)
end

local function signature(method: any): string
	return `{method.name}({table.concat(method.params, ",")})`
end

return {
	["every ported component declares what upstream's does"] = function()
		local count = 0
		for name, module in modules() do
			-- BuildingComp is the world lane's, assembled by hand in entities/Building.luau
			if name == "BuildingComp" then
				continue
			end
			count += 1
			local java = declared.comps[name]
			local meta = module.component
			assert.truthy(meta ~= nil, `{name} has a component table`)
			assert.equal(meta.name, name)
			assert.equal(meta.base == true, java.base == true, `{name}: base`)

			local depends: { [string]: boolean } = {}
			for _, comp in meta.depends or {} do
				depends[comp.component.name] = true
			end
			local interfaces: { [string]: boolean } = {}
			for _, interface in java.interfaces do
				local comp = compName(interface)
				if comp ~= nil then
					interfaces[comp] = true
				end
			end
			-- every component depends on EntityComp, and one that names its own interface (PuddleComp) needs nothing more
			depends.EntityComp, interfaces.EntityComp, interfaces[name] = nil, nil, nil
			assert.equal(sorted(depends), sorted(interfaces), `{name}: depends`)

			local renamed = RENAMED[name] or {}
			local declarations: { [string]: number } = {}
			local methods: { [string]: any } = {}
			local statics: { [string]: boolean } = {}
			for _, method in java.methods do
				if method.static then
					statics[method.name] = not method.private
				end
				if method.private or method.static then
					continue
				end
				declarations[method.name] = (declarations[method.name] or 0) + 1
				local luau = renamed[method.name] or method.name
				local found = methods[luau] or { empty = true, abstract = true }
				methods[luau] = found
				found.empty = found.empty and method.empty == true
				found.abstract = found.abstract and method.abstract == true
				found.replace = found.replace or method.replace == true
				found.priority = found.priority or method.priority
				found.getter = (found.getter == nil or found.getter) and method.returns == true and #method.params == 0
			end

			-- where each field is declared
			local kinds: { [string]: string } = {}
			for field in module.fields do
				kinds[field] = "constant"
			end
			for _, field in meta.nulls or {} do
				assert.equal(kinds[field], nil, `{name}: {field} twice`)
				kinds[field] = "null"
			end
			for _, field in meta.fresh or {} do
				assert.equal(kinds[field.name], nil, `{name}: {field.name} twice`)
				kinds[field.name] = if field.primitive then "fresh primitive" else "fresh"
			end
			local javaFields: { [string]: boolean } = {}
			local sync: { [string]: string } = {}
			local marks: { [string]: { [string]: boolean } } = { syncLocal = {}, noSync = {}, noSerialize = {} }
			for _, field in java.fields do
				if field.static or field.import then
					continue
				end
				javaFields[field.name] = true
				local method = methods[field.name]
				local luau = if method ~= nil and not method.getter then `{field.name}Field` else field.name
				local kind = kinds[luau]
				kinds[luau] = nil
				local label = `{name}.{field.name} ({field.type})`
				assert.truthy(kind ~= nil, `{label} is declared, as {luau}`)
				if PRIMITIVES[field.type] then
					assert.truthy(kind == "constant" or kind == "fresh primitive", `{label} is {kind}`)
					if not field.initialized then
						local zero: any = if field.type == "boolean" then false else 0
						assert.equal(module.fields[luau], zero, `{label}'s default`)
					end
				elseif field.initialized then
					assert.truthy(kind == "constant" or kind == "fresh", `{label} is {kind}`)
				else
					assert.equal(kind, "null", label)
				end
				if field.syncField ~= nil then
					sync[luau] = if field.syncField == "true" then "lerp" else "slerp"
				end
				for mark, fields in marks do
					if (field :: any)[mark] then
						fields[luau] = true
					end
				end
			end
			assert.equal(sorted(kinds), {}, `{name}: fields upstream doesn't have`)
			assert.equal(meta.sync or {}, sync, `{name}: sync fields`)
			for mark, fields in marks do
				assert.equal((meta :: any)[mark] or {}, fields, `{name}: {mark} fields`)
			end

			local replace, priority, abstract, empty = {}, {}, {}, {}
			for method, found in methods do
				if (LEFT_OUT[name] or {})[method] or (found.getter and javaFields[method]) then
					continue
				end
				assert.equal(type(module[method]), "function", `{name}.{method}`)
				replace[method] = if found.replace then true else nil
				priority[method] = found.priority
				abstract[method] = if found.abstract then true else nil
				empty[method] = if found.empty then true else nil
			end
			assert.equal(meta.replace or {}, replace, `{name}: replace`)
			assert.equal(meta.priority or {}, priority, `{name}: priority`)
			assert.equal(meta.abstract or {}, abstract, `{name}: abstract`)
			assert.equal(meta.empty or {}, empty, `{name}: empty`)

			local overloads: { [string]: number } = {}
			for overload, method in OVERLOADS[name] or {} do
				assert.equal(type(module[overload]), "function", `{name}.{overload}`)
				overloads[method] = (overloads[method] or 0) + 1
			end
			for method, number in overloads do
				assert.equal(declarations[method], number + 1, `{name}.{method}: overloads`)
			end

			-- what else upstream's class doesn't have is an interface's default method
			for method, value in module do
				local overload = (OVERLOADS[name] or {})[method] ~= nil
				if type(value) == "function" and methods[method] == nil and not overload then
					assert.truthy(
						value == (Position :: any)[method]
							or value == (Scaled :: any)[method]
							or value == (UnitController :: any)[method]
							or statics[method],
						`{name}.{method} is upstream's`
					)
				end
			end
		end
		assert.truthy(count >= 20, `{count} components`)
	end,

	["the assembler merges as upstream's processor does, for every class"] = function()
		-- components with nothing but upstream's declarations, one function for each signature
		local fakes: { [string]: any } = {}
		for name, java in declared.comps do
			local meta = { name = name, depends = {}, replace = {}, priority = {}, abstract = {}, empty = {} }
			local fake: any = { component = meta, fields = {} }
			for _, method in java.methods do
				if not method.private and not method.static and not method.internal then
					local key = signature(method)
					fake[key] = function() end
					meta.replace[key] = method.replace
					meta.priority[key] = method.priority
					meta.abstract[key] = method.abstract
					meta.empty[key] = method.empty
				end
			end
			fakes[name] = fake
		end
		for name, java in declared.comps do
			for _, interface in java.interfaces do
				local comp = compName(interface)
				-- BuildingComp implements its own Buildingc
				if comp ~= nil and comp ~= name then
					table.insert(fakes[name].component.depends, fakes[comp])
				end
			end
		end

		local classes: { [string]: any } = {}
		for _, class in generated do
			classes[class.name] = class
		end

		local checked, merged = 0, 0
		for _, def in declared.defs do
			local class = classes[classOf(def)]
			assert.truthy(class ~= nil, `{def.name}'s class {classOf(def)}`)
			local value = {}
			for _, name in def.value do
				table.insert(value, fakes[`{name}Comp`])
			end
			local components = EntityProcess.allComponents(value)
			-- the assembler adds the real EntityComp to everything
			for i = #components, 1, -1 do
				if components[i] ~= fakes[components[i].component.name] then
					table.remove(components, i)
				end
			end
			if table.find(components, fakes.EntityComp) == nil then
				table.insert(components, fakes.EntityComp)
			end
			checked += 1
			if def.legacy ~= true then
				local expected = table.clone(class.groups)
				assert.equal(EntityProcess.groupsOf(components, def.excludeGroups), expected, `{def.name}: groups`)
			end

			local signatures: { [string]: boolean } = {}
			for _, comp in components do
				for key, member in comp do
					if type(member) == "function" then
						signatures[key] = true
					end
				end
			end
			for key in signatures do
				local labels = {}
				for _, comp in EntityProcess.resolve(components, key) do
					if not comp.component.empty[key] then
						table.insert(labels, string.lower(string.match(comp.component.name, "^(%w+)Comp$") :: string))
					end
				end
				local java = class.merged[key]
				if java ~= nil then
					merged += 1
					assert.equal(labels, java, `{class.name}.{key}`)
				else
					assert.truthy(#labels <= 1, `{class.name}.{key} runs {table.concat(labels, ", ")}`)
				end
			end
		end
		assert.truthy(checked >= 70 and merged >= 500, `{checked} definitions, {merged} merged methods`)
	end,

	-- Java's player.unit() and player.team() read fields, and the port's player has only the fields.
	["a player's unit and team are fields everywhere"] = function()
		local Player: any = require("../src/core/entities/Player")
		local player = Player.create()
		assert.equal({ type(player.unit) == "function", type(player.team) == "function" }, { false, false })
		assert.equal(source.playerMethods("a.player:unit():item() Vars.player:team() localPlayer:unit()"), 3)
		assert.equal(source.playerMethods("player\n\t\t:unit()\n\t\t:item()"), 1)
		assert.equal(source.playerMethods("player.team tile:team() player:setUnit(unit) player:dead()"), 0)
		local found: { string } = {}
		for _, dir in { "src", "roblox" } do
			for _, path in source.files(dir) do
				if source.playerMethods(source.codeOnly(fs.readFile(path))) > 0 then
					table.insert(found, path)
				end
			end
		end
		assert.equal(found, {}, "write player.unit and player.team (docs/ENTITY_COMPONENTS.md)")
	end,

	["one winner: priority, then @Replace, then the most dependencies"] = function()
		local function make(name: string, depends: { any }, meta: { [string]: any }?): any
			local comp = { name = name, depends = depends }
			for key, value in meta or {} :: any do
				comp[key] = value
			end
			return { component = comp, fields = {}, run = function() end }
		end
		local function winner(...: any): string
			local found = EntityProcess.resolve({ ... }, "run")
			assert.equal(#found, 1)
			return found[1].component.name
		end
		local replace = { run = true }
		local base = make("BaseComp", {})
		local middle = make("MiddleComp", { base }, { replace = replace })
		local top = make("TopComp", { middle }, { replace = replace })
		local plain = make("PlainComp", { top })
		-- the one with more dependencies, whatever the order they come in
		assert.equal(winner(base, middle, top), "TopComp")
		assert.equal(winner(top, middle, base), "TopComp")
		-- @Replace beats more dependencies without it
		assert.equal(winner(plain, middle), "MiddleComp")
		assert.equal(winner(middle, plain), "MiddleComp")
		-- and priority beats both
		local first = make("FirstComp", {}, { priority = { run = 1 } })
		assert.equal(winner(first, top), "FirstComp")
		assert.equal(winner(top, first), "FirstComp")

		local ok, err =
			pcall(EntityProcess.resolve, { middle, make("TwinComp", { base }, { replace = replace }) }, "run")
		assert.truthy(not ok and string.find(tostring(err), "use priority", 1, true) ~= nil, tostring(err))

		-- without @Replace they all run: lowest priority first, then by name
		local order = {}
		for i, comp in EntityProcess.resolve({ plain, first, base }, "run") do
			order[i] = comp.component.name
		end
		assert.equal(order, { "BaseComp", "PlainComp", "FirstComp" })
	end,

	["assembled classes have their generated twins' ids, groups and reset order"] = function()
		local groups: { [string]: { string } } = {}
		for _, java in generated do
			groups[java.name] = java.groups
		end
		local checked = 0
		for _, java in generated do
			local path = `src/core/entities/{java.name}.luau`
			if java.name == "Building" or not fs.isFile(path) then
				continue
			end
			local class: any = (require :: any)(`../src/core/entities/{java.name}`)
			checked += 1
			assert.equal(class.classId(nil), java.classId, `{java.name}: classId`)
			-- a legacy class has only its id: it extends the class it was, and joins that one's groups
			local grouped = if string.find(java.name, "Legacy", 1, true) then groups[java.extends] else java.groups
			assert.equal(class.groups, grouped, `{java.name}: groups`)
			assert.equal(class.reset ~= nil, java.reset ~= nil, `{java.name}: pooled`)
			-- a player isn't pooled: its reset is a method of its component's (tests/core/entities/PlayerRuns.spec.luau)
			assert.equal(
				class[Pool.Poolable] == true,
				java.reset ~= nil and java.name ~= "Player",
				`{java.name}: Poolable`
			)
			if class[Pool.Poolable] then
				-- a reset writes its fields in upstream's order, and no others
				local order: { string } = {}
				class.reset(setmetatable({}, {
					__newindex = function(_: any, name: string)
						table.insert(order, name)
					end,
				}))
				local expected: { string } = {}
				for i, field in java.reset do
					-- a field that shares its name with a method takes a Field suffix
					expected[i] = if type(class[field]) == "function" then `{field}Field` else field
				end
				assert.equal(order, expected, `{java.name}: reset`)
			end
		end
		assert.truthy(checked >= 3, `{checked} classes`)
	end,
}
