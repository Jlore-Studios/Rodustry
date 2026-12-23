--!strict
-- Rodustry: original file (GPL-3.0).
-- The entity-component extraction (docs/ENTITY_COMPONENTS.md), run from the repository root:
--
--   lune run tools/entity-comps extract   write data/upstream/entity-comps.json from upstream's component sources
--   lune run tools/entity-comps check      fail if the extraction isn't what extract writes (a stale one fails)
--   lune run tools/entity-comps generated  write data/upstream/entity-classes.json from the classes the processor
--                                          generated (any tools/upstream-test.sh run builds them)
--
-- Upstream's annotation processor (EntityProcess.java) reads every @Component class's fields, methods and annotations,
-- and merges them into one class per @EntityDef. This tool reads the same declarations from the same files: for each
-- component its interfaces, whether it is a base class, its fields (name, type, modifiers) and its methods (name,
-- parameter types, whether it returns a value, @Replace, @MethodPriority, abstract, @InternalImpl, an empty body);
-- and for each definition its components and flags. entity-classes.json is the processor's own answer for each class:
-- the order it runs a merged method's components in, the groups add() joins, its save id, and the order a pool's
-- reset() goes through the fields. No upstream code is copied, only names.
--
-- tests/EntityComps.spec.luau holds src/core/entities' component metadata to it.

local fs = require("@lune/fs")
local process = require("@lune/process")

local ROOT = "upstream/mindustry/core/src/mindustry"
local COMPS = `{ROOT}/entities/comp`
-- The components and definitions outside entities/comp.
local OTHERS = { "content/UnitTypes.java", "type/Weather.java", "world/blocks/campaign/LaunchPad.java" }
local GROUPS = `{ROOT}/entities/GroupDefs.java`
local TARGET = "data/upstream/entity-comps.json"
local GENERATED = "upstream/mindustry/core/build/generated/source/kapt/main/mindustry/gen"
local GENERATED_TARGET = "data/upstream/entity-classes.json"

type Flags = { [string]: string }
type Member = { flags: Flags, annotations: { [string]: string }, text: string, body: string? }

-- Java's modifiers, which come before a member's type.
local MODIFIERS = {}
for _, word in
	{ "public", "private", "protected", "static", "final", "transient", "abstract", "native", "synchronized" }
do
	MODIFIERS[word] = true
end

-- The source with comments removed and the text of strings and characters emptied, so its braces and commas are code.
local function strip(text: string): string
	local out: { string } = {}
	local i, n = 1, #text
	while i <= n do
		local two = string.sub(text, i, i + 1)
		local c = string.sub(text, i, i)
		if two == "//" then
			local stop = string.find(text, "\n", i, true) or n + 1
			i = stop
		elseif two == "/*" then
			local _, stop = string.find(text, "*/", i + 2, true)
			i = (stop :: number) + 1
			table.insert(out, " ")
		elseif c == '"' or c == "'" then
			local j = i + 1
			while string.sub(text, j, j) ~= c do
				j += if string.sub(text, j, j) == "\\" then 2 else 1
			end
			table.insert(out, c .. c)
			i = j + 1
		else
			table.insert(out, c)
			i += 1
		end
	end
	return table.concat(out)
end

local OPEN = { ["("] = true, ["{"] = true, ["["] = true }
local CLOSE = { [")"] = true, ["}"] = true, ["]"] = true }

-- The index of the bracket that closes the one at i.
local function matching(text: string, i: number): number
	local depth = 0
	for j = i, #text do
		local c = string.sub(text, j, j)
		if OPEN[c] then
			depth += 1
		elseif CLOSE[c] then
			depth -= 1
			if depth == 0 then
				return j
			end
		end
	end
	error("entity-comps: unbalanced brackets")
end

local function trim(text: string): string
	return (string.gsub(string.match(text, "^%s*(.-)%s*$") :: string, "%s+", " "))
end

