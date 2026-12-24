--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/mod/ContentParser.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Java's reflection is java/Class.
--
-- Reads content from a pack's JSON: each file makes, or edits, one piece of content, and each value is read as the class
-- its field has.
--
-- The translation:
-- - Classes are java/Class's, and reach their modules on first use, so a pack that names a class another lane hasn't
--   ported errors "not yet ported". That error always passes through: it is never taken for a mistake in the pack, as
--   upstream takes what it catches (caught, below).
-- - A pack's mod is any table with a name, and an erroredContent if markError may be called: upstream's LoadedMod. Files
--   are arc/files/Fi's.
-- - onNewInstance, warnContext and the rest may be set on an instance, as upstream's anonymous subclasses override them.
-- - checkNullFields: Java's null and a field the port's class doesn't set yet are both nil here. A nil is Java's null if
--   upstream's constructor leaves the field null (java/ClassData's nulls), or if the JSON gave null for it.
-- - LoadedMod's class loader (mods.mainLoader()) has nothing to load.
local Attribute = require("../world/meta/Attribute")
local Attributes = require("../world/blocks/Attributes")
local Class = require("../java/Class")
local ClassMap = require("./ClassMap")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Icon = require("../gen/Icon")
local Json = require("../arc/util/serialization/Json")
local JsonValue = require("../arc/util/serialization/JsonValue")
local Jval = require("../arc/util/serialization/Jval")
local Log = require("../arc/util/Log")
local Mat3D = require("../arc/math/geom/Mat3D")
local Music = require("../arc/audio/Music")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local RandomSound = require("../arc/audio/RandomSound")
local Rect = require("../arc/math/geom/Rect")
local SaveFileReader = require("../io/SaveFileReader")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local SerializationException = require("../arc/util/serialization/SerializationException")
local Sound = require("../arc/audio/Sound")
local Sounds = require("../gen/Sounds")
local Strings = require("../arc/util/Strings")
local Team = require("../game/Team")
local Throwable = require("../java/Throwable")
local Vars = require("../Vars")
local Vec3 = require("../arc/math/geom/Vec3")

local ContentParser = {}
ContentParser.__index = ContentParser

export type ContentParser = any
type Json = any
type JsonData = any

local ignoreUnknownFields = true
local typesToSearch = { ContentType.block, ContentType.item, ContentType.unit, ContentType.liquid, ContentType.planet }

-- The class of a short name in upstream's mindustry package: class("type.Item").
local function class(name: string): any
	return Class.forName("mindustry." .. name)
end

-- The ported module of one, on first use.
local function port(name: string): any
	return class(name):module()
end

local CONTENT, UNLOCKABLE = class("ctype.Content"), class("ctype.UnlockableContent")
local SEQ, OBJECT_SET = Class.forName("arc.struct.Seq"), Class.forName("arc.struct.ObjectSet")
local OBJECT_MAP = Class.forName("arc.struct.ObjectMap")
local OBJECT_INT_MAP = Class.forName("arc.struct.ObjectIntMap")
local OBJECT_FLOAT_MAP = Class.forName("arc.struct.ObjectFloatMap")
local OBJECT = Class.forName("java.lang.Object")
local INT, INTEGER = Class.forName("int"), Class.forName("java.lang.Integer")
local BLOCK, ITEM_STACK, LIQUID_STACK = class("world.Block"), class("type.ItemStack"), class("type.LiquidStack")
local CONSUME, CONSUME_ITEMS = class("world.consumers.Consume"), class("world.consumers.ConsumeItems")
local CONSUME_LIQUID, CONSUME_LIQUIDS = class("world.consumers.ConsumeLiquid"), class("world.consumers.ConsumeLiquids")
local PART_PROGRESS = class("entities.part.DrawPart$PartProgress")
local PAYLOAD_STACK, RECT = class("type.PayloadStack"), Class.forName("arc.math.geom.Rect")
local ITEM_STACKS, LIQUID_STACKS = ITEM_STACK:arrayType(), LIQUID_STACK:arrayType()

local REGION = Class.forName("arc.graphics.g2d.TextureRegion")
local SOUND, MUSIC = Class.forName("arc.audio.Sound"), Class.forName("arc.audio.Music")

-- The classes whose null fields are no mistake, by Class.
ContentParser.implicitNullable = table.freeze({
	[REGION] = true,
	[REGION:arrayType()] = true,
	[REGION:arrayType():arrayType()] = true,
	[REGION:arrayType():arrayType():arrayType()] = true,
}) :: { [any]: boolean }

local function raise(className: string, message: string): never
	return error(Throwable.new(className, message), 0)
end

local function illegalArgument(message: string): never
	return raise("java.lang.IllegalArgumentException", message)
end

local function runtime(message: string): never
	return raise("java.lang.RuntimeException", message)
end

-- What Java's catch holds, but for "not yet ported", which is raised again.
local function caught(thrown: any): any
	local e = Throwable.of(thrown)
	if string.find(e:printStackTrace(), "[Nn]ot yet ported") then
		error(thrown, 0)
	end
	return e
end
ContentParser.caught = caught

-- throw new RuntimeException(e).
local function wrap(e: any): never
	return error(Throwable.new("java.lang.RuntimeException", e:toString(), e), 0)
end

