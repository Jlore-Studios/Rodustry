--!strict
-- Rodustry: original file (GPL-3.0).
-- A stand-in for java.lang.Class and java.lang.reflect.Field, for the code upstream writes against reflection: Arc's
-- Json, and Mindustry's ContentParser and DataPatcher. What Java's reflection says of upstream's classes is in
-- ClassData.luau (tools/classes); this module ties each class to the Luau module that ports it.
--
-- - Class.forName(name) takes Class.getName()'s text: "mindustry.type.Item", "mindustry.game.Rules$TeamRule", "float",
--   "[Lmindustry.type.ItemStack;". There is one Class per name, so classes compare by identity, as Java's do. It loads
--   no module, and a class whose port doesn't exist yet still has its name, its superclass and its fields.
-- - class:module() is the class table that ports it, at the path upstream's file gives it (CLAUDE.md, rule 3): a nested
--   class is a field of its outer class's module, and a generated entity (mindustry.gen) is in entities/ or gen/. A
--   class not ported yet errors "not yet ported".
-- - Class.of(x) is x.getClass(), and Class.ofModule(module) the class a class table ports. Luau's class tables don't
--   carry their Java names, so the first question about a table not met before looks through every ported class once
--   (Class.scan).
--   A value Luau can't type as Java does gets the nearest answer: a number is an Integer or a Float as Obj.hashCode
--   reads one, a table without a metatable is an Object[], and a function a class named "java.lang.Object".
-- - A class of the caller's own, as a test makes, is described with Class.define(module, data).
-- - Field.get and Field.set read and write a table's own key, so a method of the same name isn't taken for a value. set
--   checks its value as Java does, where Luau can tell.
local ClassData = require("./ClassData")

local Class = {}
Class.__index = Class

local Field = {}
Field.__index = Field
Class.Field = Field

export type Class = any
export type Field = any

local byName: { [string]: Class } = {}
local byModule: { [any]: Class } = setmetatable({}, { __mode = "k" }) :: any
local byConstant: { [any]: Class } = setmetatable({}, { __mode = "k" }) :: any

local PRIMITIVES = {
	boolean = "Z",
	byte = "B",
	char = "C",
	double = "D",
	float = "F",
	int = "I",
	long = "J",
	short = "S",
	void = "V",
}
local BY_CODE = {
	Z = "boolean",
	B = "byte",
	C = "char",
	D = "double",
	F = "float",
	I = "int",
	J = "long",
	S = "short",
}
-- The java.lang classes Json and its kin meet, with what they extend.
local WRAPPERS = {
	["java.lang.Boolean"] = "boolean",
	["java.lang.Byte"] = "byte",
	["java.lang.Character"] = "char",
	["java.lang.Double"] = "double",
	["java.lang.Float"] = "float",
	["java.lang.Integer"] = "int",
	["java.lang.Long"] = "long",
	["java.lang.Short"] = "short",
}
local JAVA: { [string]: any } = {
	["java.lang.Object"] = { kind = "class", make = "0" },
	["java.lang.String"] = { kind = "class", make = "0s", interfaces = { "java.lang.CharSequence" } },
	["java.lang.CharSequence"] = { kind = "interface" },
	["java.lang.Number"] = { kind = "abstract" },
	["java.lang.Boolean"] = { kind = "class" },
	["java.lang.Character"] = { kind = "class" },
	["java.lang.Byte"] = { kind = "class", super = "java.lang.Number" },
	["java.lang.Double"] = { kind = "class", super = "java.lang.Number" },
	["java.lang.Float"] = { kind = "class", super = "java.lang.Number" },
	["java.lang.Integer"] = { kind = "class", super = "java.lang.Number" },
	["java.lang.Long"] = { kind = "class", super = "java.lang.Number" },
	["java.lang.Short"] = { kind = "class", super = "java.lang.Number" },
	["java.lang.Class"] = { kind = "class" },
	["java.lang.Runnable"] = { kind = "interface" },
	["java.lang.Enum"] = { kind = "abstract" },
	["java.util.Collection"] = { kind = "interface" },
	["java.util.Map"] = { kind = "interface" },
}