-- Splits on commas outside brackets and generics.
local function splitCommas(text: string): { string }
	local out: { string } = {}
	local depth, start = 0, 1
	for i = 1, #text do
		local c = string.sub(text, i, i)
		if OPEN[c] or c == "<" then
			depth += 1
		elseif CLOSE[c] or c == ">" then
			depth -= 1
		elseif c == "," and depth == 0 then
			table.insert(out, trim(string.sub(text, start, i - 1)))
			start = i + 1
		end
	end
	local last = trim(string.sub(text, start))
	if last ~= "" then
		table.insert(out, last)
	end
	return out
end

-- Takes the annotations and modifiers off the front of a declaration.
local function head(text: string): Member
	local flags: Flags, annotations: { [string]: string } = {}, {}
	local rest = trim(text)
	while true do
		local name = string.match(rest, "^@([%w_%.]+)")
		if name ~= nil then
			rest = string.sub(rest, #name + 2)
			local args = ""
			if string.match(rest, "^%s*%(") then
				local open = string.find(rest, "(", 1, true) :: number
				local close = matching(rest, open)
				args = string.sub(rest, open + 1, close - 1)
				rest = string.sub(rest, close + 1)
			end
			annotations[name] = args
			rest = trim(rest)
		else
			local word = string.match(rest, "^([%a]+)%s")
			if word == nil or not MODIFIERS[word] then
				break
			end
			flags[word] = word
			rest = trim(string.sub(rest, #word + 1))
		end
	end
	return { flags = flags, annotations = annotations, text = rest }
end

-- A class body's members: fields end at a semicolon, methods and types at their closing brace.
local function members(body: string): { Member }
	local out: { Member } = {}
	local i, start, assigned = 1, 1, false
	while i <= #body do
		local c = string.sub(body, i, i)
		if c == "(" or c == "[" then
			i = matching(body, i)
		elseif c == "=" then
			assigned = true
		elseif c == "{" then
			local close = matching(body, i)
			if not assigned then
				local member = head(string.sub(body, start, i - 1))
				member.body = string.sub(body, i + 1, close - 1)
				table.insert(out, member)
				start = close + 1
			end
			i = close
		elseif c == ";" then
			local text = string.sub(body, start, i - 1)
			if trim(text) ~= "" then
				table.insert(out, head(text))
			end
			start = i + 1
			assigned = false
		end
		i += 1
	end
	return out
end

local function str(value: string): string
	assert(not string.find(value, '[%c\\"]'), `entity-comps: can't write {value}`)
	return `"{value}"`
end

local function strings(values: { string }): string
	local parts = {}
	for _, value in values do
		table.insert(parts, str(value))
	end
	return `[{table.concat(parts, ",")}]`
end

-- An object of the entries that aren't nil, in the order given.
local function object(entries: { { any } }): string
	local parts = {}
	for _, entry in entries do
		if entry[2] ~= nil then
			table.insert(parts, `{str(entry[1])}:{entry[2]}`)
		end
	end
	return `\{{table.concat(parts, ",")}}`
end

local function yes(value: any): string?
	return if value then "true" else nil
end

-- "float x, y = 2" is two fields of type float.
local function fieldsOf(member: Member): { string }
	local out = {}
	-- the type is the first word with its generics and brackets
	local text = member.text
	local stop = 1
	local depth = 0
	while true do
		local c = string.sub(text, stop, stop)
		if c == "<" then
			depth += 1
		elseif c == ">" then
			depth -= 1
		elseif c == " " and depth == 0 then
			break
		end
		stop += 1
	end
	local javaType = (string.gsub(string.sub(text, 1, stop - 1), " ", ""))
	for _, declared in splitCommas((string.gsub(string.sub(text, stop + 1), "[<>]", ""))) do
		local name = string.match(declared, "^([%w_]+)") :: string
		local private = member.flags.private
		local anno = member.annotations
		table.insert(
			out,
			object({
				{ "name", str(name) },
				{ "type", str(javaType) },
				{ "initialized", yes(string.find(declared, "=", 1, true)) },
				{ "static", yes(member.flags.static) },
				{ "final", yes(member.flags.final) },
				{ "transient", yes(member.flags.transient) },
				{ "private", yes(private) },
				{ "import", yes(anno.Import) },
				{ "readOnly", yes(anno.ReadOnly) },
				{ "syncField", if anno.SyncField ~= nil then str(anno.SyncField) else nil },
				{ "syncLocal", yes(anno.SyncLocal) },
				{ "noSync", yes(anno.NoSync) },
				{ "noSerialize", yes(anno.NoSerialize) },
			})
		)
	end
	return out
end

local function methodOf(member: Member): string
	local open = string.find(member.text, "(", 1, true) :: number
	local before = trim(string.sub(member.text, 1, open - 1))
	local params = string.sub(member.text, open + 1, matching(member.text, open) - 1)
	local name = string.match(before, "([%w_]+)$") :: string
	local returns = trim(string.sub(before, 1, #before - #name))
	-- a method's own type variables: "<T extends Entityc> T"
	if string.sub(returns, 1, 1) == "<" then
		returns = trim(string.sub(returns, (string.find(returns, ">", 1, true) :: number) + 1))
	end
	local types = {}
	for _, param in splitCommas(params) do
		local declared = head(param).text
		table.insert(types, (string.gsub(trim(string.gsub(declared, "[%w_]+$", "") :: any), " ", "")))
	end
	local body = member.body
	local priority = member.annotations.MethodPriority
	return object({
		{ "name", str(name) },
		{ "params", strings(types) },
		{ "returns", yes(returns ~= "void") },
		{ "static", yes(member.flags.static) },
		{ "private", yes(member.flags.private) },
		{ "abstract", yes(member.flags.abstract or member.flags.native) },
		{ "internal", yes(member.annotations.InternalImpl) },
		{ "replace", yes(member.annotations.Replace) },
		{ "priority", if priority ~= nil then (string.gsub(priority, "f$", "")) else nil },
		{ "empty", yes(body ~= nil and trim(body) == "") },
	})
end

-- "{Unitc.class, Mechc.class}" or "Unitc.class" as the components' names.
local function classes(text: string): { string }
	local out = {}
	for name in string.gmatch(text, "([%w_]+)c%.class") do
		table.insert(out, name)
	end
	return out
end

-- An @EntityDef's or a @GroupDef's arguments. A value alone has no name.
local function arguments(text: string): { [string]: string }
	local out: { [string]: string } = {}
	for _, part in splitCommas(text) do
		local name, value = string.match(part, "^(%w+)%s*=%s*(.*)$")
		if name ~= nil then
			out[name] = value :: string
		else
			out.value = part
		end
	end
	return out
end

type Found = { comps: { [string]: string }, defs: { { name: string, json: string } } }

local function defOf(name: string, text: string): string
	local args = arguments(text)
	local excluded = {}
	for group in string.gmatch(args.excludeGroups or "", "[%w_]+") do
		table.insert(excluded, group)
	end
	return object({
		{ "name", str(name) },
		{ "value", strings(classes(args.value)) },
		{ "pooled", yes(args.pooled == "true") },
		{ "serialize", if args.serialize == "false" then "false" else nil },
		{ "genio", if args.genio == "false" then "false" else nil },
		{ "legacy", yes(args.legacy == "true") },
		{ "excludeGroups", if #excluded > 0 then strings(excluded) else nil },
	})
end

-- excludeGroups' strings are emptied by strip, so they are put back as words first.
local function read(path: string): string
	return strip((string.gsub(fs.readFile(path), 'excludeGroups = {"(%w+)"}', "excludeGroups = {%1}")))
end

local function scanFile(path: string, found: Found)
	local text = read(path)

	-- components: "class XComp ... {"
	local at = 1
	while true do
		local first, last, name = string.find(text, "class%s+(%w+Comp)[%s{]", at)
		if first == nil then
			break
		end
		at = last :: number
		-- the annotations are the @ lines right before it
		local before = string.sub(text, 1, (first :: number) - 1)
		local from = 1
		for i = #before, 1, -1 do
			local c = string.sub(before, i, i)
			if c == ";" or (c == "}" and string.match(string.sub(before, i + 1), "^%s*[@%a]") ~= nil) then
				from = i + 1
				break
			end
		end
		local declared = head(string.sub(before, from) .. " class ")
		if declared.annotations.Component == nil then
			continue
		end
		local open = string.find(text, "{", last, true) :: number
		local clause = string.match(string.sub(text, last :: number, open - 1), "implements%s+(.*)$") or ""
		local interfaces = {}
		for _, interface in splitCommas(clause) do
			table.insert(interfaces, interface)
		end
		local fields, methods = {}, {}
		for _, member in members(string.sub(text, open + 1, matching(text, open) - 1)) do
			-- an inner type isn't a member of the entity
			if string.match(member.text, "^interface%s") or string.match(member.text, "^class%s") then
				continue
			end
			local equals = string.find(member.text, "=", 1, true)
			local paren = string.find(member.text, "(", 1, true)
			if member.body ~= nil or (paren ~= nil and (equals == nil or paren < equals)) then
				table.insert(methods, methodOf(member))
			else
				for _, field in fieldsOf(member) do
					table.insert(fields, field)
				end
			end
		end
		found.comps[name :: string] = object({
			{ "interfaces", strings(interfaces) },
			{ "base", yes(string.find(declared.annotations.Component, "base = true", 1, true)) },
			{ "baseComponent", yes(declared.annotations.BaseComponent) },
			{ "fields", `[\n   {table.concat(fields, ",\n   ")}\n  ]` },
			{ "methods", `[\n   {table.concat(methods, ",\n   ")}\n  ]` },
		})
	end

	-- definitions, on a component or on a content field, whose first name upstream names the class for
	at = 1
	while true do
		local first, last = string.find(text, "@EntityDef%s*%(", at)
		if first == nil then
			break
		end
		local close = matching(text, last :: number)
		at = close
		local args = string.sub(text, (last :: number) + 1, close - 1)
		local after = head(string.sub(text, close + 1, (string.find(text, "[{;]", close + 1) :: number) - 1)).text
		local class = string.match(after, "class%s+(%w+)") or string.match(after, "^interface%s+(%w+)")
		if class ~= nil then
			table.insert(found.defs, { name = class, json = defOf(class, args) })
		else
			for _, name in splitCommas(string.match(after, "^%w+%s+(.*)$") :: string) do
				table.insert(found.defs, { name = name, json = defOf(name, args) })
			end
		end
	end
end

local function groups(): string
	local text = read(GROUPS)
	local out = {}
	for args, name in string.gmatch(text, "@GroupDef(%b())%s*G%s+(%w+)") do
		local parsed = arguments(string.sub(args, 2, -2))
		table.insert(
			out,
			object({
				{ "name", str(name) },
				{ "value", strings(classes(parsed.value)) },
				{ "exclude", if parsed.exclude then strings(classes(parsed.exclude)) else nil },
				{ "collide", yes(parsed.collide == "true") },
				{ "spatial", yes(parsed.spatial == "true") },
				{ "mapping", yes(parsed.mapping == "true") },
				{ "update", yes(parsed.update == "true") },
			})
		)
	end
	return `[\n  {table.concat(out, ",\n  ")}\n ]`
end

local function build(): string
	local found: Found = { comps = {}, defs = {} }
	local files = {}
	for _, entry in fs.readDir(COMPS) do
		if string.match(entry, "%.java$") then
			table.insert(files, `{COMPS}/{entry}`)
		end
	end
	table.sort(files)
	for _, other in OTHERS do
		table.insert(files, `{ROOT}/{other}`)
	end
	for _, path in files do
		scanFile(path, found)
	end

	local names = {}
	for name in found.comps do
		table.insert(names, name)
	end
	table.sort(names)
	local comps, defs = {}, {}
	for _, name in names do
		table.insert(comps, `{str(name)}:{found.comps[name]}`)
	end
	for _, def in found.defs do
		table.insert(defs, def.json)
	end
	return table.concat({
		'{"comps":{\n  ',
		table.concat(comps, ",\n  "),
		'\n },\n "defs":[\n  ',
		table.concat(defs, ",\n  "),
		'\n ],\n "groups":',
		groups(),
		"}\n",
	})
end

-- The generated classes, whose merged methods label each component's block with its name in lower case.
local function buildGenerated(): string
	local names = {}
	for _, entry in fs.readDir(GENERATED) do
		local name = string.match(entry, "^(%w+)%.java$")
		if name ~= nil then
			local text = fs.readFile(`{GENERATED}/{entry}`)
			if
				string.find(text, "public int classId()", 1, true)
				and string.find(text, "public boolean serialize()", 1, true)
			then
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	local out = {}
	for _, name in names do
		local text = strip(fs.readFile(`{GENERATED}/{name}.java`))
		local open = string.find(text, "{", (string.find(text, "class " .. name, 1, true)) :: number, true) :: number
		local id = string.match(text, "int classId%(%)%s*{%s*return (%d+);")
		if id == nil then
			-- the abstract base classes
			continue
		end
		local merged, joined, reset = {}, {}, {}
		for _, member in members(string.sub(text, open + 1, matching(text, open) - 1)) do
			local paren = string.find(member.text, "(", 1, true)
			local body = member.body
			if body == nil or paren == nil then
				continue
			end
			local method = string.match(string.sub(member.text, 1, paren - 1), "([%w_]+)%s*$") :: string
			local labels = {}
			for label in string.gmatch("\n" .. body, "\n%s*(%l+): {") do
				table.insert(labels, label)
			end
			if #labels > 0 then
				local types = {}
				for _, param in splitCommas(string.sub(member.text, paren + 1, matching(member.text, paren) - 1)) do
					table.insert(types, (string.gsub(head(param).text, "%s+[%w_]+$", "")))
				end
				table.insert(merged, `{str(`{method}({table.concat(types, ",")})`)}:{strings(labels)}`)
			end
			if method == "add" then
				for group in string.gmatch(body, "Groups%.(%w+)%.addIndex") do
					table.insert(joined, group)
				end
			elseif method == "reset" then
				for field in string.gmatch("\n" .. body, "\n%s*([%w_]+) = ") do
					table.insert(reset, field)
				end
			end
		end
		table.sort(merged)
		table.insert(
			out,
			object({
				{ "name", str(name) },
				{
					"extends",
					if string.match(text, "class %w+ extends (%w+)")
						then str(string.match(text, "class %w+ extends (%w+)") :: string)
						else nil,
				},
				{ "classId", id },
				{ "groups", strings(joined) },
				{ "reset", if #reset > 0 then strings(reset) else nil },
				{ "merged", `\{\n   {table.concat(merged, ",\n   ")}\n  }` },
			})
		)
	end
	return `[\n {table.concat(out, ",\n ")}\n]\n`
end

local command = process.args[1]
if command == "extract" then
	fs.writeFile(TARGET, build())
	print(`entity-comps: wrote {TARGET}`)
elseif command == "generated" then
	fs.writeFile(GENERATED_TARGET, buildGenerated())
	print(`entity-comps: wrote {GENERATED_TARGET}`)
elseif command == "check" then
	if not fs.isFile(TARGET) or fs.readFile(TARGET) ~= build() then
		print(`entity-comps: {TARGET} is stale: run lune run tools/entity-comps extract`)
		process.exit(1)
	end
	print("entity-comps: extraction current")
else
	print("usage: lune run tools/entity-comps extract|check|generated")
	process.exit(2)
end
