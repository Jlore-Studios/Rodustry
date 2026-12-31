--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/JsonIO.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: read(T, String) is readBase, class tags are added on first use, and write takes what was written before.

-- The game's JSON: Arc's Json, writing content by its name and reading it back.
--
-- The translation:
-- - read(Class, String) is read(type, string), and read(T base, String), which reads onto base, is readBase. A type is
--   what Json takes: a class table or a java/Class.
-- - write(object, class?) and writeBytes(value, elementType, output, class?) take an array's class, which Luau can't
--   tell.
-- - JsonIO.json's class is Java's anonymous subclass of Json, with writeValue and convertToString overridden
--   as Java does, and what the lines below say.
-- - A number read with no type to say what it is, as a StringMap's is, is a boxed Float (java/JavaNumber), as Java's is.
-- - Java's static block adds a tag for each of Maps.allFilterTypes, and MapObjectives' adds its own. Those modules can't
--   be used while this one loads, so the tags are added when a tag or a class name is first looked for.
-- - A MapObjectives reads and writes through its fields: all, and each objective's parents, editorX, editorY and
--   validate().
-- - readSliced isn't upstream's: read, for what comes while a world is played, as its rules do.
local Attribute = require("../world/meta/Attribute")
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Integer = require("../java/Integer")
local ItemStack = require("../type/ItemStack")
local JavaNumber = require("../java/JavaNumber")
local Json = require("../arc/util/serialization/Json")
local JsonReader = require("../arc/util/serialization/JsonReader")
local MapObjectives = require("../game/MapObjectives")
local MappableContent = require("../ctype/MappableContent")
local MusicContainer = require("../audio/MusicContainer")
local Point2 = require("../arc/math/geom/Point2")
local Strings = require("../arc/util/Strings")
local Team = require("../game/Team")
local Threads = require("../arc/util/Threads")
local UBJsonReader = require("../arc/util/serialization/UBJsonReader")
local UBJsonWriter = require("../arc/util/serialization/UBJsonWriter")
local Vars = require("../Vars")

local JsonIO = {}

