--!strict
-- Rodustry: original file (GPL-3.0).
-- The content check (docs/PLAN.md, M4): the port's content after init, held to upstream's after init
-- (data/upstream/content/initialized, which tools/extract/ContentDump.java writes).
--
-- It builds the base content as a game does (Vars.init, createBaseContent, init) and holds every entry the dump has to
-- the port's, field by field: a number to the bit, a reference to the same content, a color by its text (and its floats
-- where the dump has them) and by which object it is, an Interp or a part's progress by what it gives at a few inputs, an enum constant by
-- name, a static instance by identity, a list in order, a set by its members. A field the port has and the dump doesn't is the port's own business. A stand-in
-- (ContentData) is a mismatch in itself: its class isn't ported.
--
-- port/content-pending.json lists what isn't expected to match yet, each a string:
--   "block"              every entry of the type
--   "item.stats"         that field of every entry of the type
--   "block/duo"          one entry ("bullet#12" for unnamed content, "effect#3", "techtree#40")
--   "block/duo.health"   one entry's field
--   "block:mindustry.world.blocks.defense.turrets.ItemTurret"
--                        every entry of that class (an anonymous class that only sets fields counts as its superclass)
-- The check fails on a mismatch nothing pending covers, and on a pending string that covers none, so the list only
-- shrinks as the port grows. A type pending whole isn't compared while it has a stand-in, and nothing narrower may be
-- pending under it.

local fs = require("@lune/fs")

local Bits = require("../../src/core/arc/struct/Bits")
local Color = require("../../src/core/arc/graphics/Color")
local ContentData = require("../../src/core/content/ContentData")
local ContentType = require("../../src/core/ctype/ContentType")
local DrawPart = require("../../src/core/entities/part/DrawPart")
local IntSet = require("../../src/core/arc/struct/IntSet")
local Vars = require("../../src/core/Vars")
local json = require("../json")
local lib = require("./lib")

local parity = {}

parity.SOURCE = "data/upstream/content/initialized"
parity.PENDING = "port/content-pending.json"

export type Mismatch = { type: string, ref: string, class: string, field: string?, why: string }

local NULL = lib.NULL

-- The dump's reference for a piece of content: "<type>/<name>", or "<type>#<id>" for unnamed content.
local function refOf(x: any): string?
	if type(x) ~= "table" or type(x.getContentType) ~= "function" then
		return nil
	end
	local contentType = x:getContentType()
	if contentType == nil then
		return nil
	end
	if x.name ~= nil and contentType ~= ContentType.bullet then
		return `{contentType.name}/{x.name}`
	end
	return `{contentType.name}#{x.id}`
end

local function written(v: any): string
	if v == NULL then
		return "null"
	elseif type(v) == "table" then
		local ok, text = pcall(lib.write, v, 0)
		local shown = if ok then text else "<table>"
		return if #shown > 80 then string.sub(shown, 1, 77) .. "..." else shown
	end
	return tostring(v)
end

-- Set while content that init hasn't seen is compared. What init puts in its class (a unit's weapons, a block's
-- consumers) is until then a plain table that names it.
local beforeInit = false

-- Set while a comparison only asks whether two values match: the words of its answer are thrown away, and showing a
-- class writes the whole of it out.
local quiet = false

-- A value, for a mismatch's words.
local function show(v: any): string
	return if quiet then "" else written(v)
end

local function isNaN(x: any): boolean
	return x ~= x
end

local FLOATS = { NaN = 0 / 0, Infinity = math.huge, ["-Infinity"] = -math.huge }

-- A key for a member of a set, comparable across the dump and the port: content by its reference, anything plain by
-- its text.
local function expectedKey(v: any): string
	if type(v) == "table" and v["$ref"] ~= nil then
		return v["$ref"]
	end
	return written(v)
end

local function actualKey(v: any): string
	return refOf(v) or written(v)
end