-- What Java's split("/") gives: no empty strings at the end.
local function split(text: string): { string }
	local parts = string.split(text, "/")
	while parts[#parts] == "" do
		parts[#parts] = nil
	end
	return parts
end

-- parts[i], from 0.
local function part(parts: { string }, i: number): string
	return parts[i + 1]
		or raise("java.lang.ArrayIndexOutOfBoundsException", `Index {i} out of bounds for length {#parts}`)
end

local function each(value: JsonData): () -> JsonData
	local child = value:child()
	return function()
		local current = child
		if current ~= nil then
			child = current:next()
		end
		return current
	end
end

-- Class parsers --------------------------------------------------------------------------------------------------------

type FieldParser = (self: ContentParser, type: any, data: JsonData) -> any

local FIELD_PARSERS: { { any } } = {}

local function put(type: any, parse: FieldParser)
	table.insert(FIELD_PARSERS, { type, parse })
end

-- The shape most classes share: "type" names the class to make, def without one, and the fields are read into it.
local function typed(def: any?): FieldParser
	return function(self: ContentParser, _type: any, data: JsonData): any
		local bc = self:resolve(data:getString("type", ""), def)
		data:remove("type")
		local result = self:make(bc)
		self:readFields(result, data)
		return result
	end
end

local function statics(holder: any): FieldParser
	return function(self: ContentParser, _type: any, data: JsonData): any
		return self:field(holder, data)
	end
end

put(class("entities.Effect"), function(self, type, data)
	if data:isString() then
		return self:field(class("content.Fx"), data)
	end
	if data:isArray() then
		return port("entities.effect.MultiEffect").new(self.parser:readValue(type:arrayType(), data))
	end
	return typed(class("entities.effect.ParticleEffect"))(self, type, data)
end)
put(class("entities.Units$Sortf"), statics(class("entities.UnitSorts")))
put(Class.forName("arc.math.Interp"), statics(Class.forName("arc.math.Interp")))
put(Class.forName("arc.graphics.Blending"), statics(Class.forName("arc.graphics.Blending")))
put(class("graphics.CacheLayer"), statics(class("graphics.CacheLayer")))
put(class("world.meta.Attribute"), function(_self, _type, data)
	local attr = data:asString()
	if Attribute.exists(attr) then
		return Attribute.get(attr)
	end
	return Attribute.add(attr)
end)
put(class("world.blocks.Attributes"), function(_self, _type, data)
	if not data:isObject() then
		illegalArgument("Attribute definitions must be objects, e.g. {heat: 10}")
	end
	local attr = Attributes.new()
	for child in each(data) do
		local name = child:name()
		local value = if Attribute.exists(name) then Attribute.get(name) else Attribute.add(name)
		attr:set(value, child:asFloat())
	end
	return attr
end)
put(class("world.meta.BuildVisibility"), statics(class("world.meta.BuildVisibility")))
put(class("game.Schematic"), function(self, _type, data)
	local result = self:fieldOpt(class("content.Loadouts"), data)
	if result ~= nil then
		return result
	end
	local str = data:asString()
	local Schematics = (require :: any)("../game/Schematics")
	if string.sub(str, 1, #Vars.schematicBaseStart) == Vars.schematicBaseStart then
		return Schematics.readBase64(str)
	end
	return Schematics.read(Vars.tree:get(`schematics/{str}.{Vars.schematicExtension}`))
end)
put(REGION, function(self, _type, data)
	if Core.atlas == nil then
		return nil
	end
	local str = data:asString()
	if string.sub(str, 1, 5) == "icon-" then
		local icon = Icon.icons:get(string.sub(str, 6))
		if icon ~= nil then
			icon:getRegion().scale = Num.f32(1 / Scl.scl(1))
			return icon:getRegion()
		end
	end
	local result = Core.atlas:find(str)
	if not result:found() then
		self:warn(`Sprite not found: '{str}'`)
	end
	return result
end)
put(Class.forName("arc.graphics.Color"), function(self, _type, data)
	if data:isNumber() then
		local len = #data:asString()
		if len ~= 6 and len ~= 8 then
			self:warn(
				"@Colors should strings, not numbers. Make sure you have quotes around the value, or they will not be parsed correctly: '@'",
				{ self:contentPrefix(), data }
			)
		end
	end
	local hex = data:asString()
	if hex == nil then
		raise("java.lang.NullPointerException", 'Cannot invoke "String.charAt(int)" because "hex" is null')
	end
	return Color.valueOf(hex)
end)
put(class("type.StatusEffect"), function(self, _type, data)
	if data:isString() then
		return self:locate(ContentType.status, data:asString())
			or illegalArgument(`Unknown status effect: '{data:asString()}'`)
	end
	-- Java's precedence: without a mod, the name is null's text and the pack's name is dropped.
	local name = (if self.currentMod == nil then "null" else self.currentMod.name .. "-") .. data:getString("name")
	local effect = port("type.StatusEffect").new(name)
	effect.minfo.mod = self.currentMod
	self:readFields(effect, data)
	return effect
end)
put(class("ai.UnitCommand"), function(_self, _type, data)
	if not data:isString() then
		illegalArgument("Unit commands must be strings.")
	end
	return Vars.content:unitCommand(data:asString()) or illegalArgument(`Unknown unit command name: {data:asString()}`)
end)
put(class("ai.UnitStance"), function(_self, _type, data)
	if not data:isString() then
		illegalArgument("Unit stances must be strings.")
	end
	return Vars.content:unitStance(data:asString()) or illegalArgument(`Unknown unit stance name: {data:asString()}`)
end)
put(class("entities.bullet.BulletType"), function(self, type, data)
	if data:isString() then
		return self:field(class("content.Bullets"), data)
	elseif data:isArray() then
		return port("entities.bullet.MultiBulletType").new(self.parser:readValue(type:arrayType(), data))
	end
	local alternate = self:resolve(Strings.capitalize(data:getString("type", "basic")) .. "BulletType", OBJECT, false)
	local bc = if alternate == OBJECT
		then self:resolve(data:getString("type", ""), class("entities.bullet.BasicBulletType"))
		else alternate
	data:remove("type")
	local result = self:make(bc)
	result.minfo.mod = self.currentMod
	self:readFields(result, data)
	return result
end)
put(class("entities.bullet.MassDriverBolt"), function(self, type, data)
	local result = self:make(type)
	self:readFields(result, data)
	return result
end)
put(class("world.draw.DrawBlock"), function(self, type, data)
	if data:isString() then
		-- try to instantiate
		return self:make(self:resolve(data:asString()))
	end
	-- array is shorthand for DrawMulti
	if data:isArray() then
		return port("world.draw.DrawMulti").new(self.parser:readValue(type:arrayType(), data))
	end
	return typed(class("world.draw.DrawDefault"))(self, type, data)
end)
put(class("entities.pattern.ShootPattern"), typed(class("entities.pattern.ShootPattern")))
put(class("entities.part.DrawPart"), typed(class("entities.part.RegionPart")))
put(PART_PROGRESS, function(self, _type, data)
	-- simple case: it's a string or number constant
	if data:isString() then
		return self:field(PART_PROGRESS, data)
	end
	if data:isNumber() then
		return PART_PROGRESS:module().constant(data:asFloat())
	end

	if not data:has("type") then
		runtime("PartProgress object need a 'type' string field. Check the PartProgress class for a list of constants.")
	end

	local base = self:fieldNamed(PART_PROGRESS, data:getString("type"))
	local opval = data:get("operation") or data:get("op")

	-- no singular operation, check for multi-operation
	if opval == nil then
		local opsVal = data:get("operations") or data:get("ops")
		if opsVal ~= nil then
			if not opsVal:isArray() then
				runtime("Chained PartProgress operations must be an array.")
			end
			for val in each(opsVal) do
				local op = val:get("operation")
					or val:get("op")
					or raise(
						"java.lang.NullPointerException",
						'Cannot invoke "arc.util.serialization.JsonValue.asString()" because "op" is null'
					)
				base = self:parseProgressOp(base, op:asString(), val)
			end
		end
		return base
	end

	-- this is the name of the method to call
	return self:parseProgressOp(base, opval:asString(), data)
end)
put(class("maps.generators.PlanetGenerator"), function(self, _type, data)
	local result = port("maps.planet.AsteroidGenerator").new() -- only one type for now
	if data:isObject() then
		self:readFields(result, data)
	end
	return result
end)
put(Class.forName("arc.math.geom.Vec3"), function(_self, _type, data)
	if data:isArray() then
		return Vec3.new(data:asFloatArray() :: any)
	end
	return Vec3.new(data:getFloat("x", 0), data:getFloat("y", 0), data:getFloat("z", 0))
end)
-- Without a client upstream passes over the sound or the track that data names. If the host says which the map brings (bringsAudio), a
-- name that nobody has is told of here as on a client. Rodustry's own: src/api/Packs.
local function passedOver(self: any, what: string, statics_: any, data: JsonData)
	local brings: ((name: string) -> boolean)?, name = self.bringsAudio, data:asString()
	if brings == nil or name == nil or self:fieldOpt(statics_, data) ~= nil then
		return
	end
	for _, extension in { ".ogg", ".mp3", "" } do
		if brings(name .. extension) then
			return
		end
	end
	self:warn(`{what} not found: {name}`)
end
-- The field of Sounds or Musics that data names, or else the asset it does, or nil.
local function audioAsset(self: any, statics_: any, type: any, data: JsonData): any
	local field = self:fieldOpt(statics_, data)
	--try grabbing it from the asset manager directly (relevant for data patches)
	for _, extension in { ".ogg", ".mp3", "" } do
		if field ~= nil then
			break
		end
		field = Core.assets:getOrNull(data:asString() .. extension, type)
	end
	return field
end
put(SOUND, function(self, type, data)
	if data:isArray() then
		return RandomSound.new(self.parser:readValue(type:arrayType(), data))
	end

	if Vars.headless then
		passedOver(self, "Sound", class("gen.Sounds"), data)
		return Sounds.none --no reason to fetch on a server
	end

	local field = audioAsset(self, class("gen.Sounds"), Sound, data)
	if not self.allowAssetLoading and field == nil then
		self:warn(`Sound not found: {data:asString()}`)
		return Sounds.none
	end
	return if field ~= nil then field else Vars.tree:loadSound(data:asString())
end)
put(MUSIC, function(self, _type, data)
	if Vars.headless then
		passedOver(self, "Music", class("gen.Musics"), data)
		return Music.new() --no reason to fetch on a server
	end

	local field = audioAsset(self, class("gen.Musics"), Music, data)
	if not self.allowAssetLoading and field == nil then
		self:warn(`Music not found: {data:asString()}`)
		return Music.new()
	end
	return if field ~= nil then field else Vars.tree:loadMusic(data:asString())
end)
put(class("game.Objectives$Objective"), function(self, type, data)
	if data:isString() then
		local cont = self:locateAny(data:asString()) or illegalArgument(`Unknown objective content: {data:asString()}`)
		return port("game.Objectives$Research").new(cont)
	end
	return typed(class("game.Objectives$SectorComplete"))(self, type, data)
end)
put(class("entities.abilities.Ability"), typed(nil))
put(class("type.Weapon"), function(self, type, data)
	local weapon = typed(type)(self, type, data)
	if self.currentMod ~= nil then
		weapon.name = self.currentMod.name .. "-" .. weapon.name
	end
	return weapon
end)
put(CONSUME, typed(CONSUME))
put(class("world.consumers.ConsumeLiquidBase"), typed(class("world.consumers.ConsumeLiquidBase")))
put(class("game.Team"), function(_self, _type, data)
	if data:isString() then
		for _, team in Team.baseTeams do
			if team.name == data:asString() then
				return team
			end
		end
		return illegalArgument(`Unknown team: {data:asString()}`)
	elseif data:isNumber() then
		if data:asInt() >= #Team.all or data:asInt() < 0 then
			illegalArgument(`Unknown team: {data:asString()}`)
		end
		return Team.get(data:asInt())
	end
	return illegalArgument(`Unknown team: {data:asString()}. Team must either be a string or a number.`)
end)

-- The parser's Json -----------------------------------------------------------------------------------------------------

local function internalRead(self: ContentParser, type: any, elementType: any, jsonData: JsonData, keyType: any): any
	if type == nil then
		return Json.readValueKeyed(self.parser, type, elementType, jsonData, keyType)
	end
	local parse = self.classParsers:get(type)
	if jsonData == nil then
		-- Java's name for it: a class parser's parameter, or this method's.
		raise(
			"java.lang.NullPointerException",
			'Cannot invoke "arc.util.serialization.JsonValue.isString()" because '
				.. `"{if parse ~= nil then "data" else "jsonData"}" is null`
		)
	end
	if parse ~= nil then
		return parse(self, type, jsonData)
	end

	-- try to parse env bits
	if (type == INT or type == INTEGER) and jsonData:isArray() then
		local value = 0
		for str in each(jsonData) do
			if not str:isString() then
				error(
					SerializationException.new(`Integer bitfield values must all be strings. Found: {str:toString()}`),
					0
				)
			end
			local ok, bits = pcall(Class.getStatic, class("world.meta.Env"), str:asString())
			if not ok then
				wrap(caught(bits))
			end
			value = bit32.bor(value, bits)
		end
		return Num.int32(value)
	end

	local text: string? = if jsonData:isString() then jsonData:asString() else nil
	if text ~= nil and string.find(text, "/", 1, true) then
		local parts = split(text)
		if type == ITEM_STACK then
			-- "item/amount" syntax
			return self.parser:fromJson(type, `\{item: {part(parts, 0)}, amount: {part(parts, 1)}}`)
		elseif type == PAYLOAD_STACK then
			-- "payloaditem/amount" syntax
			local number = Strings.parseInt(part(parts, 1), 1)
			local cont = Vars.content:unit(parts[1]) or Vars.content:block(parts[1])
			return PAYLOAD_STACK:module().new(cont or port("content.Blocks").router, number)
		elseif type == LIQUID_STACK or type == CONSUME_LIQUID then
			-- "liquid/amount" syntax
			return self.parser:fromJson(type, `\{liquid: {part(parts, 0)}, amount: {part(parts, 1)}}`)
		end
	end

	-- try to parse Rect as array
	if type == RECT and jsonData:isArray() and jsonData.size == 4 then
		return Rect.new(
			jsonData:get(0):asFloat(),
			jsonData:get(1):asFloat(),
			jsonData:get(2):asFloat(),
			jsonData:get(3):asFloat()
		)
	end

	-- search across different content types to find one by name
	if type == UNLOCKABLE then
		for _, c in typesToSearch do
			local found = self:locate(c, jsonData:asString())
			if found ~= nil then
				return found
			end
		end
		illegalArgument(`"{jsonData:name() or "null"}": No content found with name '{jsonData:asString() or "null"}'.`)
	end

	if CONTENT:isAssignableFrom(type) then
		local ctype = self.contentTypes:get(type)
			or illegalArgument(`No content type for class: {type:getSimpleName()}`)
		local name = jsonData:asString() or "null"
		local prefix = if self.currentMod ~= nil then self.currentMod.name .. "-" else ""
		local one = Vars.content:getByName(ctype, prefix .. name) or Vars.content:getByName(ctype, jsonData:asString())
		if one ~= nil then
			return one
		end
		illegalArgument(
			(if jsonData:name() == nil then "" else `"{jsonData:name()}": `)
				.. `No {ctype.name} found with name '{name}'.\nMake sure '{name}' is spelled correctly, and that it `
				.. "really exists!\nThis may also occur because its file failed to parse."
		)
	end

	return Json.readValueKeyed(self.parser, type, elementType, jsonData, keyType)
end

local function newJson(self: ContentParser): Json
	local parser: any = Json.new()

	function parser.resolveClass(json: Json, className: string): any
		if self.allowClassResolution then
			return Json.resolveClass(json, className)
		end
		return error(
			SerializationException.new(
				`Resolving arbitrary classes ({className}) is not allowed. Use short names for classes only `
					.. "(without the package prefix)."
			),
			0
		)
	end

	function parser.newInstance(json: Json, type: any): any
		local o = Json.newInstance(json, type)
		self:onNewInstance(o, json:toClass(type))
		return o
	end

	function parser.readValueKeyed(json: Json, rawType: any, elementType: any, jsonData: JsonData, keyType: any): any
		local type = json:toClass(rawType)
		local t = internalRead(self, type, elementType, jsonData, keyType)
		if
			t ~= nil
			and typeof(t) ~= "number"
			and typeof(t) ~= "boolean"
			and (type == nil or not type:isPrimitive())
		then
			self:checkNullFields(t, jsonData)
			if jsonData:isObject() then
				self.listeners:each(function(hook: any)
					hook(type, jsonData, t)
				end)
			end
		end
		return t
	end

	return parser
end

-- Consumers ------------------------------------------------------------------------------------------------------------

-- The consumers named for their class alone: "itemCharged" is a ConsumeItemCharged.
local PLAIN_CONSUMERS = table.freeze({
	itemCharged = "ConsumeItemCharged",
	itemFlammable = "ConsumeItemFlammable",
	itemRadioactive = "ConsumeItemRadioactive",
	itemExplosive = "ConsumeItemExplosive",
	itemList = "ConsumeItemList",
	itemExplode = "ConsumeItemExplode",
	liquidFlammable = "ConsumeLiquidFlammable",
	liquid = "ConsumeLiquid",
	coolant = "ConsumeCoolant",
}) :: { [string]: string }

function ContentParser.readBlockConsumers(self: ContentParser, block: any, value: JsonData)
	local parser = self.parser
	local function items(child: JsonData): any
		return if child:isArray()
			then CONSUME_ITEMS:module().new(parser:readValue(ITEM_STACKS, child))
			else parser:readValue(CONSUME_ITEMS, child)
	end
	local function liquids(child: JsonData): any
		return if child:isArray()
			then CONSUME_LIQUIDS:module().new(parser:readValue(LIQUID_STACKS, child))
			else parser:readValue(CONSUME_LIQUIDS, child)
	end

	for child in each(value) do
		local name = child:name()
		if name == "remove" then
			local values = if child:isString() then { child:asString() } else child:asStringArray()
			for _, type in values do
				if type == "all" then
					block:removeConsumers(function(): boolean
						return true
					end)
				else
					local consumeType = self:resolve("Consume" .. Strings.capitalize(type), CONSUME)
					if consumeType ~= CONSUME then
						block:removeConsumers(function(b: any): boolean
							return consumeType:isAssignableFrom(Class.of(b))
						end)
					else
						self:warn(
							"Unknown consumer type '@' (Class: @) in consume: remove.",
							{ type, "Consume" .. Strings.capitalize(type) }
						)
					end
				end
			end
		elseif name == "item" then
			block:consumeItem(self:find(ContentType.item, child:asString()))
		elseif PLAIN_CONSUMERS[name] ~= nil then
			block:consume(parser:readValue(class("world.consumers." .. PLAIN_CONSUMERS[name]), child))
		elseif name == "items" then
			block:consume(
				if child:isString()
					then CONSUME_ITEMS:module().new({ parser:readValue(ITEM_STACK, child) })
					else items(child)
			)
		elseif name == "itemsBoost" then
			block:consume(items(child)):boost()
		elseif name == "liquids" then
			block:consume(liquids(child))
		elseif name == "liquidsBoost" then
			block:consume(liquids(child)):boost()
		elseif name == "power" then
			if child:isNumber() then
				block:consumePower(child:asFloat())
			else
				block:consume(parser:readValue(class("world.consumers.ConsumePower"), child))
			end
		elseif name == "powerBuffered" then
			block:consumePowerBuffered(child:asFloat())
		else
			illegalArgument(`Unknown consumption type: '{name}' for block '{block.name}'.`)
		end
	end
	value:remove("consumes")
end

-- Type parsers ---------------------------------------------------------------------------------------------------------

type TypeParser = (self: ContentParser, mod: string, name: string, value: JsonData) -> any

local parsers: { [any]: TypeParser } = {}

-- The shape of the types that edit what they find: the one with this name if patching may find it, else a new one.
local function editing(type: any, construct: TypeParser): TypeParser
	return function(self: ContentParser, mod: string, name: string, value: JsonData): any
		local item = if self.allowPatching then self:locate(type, name) else nil
		self:readBundle(type, name, value)
		if item == nil then
			item = construct(self, mod, name, value)
		end
		self.currentContent = item
		self:read(function()
			self:readFields(item, value)
		end)
		return item
	end
end

parsers[ContentType.block] = function(self, mod, name, value)
	self:readBundle(ContentType.block, name, value)

	local block: any
	if self.allowPatching and self:locate(ContentType.block, name) ~= nil then
		if value:has("type") then
			self:warn(
				`Warning: '{self.currentMod.name}-{name}' re-declares a type. This will be interpreted as a new block. `
					.. "If you wish to override a vanilla block, omit the 'type' section, as vanilla block `type`s "
					.. "cannot be changed."
			)
			block = self:make(self:resolve(value:getString("type", ""), BLOCK), `{mod}-{name}`)
		else
			block = self:locate(ContentType.block, name)
		end
	else
		local def = if self.allowPatching then BLOCK else nil
		block = self:make(self:resolve(value:getString("type", "Block"), def), `{mod}-{name}`)
	end

	self.currentContent = block

	self:read(function()
		if value:has("consumes") and value:get("consumes"):isObject() then
			self:readBlockConsumers(block, value:get("consumes"))
			value:remove("consumes")
		end

		self:readFields(block, value, true)

		if block.size > Vars.maxBlockSize then
			illegalArgument(`Blocks cannot be larger than {Vars.maxBlockSize}`)
		end

		-- make block visible by default if there are requirements and no visibility set
		local BuildVisibility = port("world.meta.BuildVisibility")
		if value:has("requirements") and block.buildVisibility == BuildVisibility.hidden then
			block.buildVisibility = BuildVisibility.shown
		end
	end)

	return block
end

parsers[ContentType.unit] = function(self, mod, name, value)
	self:readBundle(ContentType.unit, name, value)

	local unit: any
	if not self.allowPatching or self:locate(ContentType.unit, name) == nil then
		unit = self:make(self:resolve(value:getString("template", ""), class("type.UnitType")), `{mod}-{name}`)

		if value:has("template") then
			value:remove("template")
		end

		local typeVal = value:get("type")
		if typeVal ~= nil and not typeVal:isString() then
			runtime(`Unit '{name}' has an incorrect type. Types must be strings.`)
		end
		-- A template can set a constructor of its own, as MissileUnitType does.
		if unit.constructor == nil or typeVal ~= nil then
			unit.constructor = self:unitType(typeVal)
		end
	else
		unit = self:locate(ContentType.unit, name)
	end

	self.currentContent = unit
	self:read(function()
		unit:beforeParse()
		-- add reconstructor type
		if value:has("requirements") then
			local rec = value:remove("requirements")
			local req = self.parser:readValue(class("mod.ContentParser$UnitReq"), rec)

			local kind = if req.block ~= nil then Class.of(req.block) else nil
			if kind ~= nil and class("world.blocks.units.Reconstructor"):isAssignableFrom(kind) then
				if req.previous ~= nil then
					req.block.upgrades:add({ req.previous, unit })
				end
			elseif kind ~= nil and class("world.blocks.units.UnitFactory"):isAssignableFrom(kind) then
				req.block.plans:add(
					port("world.blocks.units.UnitFactory$UnitPlan").new(unit, req.time, req.requirements)
				)
			else
				illegalArgument("Missing a valid 'block' in 'requirements'")
			end
		end

		if value:has("controller") or value:has("aiController") then
			unit.aiController =
				self:resolveController(value:getString("controller", value:getString("aiController", "")))
			value:remove("controller")
		end

		if value:has("defaultController") then
			local sup = self:resolveController(value:getString("defaultController"))
			unit.controller = function(_u: any): any
				return sup()
			end
			value:remove("defaultController")
		end

		-- read extra default waves
		if value:has("waves") then
			local waves = value:remove("waves")
			local groups = self.parser:readValue(class("game.SpawnGroup"):arrayType(), waves)
			for _, group in groups do
				group.type = unit
			end
			Vars.waves:get():addAll(groups)
		end

		self:readFields(unit, value, true)
	end)

	return unit
end

parsers[ContentType.weather] = editing(ContentType.weather, function(self, mod, name, value)
	local item = self:make(self:resolve(self:getType(value), class("type.weather.ParticleWeather")), `{mod}-{name}`)
	value:remove("type")
	return item
end)

parsers[ContentType.item] = editing(ContentType.item, function(_self, mod, name)
	return port("type.Item").new(`{mod}-{name}`)
end)

parsers[ContentType.liquid] = editing(ContentType.liquid, function(self, mod, name, value)
	local liquid = self:make(self:resolve(value:getString("type", nil), class("type.Liquid")), `{mod}-{name}`)
	value:remove("type")
	return liquid
end)

local readStatus = editing(ContentType.status, function(_self, mod, name)
	return port("type.StatusEffect").new(`{mod}-{name}`)
end)
parsers[ContentType.status] = function(self, mod, name, value)
	local status = readStatus(self, mod, name, value)

	status:init(function()
		local oldOpposite = status.opposites:copy()
		status.opposites:clear()
		status:opposite(oldOpposite:toSeq():toArray())

		local oldAffinities = status.affinities:copy()
		status.affinities:clear()
		for _, affinity in oldAffinities do
			status:affinity(affinity, function(unit: any, _result: any, _time: number)
				unit:damagePierce(status.transitionDamage)
			end)
		end
	end)

	return status
end

-- The rules setter a pack's "rules" makes, for a sector or a planet.
local function ruleReader(value: JsonData): (any) -> ()
	local r = value:remove("rules")
	if not r:isObject() then
		runtime("Rules must be an object!")
	end
	return function(rules: any)
		-- Use standard JSON, this is not content-parser relevant
		local ok, thrown = pcall(function()
			port("io.JsonIO").json:readFields(rules, r)
		end)
		if not ok then
			-- Try not to crash here, as that would be catastrophic and confusing
			Log.errThrowable(caught(thrown))
		end
	end
end

parsers[ContentType.sector] = function(self, mod, name, value)
	self:readBundle(ContentType.sector, name, value)
	if value:isString() then
		return self:locate(ContentType.sector, name)
	end

	local preset: any = if self.allowPatching then self:locate(ContentType.sector, name) else nil
	if preset == nil then
		if not value:has("sector") or not value:get("sector"):isNumber() then
			runtime("SectorPresets must have a sector number.")
		end
		preset = port("type.SectorPreset").newModded(`{mod}-{name}`, nil, self.currentMod)
	end
	self.currentContent = preset
	self:read(function()
		local planet = if preset.planet == nil then port("content.Planets").serpulo else preset.planet
		if value:has("planet") then
			planet = self:locate(ContentType.planet, value:getString("planet", "serpulo"))
				or runtime(`Planet '{value:getString("planet")}' not found.`)
		end

		if value:has("sector") then
			-- clear old value
			local prev = preset.sector
			if prev ~= nil and prev.preset == preset then
				prev.preset = nil
			end
			local sector = Num.imod(value:getInt("sector", 0), planet.sectors.size)
			if not self.allowPatching and sector > 0 and planet.sectors:get(sector).preset ~= nil then
				runtime("Overwriting existing sectors is not allowed.")
			end
			preset:initialize(planet, sector, true)
		end

		value:remove("sector")
		value:remove("planet")

		if value:has("rules") then
			preset.rules = ruleReader(value)
		end

		self:readFields(preset, value)
	end)
	return preset
end

parsers[ContentType.planet] = function(self, mod, name, value)
	self:readBundle(ContentType.planet, name, value)
	if value:isString() then
		return self:locate(ContentType.planet, name)
	end

	local parent = self:locate(ContentType.planet, value:getString("parent", ""))
	-- TODO: even if allowPatching is off, this modifies the parent.
	local planet =
		port("type.Planet").new(`{mod}-{name}`, parent, value:getFloat("radius", 1), value:getInt("sectorSize", 0))

	value:remove("sectorSize")

	-- A loader for a mesh: an error is logged, and fallback's is used.
	local function loader(key: string, fallback: () -> any): () -> any
		local mesh = value:get(key)
		if not mesh:isObject() and not mesh:isArray() then
			runtime("Meshes must be objects.")
		end
		value:remove(key)
		return function(): any
			local ok, result = pcall(self.parseMesh, self, planet, mesh)
			if ok then
				return result
			end
			Log.errThrowable(caught(result))
			return fallback()
		end
	end

	if value:has("mesh") then
		planet.meshLoader = loader("mesh", function(): any
			return port("graphics.g3d.ShaderSphereMesh").new(planet, port("graphics.Shaders").unlit, 2)
		end)
	end

	if value:has("cloudMesh") then
		planet.cloudMeshLoader = loader("cloudMesh", function(): any
			return nil
		end)
	end

	if value:has("rules") then
		planet.ruleSetter = ruleReader(value)
	end

	-- always one sector right now...
	planet.sectors:add(port("type.Sector").new(planet, port("graphics.g3d.PlanetGrid$Ptile").empty))

	self.currentContent = planet
	self:read(function()
		self:readFields(planet, value)
	end)
	return planet
end

parsers[ContentType.team] = function(self, mod, name, value)
	if not value:has("team") then
		runtime("Team field missing.")
	end
	local team = self.classParsers:get(class("game.Team"))(self, class("game.Team"), value:get("team"))
	value:remove("team")

	return editing(ContentType.team, function()
		return port("type.TeamEntry").new(`{mod}-{name}`, team)
	end)(self, mod, name, value)
end

-- The parser -----------------------------------------------------------------------------------------------------------

function ContentParser.new(): ContentParser
	local self: any = setmetatable({
		contentTypes = ObjectMap.new(),
		listeners = Seq.new(),
		-- If false, arbitrary class names cannot be resolved with Class.forName.
		allowClassResolution = true,
		-- If false, sound asset loading is disabled.
		allowAssetLoading = true,
		-- If false, vanilla content cannot be edited.
		allowPatching = true,
		-- FieldParsers by class: function(parser, type, data).
		classParsers = ObjectMap.new(),
		-- Stores things that need to be parsed fully, e.g. reading fields of content.
		-- This is done to accommodate binding of content names first.
		reads = Seq.new(),
		postreads = Seq.new(),
		-- Objects that aren't read yet, as keys.
		toBeParsed = {},
		-- The fields each object's JSON set to null, by object, then name.
		nulled = setmetatable({}, { __mode = "k" }),
		currentMod = nil,
		currentContent = nil,
		currentFile = nil,
	}, ContentParser)
	for _, entry in FIELD_PARSERS do
		self.classParsers:put(entry[1], entry[2])
	end
	self.parser = newJson(self)
	return self
end

local UNIT_TYPES = table.freeze({
	flying = "UnitEntity",
	mech = "MechUnit",
	legs = "LegsUnit",
	naval = "UnitWaterMove",
	payload = "PayloadUnit",
	missile = "TimedKillUnit",
	tank = "TankUnit",
	hover = "ElevationMoveUnit",
	tether = "BuildingTetherPayloadUnit",
	crawl = "CrawlUnit",
}) :: { [string]: string }

function ContentParser.unitType(_self: ContentParser, value: JsonData?): () -> any
	local name = if value == nil then "UnitEntity" else UNIT_TYPES[value:asString()]
	if name == nil then
		illegalArgument(
			`Invalid unit type: '{(value :: any):asString()}'. Must be `
				.. "'flying/mech/legs/naval/payload/missile/tether/crawl'."
		)
	end
	return function(): any
		return port("gen." .. name).create()
	end
end

function ContentParser.getString(_self: ContentParser, value: JsonData, key: string): string
	if value:has(key) then
		return value:getString(key)
	end
	return illegalArgument(`You are missing a "{key}". It must be added before the file can be parsed.`)
end

function ContentParser.getType(self: ContentParser, value: JsonData): string
	return self:getString(value, "type")
end

function ContentParser.find(self: ContentParser, type: any, name: string): any
	local c = Vars.content:getByName(type, name)
	if c == nil and self.currentMod ~= nil then
		c = Vars.content:getByName(type, `{self.currentMod.name}-{name}`)
	end
	return c or illegalArgument(`No {type.name} found with name '{name}'`)
end

function ContentParser.readBundle(self: ContentParser, type: any, name: string, value: JsonData)
	local cont = if self.allowPatching then self:locate(type, name) else nil
	if cont ~= nil and not UNLOCKABLE:isAssignableFrom(Class.of(cont)) then
		cont = nil
	end

	local entryName = if cont == nil then `{type.name}.{self.currentMod.name}-{name}.` else `{type.name}.{cont.name}.`
	local bundle: any = Core.bundle
	while bundle:getParent() ~= nil do
		bundle = bundle:getParent()
	end

	for _, pair in { { "name", "localizedName" }, { "description", "description" } } do
		local key, field = pair[1], pair[2]
		if value:has(key) then
			if not Core.bundle:has(entryName .. key) then
				bundle:getProperties():put(entryName .. key, value:getString(key))
				if cont ~= nil then
					cont[field] = value:getString(key)
				end
			end
			value:remove(key)
		end
	end
end

-- Call to read a content's extra info later.
function ContentParser.read(self: ContentParser, run: () -> ())
	local cont, mod, file = self.currentContent, self.currentMod, self.currentFile
	self.reads:add(function()
		self.currentFile = file
		self.currentMod = mod
		self.currentContent = cont
		run()

		-- check nulls after parsing
		if cont ~= nil then
			self.toBeParsed[cont] = nil
			self:checkNullFields(cont)
		end
	end)
end

local function init(self: ContentParser)
	for _, type in ContentType.all do
		local arr = Vars.content:getBy(type)
		if arr.size > 0 then
			local c: any = Class.of(arr:first())
			-- get base content class, skipping intermediates
			while
				not (c:getSuperclass() == CONTENT or c:getSuperclass() == UNLOCKABLE or c:getSuperclass():isAbstract())
			do
				c = c:getSuperclass()
			end
			self.contentTypes:put(c, type)
		end
	end
end

local function attempt(self: ContentParser, run: () -> ())
	local ok, thrown = pcall(run :: any)
	if not ok then
		-- don't overwrite double errors
		self:markContentError(self.currentContent, caught(thrown))
	end
end

function ContentParser.finishParsing(self: ContentParser)
	-- By index: Java's each reads the size as it goes.
	for _, list in { self.reads, self.postreads } do
		local i = 0
		while i < list.size do
			attempt(self, list:get(i))
			i += 1
		end
	end
	self.reads:clear()
	self.postreads:clear()
	table.clear(self.toBeParsed)
	self.currentMod = nil
	self.currentFile = nil
end

-- Parses content from a json file.
-- @param name the name of the file without its extension
-- @param json the json to parse
-- @param type the type of content this is
-- @param file file that this content is being parsed from
-- @return the content that was parsed
function ContentParser.parse(self: ContentParser, mod: any, name: string, json: string, file: any, type: any): any
	self:checkInit()

	-- remove extra # characters to make it valid json... apparently some people have *unquoted* # characters in their
	-- json
	if file:extension() == "json" then
		json = string.gsub(json, "#", "\\#")
	end

	self.currentFile = file
	self.currentMod = mod

	local value = self.parser:fromJson(nil, Jval.read(json):toString(Jval.Jformat.plain))
	if getmetatable(value) ~= JsonValue then
		error(SerializationException.new("Content JSON must be an object, not a single value."), 0)
	end

	local parseType = parsers[type]
	if parseType == nil then
		error(SerializationException.new(`No parsers for content type '{type.name}'`), 0)
	end

	local located = self.allowPatching and self:locate(type, name) ~= nil
	local c = parseType(self, mod.name, name, value)
	c.minfo.sourceFile = file
	self.toBeParsed[c] = true

	if not located then
		c.minfo.mod = mod
	end

	self.currentMod = nil
	self.currentFile = nil
	return c
end

function ContentParser.checkInit(self: ContentParser)
	if self.contentTypes.size == 0 then
		init(self)
	end
end

-- Java's makeError(Throwable, Fi).
local function makeError(t: any, file: any): string
	local builder = { `[lightgray]File: {file:name()}[]\n\n` }

	local simple = Throwable.simpleName(t.className)
	if t:getMessage() ~= nil and simple == "JsonParseException" then
		table.insert(builder, `[accent][[JsonParse][] :\n{t:getMessage()}`)
	elseif simple == "NullPointerException" then
		table.insert(builder, Strings.neatError(t))
	else
		for _, e in Strings.getCauses(t) :: any do
			local name = string.gsub(Throwable.simpleName(e.className), "Exception", "")
			local message = string.gsub(e:getMessage() or "", "mindustry%.", "")
			table.insert(builder, `[accent][[{name}][] {(string.gsub(message, "arc%.", ""))}\n`)
		end
	end
	return table.concat(builder)
end

-- Java's markError(Content, LoadedMod, Fi, Throwable).
function ContentParser.markError(_self: ContentParser, content: any, mod: any, file: any, thrown: any)
	Log.errThrowable(`Error loading content: {if file == nil then "null" else file:toString()}`, thrown)

	content.minfo.mod = mod
	content.minfo.sourceFile = file
	content.minfo.error = makeError(thrown, file)
	content.minfo.baseError = thrown
	if mod ~= nil then
		mod.erroredContent:add(content)
	end
end

-- Java's markError(Content, Throwable).
function ContentParser.markContentError(self: ContentParser, content: any, thrown: any)
	if content.minfo ~= nil and not content:hasErrored() then
		self:markError(content, content.minfo.mod, content.minfo.sourceFile, thrown)
	end
end

function ContentParser.locate(self: ContentParser, type: any, name: string?): any
	local first = Vars.content:getByName(type, name) -- try vanilla replacement
	if first ~= nil then
		return first
	end
	return Vars.content:getByName(
		type,
		if self.currentMod == nil then name else `{self.currentMod.name}-{name or "null"}`
	)
end

function ContentParser.locateAny(self: ContentParser, name: string): any
	for _, t in ContentType.all do
		local out = self:locate(t, name)
		if out ~= nil then
			return out
		end
	end
	return nil
end

-- The class parser of Mat3D, a mesh's placement. ClassData has no Mat3D, and only MatMesh reads one, so it is called
-- from there.
local function parseMat3D(self: ContentParser, data: JsonData?): any
	if data == nil then
		-- Json.readValue gets to it before the parser does.
		return raise(
			"java.lang.NullPointerException",
			'Cannot invoke "arc.util.serialization.JsonValue.isObject()" because "jsonData" is null'
		)
	end
	local mat = (Mat3D :: any).new()

	-- transform x y z format
	if data:has("x") and data:has("y") and data:has("z") then
		return mat:translate(data:getFloat("x", 0), data:getFloat("y", 0), data:getFloat("z", 0))
	end

	-- transform array format
	if data:isArray() and data.size == 3 then
		return mat:setToTranslation(Vec3.new(data:asFloatArray() :: any))
	end

	-- Each reads the matrix's own object, not its value: upstream's do.
	local function vec(): any
		return self.parser:readValue(Class.forName("arc.math.geom.Vec3"), data)
	end
	for val in each(data) do
		local name = val.nameField
		if name == nil then
			raise("java.lang.NullPointerException", 'Cannot invoke "String.hashCode()" because "<local6>" is null')
		elseif name == "translate" or name == "trans" then
			mat:translate(vec())
		elseif name == "scale" or name == "scl" then
			mat:scale(vec())
		elseif name == "rotate" or name == "rot" then
			mat:rotate(vec(), data:getFloat("degrees", 0))
		elseif name == "multiply" or name == "mul" then
			mat:mul(parseMat3D(self, data))
		elseif name ~= "x" and name ~= "y" and name ~= "z" then
			runtime(`Unknown matrix transformation: '{name}'`)
		end
	end

	return mat
end

function ContentParser.parseMeshes(self: ContentParser, planet: any, array: JsonData): { any }
	local res = {}
	for data in each(array) do
		table.insert(res, self:parseMesh(planet, data))
	end
	return res
end

function ContentParser.parseMesh(self: ContentParser, planet: any, data: JsonData): any
	if data:isArray() then
		return port("graphics.g3d.MultiMesh").new(self:parseMeshes(planet, data))
	end

	local tname = Strings.capitalize(data:getString("type", "NoiseMesh"))
	local function color(key: string): any
		return Color.valueOf(data:getString(key, data:getString("color", "ffffff")))
	end

	if tname == "NoiseMesh" then
		return port("graphics.g3d.NoiseMesh").new(
			planet,
			data:getInt("seed", 0),
			data:getInt("divisions", 1),
			data:getFloat("radius", 1),
			data:getInt("octaves", 1),
			data:getFloat("persistence", 0.5),
			data:getFloat("scale", 1),
			data:getFloat("mag", 0.5),
			color("color1"),
			color("color2"),
			data:getInt("colorOct", 1),
			data:getFloat("colorPersistence", 0.5),
			data:getFloat("colorScale", 1),
			data:getFloat("colorThreshold", 0.5)
		)
	elseif tname == "SunMesh" then
		local colors = {}
		for i, cval in data:get("colors"):asStringArray() do
			colors[i] = Color.valueOf(cval)
		end
		return port("graphics.g3d.SunMesh").new(
			planet,
			data:getInt("divisions", 1),
			data:getInt("octaves", 1),
			data:getFloat("persistence", 0.5),
			data:getFloat("scl", 1),
			data:getFloat("pow", 1),
			data:getFloat("mag", 0.5),
			data:getFloat("colorScale", 1),
			colors
		)
	elseif tname == "HexSkyMesh" then
		return port("graphics.g3d.HexSkyMesh").new(
			planet,
			data:getInt("seed", 0),
			data:getFloat("speed", 0),
			data:getFloat("radius", 1),
			data:getInt("divisions", 3),
			Color.valueOf(data:getString("color", "ffffff")),
			data:getInt("octaves", 1),
			data:getFloat("persistence", 0.5),
			data:getFloat("scale", 1),
			data:getFloat("thresh", 0.5)
		)
	elseif tname == "MultiMesh" then
		return port("graphics.g3d.MultiMesh").new(self:parseMeshes(planet, data:get("meshes")))
	elseif tname == "MatMesh" then
		return port("graphics.g3d.MatMesh").new(
			self:parseMesh(planet, data:get("mesh")),
			parseMat3D(self, data:get("mat"))
		)
	end
	return runtime(`Unknown mesh type: {tname}`)
end

function ContentParser.parseProgressOp(self: ContentParser, base: any, op: string, data: JsonData): any
	local Progress = PART_PROGRESS:module()
	local function other(): any
		return self.parser:readValue(PART_PROGRESS, data:get("other"))
	end
	-- I have to hard-code this, no easy way of getting parameter names, unfortunately
	if op == "inv" or op == "slope" or op == "clamp" then
		return Progress[op](base)
	elseif op == "delay" or op == "shorten" or op == "mod" then
		return Progress[op](base, data:getFloat("amount"))
	elseif op == "sustain" then
		return Progress.sustain(base, data:getFloat("offset", 0), data:getFloat("grow", 0), data:getFloat("sustain"))
	elseif op == "compress" then
		return Progress.compress(base, data:getFloat("start"), data:getFloat("end"))
	elseif op == "add" then
		return if data:has("amount")
			then Progress.add(base, data:getFloat("amount"))
			else Progress.addPartProgress(base, other())
	elseif op == "blend" then
		return Progress.blend(base, other(), data:getFloat("amount"))
	elseif op == "mul" then
		return if data:has("amount")
			then Progress.mul(base, data:getFloat("amount"))
			else Progress.mulPartProgress(base, other())
	elseif op == "min" then
		return Progress.min(base, other())
	elseif op == "sin" then
		local offset = if data:has("offset") then data:getFloat("offset") else 0
		return Progress.sin(base, offset, data:getFloat("scl"), data:getFloat("mag"))
	elseif op == "absin" then
		return Progress.absin(base, data:getFloat("scl"), data:getFloat("mag"))
	elseif op == "loop" then
		return Progress.loop(base, data:getFloat("time"))
	elseif op == "curve" then
		return if data:has("interp")
			then Progress.curveInterp(base, self.parser:readValue(Class.forName("arc.math.Interp"), data:get("interp")))
			else Progress.curve(base, data:getFloat("offset"), data:getFloat("duration"))
	end
	return runtime(`Unknown operation '{op}', check PartProgress class for a list of methods.`)
end

-- Java's make(Class) and make(Class, String).
function ContentParser.make(_self: ContentParser, type: any, name: string?): any
	local ok, result = pcall(type.newInstance, type, name)
	if ok then
		return result
	end
	local e = caught(result)
	if e.className ~= "java.lang.NoSuchMethodException" and e.className ~= "java.lang.InstantiationException" then
		-- What a constructor throws, reflection wraps.
		e = Throwable.new("java.lang.reflect.InvocationTargetException", nil, e)
	end
	return wrap(e)
end

function ContentParser.resolveController(self: ContentParser, type: string): () -> any
	-- this is used as a captured value to avoid parsing it multiple times
	local found = self:resolve(type, class("ai.types.FlyingAI"))
	if not string.find(found.data.make or "", "0", 1, true) then
		wrap(Throwable.new("java.lang.NoSuchMethodException", `{found.name}.<init>()`))
	end
	return function(): any
		return self:make(found)
	end
end

-- Java's field(Class, JsonValue).
function ContentParser.field(self: ContentParser, type: any, value: JsonData): any
	return self:fieldNamed(type, value:asString())
end

-- Java's field(Class, String): gets a field from a static class by name, throwing a descriptive exception if not found.
function ContentParser.fieldNamed(_self: ContentParser, type: any, name: string): any
	local ok, result = pcall(type.getStatic, type, name)
	if not ok then
		wrap(caught(result))
	end
	if result == nil then
		wrap(Throwable.new("java.lang.IllegalArgumentException", `{type:getSimpleName()}: not found: '{name}'`))
	end
	return result
end

function ContentParser.fieldOpt(_self: ContentParser, type: any, value: JsonData): any
	local ok, result = pcall(type.getStatic, type, value:asString())
	if not ok then
		caught(result)
		return nil
	end
	return result
end

-- Object.toString, where the class has none of its own: its name, "@" and a hash.
local function textOf(object: any, kind: any): string
	return if type(object.toString) == "function"
		then Obj.toString(object)
		else string.format("%s@%x", kind.name, Obj.hashCode(object))
end

-- jsonData, the port's own, is what the object was read from: a field it holds null for is null.
function ContentParser.checkNullFields(self: ContentParser, object: any, jsonData: JsonData?)
	if type(object) ~= "table" or self.toBeParsed[object] then
		return
	end
	local kind: any = Class.of(object)
	if kind == nil or kind:isArray() or string.sub(kind.name, 1, 4) == "arc." or kind.data.opaque then
		return
	end

	local nulls, nulled = kind:getNullFields(), self.nulled[object]
	for _, metadata in self.parser:getFields(kind):values():toSeq() do
		local field = metadata.field
		if
			field.type:isPrimitive()
			or field.nullable
			or ContentParser.implicitNullable[field.type]
			or field:get(object) ~= nil
		then
			continue
		end
		local given = if jsonData ~= nil and jsonData:isObject() then jsonData:get(field.name) else nil
		if nulls[field.name] or (nulled ~= nil and nulled[field.name]) or (given ~= nil and given:isNull()) then
			local message = `'{field.name}' in {kind:getSimpleName()} is missing! {textOf(object, kind)}.{field.name}`
				.. " cannot be null."
			wrap(Throwable.new("java.lang.RuntimeException", message))
		end
	end
end

-- "[file]: ", the start of a warning about the content being read.
function ContentParser.contentPrefix(self: ContentParser): string
	return if self.currentContent == nil then "" else `[{self.currentContent.minfo.sourceFile:name()}]: `
end

local function addResearch(self: ContentParser, unlock: any, research: JsonData)
	-- research can be a single string or an object with parent and requirements
	local researchName: string?
	local customRequirements: { any }?
	if research:isString() then
		researchName = research:asString()
	else
		researchName = research:getString("parent", nil)
		customRequirements = if research:has("requirements")
			then self.parser:readValue(ITEM_STACKS, research:get("requirements"))
			else nil
	end

	local TechTree = port("content.TechTree")
	local function find(pred: (any) -> boolean): any
		return TechTree.all:find(pred)
	end

	-- remove old node
	local lastNode = find(function(t: any): boolean
		return t.content == unlock
	end)
	if lastNode ~= nil then
		lastNode:remove()
	end

	local node = TechTree.TechNode.new(nil, unlock, customRequirements or ITEM_STACK:module().empty)
	local cur, file = self.currentMod, self.currentFile

	self.postreads:add(function()
		self.currentContent = unlock
		self.currentMod = cur
		self.currentFile = file

		-- add custom objectives
		if research:has("objectives") then
			node.objectives:addAll(
				self.parser:readValue(class("game.Objectives$Objective"):arrayType(), research:get("objectives"))
			)
		end

		-- all items have a produce requirement unless already specified
		local kind = unlock:getContentType()
		if kind == ContentType.item or kind == ContentType.liquid then
			local Produce = port("game.Objectives$Produce")
			local produced = false
			for _, o in node.objectives do
				produced = produced or (getmetatable(o) == Produce and o.content == unlock)
			end
			if not produced then
				node.objectives:add(Produce.new(unlock))
			end
		end

		-- remove old node from parent
		if node.parent ~= nil then
			node.parent.children:remove(node)
		end

		if customRequirements == nil then
			node:setupRequirements(unlock:researchRequirements())
		end

		if research:has("planet") then
			node.planet = self:find(ContentType.planet, research:getString("planet"))
		end

		if research:getBoolean("root", false) then
			node.name = research:getString("name", unlock.name)
			node.requiresUnlock = research:getBoolean("requiresUnlock", false)
			TechTree.roots:add(node)
		elseif researchName ~= nil then
			-- find parent node.
			local parent = find(function(t: any): boolean
				local name = t.content.name
				return name == researchName
					or name == `{self.currentMod.name}-{researchName}`
					or name == SaveFileReader.mapFallback(researchName)
			end)

			if parent == nil then
				self:warn(
					`Content '{researchName}' isn't in the tech tree, but '{unlock.name}' requires it to be researched.`
				)
			else
				-- add this node to the parent
				if not parent.children:contains(node) then
					parent.children:add(node)
				end
				-- reparent the node
				node.parent = parent
				node.planet = parent.planet
			end
		else
			self:warn(`{unlock.name} is not a root node, and does not have a \`parent: \` property. Ignoring.`)
		end
	end)
end

-- Reads one child of an object's JSON into the object's field.
local function readField(self: ContentParser, object: any, metadata: any, child: JsonData)
	local field, parser = metadata.field, self.parser
	local type = field.type
	if child:isObject() and child:has("add") and (SEQ:isAssignableFrom(type) or OBJECT_SET:isAssignableFrom(type)) then
		local added = parser:readValueKeyed(type, metadata.elementType, child:get("add"), metadata.keyType)
		local held = field:get(object)
		if held == nil then
			error(SerializationException.new("This should be impossible"), 0)
		end
		held:addAll(added)
		return
	end

	local isMap = OBJECT_MAP:isAssignableFrom(type)
		or OBJECT_INT_MAP:isAssignableFrom(type)
		or OBJECT_FLOAT_MAP:isAssignableFrom(type)
	local mergeMap = isMap and child:has("add") and child:get("add"):isBoolean() and child:getBoolean("add", false)

	if mergeMap then
		child:remove("add")
	end

	local value = parser:readValueKeyed(type, metadata.elementType, child, metadata.keyType)
	local held = field:get(object)

	-- if a map has add: true, add its contents to the map instead
	if mergeMap and held ~= nil then
		held:putAll(value)
	else
		field:set(object, value)
		if value == nil then
			local nulled = self.nulled[object] or {}
			nulled[field.name] = true
			self.nulled[object] = nulled
		elseif self.nulled[object] ~= nil then
			self.nulled[object][field.name] = nil
		end
	end
end

-- Java's readFields(Object, JsonValue) and readFields(Object, JsonValue, boolean).
function ContentParser.readFields(self: ContentParser, object: any, jsonMap: JsonData, stripType: boolean?)
	if stripType then
		jsonMap:remove("type")
	end
	if not jsonMap:isObject() then
		error(SerializationException.new(`Expecting an object, but found: '{jsonMap:toString()}'`), 0)
	end
	local research = jsonMap:remove("research")

	self.toBeParsed[object] = nil
	local type: any = Class.of(object)
	local fields = self.parser:getFields(type)
	local child = jsonMap:child()
	while child ~= nil do
		local current = child
		local metadata = fields:get((string.gsub(current:name(), " ", "_")))
		if metadata == nil then
			if ignoreUnknownFields then
				self:warn(
					"@Unknown field '@' for class '@'",
					{ self:contentPrefix(), current:name(), type:getSimpleName() }
				)
			end
		else
			local ok: boolean, thrown: any = pcall(readField :: any, self, object, metadata, current)
			if not ok then
				local place = `{metadata.field.name} ({type.name})`
				if SerializationException.instanceOf(thrown) then
					thrown:addTrace(place)
					error(thrown, 0)
				end
				local ex: any = SerializationException.new(Throwable.of(thrown))
				ex:addTrace(current:trace())
				ex:addTrace(place)
				error(ex, 0)
			end
		end
		child = current:next()
	end

	if research ~= nil and UNLOCKABLE:isAssignableFrom(type) then
		if not self.allowPatching then
			self:warn(
				"Modifying the tech tree is not allowed (@)",
				{ if self.currentFile == nil then "null" else self.currentFile }
			)
			return
		end
		-- add research tech node
		addResearch(self, object, research)
	end
end

-- Tries to resolve a class from the class type map. Java's resolve(String), resolve(String, Class) and resolve(String,
-- Class, boolean).
function ContentParser.resolve(self: ContentParser, base: string?, def: any?, warn: boolean?): any
	-- no base class specified
	if (base == nil or base == "") and def ~= nil then
		return def
	end
	if base == nil then
		return raise("java.lang.NullPointerException", 'Cannot invoke "String.isEmpty()" because "base" is null')
	end

	-- return mapped class if found in the global map
	local out = ClassMap.classes:get(if string.find(base, "^%l") then Strings.capitalize(base) else base)
	if out ~= nil then
		return out
	end

	-- try to resolve it as a raw class name
	if string.find(base, ".", 1, true) and self.allowClassResolution then
		local found = Class.find(base)
		if found ~= nil then
			return found
		end
	end

	if def ~= nil then
		if warn ~= false then
			local where: any = ""
			if self.currentFile ~= nil then
				where = self.currentFile
			elseif self.currentMod ~= nil then
				where = self.currentMod.name
			end
			self:warn(`[@] No type '{base}' found, defaulting to type '{def:getSimpleName()}'`, { where })
		end
		return def
	end
	return illegalArgument(`Type not found: {base}`)
end

function ContentParser.warn(self: ContentParser, string: string, format: { any }?)
	self:warnContext(self.currentContent, self.currentFile, string, format)
end

function ContentParser.warnContext(
	_self: ContentParser,
	_currentContent: any?,
	_currentFile: any?,
	string: string,
	format: { any }?
)
	Log.warn(string, format)
end

function ContentParser.onNewInstance(_self: ContentParser, _object: any, _type: any) end

function ContentParser.getJson(self: ContentParser): Json
	self:checkInit()
	return self.parser
end

-- intermediate class for parsing
local UnitReq = {}
UnitReq.__index = UnitReq
ContentParser.UnitReq = UnitReq

function UnitReq.new(): any
	return setmetatable({
		block = nil :: any,
		requirements = {},
		previous = nil :: any,
		time = 60 * 10,
	}, UnitReq)
end

return ContentParser