-- Whether x's class is, or extends, this one.
local function instanceOf(x: any, class: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local meta = getmetatable(x)
	while type(meta) == "table" do
		if meta == class then
			return true
		end
		meta = getmetatable(meta)
	end
	return false
end

-- Java's anonymous new Json(){ ... }.
local GameJson = setmetatable({}, Json) :: any
GameJson.__index = GameJson

local filtersTagged = false
local objectiveTags = 0

local function addTags(self: any)
	-- MapObjectives keeps the tags Java's registers here, in order.
	local classTags = MapObjectives.classTags
	while objectiveTags < classTags.size do
		local tag = classTags:get(objectiveTags)
		objectiveTags += 1
		self:addClassTag(tag[1], Class.forName("mindustry.game.MapObjectives$" .. tag[2].simpleName))
	end
	if filtersTagged then
		return
	end
	filtersTagged = true
	local Maps = (require :: any)("../maps/Maps")
	-- use short names for all filter types
	for _, filter in Maps.allFilterTypes do
		local i = filter()
		local class = Class.of(i) :: any
		self:addClassTag(Strings.camelize((string.gsub(class:getSimpleName(), "Filter", ""))), class)
	end
end

-- A Float, a Long or a Double that says it is one: with no known type that is a number's, Java writes its class too.
local function writeBoxed(self: any, value: any, ...: any)
	local class: any = Class.forName("java.lang." .. tostring(JavaNumber.kind(value)))
	local number = JavaNumber.toDouble(value)
	local known = ...
	if select("#", ...) == 0 or (Class.isInstanceOfClass(known) and known:primitiveName() ~= nil) then
		Json.writeValue(self, number, class)
		return
	end
	self:writeObjectStart(class, nil)
	self:writeValueNamed("value", number, class)
	self:writeObjectEnd()
end

-- What JsonIO.write was given of the values that were written before, while it runs.
local given: { [any]: string }? = nil

function GameJson.writeValue(self: any, value: any, ...: any)
	if given ~= nil and type(value) == "table" and given[value] ~= nil then
		self:getWriter():raw(given[value])
	elseif instanceOf(value, MappableContent) then
		self:getWriter():value(value.name)
	elseif type(value) == "table" and JavaNumber.instanceOf(value) then
		writeBoxed(self, value, ...)
	else
		addTags(self)
		Json.writeValue(self, value, ...)
	end
end

-- A number whose type nothing says is a Float, which writing it again has to know.
function GameJson.readValueKeyed(self: any, type: any, elementType: any, jsonData: any, keyType: any): any
	if type == nil and jsonData ~= nil and jsonData:isNumber() then
		return JavaNumber.float(jsonData:asFloat())
	end
	return Json.readValueKeyed(self, type, elementType, jsonData, keyType)
end

-- Java makes its content once. Here Vars.init() starts a game over with new content, and the default values that writeFields
-- compares with must not be the last game's.
function GameJson.writeFields(self: any, object: any)
	if self.contentOfDefaults ~= Vars.content then
		self.contentOfDefaults = Vars.content
		table.clear(self.classToDefaultValues)
	end
	Json.writeFields(self, object)
end

function GameJson.convertToString(self: any, object: any): string
	if instanceOf(object, MappableContent) then
		return object.name
	end
	return Json.convertToString(self, object)
end

function GameJson.getClass(self: any, tag: string): any
	addTags(self)
	return Json.getClass(self, tag)
end

function GameJson.getTag(self: any, class: any): string?
	addTags(self)
	return Json.getTag(self, class)
end

function GameJson.resolveClass(self: any, className: string): any
	addTags(self)
	return Json.resolveClass(self, className)
end

local json: any = setmetatable(Json.new() :: any, GameJson)
JsonIO.json = json

function JsonIO.writeBytes(value: any, elementType: any, output: any, class: any?)
	json:setWriter(UBJsonWriter.new(output))
	json:writeValue(value, if value == nil then nil else class or Class.of(value), elementType)
end

function JsonIO.readBytes(type: any, elementType: any, input: any): any
	return json:readValueElement(type, elementType, UBJsonReader.new():parseWihoutClosing(input))
end

-- An array's class is given (java/Class): Luau can't tell a String[] from an Object[].
-- before: not upstream's. The JSON of objects in it that whoever calls this knows, each as write(object) gives it.
function JsonIO.write(object: any, class: any?, before: { [any]: string }?): string
	if before == nil then
		return json:toJson(object, class or Class.of(object))
	end
	given = before
	local ok, text = pcall(json.toJson, json, object, class or Class.of(object))
	given = nil
	if not ok then
		error(text, 0)
	end
	return text
end

-- Copies onto dest, or into a new object by writing and reading it.
function JsonIO.copy(object: any, dest: any?): any
	if dest ~= nil then
		json:copyFields(object, dest)
		return dest
	end
	return JsonIO.read(Class.of(object), JsonIO.write(object))
end

-- Java's use of a null, which throws.
local function notNull(x: any): any
	if x == nil then
		error("NullPointerException", 0)
	end
	return x
end

local function withoutOldPackage(string_: string): string
	return (string.gsub(string_, "io%.anuke%.", ""))
end

function JsonIO.read(type: any, string_: string): any
	return json:fromJson(type, withoutOldPackage(string_))
end

-- Not upstream's: read, where a host whose frames are too long can go on in the next one between its parts (Threads.slice).
function JsonIO.readSliced(type: any, string_: string): any
	local text = withoutOldPackage(string_)
	Threads.slice()
	local value = JsonReader.new():parse(text)
	Threads.slice()
	local object = json:readValueKeyed(type, nil, value, nil)
	Threads.slice()
	return object
end

function JsonIO.readBase(base: any, string_: string): any
	json:readFields(base, JsonReader.new():parse(withoutOldPackage(string_)))
	return base
end

function JsonIO.print(in_: string): string
	return json:prettyPrint(in_)
end

function JsonIO.classTag(tag: string, type: any)
	json:addClassTag(tag, type)
end

-- The static block --------------------------------------------------------------------------------------------------

-- By its Java name: finding a class table's class loads every ported module, and this one is still loading.
local function class(name: string): any
	return Class.forName(name)
end

local RULES = class("mindustry.game.Rules")
json:setElementType(RULES, "spawns", class("mindustry.game.SpawnGroup"))
json:setElementType(RULES, "loadout", class("mindustry.type.ItemStack"))

local function writeName(self: any, object: any, _knownType: any)
	self:writeValue(object.name)
end

-- A content type's serializer: its name, read with what no name (none) and an unknown one (unknown) give.
local function contentSerializer(contentType: any, none: (() -> any)?, unknown: (() -> any)?): any
	return {
		write = writeName,
		read = function(_json: any, jsonData: any, _type: any): any
			local name = jsonData:asString()
			if name == nil and none ~= nil then
				return none()
			end
			local found = Vars.content:getByName(contentType, name)
			if found == nil and unknown ~= nil then
				return unknown()
			end
			return found
		end,
	}
end

json:setSerializer(class("mindustry.audio.MusicContainer"), {
	write = writeName,
	read = function(_json: any, jsonData: any, _type: any): any
		return MusicContainer.new(if jsonData:isString() then jsonData:asString() else "")
	end,
})

json:setSerializer(class("arc.graphics.Color"), {
	write = function(self: any, object: any, _knownType: any)
		self:writeValue(object:toString())
	end,
	read = function(self: any, jsonData: any, _type: any): any
		if jsonData:isString() then
			return Color.valueOf(jsonData:asString())
		end
		local out = Color.new()
		self:readFields(out, jsonData)
		return out
	end,
})

json:setSerializer(class("mindustry.type.Sector"), {
	write = function(self: any, object: any, _knownType: any)
		self:writeValue(object.planet.name .. "-" .. object.id)
	end,
	read = function(_json: any, jsonData: any, _type: any): any
		local name = notNull(jsonData:asString())
		local planet, id = string.match(name, "^(.*)%-([^%-]*)$")
		if planet == nil then
			local length = #name
			error(`StringIndexOutOfBoundsException: begin 0, end -1, length {length}`, 0)
		end
		return notNull(Vars.content:getByName(ContentType.planet, planet)).sectors:get(Integer.parseInt(id :: string))
	end,
})

json:setSerializer(class("mindustry.type.SectorPreset"), contentSerializer(ContentType.sector))

local function defaultOf(module: string, name: string): () -> any
	return function(): any
		return (require :: any)(module)[name]
	end
end

local water = defaultOf("../content/Liquids", "water")
json:setSerializer(class("mindustry.type.Liquid"), contentSerializer(ContentType.liquid, water, water))

json:setSerializer(class("mindustry.world.meta.Attribute"), {
	write = writeName,
	read = function(_json: any, jsonData: any, _type: any): any
		return Attribute.get(jsonData:asString())
	end,
})

local copper = defaultOf("../content/Items", "copper")
local ITEM = class("mindustry.type.Item")
json:setSerializer(ITEM, contentSerializer(ContentType.item, copper, copper))

json:setSerializer(class("mindustry.game.Team"), {
	write = function(self: any, object: any, _knownType: any)
		self:writeValue(object.id)
	end,
	read = function(_json: any, jsonData: any, _type: any): any
		return Team.get(jsonData:asInt())
	end,
})

json:setSerializer(class("mindustry.world.Block"), {
	write = writeName,
	read = function(_json: any, jsonData: any, _type: any): any
		local SaveFileReader = (require :: any)("./SaveFileReader")
		local block = Vars.content:getByName(ContentType.block, jsonData:asString())
		if block == nil then
			block = Vars.content:getByName(ContentType.block, SaveFileReader.fallback:get(jsonData:asString(), ""))
		end
		return if block == nil then (require :: any)("../content/Blocks").air else block
	end,
})

json:setSerializer(
	class("mindustry.type.Planet"),
	contentSerializer(ContentType.planet, function(): any
		return nil
	end, defaultOf("../content/Planets", "serpulo"))
)

json:setSerializer(class("mindustry.type.Weather"), contentSerializer(ContentType.weather))

local dagger = defaultOf("../content/UnitTypes", "dagger")
json:setSerializer(class("mindustry.type.UnitType"), contentSerializer(ContentType.unit, dagger, dagger))

json:setSerializer(class("mindustry.type.ItemStack"), {
	write = function(self: any, object: any, _knownType: any)
		self:writeObjectStart()
		self:writeValueNamed("item", object.item)
		self:writeValueNamed("amount", object.amount)
		self:writeObjectEnd()
	end,
	read = function(self: any, jsonData: any, _type: any): any
		return ItemStack.new(
			self:getSerializer(ITEM).read(self, notNull(jsonData:get("item")), ITEM),
			jsonData:getInt("amount")
		)
	end,
})

json:setSerializer(class("mindustry.ctype.UnlockableContent"), {
	write = function(self: any, object: any, _knownType: any)
		self:writeValue(if object == nil then nil else object.name)
	end,
	read = function(_json: any, jsonData: any, _type: any): any
		if jsonData:isNull() then
			return nil
		end
		local map = Vars.content:byName(jsonData:asString())
		return if instanceOf(map, (require :: any)("../ctype/UnlockableContent")) then map else nil
	end,
})

local MAP_OBJECTIVE = class("mindustry.game.MapObjectives$MapObjective")
json:setSerializer(class("mindustry.game.MapObjectives"), {
	write = function(self: any, exec: any, _knownType: any)
		self:writeArrayStart()
		for _, obj in exec.all do
			self:writeObjectStart(Class.of(obj), nil)
			self:writeFields(obj)

			self:writeArrayStart("parents")
			for _, parent in obj.parents do
				self:writeValue(exec.all:indexOf(parent))
			end

			self:writeArrayEnd()

			self:writeValueNamed("editorPos", Point2.pack(obj.editorX, obj.editorY))
			self:writeObjectEnd()
		end

		self:writeArrayEnd()
	end,
	read = function(self: any, data: any, _type: any): any
		local exec = MapObjectives.new()
		-- First iteration to instantiate the objectives.
		local value = data:child()
		while value ~= nil do
			-- The old objectives had lowercase class tags, now they're uppercase, and either way they can't be
			-- deserialized without errors.
			if value:has("class") and string.find(value:getString("class"), "^%l") ~= nil then
				return MapObjectives.new()
			end

			local obj = self:readValue(MAP_OBJECTIVE, value)

			if value:has("editorPos") then
				local pos = value:getInt("editorPos")
				obj.editorX = Point2.x(pos)
				obj.editorY = Point2.y(pos)
			end

			exec.all:add(obj)
			obj:validate()
			value = value:next()
		end

		-- Second iteration to map the parents.
		local i = 0
		value = data:child()
		while value ~= nil do
			local parent = notNull(value:get("parents")):child()
			while parent ~= nil do
				local val = parent:asInt()
				if val >= 0 and val < exec.all.size then
					exec.all:get(i).parents:add(exec.all:get(val))
				end
				parent = parent:next()
			end
			value = value:next()
			i += 1
		end

		return exec
	end,
})

return JsonIO