-- A map's key, as a path names it: a class's (a config's) is written out once.
local keyNames: { [any]: string } = {}
local function keyName(v: any): string
	if type(v) ~= "table" then
		return actualKey(v)
	end
	local name = refOf(v) or keyNames[v]
	if name == nil then
		name = written(v)
		keyNames[v] = name
	end
	return name
end

-- Whether a Luau value is a Seq, an ObjectSet or one of their kin: a collection with a size and items.
local function isCollection(x: any): boolean
	return type(x) == "table" and getmetatable(x) ~= nil and type(x.size) == "number"
end

-- Fields the port holds under another name than the dump's, by Java class: Java keeps a subclass's field
-- and the hidden superclass field it shadows side by side (the dump writes the shadowed one "field@class"),
-- where one Luau table holds one of them under the plain name and the other under the port's own
-- (ConsumePowerDynamic's header: usage the number, usageFunc the function).
local RENAMED: { [string]: { [string]: string } } = {
	["arc.files.Fi"] = { file = "fileField", type = "typeField" },
	-- BasicGenerator has a method ore too.
	["mindustry.maps.planet.AsteroidGenerator"] = {
		ore = "oreField",
		rand = "asteroidRand",
		["rand@mindustry.maps.generators.BasicGenerator"] = "rand",
		seed = "asteroidSeed",
		["seed@mindustry.maps.generators.PlanetGenerator"] = "seed",
	},
	["mindustry.maps.planet.ErekirPlanetGenerator"] = { ore = "oreField" },
	["mindustry.maps.planet.SerpuloPlanetGenerator"] = { ore = "oreField" },
	["mindustry.maps.planet.TantrosPlanetGenerator"] = { ore = "oreField" },
	["mindustry.world.blocks.environment.Cliff"] = {
		size = "cliffSize",
		["size@mindustry.world.Block"] = "size",
	},
	["mindustry.world.consumers.ConsumePowerDynamic"] = {
		usage = "usageFunc",
		["usage@mindustry.world.consumers.ConsumePower"] = "usage",
	},
}

-- The port's name for a Java field: the one RENAMED gives it, or with "Field" after it where a method has the name.
local function heldAs(renamed: { [string]: string }?, actual: any, key: string): string
	if renamed ~= nil and renamed[key] ~= nil then
		return renamed[key]
	elseif rawget(actual, key) == nil and type(actual[key]) == "function" then
		return key .. "Field"
	end
	return key
end

local compare: (expected: any, actual: any, path: string, seen: { [string]: any }) -> string?

-- An object's fields, sorted, without the markers. The dump doesn't change (lib.decode freezes it), so they are found
-- once.
local namesOf: { [any]: { string } } = {}
local function fieldNames(value: { [string]: any }): { string }
	local names = namesOf[value]
	if names ~= nil then
		return names
	end
	names = {}
	for key in value do
		if string.sub(key, 1, 1) ~= "$" then
			table.insert(names, key)
		end
	end
	table.sort(names)
	if table.isfrozen(value) then
		namesOf[value] = names
	end
	return names
end

-- Whether a plain value of the dump's is what the port has, to know without a path that nothing differs. compare
-- settles the rest.
local function same(expected: any, actual: any): boolean
	return expected == actual and type(expected) ~= "table"
end

local function compareObject(expected: { [string]: any }, actual: any, path: string, seen: { [string]: any }): string?
	if type(actual) ~= "table" then
		return `{path}: expected a {expected["$class"]}, got {show(actual)}`
	end
	if ContentData.isStandIn(actual) then
		return `{path}: {expected["$class"]} isn't ported (a stand-in)`
	end
	-- Its class, if the port has it: an anonymous class that only sets fields is its superclass, and one that overrides
	-- a method is a subclass of it.
	local module = ContentData.module(expected["$extends"] or expected["$class"])
	if module ~= nil then
		local class = getmetatable(actual)
		while class ~= module and expected["$overrides"] ~= nil and #expected["$overrides"] > 0 and class ~= nil do
			class = getmetatable(class)
		end
		local waits = beforeInit and getmetatable(actual) == nil and actual["$class"] == expected["$class"]
		if class ~= module and not waits then
			return `{path}: expected a {expected["$class"]}, got another class`
		end
	end
	seen[path] = actual
	if expected["$class"] == "arc.struct.Bits" and getmetatable(actual) == Bits then
		-- A Bits: its words, which the port keeps as halves.
		local want, got = ContentData.longHalves(expected.bits), actual.bits
		if #got ~= #want then
			return `{path}.bits: expected {#want // 2} words, got {#got // 2}`
		end
		for i, half in want do
			if got[i] ~= half then
				return `{path}.bits: word {(i - 1) // 2} differs`
			end
		end
		return nil
	end
	local renamed = RENAMED[expected["$class"]] or RENAMED[expected["$extends"]]
	for _, key in fieldNames(expected) do
		local held = heldAs(renamed, actual, key)
		local want, got = expected[key], (actual :: any)[held]
		if not same(want, got) then
			local why = compare(want, got, `{path}.{key}`, seen)
			if why then
				return why
			end
		end
	end
	return nil
end

local function itemsOf(actual: any): { any }?
	if IntSet.instanceOf(actual) then
		-- Its members, sorted, as the dump has them.
		local out = {}
		actual:each(function(member: number)
			table.insert(out, member)
		end)
		table.sort(out)
		return out
	elseif isCollection(actual) then
		if type(actual.items) == "table" and type(actual.get) == "function" and actual.keyTable == nil then
			-- A Seq (or kin): its items in order.
			local out = {}
			for i = 0, actual.size - 1 do
				out[i + 1] = actual:get(i)
			end
			return out
		end
		return nil
	elseif type(actual) == "table" and getmetatable(actual) == nil and actual["$class"] == nil then
		return actual
	end
	return nil
end

-- Where two functions are held to each other: an Interp's fractions, and a part's progress' parameters, each unlike the
-- others.
local POINTS: { any } = { 0, 0.1, 0.25, 0.4, 0.5, 0.65, 0.8, 1 }
local PARAMS: { any }? = nil
-- An Interp is held at more fractions, 0 to 1 by sixteenths.
local FRACTIONS: { any } = table.create(17)
for i = 0, 16 do
	FRACTIONS[i + 1] = i / 16
end

local function params(): { any }
	if PARAMS == nil then
		local PartParams = DrawPart.PartParams
		PARAMS = {}
		for i, point in POINTS do
			-- Each value takes the points in an order of its own.
			local function at(step: number): number
				return POINTS[(i * step) % #POINTS + 1]
			end
			local p = PartParams.new():set(point, at(3), at(5), at(7), 1 - point, 1 - at(3), 0, 0, 0)
			p.life = 1 - at(5)
			table.insert(PARAMS :: { any }, p)
		end
	end
	return PARAMS :: { any }
end

-- Nil if both functions give the same at each input, and else why not.
local function sameFunction(want: (any) -> number, actual: any, inputs: { any }, path: string): string?
	if type(actual) ~= "function" then
		return `{path}: expected a function, got {show(actual)}`
	end
	for i, input in inputs do
		local wanted, got = want(input), actual(input)
		if wanted ~= got and not (isNaN(wanted) and isNaN(got)) then
			return `{path}: expected a function that gives {wanted} at input {i}, and it gives {got}`
		end
	end
	return nil
end

local function compareArray(expected: { any }, actual: any, path: string, seen: { [string]: any }): string?
	local list = itemsOf(actual)
	if list ~= nil then
		seen[path] = actual
		-- An array with nulls in it has its length as n.
		local n = if isCollection(actual) then actual.size else actual.n or #list
		if n ~= #expected then
			return `{path}: expected {#expected} items, got {n}`
		end
		for i, item in expected do
			if not same(item, list[i]) then
				local why = compare(item, list[i], `{path}[{i - 1}]`, seen)
				if why then
					return why
				end
			end
		end
		return nil
	elseif isCollection(actual) then
		-- A set: the same members, in any order (the dump sorts a hash-ordered set).
		seen[path] = actual
		if actual.size ~= #expected then
			return `{path}: expected {#expected} members, got {actual.size}`
		end
		local want = {}
		for _, item in expected do
			want[expectedKey(item)] = true
		end
		for _, item in actual do
			if not want[actualKey(item)] then
				return `{path}: has {actualKey(item)}, which upstream's doesn't`
			end
		end
		return nil
	end
	return `{path}: expected a list, got {show(actual)}`
end

local function compareMap(expected: { any }, actual: any, path: string, seen: { [string]: any }): string?
	if type(actual) == "table" and actual["$map"] ~= nil then
		-- A stand-in's map: its pairs in the dump's order.
		seen[path] = actual
		local pairList = actual["$map"]
		if #pairList ~= #expected then
			return `{path}: expected {#expected} entries, got {#pairList}`
		end
		for i, pair in expected do
			local at = `{path}\{{i - 1}}`
			local why = compare(pair[1], pairList[i][1], at, seen) or compare(pair[2], pairList[i][2], at, seen)
			if why then
				return why
			end
		end
		return nil
	elseif isCollection(actual) and type(actual.get) == "function" then
		seen[path] = actual
		if actual.size ~= #expected then
			return `{path}: expected {#expected} entries, got {actual.size}`
		end
		-- Keys match by comparing them, as a stand-in's pairs do above: a class key the
		-- port has (a sorter's Item) is its module after the decode, which no key text
		-- of the dump's $javaclass marker can spell. A $javaclass key the port hasn't
		-- (Integer, void) compares as any table, so exact keys match first (the same
		-- module, or the decode's marker of the same class) and only then loose ones:
		-- a UnitFactory's four config keys would otherwise pair up by table-ness and
		-- compare the wrong handlers.
		-- Snapshot the pairs: a map's iterator hands out one entry, mutated per step.
		local entries = {}
		for _, entry in actual do
			table.insert(entries, { key = entry.key, value = entry.value })
		end
		local function strong(wantKey: any, actualKeyValue: any): boolean
			if type(wantKey) == "table" and wantKey["$javaclass"] ~= nil then
				local module = ContentData.module(wantKey["$javaclass"])
				return (module ~= nil and actualKeyValue == module)
					or (type(actualKeyValue) == "table" and actualKeyValue["$javaclass"] == wantKey["$javaclass"])
			end
			return compare(wantKey, actualKeyValue, path, seen) == nil
		end
		local function matches(pass: number, wantKey: any, actualKeyValue: any): boolean
			local before = quiet
			quiet = true
			local match = if pass == 1
				then strong(wantKey, actualKeyValue)
				else compare(wantKey, actualKeyValue, `{path}\{}`, seen) == nil
			quiet = before
			return match
		end
		local used: { [number]: boolean } = {}
		local wantOf: { [number]: any } = {}
		for pass = 1, 2 do
			for entryIndex, entry in entries do
				if wantOf[entryIndex] == nil then
					for i, pair in expected do
						if not used[i] and matches(pass, pair[1], entry.key) then
							used[i] = true
							wantOf[entryIndex] = pair[2]
							break
						end
					end
				end
			end
		end
		for entryIndex, entry in entries do
			local key = keyName(entry.key)
			local at = `{path}\{{key}}`
			if wantOf[entryIndex] == nil then
				return `{path}: has the key {key}, which upstream's doesn't`
			end
			local why = compare(wantOf[entryIndex], entry.value, at, seen)
			if why then
				return why
			end
		end
		return nil
	end
	return `{path}: expected a map, got {show(actual)}`
end

-- While the whole content is compared, the colors that share: the object each of the dump's numbers is, and the static
-- field or number each object is.
local comparingAll = false
local sharedColors: { [number]: any } = {}
local colorOwners: { [any]: string } = {}

-- Whether a color is the object it is in Java: a static field's, the one of its number, or no other field's.
local function compareColorObject(expected: { [string]: any }, actual: any, path: string): string?
	local owner = expected.static
	if owner ~= nil and actual ~= ContentData.color(owner) then
		return `{path}: expected {owner} itself, got another color`
	end
	if not comparingAll then
		return nil
	end
	if expected.shared ~= nil then
		owner = `shared color {expected.shared}`
		sharedColors[expected.shared] = sharedColors[expected.shared] or actual
		if actual ~= sharedColors[expected.shared] then
			return `{path}: expected the {owner}, got another color`
		end
	end
	owner = owner or "color of its own"
	local known = colorOwners[actual]
	if expected.static == nil and known ~= nil and known ~= owner then
		return `{path}: expected a {owner}, got a {known}`
	end
	colorOwners[actual] = owner :: any
	return nil
end

compare = function(expected: any, actual: any, path: string, seen: { [string]: any }): string?
	if expected == NULL then
		return if actual == nil then nil else `{path}: expected null, got {show(actual)}`
	end
	local kind = type(expected)
	if kind ~= "table" then
		if
			kind == "number"
			and type(actual) == "number"
			and (actual == expected or (isNaN(actual) and isNaN(expected)))
		then
			return nil
		elseif actual == expected then
			return nil
		end
		return `{path}: expected {show(expected)}, got {show(actual)}`
	end
	if expected["$asset"] ~= nil then
		return nil -- Rendering state: not ported as data.
	elseif expected["$ref"] ~= nil then
		local ref = refOf(actual)
		return if ref == expected["$ref"] then nil else `{path}: expected {expected["$ref"]}, got {show(ref or actual)}`
	elseif expected["$color"] ~= nil then
		local text = if type(actual) == "table" and actual.r ~= nil then actual:toString() else nil
		if text ~= expected["$color"] then
			return `{path}: expected the color {expected["$color"]}, got {show(text or actual)}`
		end
		local rgba = expected.rgba
		if
			rgba ~= nil and (actual.r ~= rgba[1] or actual.g ~= rgba[2] or actual.b ~= rgba[3] or actual.a ~= rgba[4])
		then
			return `{path}: expected the color {show(rgba)}, got {actual.r}, {actual.g}, {actual.b}, {actual.a}`
		end
		return compareColorObject(expected, actual, path)
	elseif expected["$static"] ~= nil then
		local want = ContentData.static(expected["$static"])
		local ok = if want ~= nil
			then actual == want
			else type(actual) == "table" and actual["$static"] == expected["$static"]
		return if ok then nil else `{path}: expected {expected["$static"]}, got {show(actual)}`
	elseif expected["$javaclass"] ~= nil then
		-- A class the port has is that module. An anonymous class, or one not ported, has none to be: its object's
		-- class, or a marker, will do.
		local want = ContentData.module(expected["$javaclass"])
		local ok = if want ~= nil then actual == want else type(actual) == "table"
		return if ok then nil else `{path}: expected the class {expected["$javaclass"]}, got {show(actual)}`
	elseif expected["$float"] ~= nil then
		local want = FLOATS[expected["$float"]]
		return if actual == want or (isNaN(want) and type(actual) == "number" and isNaN(actual))
			then nil
			else `{path}: expected {expected["$float"]}, got {show(actual)}`
	elseif expected["$double"] ~= nil then
		local want = tonumber(expected["$double"])
		return if actual == want then nil else `{path}: expected the double {expected["$double"]}, got {show(actual)}`
	elseif expected["$enum"] ~= nil then
		local name = if type(actual) == "table" then actual.name or actual["$enum"] else nil
		return if name == expected["$enum"] then nil else `{path}: expected {expected["$enum"]}, got {show(actual)}`
	elseif expected["$fn"] ~= nil then
		local isInterp = expected["$lambda"] == "arc.math.Interp"
		return sameFunction(
			ContentData.func(expected, path, seen),
			actual,
			if isInterp then FRACTIONS else params(),
			path
		)
	elseif expected["$class"] ~= nil and ContentData.interp(expected) ~= nil then
		seen[path] = actual
		return sameFunction(ContentData.interp(expected) :: any, actual, FRACTIONS, path)
	elseif expected["$lambda"] ~= nil and ContentData.ownLambda(expected) ~= nil then
		-- Upstream's own is a trail's Interp or a part's progress.
		local isTrail = string.match(path, "Interp$") ~= nil
		return sameFunction(ContentData.ownLambda(expected), actual, if isTrail then FRACTIONS else params(), path)
	elseif expected["$lambda"] ~= nil then
		local ok = type(actual) == "function" or (type(actual) == "table" and actual["$lambda"] == expected["$lambda"])
		return if ok then nil else `{path}: expected a lambda, got {show(actual)}`
	elseif expected["$rand"] ~= nil then
		return if actual ~= nil then nil else `{path}: expected a random generator, got nil`
	elseif expected["$effect"] ~= nil then
		local want = ContentData.effects()[expected["$effect"] + 1]
		return if actual == want and want ~= nil then nil else `{path}: expected effect {expected["$effect"]}`
	elseif expected["$tech"] ~= nil then
		local want = ContentData.techNodes()[expected["$tech"] + 1]
		return if actual == want and want ~= nil then nil else `{path}: expected tech node {expected["$tech"]}`
	elseif expected["$same"] ~= nil then
		local want = seen[expected["$same"]]
		return if actual == want and want ~= nil then nil else `{path}: expected the object at {expected["$same"]}`
	elseif expected["$map"] ~= nil then
		return compareMap(expected["$map"], actual, path, seen)
	elseif expected["$class"] ~= nil then
		return compareObject(expected, actual, path, seen)
	end
	return compareArray(expected, actual, path, seen)
end

-- The pending strings, from port/content-pending.json.
function parity.readPending(): { string }
	local list = json.decode(fs.readFile(parity.PENDING))
	return list.pending
end

-- The data types, in the dump's files.
local function types(): { string }
	local out = {}
	for _, file in fs.readDir(parity.SOURCE) do
		local name = string.match(file, "^(.+)%.json$")
		if name then
			table.insert(out, name)
		end
	end
	table.sort(out)
	return out
end

-- The port's object for a dump entry, and the entry's reference.
local function find(typeName: string, entry: { [string]: any }): (any, string)
	if typeName == "effect" then
		return ContentData.effects()[entry.id + 1], `effect#{entry.id}`
	elseif typeName == "techtree" then
		return ContentData.techNodes()[entry["$tech"] + 1], `techtree#{entry["$tech"]}`
	end
	local contentType = ContentType[typeName]
	local ref = if entry.name ~= nil and typeName ~= "bullet"
		then `{typeName}/{entry.name}`
		else `{typeName}#{entry.id}`
	return Vars.content:getByID(contentType, entry.id), ref
end

-- Whether any entry of a type is a stand-in.
local function hasStandIn(typeName: string): boolean
	if typeName == "effect" then
		for _, effect in ContentData.effects() do
			if ContentData.isStandIn(effect) then
				return true
			end
		end
		return false
	elseif typeName == "techtree" then
		for _, node in ContentData.techNodes() do
			if ContentData.isStandIn(node) then
				return true
			end
		end
		return false
	end
	for _, content in Vars.content:getBy(ContentType[typeName]) do
		if ContentData.isStandIn(content) then
			return true
		end
	end
	return false
end

-- Builds the base content and initializes it, as a game does.
function parity.build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

-- The dump's entries of a type after init, read once.
local initialized: { [string]: { { [string]: any } } } = {}

local function entriesOf(typeName: string): { { [string]: any } }
	local entries = initialized[typeName]
	if entries == nil then
		entries = lib.decode(fs.readFile(`{parity.SOURCE}/{typeName}.json`)).entries
		initialized[typeName] = entries
	end
	return entries :: { { [string]: any } }
end

-- Whether a value matches the dump's: nil if it does, or why not. early says that no init has seen it.
function parity.compare(expected: any, actual: any, early: boolean?): string?
	beforeInit = early == true
	local why = compare(expected, actual, "", { [""] = actual })
	beforeInit = false
	return why
end

-- The fields of an object's entry (with its $class) that the port's object has otherwise, sorted, and why.
function parity.fields(entry: { [string]: any }, actual: any): { { field: string, why: string } }
	local out = {}
	local seen = { [""] = actual }
	local renamed = RENAMED[entry["$class"]] or RENAMED[entry["$extends"]]
	for _, key in fieldNames(entry) do
		local held = heldAs(renamed, actual, key)
		local want, got = entry[key], actual[held]
		local why = if same(want, got) then nil else compare(want, got, `.{key}`, seen)
		if why then
			table.insert(out, { field = key, why = why })
		end
	end
	return out
end

-- Every mismatch in the types not pending whole, with how many entries were compared.
function parity.mismatches(skip: { [string]: boolean }): ({ Mismatch }, number)
	local out: { Mismatch } = {}
	local compared = 0
	table.clear(sharedColors)
	table.clear(colorOwners)
	for _, holder in { "arc.graphics.Color", "mindustry.graphics.Pal" } do
		for _, value in ContentData.module(holder) do
			if type(value) == "table" and getmetatable(value) == Color then
				colorOwners[value] = "static field's color"
			end
		end
	end
	comparingAll = true
	for _, typeName in types() do
		if not skip[typeName] then
			for _, entry in entriesOf(typeName) do
				compared += 1
				local actual, ref = find(typeName, entry)
				-- The class the port makes it as: an anonymous class that only sets fields is its superclass.
				local class = if entry["$anon"] and #entry["$overrides"] == 0
					then entry["$extends"]
					else entry["$class"]
				if actual == nil then
					table.insert(out, { type = typeName, ref = ref, class = class, field = nil, why = "missing" })
				elseif ContentData.isStandIn(actual) then
					table.insert(out, {
						type = typeName,
						ref = ref,
						class = class,
						field = nil,
						why = `{class} isn't ported (a stand-in)`,
					})
				else
					for _, found in parity.fields(entry, actual) do
						table.insert(
							out,
							{ type = typeName, ref = ref, class = class, field = found.field, why = found.why }
						)
					end
				end
			end
		end
	end
	comparingAll = false
	return out, compared
end

export type Result = {
	-- Mismatches nothing pending covers.
	failures: { Mismatch },
	-- Pending strings that cover no mismatch, or sit under a type pending whole.
	stale: { string },
	-- Entries compared, and mismatches pending covers.
	compared: number,
	covered: number,
}

-- Runs the check against the pending list (by default port/content-pending.json's), on content it builds, or on
-- Vars.content as it is when built is true.
function parity.check(pending: { string }?, built: boolean?): Result
	local list = pending or parity.readPending()
	if not built then
		parity.build()
	end

	-- A type pending whole isn't compared while it has a stand-in: it can't match yet.
	local skip: { [string]: boolean } = {}
	for _, key in list do
		if not string.find(key, "[./#:]") and hasStandIn(key) then
			skip[key] = true
		end
	end

	local mismatches, compared = parity.mismatches(skip)
	local pendingSet: { [string]: boolean } = {}
	for _, key in list do
		pendingSet[key] = true
	end
	local used: { [string]: boolean } = {}
	local failures: { Mismatch } = {}
	local covered = 0
	for _, m in mismatches do
		local keys = { m.type, m.ref, `{m.type}:{m.class}` }
		if m.field ~= nil then
			table.insert(keys, `{m.type}.{m.field}`)
			table.insert(keys, `{m.ref}.{m.field}`)
		end
		local hit = false
		for _, key in keys do
			if pendingSet[key] then
				used[key] = true
				hit = true
			end
		end
		if hit then
			covered += 1
		else
			table.insert(failures, m)
		end
	end

	local stale: { string } = {}
	for _, key in list do
		local typeName = string.match(key, "^([^./#:]+)") :: string
		if key ~= typeName and skip[typeName] then
			table.insert(stale, `{key} (its type is pending whole)`)
		elseif not used[key] and not skip[key] then
			table.insert(stale, key)
		end
	end
	table.sort(stale)
	return { failures = failures, stale = stale, compared = compared, covered = covered }
end

return table.freeze(parity)