local function raise(className: string, message: string): never
	error(`{className}: {message}`, 0)
end

local function make(name: string, data: any): Class
	local class = setmetatable({
		name = name,
		data = data,
		component = nil :: Class?,
		declared = nil :: { Field }?,
		nullFields = nil :: { [string]: boolean }?,
		loaded = nil :: any,
	}, Class)
	byName[name] = class
	return class
end

-- The class with this getName(), or nil if neither upstream nor the java.lang classes above have one.
function Class.find(name: string): Class?
	local class = byName[name]
	if class ~= nil then
		return class
	end
	if string.sub(name, 1, 1) == "[" then
		local rest = string.sub(name, 2)
		local component: Class?
		if string.sub(rest, 1, 1) == "L" and string.sub(rest, -1) == ";" then
			component = Class.find(string.sub(rest, 2, -2))
		elseif string.sub(rest, 1, 1) == "[" then
			component = Class.find(rest)
		elseif BY_CODE[rest] ~= nil then
			component = Class.find(BY_CODE[rest])
		end
		if component == nil then
			return nil
		end
		local array = make(name, { kind = "class" })
		array.component = component
		return array
	end
	if PRIMITIVES[name] ~= nil then
		return make(name, { kind = "class" })
	end
	local data = ClassData[name] or JAVA[name]
	return if data ~= nil then make(name, data) else nil
end

-- Class.forName: errors for a class there is none of.
function Class.forName(name: string): Class
	return Class.find(name) or raise("java.lang.ClassNotFoundException", name)
end

-- The class of a type ClassData names. Java's library classes it has no more to say about (java.lang.Cloneable) are
-- known by their names alone.
local function named(name: string): Class
	return Class.find(name) or make(name, { kind = "class", opaque = true })
end

-- The class of arrays of this one.
function Class.arrayType(self: Class): Class
	if self.component ~= nil then
		return Class.forName("[" .. self.name)
	end
	local code = PRIMITIVES[self.name]
	return Class.forName("[" .. (if code ~= nil then code else `L{self.name};`))
end

-- Describes a class of the caller's own: data is laid out as ClassData's entries are, and has a name.
function Class.define(module: any, data: any): Class
	if byName[data.name] ~= nil then
		error(`Class: {data.name} is already defined`, 2)
	end
	local class = make(data.name, data)
	class.loaded = module
	byModule[module] = class
	for _, name in data.constants or {} do
		byConstant[module[name]] = class
	end
	return class
end

-- Names ----------------------------------------------------------------------------------------------------------------

function Class.getName(self: Class): string
	return self.name
end

-- The name as source code writes it: "mindustry.type.ItemStack[]".
function Class.getTypeName(self: Class): string
	return if self.component ~= nil then Class.getTypeName(self.component) .. "[]" else self.name
end

function Class.getSimpleName(self: Class): string
	if self.component ~= nil then
		return Class.getSimpleName(self.component) .. "[]"
	end
	return string.match(self.name, "[^.$]*$") :: string
end

function Class.toString(self: Class): string
	if PRIMITIVES[self.name] ~= nil then
		return self.name
	end
	return (if self.data.kind == "interface" then "interface " else "class ") .. self.name
end

Class.__tostring = Class.toString

-- Kinds ----------------------------------------------------------------------------------------------------------------

function Class.isInstanceOfClass(x: any): boolean
	return type(x) == "table" and getmetatable(x) == Class
end

function Class.isArray(self: Class): boolean
	return self.component ~= nil
end

function Class.getComponentType(self: Class): Class?
	return self.component
end

function Class.isPrimitive(self: Class): boolean
	return PRIMITIVES[self.name] ~= nil
end

-- Reflect.isWrapper: a java.lang class that boxes a primitive.
function Class.isWrapper(self: Class): boolean
	return WRAPPERS[self.name] ~= nil
end

-- The primitive a class boxes or is ("int" for int and Integer), or nil.
function Class.primitiveName(self: Class): string?
	return if PRIMITIVES[self.name] ~= nil then self.name else WRAPPERS[self.name]
