--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/DataPatcher.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: reflection is java/Class.
--
-- Applies a map's data patches: edits to the fields of the game's content, by path ("unit.dagger.weapons.0.bullet"), and
-- content of its own, all undone when the map is left.
--
-- The translation:
-- - A Runnable, Prov or Cons is a function. A getter gives nil for a field that is null, and then a second value, what is
--   missing, if Java's isn't null and the port doesn't set it: such a value can be replaced, but not edited in place or
--   looked into, so that errors "not yet ported". In the base game's content that is only an OrderedMap's keys, a
--   BaseGenerator's cores and tiles, and a BuildVisibility's function.
-- - An error that says "not yet ported" passes through every catch (ContentParser.caught), so it is never a warning in
--   the patch. What was applied before it is still undone by unapply().
-- - An array with a null in it says how long it is in n, as table.pack's does. One without n has no null.
-- - The parser is made on first use: it loads the classes' data, which a game without patches has no need of.
local Attribute = require("../world/meta/Attribute")
local Attributes = require("../world/blocks/Attributes")
local Class = require("../java/Class")
local ContentAsset = require("./data/ContentAsset")
local ContentType = require("../ctype/ContentType")
local Fi = require("../arc/files/Fi")
local JsonValue = require("../arc/util/serialization/JsonValue")
local Jval = require("../arc/util/serialization/Jval") :: any
local Log = require("../arc/util/Log")
local Mods = require("./Mods")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectFloatMap = require("../arc/struct/ObjectFloatMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local SerializationException = require("../arc/util/serialization/SerializationException")
local Strings = require("../arc/util/Strings")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars") :: any

local DataPatcher = {}
DataPatcher.__index = DataPatcher

export type DataPatcher = any
type Getter = () -> (any, string?)
type Setter = (any) -> ()

local dpModMeta = Mods.ModMeta.new()
dpModMeta.name, dpModMeta.internalName = "dp", "dp"

DataPatcher.dpMod = Mods.LoadedMod.new(Fi.new("dp"), Fi.new(""), nil, nil, dpModMeta)

-- The one parser, which outlives each patch: nil until the first use.
DataPatcher.parser = nil :: any

DataPatcher.maxImageSize = 2000
DataPatcher.patchFormatVersion = 2

local INT_MIN = -2147483648

local needsArrayFix = false
local root = table.freeze({})
local nameToType: { [string]: any } = {}
local currentDataPatcher: DataPatcher?

for _, type in ContentType.all do
	if not string.find(type.name, "_", 1, true) then
		nameToType[string.lower(type.name)] = type
	end
end

local function class(name: string): any
	return Class.forName("mindustry." .. name)
end

local CONTENT, UNLOCKABLE, MAPPABLE =
	class("ctype.Content"), class("ctype.UnlockableContent"), class("ctype.MappableContent")
local BLOCK, UNIT_TYPE, WEAPON = class("world.Block"), class("type.UnitType"), class("type.Weapon")
local STATUS_EFFECT = class("type.StatusEffect")
local DRAW_PART, DRAW_BLOCK = class("entities.part.DrawPart"), class("world.draw.DrawBlock")
local ATTRIBUTES = class("world.blocks.Attributes")
local SEQ, FLOAT = Class.forName("arc.struct.Seq"), Class.forName("float")
local OBJECT_MAP, OBJECT_FLOAT_MAP = Class.forName("arc.struct.ObjectMap"), Class.forName("arc.struct.ObjectFloatMap")
local STRING = Class.forName("java.lang.String")

local function notPorted(what: string): never
	return error(`DataPatcher: not yet ported ({what})`, 0)
end

local function raise(className: string, message: string?): never
	return error(Throwable.new(className, message), 0)
end

-- x instanceof the class.
local function is(kind: any, x: any): boolean
	if type(x) ~= "table" or x == root then
		return false
	end
	local own = Class.of(x)
	return own ~= nil and kind:isAssignableFrom(own)
end

local function isArray(x: any): boolean
	return type(x) == "table" and getmetatable(x) == nil and (Class.of(x) :: any):isArray()
end

local function isJson(x: any): boolean
	return Obj.instanceOf(x, JsonValue)
end

-- A caught error, as Java's catch holds it.
local function caught(thrown: any): any
	return (require :: any)("./ContentParser").caught(thrown)
end

-- How Java writes an object in a string: its toString(), or its class and hash if it has none of its own.
local function text(x: any): any
	if type(x) ~= "table" then
		return x
	elseif x == root then
		return string.format("java.lang.Object@%x", Obj.hashCode(x))
	elseif isArray(x) then
		local out = table.create(#x)
		for i, item in x do
			out[i] = text(item)
		end
		return out
	elseif type(x.toString) == "function" then
		return x
	end
	local kind: any = Class.of(x)
	if kind ~= nil and kind.data.kind == "enum" then
		return x.name
	end
	return string.format("%s@%x", if kind ~= nil then kind.name else "java.lang.Object", Obj.hashCode(x))
end

-- Java's string + object, which writes an array as an object.
local function concat(x: any): string
	return if isArray(x)
		then string.format("%s@%x", (Class.of(x) :: any).name, Obj.hashCode(x))
		else Obj.toString(text(x))
end

-- Java's field.split("\\."), which drops the empty strings at the end.
local function split(field: string): { string }
	local parts = string.split(field, ".")
	while #parts > 0 and parts[#parts] == "" do
		parts[#parts] = nil
	end
	return parts
end

-- The JSON's children: each one's next is read before it is given, as Java's iterator does.
local function each(value: any): () -> any
	local child = value:child()
	return function()
		local current = child
		if current ~= nil then
			child = current:next()
		end
		return current
	end
end

-- What a field holds, as a Getter gives it.
local function read(object: any, field: any): (any, string?)
	local value = field:get(object)
	if value ~= nil or field.nullable then
		return value
	end
	local ContentParser = (require :: any)("./ContentParser")
	if ContentParser.implicitNullable[field.type] or (Class.of(object) :: any):getNullFields()[field.name] then
		return nil
	end
	return nil, `{field.declaringClass.name}.{field.name}`
end

-- Reflect.set.
local function write(object: any, field: any, value: any)
	local ok, thrown = pcall(field.set, field, object, value)
	if not ok then
		local e = caught(thrown)
		error(Throwable.new("java.lang.RuntimeException", e:toString(), e), 0)
	end
end

-- A Java array's length. One with a null in it has it as n, as table.pack's have.
local function lengthOf(array: any): number
	return array.n or #array
end

-- array[i] = value, where i can be the array's length, for a copy with room for one more.
local function setAt(array: any, i: number, value: any)
	local length = math.max(lengthOf(array), i + 1)
	array[i + 1] = value
	if value == nil or array.n ~= nil then
		array.n = length
	end
end

-- FieldData ------------------------------------------------------------------------------------------------------------

local FieldData = {}
FieldData.__index = FieldData

type FieldData = any

function FieldData.new(type: any, elementType: any, keyType: any): FieldData
	return setmetatable({ type = type, elementType = elementType, keyType = keyType }, FieldData)
end

-- Java's FieldData(FieldMetadata).
local function dataOf(data: any): FieldData
	return FieldData.new(data.field.type, data.elementType, data.keyType)
end

function FieldData.toString(self: FieldData): string
	return `FieldData\{type={Obj.toString(self.type)}, elementType={Obj.toString(self.elementType)}, keyType={Obj.toString(
		self.keyType
	)}}`
end

-- metadata, or Java's exception for reading a field of null.
local function present(metadata: FieldData?, field: string): FieldData
	return metadata or raise("java.lang.NullPointerException", `Cannot read field "{field}" because "metadata" is null`)
end

-- PatchRecord ----------------------------------------------------------------------------------------------------------

local PatchRecord = {}
PatchRecord.__index = PatchRecord

function PatchRecord.new(target: any, field: any, value: any): any
	return setmetatable({ target = target, field = field, value = value }, PatchRecord)
end

function PatchRecord.equals(self: any, o: any): boolean
	if self == o then
		return true
	end
	if type(o) ~= "table" or getmetatable(o) ~= PatchRecord then
		return false
	end
	return Obj.equals(self.target, o.target) and self.field == o.field
end

function PatchRecord.hashCode(self: any): number
	return Num.int32(Num.int32(31 * Obj.hashCode(self.target)) + Obj.hashCode(self.field))
end

-- DataPatcher ----------------------------------------------------------------------------------------------------------

function DataPatcher.new(): DataPatcher
	return setmetatable({
		applied = false,
		contentLoader = nil :: any,
		usedpatches = ObjectSet.new(),
		resetters = Seq.new(),
		afterCallbacks = Seq.new(),
		visitStack = Seq.new(),
		addedContent = Seq.new(),
		currentlyApplyingPatch = nil :: any,
		currentlyApplyingContent = nil :: any,
		addedVars = Seq.new(),
	}, DataPatcher)
end

function DataPatcher.createParser(): any
	local cont = (require :: any)("./ContentParser").new()
	function cont.warnContext(_self: any, currentContent: any, currentFile: any, string: string, format: { any }?)
		-- forward warnings to the current patcher - this is a bit hacky, but I do not want to re-initialize the parser
		-- every time
		if currentDataPatcher ~= nil then
			currentDataPatcher:warnContext(currentContent, currentFile, string, format)
		end
	end
	cont.allowClassResolution = false
	cont.allowAssetLoading = false
	cont.allowPatching = false

	return cont
end

local function parser(): any
	if DataPatcher.parser == nil then
		DataPatcher.parser = DataPatcher.createParser()
	end
	return DataPatcher.parser
end

function DataPatcher.isPatched(self: DataPatcher, object: any): boolean
	return self.usedpatches:contains(object)
end

-- Calls a method of each piece of content, which is taken out if that fails.
local function initialize(all: any, method: string)
	for _, cont in all do
		local ok, thrown = pcall(cont[method], cont)
		if not ok then
			local t = caught(thrown)
			Vars.content:remove(cont)
			if cont.minfo.asset ~= nil then
				cont.minfo.asset.errored = true
			end
			parser():markError(cont, DataPatcher.dpMod, cont.minfo.sourceFile, t)
		end
	end
end

local function applyContent(self: DataPatcher, content: any, reloadContentWorld: boolean)
	local dpMod = DataPatcher.dpMod
	content:sort()

	dpMod.erroredContent:clear()

	for _, asset in content do
		asset.errored = false
		asset.content = nil
		asset.warnings:clear()

		self.currentlyApplyingContent = asset

		if not table.find(ContentAsset.loadableContent, asset.type) then
			self:warn("Content @ is of type '@', which is not supported. Skipping.", asset.path, asset.type)
			continue
		end

		local current = Vars.content:getLastAdded()
		local file = Fi.new(asset.path)

		-- this is very important for resizing various arrays used in the game
		-- checking for blocks is also important, as those can be added/removed, and corresponding blocks need to be
		-- updated
		if asset.type == ContentType.item or asset.type == ContentType.liquid or asset.type == ContentType.block then
			needsArrayFix = true
		end

		local ok, thrown = pcall(function()
			-- this binds the content but does not load it entirely
			asset.content = parser():parse(dpMod, asset.name, asset.data, file, asset.type)
			asset.content.minfo.asset = asset
		end)
		if not ok then
			local e = caught(thrown)
			asset.warnings:add(Strings.getFinalMessage(e))
			asset.errored = true

			local lastAdded = Vars.content:getLastAdded()
			if current ~= lastAdded and lastAdded ~= nil then
				Vars.content:remove(lastAdded)
				-- markError should log it already
				parser():markError(lastAdded, dpMod, file, e)
			else
				Log.errThrowable("Error loading content: " .. asset.path, e)
			end
		end
	end

	self.currentlyApplyingContent = nil

	parser():finishParsing()

	self.addedContent:clear()
	local all = self.addedContent

	for _, arr in Vars.content:getContentMap() do
		all:addAll(arr:select(function(c: any): boolean
			return c.minfo.mod == dpMod
		end))
	end

	for _, errored in dpMod.erroredContent do
		if errored.minfo.error ~= nil and errored.minfo.asset ~= nil then
			errored.minfo.asset.warnings:add(errored.minfo.error)
		end
		Vars.content:remove(errored)
	end

	initialize(all, "init")
	initialize(all, "postInit")

	-- register global variables
	for _, cont in all do
		if not cont:hasErrored() and is(UNLOCKABLE, cont) then
			local name = "@" .. (if is(STATUS_EFFECT, cont) then "status-" else "") .. cont.name
			if Vars.logicVars:get(name) == nil then
				self.addedVars:add(Vars.logicVars:put(name, cont, false))
			end
		end
	end

	if not Vars.headless then
		for _, cont in all do
			local ok, thrown = pcall(function()
				cont:loadIcon()
				cont:load()
				if cont.minfo.asset ~= nil and is(UNLOCKABLE, cont) then
					local kind = cont:getContentType()
					if not cont.uiIcon:found() and kind ~= ContentType.planet and kind ~= ContentType.weather then
						local short = string.sub(cont.name, #cont.minfo.mod.name + 2)
						cont.minfo.asset.warnings:add(
							`[{short}] Could not find an icon. Ensure that you have an image named '{cont.name}' loaded. `
								.. "Remember that imported images always have the 'dp-' prefix automatically applied."
						)
					end
				end
			end)
			if not ok then
				local t = caught(thrown)
				-- not removed here, as this code is only called clientside, and removing it would cause a desync
				if cont.minfo.asset ~= nil then
					cont.minfo.asset.errored = true
				end
				parser():markError(cont, dpMod, cont.minfo.sourceFile, t)
			end
		end
	end

	if reloadContentWorld then
		DataPatcher.fixContentArrays()
	end
end

-- Applies one patch. False if it is for other planets, and is to be taken off the list.
local function applyPatch(self: DataPatcher, set: any): boolean
	local value = parser():getJson():fromJson(nil, Jval.read(set.patch):toString(Jval.Jformat.plain))
	if not isJson(value) then
		error(SerializationException.new("Patch must be a JSON object."), 0)
	end

	local planet = Vars.state.rules.planet
	if planet ~= nil and value:has("requiredPlanets") then
		local req = value:get("requiredPlanets")
		value:remove("requiredPlanets")

		-- this should be ignored unless this instance is a dedicated server
		if Vars.headless then
			local planets = if req:isArray() then req:asStringArray() else { req:asString() }
			if not table.find(planets, planet.name) then
				return false
			end
		end
	end

	set.json = value
	self.currentlyApplyingPatch = set
	self.visitStack:clear()

	set.name = value:getString("name", "")
	value:remove("name") -- patchsets can have a name, ignore it if present
	for child in each(value) do
		self:assign(root, child:name(), child, nil, nil, nil)
	end
	self.currentlyApplyingPatch = nil
	return true
end

local function runAll(callbacks: any)
	callbacks:each(function(run: any)
		run()
	end)
end

-- What buildings keep of their neighbors goes by the blocks, which are others now, and so does what those that rest wait for.
local function forgetKept()
	(require :: any)("../entities/comp/BuildingComp").forgetKept();
	(require :: any)("../entities/Idle").wakeAll()
end

-- What is kept of the map's writing (MapBytes) goes by the content as it was.
local function dropKept()
	local tiles = Vars.world ~= nil and Vars.world.tiles
	if tiles then
		tiles.kept = nil
	end
end

-- Applies the specified patches. If patches were already applied, the previous ones are un-applied - they do not stack!
function DataPatcher.apply(self: DataPatcher, patches: any, content: any, reloadContentWorld: boolean?)
	local reload = reloadContentWorld ~= false
	dropKept()
	-- if you're un-applying data patches, and it throws an error, just crash. this is not recoverable.
	if self.applied then
		self:unapply(reload)
		self.applied = false
	end

	if patches:isEmpty() and content:isEmpty() then
		return
	end

	currentDataPatcher = self
	self.applied = true
	self.contentLoader = Vars.content:copy()

	local oldAttributes = table.clone(Attribute.all)
	local oldAttributeMap = Attribute.map:copy()
	self:reset(function()
		Attribute.all = oldAttributes
		Attribute.map = oldAttributeMap
	end)

	if not content:isEmpty() then
		applyContent(self, content, reload)
	end

	local i = 0
	while i < patches.size do
		local set = patches:get(i)
		i += 1

		set.warnings:clear()
		set.error = false

		local ok, result = pcall(applyPatch :: any, self, set)
		if not ok then
			local notYet, e = pcall(caught, result)
			self.currentlyApplyingPatch = nil
			if not notYet then
				error(result, 0)
			end
			set.error = true
			set.name = ""
			set.warnings:add(Strings.getSimpleMessage(e))

			Log.errThrowable("Failed to apply patch: " .. set.patch, e)
		elseif result == false then
			i -= 1
			patches:removeInt(i)
		end
	end

	runAll(self.afterCallbacks)
	forgetKept()
end

function DataPatcher.unapply(self: DataPatcher, reloadContentWorld: boolean?)
	if not self.applied then
		return
	end

	dropKept()
	self:callContentRemove()
	Vars.content = self.contentLoader
	self.applied = false

	self.resetters:reverse()
	for _, reset in self.resetters do
		local ok, thrown = pcall(reset)
		if not ok then
			Log.errThrowable("Failed to un-apply patch!", caught(thrown))
		end
	end
	self.resetters:clear()
	for _, lvar in self.addedVars do
		Vars.logicVars:remove(lvar)
	end

	-- this should never throw an exception
	runAll(self.afterCallbacks)
	forgetKept()
	self.afterCallbacks:clear()
	self.usedpatches:clear()
	self.addedContent:clear()

	if reloadContentWorld ~= false then
		DataPatcher.fixContentArrays()
	end
end

function DataPatcher.getAddedContent(self: DataPatcher): any
	return self.addedContent
end

function DataPatcher.callContentRemove(_self: DataPatcher)
	for _, arr in Vars.content:getContentMap() do
		for _, value in arr do
			if value:isModded() and value.minfo.mod == DataPatcher.dpMod then
				value.removed = true
				value:removeContent()
			end
		end
	end
end

local function getReplacementBlock(existing: any): any
	local air = (require :: any)("../content/Blocks").air
	local other = Vars.content:block(existing.name)
	if other == nil then
		return air
	end
	-- make sure they are type compatible
	if getmetatable(other) == getmetatable(existing) then
		return other
	end
	-- could not find an equivalent, clear it
	return air
end

function DataPatcher.fixContentArrays()
	if not needsArrayFix then
		return
	end
	local items, liquids = Vars.content:items().size, Vars.content:liquids().size
	local ItemModule = (require :: any)("../world/modules/ItemModule")
	ItemModule.empty:checkArrayCapacity(items)

	-- block item/liquid filter
	for _, block in Vars.content:blocks() do
		-- don't waste time resizing arrays for blocks that can't use them
		if not block:synthetic() then
			continue
		end
		local last = block.lastConfig
		if is(CONTENT, last) and last.removed then
			block.lastConfig = nil
		end

		block:checkContentArrayCapacity(items, liquids)
	end

	-- resize capacities in the world (editor). this SHOULD be the only time when fixing arrays is necessary
	if not Vars.headless and Vars.ui ~= nil and Vars.ui.editor ~= nil and Vars.ui.editor:isShown() then
		local air = (require :: any)("../content/Blocks").air
		for i = 0, Vars.world:width() * Vars.world:height() - 1 do
			local tile = Vars.world.tiles:geti(i)

			-- stale checks for floor/overlay
			if tile:floor().removed then
				tile:setFloor(getReplacementBlock(tile:floor()):asFloor())
			end
			if tile:overlay().removed then
				tile:setOverlay(getReplacementBlock(tile:overlay()):asFloor())
			end

			if tile:block().removed then
				local mapped = getReplacementBlock(tile:block())
				-- tile refers to stale content; get rid of it.
				if mapped == air then
					tile:remove()
				else
					-- update internal reference of block to point to the new one with correct ID
					tile:updateBlockReference(mapped)
				end
			end

			local b = tile.build
			if b == nil or not tile:isCenter() then
				continue
			end
			if b.items ~= nil then
				b.items:checkArrayCapacity(items)
			end
			if b.liquids ~= nil then
				b.liquids:checkArrayCapacity(items) -- the items' count, as upstream has it
			end
		end
	end

	needsArrayFix = false
end

function DataPatcher.visit(self: DataPatcher, object: any)
	self.visitStack:add(object)
	if is(CONTENT, object) and self.usedpatches:add(object) then
		self:after(function()
			object:afterPatch()
		end)
	end
end

function DataPatcher.created(self: DataPatcher, object: any)
	if is(WEAPON, object) then
		object:init()
	elseif is(CONTENT, object) then
		object:init()
		object:postInit()
	end

	if not Vars.headless then
		local parent: any
		-- find last item on the stack that can be mapped to this part or weapon
		for i = self.visitStack.size - 1, 0, -1 do
			local o = self.visitStack:get(i)
			if o ~= object and (is(CONTENT, o) or is(WEAPON, o)) then
				parent = o
				break
			end
		end
		if is(DRAW_PART, object) and (is(MAPPABLE, parent) or is(WEAPON, parent)) then
			object:load(parent.name)
		elseif is(DRAW_BLOCK, object) and is(BLOCK, parent) then
			object:load(parent)
		elseif is(WEAPON, object) or is(CONTENT, object) then
			object:load()
		end
	end
end

-- The metadata of an array's or a Seq's items.
local function itemData(metadata: FieldData): FieldData
	return FieldData.new(
		if metadata.type:isArray() then metadata.type:getComponentType() else metadata.elementType,
		nil,
		nil
	)
end

local function assignAdded(
	self: DataPatcher,
	object: any,
	field: string,
	value: any,
	given: FieldData?,
	parentObject: any,
	parentField: string?
)
	local metadata = present(given, "type")
	local meta = itemData(metadata)
	local multiAdd = isJson(value) and value:isArray()
	if multiAdd then
		meta = metadata
	end
	local function none(): any
		return nil
	end

	-- handle array addition syntax
	if Seq.instanceOf(object) then
		self:modifiedField(parentObject, parentField, object:copy())

		self:assignValue(object, field, meta, none, function(val)
			if multiAdd then
				object:addAll(val)
			else
				object:add(val)
			end
		end, value, false)
	else
		self:modifiedField(parentObject, parentField, table.clone(object))

		self:assignValue(parentObject, parentField, meta, none, function(val)
			-- create copy array, put the new object in the last slot, and assign the parent's field to it
			local copy = table.clone(object)
			if multiAdd then
				for i = 1, lengthOf(val) do
					setAt(copy, lengthOf(copy), val[i])
				end
			else
				if val == nil and meta.type:isPrimitive() then
					local e = Throwable.new("java.lang.IllegalArgumentException", nil)
					error(Throwable.new("java.lang.RuntimeException", e:toString(), e), 0)
				end
				setAt(copy, lengthOf(copy), val)
			end

			self:assign(parentObject, parentField, copy, nil, nil, nil)
		end, value, false)
	end
end

local function assignIndex(
	self: DataPatcher,
	object: any,
	field: string,
	value: any,
	given: FieldData?,
	parentObject: any,
	parentField: string?
)
	local metadata = given
	if metadata ~= nil then
		local meta = itemData(metadata)
		if meta.type ~= nil then
			metadata = meta
		end
	end

	local isSeq = Seq.instanceOf(object)
	local i = Strings.parseInt(field)
	local length = if isSeq then object.size else lengthOf(object)

	if i == INT_MIN then
		self:warn("Invalid number for array access: '@'", field)
		return
	elseif i < 0 or i >= length then
		self:warn(`Number outside of array bounds: '{field}' (length is {length})`)
		return
	end

	if isSeq then
		self:modifiedField(parentObject, parentField, object:copy())

		self:assignValue(object, field, metadata, function()
			return object:get(i)
		end, function(val)
			object:set(i, val)
		end, value, true)
	else
		self:modifiedField(parentObject, parentField, table.clone(object))

		self:assignValue(object, field, metadata, function()
			return object[i + 1]
		end, function(val)
			-- What Array.set says of a null in an array of numbers.
			if val == nil and metadata ~= nil and metadata.type:isPrimitive() then
				raise("java.lang.IllegalArgumentException")
			end
			setAt(object, i, val)
		end, value, true)
	end
end

local function assignSetAdded(
	self: DataPatcher,
	set: any,
	field: string,
	value: any,
	given: FieldData?,
	parentObject: any,
	parentField: string?
)
	self:modifiedField(parentObject, parentField, set:copy())

	local metadata = present(given, "elementType")
	local multiAdd = isJson(value) and value:isArray()

	-- (Upstream makes the elements' metadata too, and uses neither: one value is read as the set's own class.)
	self:assignValue(set, field, metadata, function()
		return nil
	end, function(val)
		if multiAdd then
			set:addAll(val)
		else
			set:add(val)
		end
	end, value, false)
end

-- Whether the value is "-", which takes a key out of a map: "value": "-"
local function isRemoval(value: any): boolean
	return isJson(value) and value:isString() and value:asString() == "-"
end

local function assignEntry(
	self: DataPatcher,
	map: any,
	field: string,
	value: any,
	metadata: FieldData?,
	parentObject: any,
	parentField: string?
)
	local floats = ObjectFloatMap.instanceOf(map)
	if metadata == nil then
		self:warn(
			`{if floats then "ObjectFloatMap" else "ObjectMap"} cannot be parsed without metadata: @.@`,
			parentObject,
			parentField
		)
		return
	end
	local key = self:convertKeyType(field, if floats then metadata.elementType else metadata.keyType)
	if key == nil then
		self:warn("Null key: '@'", field)
		return
	end

	local copy = map:copy()
	self:reset(function()
		map:set(copy)
	end)

	if isRemoval(value) then
		-- removal syntax
		if floats then
			map:remove(key, 0)
		else
			map:remove(key)
		end
	elseif floats then
		self:assignValue(map, field, FieldData.new(FLOAT, nil, nil), function()
			return map:get(key, 0)
		end, function(val)
			if val == nil then
				raise(
					"java.lang.NullPointerException",
					'Cannot invoke "java.lang.Float.floatValue()" because "val" is null'
				)
			end
			map:put(key, val)
		end, value, false)
	else
		self:assignValue(map, field, FieldData.new(metadata.elementType, nil, nil), function()
			return map:get(key)
		end, function(val)
			map:put(key, val)
		end, value, false)
	end
end

local function assignAttribute(self: DataPatcher, map: any, field: string, jval: any)
	local key = Attribute.getOrNull(field)
	if key == nil then
		self:warn("Unknown attribute: '@'", field)
		return
	end
	if not jval:isNumber() then
		self:warn("Attribute value must be a number: '@'", jval)
		return
	end
	local prev = map:get(key)
	self:reset(function()
		map:set(key, prev)
	end)
	map:set(key, jval:asFloat())
end

local function assignConsumes(self: DataPatcher, bl: any, jsv: any)
	local prevBuilder = bl.consumeBuilder:copy()
	local hadItems, hadLiquids, hadPower, acceptedItems = bl.hasItems, bl.hasLiquids, bl.hasPower, bl.acceptsItems
	local function resetCons()
		if bl:isPatchContent() then
			return -- useless
		end
		bl.consumeBuilder = prevBuilder
		bl:reinitializeConsumers()
		bl.hasItems = hadItems
		bl.hasLiquids = hadLiquids
		bl.hasPower = hadPower
		bl.acceptsItems = acceptedItems
	end
	self:reset(resetCons)

	local ok, thrown = pcall(function()
		-- if a block doesn't have a power consumer, hasPower should be false. if it does, it will get set to true in
		-- reinitializeConsumers
		bl.hasPower = false
		parser():readBlockConsumers(bl, jsv)
		bl:reinitializeConsumers()
	end)
	if not ok then
		local e = caught(thrown)
		resetCons()
		Log.errThrowable(e)
		self:warn("Failed to read consumers for '@': @", bl, Strings.getSimpleMessage(e))
	end
end

local function assignField(self: DataPatcher, object: any, field: string, value: any)
	local actualType: any = Class.of(object)
	if actualType == nil then
		notPorted(`the class of {Obj.toString(object)}`)
	end

	local fields = parser():getJson():getFields(actualType)
	local fdata = fields:get(field)
	-- Sets the field of this name to a function made from the value.
	local function assignFunction(name: string, made: any)
		local fmeta = fields:get(name)
		self:assignValue(object, name, dataOf(fmeta), function()
			return read(object, fmeta.field)
		end, function(val)
			write(object, fmeta.field, val)
		end, made, true)
	end

	if isJson(value) and is(UNIT_TYPE, object) and field == "controller" then
		assignFunction("controller", function(_u: any): any
			return parser():resolveController(value:asString())()
		end)
	elseif isJson(value) and is(UNIT_TYPE, object) and field == "aiController" then
		assignFunction("aiController", parser():resolveController(value:asString()))
	elseif fdata ~= nil then
		if self:checkField(fdata.field) then
			return
		end

		self:assignValue(object, field, dataOf(fdata), function()
			return read(object, fdata.field)
		end, function(fv)
			if
				fv == nil
				and not fdata.field.nullable
				and not (Vars.headless and (require :: any)("./ContentParser").implicitNullable[fdata.field.type])
			then
				self:warn("Field '@' cannot be null.", fdata.field)
				return
			end
			write(object, fdata.field, fv)
		end, value, true)
	elseif isJson(value) and is(BLOCK, object) and value:isObject() and field == "consumes" then
		assignConsumes(self, object, value)
	elseif isJson(value) and is(UNIT_TYPE, object) and field == "type" then
		assignFunction("constructor", parser():unitType(value))
	else
		self:warn("Unknown field '@' for class '@'", field, actualType:getSimpleName())
	end
end

local function assignInto(
	self: DataPatcher,
	object: any,
	field: string,
	value: any,
	metadata: FieldData?,
	parentObject: any,
	parentField: string?
)
	-- field.field2.field3 nested syntax
	if string.find(field, ".", 1, true) then
		-- resolve the field chain until the final field is reached
		local path = split(field)
		if #path == 0 then
			raise("java.lang.ArrayIndexOutOfBoundsException", "Index -1 out of bounds for length 0")
		end
		for i = 1, #path - 1 do
			parentObject = object
			parentField = path[i]
			local found, result, data = self:resolve(object, path[i], metadata)
			if not found then
				self:warn("Failed to resolve @.@", object, path[i])
				return
			end
			object = result
			metadata = data

			if i < #path - 1 then
				self:visit(object)
			end
		end
		field = path[#path]
	end

	self:visit(object)

	if object == root then
		if isJson(value) and value:isObject() then
			for child in each(value) do
				self:assign(root, `{field}.{child:name() or "null"}`, child, nil, nil, nil)
			end
		else
			self:warn("Content '@' cannot be assigned.", field)
		end
	elseif object == nil then
		raise("java.lang.NullPointerException", 'Cannot invoke "Object.getClass()" because "object" is null')
	elseif Seq.instanceOf(object) or isArray(object) then
		if field == "+" then
			assignAdded(self, object, field, value, metadata, parentObject, parentField)
		else
			assignIndex(self, object, field, value, metadata, parentObject, parentField)
		end
	elseif ObjectSet.instanceOf(object) and field == "+" then
		assignSetAdded(self, object, field, value, metadata, parentObject, parentField)
	elseif ObjectMap.instanceOf(object) or ObjectFloatMap.instanceOf(object) then
		assignEntry(self, object, field, value, metadata, parentObject, parentField)
	elseif Obj.instanceOf(object, Attributes) and isJson(value) then
		assignAttribute(self, object, field, value)
	else
		assignField(self, object, field, value)
	end
end

function DataPatcher.assign(
	self: DataPatcher,
	object: any,
	field: string?,
	value: any,
	metadata: FieldData?,
	parentObject: any,
	parentField: string?
)
	if field == nil or field == "" then
		return
	end

	local oldLength = self.visitStack.size
	local ok, thrown = pcall(assignInto :: any, self, object, field, value, metadata, parentObject, parentField)
	self.visitStack:truncate(oldLength)
	if not ok then
		error(thrown, 0)
	end
end

local function assignJson(
	self: DataPatcher,
	object: any,
	field: string?,
	metadata: FieldData?,
	getter: Getter,
	setter: Setter,
	jsv: any,
	modify: boolean
)
	local prevValue, missing = getter()
	local typed = jsv:isObject() and jsv:has("type") and present(metadata, "type").type ~= MAPPABLE
	if prevValue == nil and missing ~= nil and jsv:isObject() and not typed then
		notPorted(missing)
	end
	if prevValue == nil or not jsv:isObject() or typed or (metadata ~= nil and metadata.type == ATTRIBUTES) then
		local data = present(metadata, "type")
		if data.type == nil then
			raise("java.lang.NullPointerException")
		end
		if UNLOCKABLE:isAssignableFrom(data.type) and jsv:isObject() then
			self:warn("New content must not be instantiated: @", jsv)
			return
		end

		if modify then
			self:modifiedField(object, field, prevValue)
		end

		-- HACK: listen for creation of objects once
		local reader = parser()
		reader.listeners:add(function(_type: any, _jsonData: any, result: any)
			self:created(result)
		end)
		local ok, thrown = pcall(function()
			setter(reader:getJson():readValueElement(data.type, data.elementType, jsv))
		end)
		reader.listeners:pop()
		if not ok then
			self:warn(
				"Failed to read value @.@ = @: (type = @ elementType = @)\n@",
				object,
				field,
				jsv,
				data.type,
				data.elementType,
				Strings.getSimpleMessages(caught(thrown))
			)
		end
	else
		-- assign each field manually
		local childFields = parser():getJson():getFields(Class.of(prevValue))
		self:visit(prevValue)

		for child in each(jsv) do
			local name = child:name()
			if name ~= nil then
				local childData: FieldData?
				if metadata ~= nil and (metadata.type == OBJECT_MAP or metadata.type == OBJECT_FLOAT_MAP) then
					childData = metadata
				elseif metadata ~= nil and metadata.type == SEQ then
					childData = FieldData.new(metadata.elementType, nil, nil)
				elseif metadata ~= nil and metadata.type:isArray() then
					childData = FieldData.new(metadata.type:getComponentType(), nil, nil)
				elseif childFields:containsKey(name) then
					childData = dataOf(childFields:get(name))
				end
				self:assign(prevValue, name, child, childData, object, field)
			end
		end
	end
end

function DataPatcher.assignValue(
	self: DataPatcher,
	object: any,
	field: string?,
	metadata: FieldData?,
	getter: Getter,
	setter: Setter,
	value: any,
	modify: boolean
)
	local ok, thrown = pcall(function()
		if isJson(value) then -- setting values from object
			assignJson(self, object, field, metadata, getter, setter, value, modify)
		else
			-- direct value is set
			if modify then
				self:modifiedField(object, field, (getter()))
			end

			setter(value)
		end
	end)
	if not ok then
		self:warn("Failed to assign @.@ = @: @", object, field, value, Strings.getStackTrace(caught(thrown)))
	end
end

-- Whether the object has such a field, what it holds, and the field's metadata, to use with deserializing collection
-- types. Java returns null, or an array of the two.
function DataPatcher.resolve(self: DataPatcher, object: any, field: string, metadata: FieldData?): (boolean, any, any)
	if object == nil then
		return false
	end

	if object == root then
		local ctype = nameToType[field]
		if ctype == nil then
			self:warn("Invalid content type: " .. field)
			return false
		end
		return true, Vars.content:getNamesBy(ctype), FieldData.new(OBJECT_MAP, MAPPABLE, STRING)
	elseif Seq.instanceOf(object) or isArray(object) then
		local isSeq = Seq.instanceOf(object)
		local i = Strings.parseInt(field)
		local length = if isSeq then object.size else lengthOf(object)

		if i == INT_MIN then
			self:warn("Invalid number for array access: '@'", field)
			return false
		elseif i < 0 or i >= length then
			self:warn(`Number outside of array bounds: '{field}' (length is {length})`)
			return false
		end

		local prev = if isSeq then object:get(i) else object[i + 1]
		self:reset(function()
			if isSeq then
				object:set(i, prev)
			else
				object[i + 1] = prev
			end
		end)

		return true,
			prev,
			if metadata ~= nil
				then FieldData.new(if isSeq then metadata.elementType else metadata.type:getComponentType(), nil, nil)
				else nil
	elseif ObjectMap.instanceOf(object) then
		local key = self:convertKeyType(field, present(metadata, "keyType").keyType)
		if key == nil then
			self:warn("Null key: '@'", field)
			return false
		end
		local mapValue = object:get(key)
		if mapValue == nil then
			self:warn("No key found: '@'", field)
			return false
		end
		return true, mapValue, nil
	end

	local actualType: any = Class.of(object)
	if actualType == nil then
		notPorted(`the class of {Obj.toString(object)}`)
	end

	local fdata = parser():getJson():getFields(actualType):get(field)
	if fdata ~= nil then
		if self:checkField(fdata.field) then
			return false
		end

		local value, missing = read(object, fdata.field)
		if missing ~= nil then
			notPorted(missing)
		end
		return true, value, dataOf(fdata)
	end
	self:warn("Unknown field: '@' for '@'", field, actualType:getName())
	return false
end

function DataPatcher.checkField(self: DataPatcher, field: any): boolean
	if field.nopatch or field.declaringClass:isNoPatch() then
		self:warn("Field '@' cannot be edited.", field)
		return true
	end
	return false
end

function DataPatcher.modifiedField(self: DataPatcher, target: any, field: string?, value: any)
	if not self.applied or target == nil then
		return
	end

	local meta = parser():getJson():getFields(Class.of(target)):get(field)
	if meta ~= nil then
		local record = PatchRecord.new(target, meta.field, value)
		if self.usedpatches:add(record) then
			self.resetters:add(function()
				-- Not Field.set: the port's own nil goes back where it was, whatever Java's type is.
				target[meta.field.name] = value
			end)
		end
	elseif Seq.instanceOf(target) or isArray(target) then
		local i = Strings.parseInt(field :: string)
		if i == INT_MIN then
			raise("java.lang.NumberFormatException", `For input string: "{field}"`)
		end
		self.resetters:add(function()
			if Seq.instanceOf(target) then
				target:set(i, value)
			else
				target[i + 1] = value
			end
		end)
	else
		self:warn(`Missing field {field or "null"} for object {concat(target)}`)
	end
end

function DataPatcher.reset(self: DataPatcher, run: () -> ())
	self.resetters:add(run)
end

function DataPatcher.convertKeyType(_self: DataPatcher, string: string, type: any): any
	return parser():getJson():fromJson(type, string)
end

function DataPatcher.warn(self: DataPatcher, error: string, ...: any)
	self:warnContext(nil, nil, error, table.pack(...))
end

function DataPatcher.warnContext(self: DataPatcher, currentContent: any, _currentFile: any, error: string, fmt: any?)
	local args: any = { n = if fmt == nil then 0 else fmt.n or #fmt }
	for i = 1, args.n do
		args[i] = text((fmt :: any)[i])
	end
	local formatted = Strings.format(error, args)

	local applying = self.currentlyApplyingContent
	if self.currentlyApplyingPatch ~= nil then
		self.currentlyApplyingPatch.warnings:add(formatted)
	elseif applying ~= nil and (applying.content == nil or applying.content.minfo.asset == nil) then
		applying.warnings:add(formatted)
	elseif currentContent ~= nil and currentContent.minfo.asset ~= nil then
		currentContent.minfo.asset.warnings:add(formatted)
	end

	Log.warn("[ContentPatcher] " .. formatted)
end

function DataPatcher.after(self: DataPatcher, run: () -> ())
	self.afterCallbacks:add(run)
end

return DataPatcher