end

function Class.isEnum(self: Class): boolean
	return self.data.kind == "enum"
end

function Class.isInterface(self: Class): boolean
	return self.data.kind == "interface"
end

function Class.isAbstract(self: Class): boolean
	return self.data.kind == "abstract" or self.data.kind == "interface"
end

-- Whether the class itself is @NoPatch.
function Class.isNoPatch(self: Class): boolean
	return self.data.nopatch == true
end

-- Nil for Object, an interface and a primitive.
function Class.getSuperclass(self: Class): Class?
	if self.name == "java.lang.Object" or PRIMITIVES[self.name] ~= nil or self.data.kind == "interface" then
		return nil
	end
	return named(self.data.super or "java.lang.Object")
end

-- Java's this.isAssignableFrom(other): whether other is this class, or extends or implements it.
function Class.isAssignableFrom(self: Class, other: Class): boolean
	if self == other then
		return true
	end
	if PRIMITIVES[self.name] ~= nil or PRIMITIVES[other.name] ~= nil then
		return false
	end
	if self.name == "java.lang.Object" then
		return true
	end
	if self.component ~= nil and other.component ~= nil then
		return Class.isAssignableFrom(self.component, other.component)
	end
	if other.data.interfaces ~= nil then
		for _, name in other.data.interfaces do
			if Class.isAssignableFrom(self, named(name)) then
				return true
			end
		end
	end
	local super = Class.getSuperclass(other)
	return super ~= nil and Class.isAssignableFrom(self, super)
end

-- Fields ---------------------------------------------------------------------------------------------------------------

local function parseField(class: Class, text: string): Field
	local name, typeName, rest = string.match(text, "^([^:]+):([^<!]+)(.*)$")
	local element, key = string.match(rest :: string, "^<([^,>]*),?([^>]*)>")
	local flags = string.match(rest :: string, "!(%a+)$") or ""
	return setmetatable({
		declaringClass = class,
		name = name,
		type = named(typeName :: string),
		elementType = if element ~= nil and element ~= "" then named(element) else nil,
		keyType = if key ~= nil and key ~= "" then named(key) else nil,
		nullable = string.find(flags, "n", 1, true) ~= nil,
		nopatch = string.find(flags, "p", 1, true) ~= nil,
		deprecated = string.find(flags, "d", 1, true) ~= nil,
		final = string.find(flags, "f", 1, true) ~= nil,
		access = if string.find(flags, "v", 1, true)
			then "private "
			elseif string.find(flags, "o", 1, true) then "protected "
			elseif string.find(flags, "k", 1, true) then ""
			else "public ",
	}, Field)
end

-- The fields the class declares itself, in order: only the ones Json keeps, neither static nor transient.
function Class.getDeclaredFields(self: Class): { Field }
	local declared = self.declared
	if declared == nil then
		if self.data.opaque then
			error(`Class: not yet ported (the fields of {self.name})`, 2)
		end
		declared = {}
		for i, text in self.data.fields or {} do
			declared[i] = parseField(self, text)
		end
		self.declared = declared
	end
	return declared
end

-- The names of the fields, the class's own and its superclasses', that a new instance has null though they aren't
-- @Nullable: { name = true }. A port-only reading of what tools/extract/VectorsMod.java constructs.
function Class.getNullFields(self: Class): { [string]: boolean }
	local names = self.nullFields
	if names == nil then
		names = {}
		for _, name in self.data.nulls or {} do
			names[name] = true
		end
		self.nullFields = names
	end
	return names
end

-- An enum's constants, by ordinal.
function Class.getEnumConstants(self: Class): { any }?
	if self.data.kind ~= "enum" then
		return nil
	end
	local module = Class.module(self)
	local out = {}
	for i, name in self.data.constants do
		local constant = module[name]
		if constant == nil then
			error(`Class: not yet ported ({self.name}.{name})`, 2)
		end
		out[i] = constant
	end
	return out
end

-- Java's getField(name).get(null) on a class whose statics ClassData lists: the value of a public static field.
function Class.getStatic(self: Class, name: string): any
	local typeName: string?
	for _, text in self.data.statics or {} do
		local field, fieldType = string.match(text, "^([^:]+):(.+)$")
		if field == name then
			typeName = fieldType
			break
		end
	end
	if typeName == nil then
		return raise("java.lang.NoSuchFieldException", name)
	end
	local value = Class.module(self)[name]
	if value == nil then
		error(`Class: not yet ported ({self.name}.{name})`, 2)
	end
	return value
end

function Field.getName(self: Field): string
	return self.name
end

function Field.getType(self: Field): Class
	return self.type
end

function Field.getDeclaringClass(self: Field): Class
	return self.declaringClass
end

function Field.toString(self: Field): string
	local final = if self.final then "final " else ""
	return `{self.access}{final}{Class.getTypeName(self.type)} {self.declaringClass.name}.{self.name}`
end

Field.__tostring = Field.toString

function Field.get(self: Field, object: any): any
	return rawget(object, self.name)
end

-- Java's Field.set: an IllegalArgumentException for a value the field's type can't hold, null in a primitive one among
-- them.
function Field.set(self: Field, object: any, value: any)
	if value == nil then
		if Class.isPrimitive(self.type) then
			raise(
				"java.lang.IllegalArgumentException",
				`Can not set {self.type.name} field {self.declaringClass.name}.{self.name} to null value`
			)
		end
	elseif not Class.isInstance(self.type, value) then
		raise(
			"java.lang.IllegalArgumentException",
			`Can not set {if self.final then "final " else ""}{Class.getTypeName(self.type)} field `
				.. `{self.declaringClass.name}.{self.name} to {Class.getName(Class.of(value))}`
		)
	end
	object[self.name] = value
end

-- Modules --------------------------------------------------------------------------------------------------------------

-- Whether require says with this message that there is no such module. Lune says "error requiring module "x": could not
-- resolve ...", and Roblox "error requiring "x": could not resolve child component ...". What is wrong inside a module
-- that is there reads otherwise.
function Class.isMissing(message: string): boolean
	-- The second is a folder with no module of its own: entities/bullet, where a disk ignores case, for entities/Bullet.
	return string.match(message, "error requiring .*could not resolve") ~= nil
		or string.find(message, "no module present at resolved path", 1, true) ~= nil
end

-- Requires the module at this path under src/core, or gives nil if there is no such file. An error the module itself
-- raises passes through.
local function load(path: string): any
	local ok, result = pcall(function()
		return (require :: any)("../" .. path)
	end)
	if ok then
		return result
	end
	if Class.isMissing(tostring(result)) then
		return nil
	end
	return error(result, 0)
end

local function findModule(name: string): any
	local outer, nested = string.match(name, "^([^$]+)%$?(.*)$")
	local path = string.gsub(outer :: string, "%.", "/")
	local entity = string.match(path, "^mindustry/gen/(.+)$")
	local module: any
	if entity ~= nil then
		module = load("entities/" .. entity) or load("gen/" .. entity)
	else
		module = load((string.gsub(path, "^mindustry/", "")))
	end
	for part in string.gmatch(nested :: string, "[^$]+") do
		if type(module) ~= "table" then
			return nil
		end
		module = module[part]
	end
	return module
end

-- The class table that ports the class of this name, known to ClassData or not, or nil if it isn't ported yet.
Class.moduleOf = findModule

-- The class table that ports this class, or nil if it isn't ported yet.
function Class.findModule(self: Class): any
	local loaded = self.loaded
	if loaded == nil and ClassData[self.name] ~= nil then
		loaded = findModule(self.name)
		if loaded ~= nil then
			self.loaded = loaded
			if type(loaded) == "table" and byModule[loaded] == nil then
				byModule[loaded] = self
			end
		end
	end
	return loaded
end

function Class.module(self: Class): any
	local loaded = Class.findModule(self)
	if loaded == nil then
		error(`Class: not yet ported ({self.name})`, 2)
	end
	return loaded
end

-- Java's getDeclaredConstructor().newInstance(), or with an argument getDeclaredConstructor(String.class)'s.
function Class.newInstance(self: Class, name: string?): any
	if not string.find(self.data.make or "", if name == nil then "0" else "s", 1, true) then
		raise("java.lang.NoSuchMethodException", `{self.name}.<init>({if name == nil then "" else "java.lang.String"})`)
	end
	if Class.isAbstract(self) then
		error("java.lang.InstantiationException", 0)
	end
	local module = Class.module(self)
	if type(module) ~= "table" or module.new == nil then
		error(`Class: not yet ported (new {self.name})`, 2)
	end
	return if name == nil then module.new() else module.new(name)
end

local scanned = false

-- Loads every ported class, so byModule and byConstant know them all. A host that has frames calls it ahead, with what to do after each class.
function Class.scan(rest: (() -> ())?)
	if scanned then
		return
	end
	local names = {}
	for name in ClassData do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local class = Class.forName(name)
		local module = Class.findModule(class)
		if class.data.kind == "enum" and type(module) == "table" then
			for _, constant in class.data.constants do
				if module[constant] ~= nil then
					byConstant[module[constant]] = class
				end
			end
		end
		if rest ~= nil then
			rest()
		end
	end
	scanned = true
end

-- The class a class table ports, or nil for a table that ports none.
function Class.ofModule(module: any): Class?
	local class = byModule[module]
	if class == nil and not scanned then
		Class.scan()
		class = byModule[module]
	end
	return class
end

-- Whether x is an enum's constant: a { name, ordinal } JavaEnum.value makes.
local function isConstant(x: any): boolean
	return type(rawget(x, "name")) == "string" and type(rawget(x, "ordinal")) == "number"
end

-- x.getClass(). Nil for a table of a class upstream doesn't have.
function Class.of(x: any): Class?
	local kind = type(x)
	if kind == "string" then
		return Class.forName("java.lang.String")
	elseif kind == "boolean" then
		return Class.forName("java.lang.Boolean")
	elseif kind == "number" then
		local int = x == math.floor(x) and x >= -2147483648 and x < 2147483648 and (x ~= 0 or 1 / x > 0)
		return Class.forName(if int then "java.lang.Integer" else "java.lang.Float")
	elseif kind ~= "table" then
		return Class.forName("java.lang.Object")
	end
	local marker = rawget(x, "$class")
	if type(marker) == "string" then
		-- An object the content dump describes and nothing has adopted (ContentData's header). An anonymous class is
		-- its superclass.
		return named(if rawget(x, "$anon") then rawget(x, "$extends") else marker)
	end
	if isConstant(x) then
		if byConstant[x] == nil and not scanned then
			Class.scan()
		end
		if byConstant[x] ~= nil then
			return byConstant[x]
		end
	end
	local module = getmetatable(x)
	if module == nil then
		return Class.forName("[Ljava.lang.Object;")
	end
	-- A subclass upstream doesn't have is what it extends, as an anonymous class is.
	while type(module) == "table" do
		local class = Class.ofModule(module)
		if class ~= nil then
			return class
		end
		module = getmetatable(module)
	end
	return nil
end

-- Java's isInstance, as far as Luau can tell: a value whose class it doesn't know passes.
function Class.isInstance(self: Class, x: any): boolean
	if x == nil then
		return false
	end
	local primitive = Class.primitiveName(self)
	if primitive == "boolean" then
		return type(x) == "boolean"
	elseif primitive ~= nil then
		return type(x) == "number"
	elseif self.name == "java.lang.Object" then
		return true
	end
	if type(x) == "function" then
		-- A lambda: any functional interface.
		return self.data.kind == "interface" or self.data.opaque == true
	end
	if self.component ~= nil then
		return type(x) == "table" and getmetatable(x) == nil and not isConstant(x)
	end
	if type(x) == "table" and self.data.kind == "interface" then
		-- Luau's class tables may implement an interface with a function value for it (DrawPart's PartProgress).
		return true
	end
	local class = Class.of(x)
	return class == nil or Class.isAssignableFrom(self, class)
end

return table.freeze(Class)
