--!strict
-- Rodustry: original file (GPL-3.0).
-- Class (src/core/java/Class.luau): names, kinds, superclasses and fields as Java's reflection gives them
-- (data/upstream/vectors/mod-classes.json), the modules that port the classes, and Field's reads and checked writes.

local fs = require("@lune/fs")

local assert = require("../../assert")
local lib = require("../../../tools/classes/lib")
local loader = require("../../../bench/loader") :: any

local BuildVisibility = require("../../../src/core/world/meta/BuildVisibility")
local Class = require("../../../src/core/java/Class")
local ClassData = require("../../../src/core/java/ClassData") :: any
local Item = require("../../../src/core/type/Item")
local ItemStack = require("../../../src/core/type/ItemStack")
local Rules = require("../../../src/core/game/Rules")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local UnlockableContent = require("../../../src/core/ctype/UnlockableContent")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local function field(class: any, name: string): any
	for _, f in class:getDeclaredFields() do
		if f.name == name then
			return f
		end
	end
	return error(`no field {name}`)
end

return {
	["ClassData is what tools/classes writes from Java's reflection"] = function()
		assert.truthy(
			fs.readFile(lib.TARGET) == lib.module(fs.readFile(lib.SOURCE)),
			"stale: run lune run tools/classes generate"
		)
	end,

	["a name gives one Class, with Java's names for it"] = function()
		local item = Class.forName("mindustry.type.Item")
		assert.equal(Class.forName("mindustry.type.Item"), item)
		assert.equal(item:toString(), "class mindustry.type.Item")
		assert.equal(item:getSimpleName(), "Item")
		assert.equal(Class.forName("mindustry.game.Rules$TeamRule"):getSimpleName(), "TeamRule")
		assert.equal(Class.forName("float"):toString(), "float")
		assert.equal(Class.forName("arc.math.geom.Position"):toString(), "interface arc.math.geom.Position")

		local array = Class.forName("[Lmindustry.type.Item;")
		assert.equal(item:arrayType(), array)
		assert.equal(array:getComponentType(), item)
		assert.equal(array:getTypeName(), "mindustry.type.Item[]")
		assert.equal(array:arrayType().name, "[[Lmindustry.type.Item;")
		assert.equal(Class.forName("[[F"):getTypeName(), "float[][]")
		assert.equal(Class.forName("int"):arrayType().name, "[I")

		assert.equal(Class.find("mindustry.type.Nothing"), nil)
		assert.errors(function()
			Class.forName("mindustry.type.Nothing")
		end, "java.lang.ClassNotFoundException: mindustry.type.Nothing")
	end,

	["isAssignableFrom follows superclasses, interfaces and arrays"] = function()
		local item = Class.forName("mindustry.type.Item")
		local unlockable = Class.forName("mindustry.ctype.UnlockableContent")
		local object = Class.forName("java.lang.Object")
		assert.equal(item:getSuperclass(), unlockable)
		assert.truthy(unlockable:isAssignableFrom(item))
		assert.equal(item:isAssignableFrom(unlockable), false)
		assert.truthy(object:isAssignableFrom(item))
		assert.equal(object:isAssignableFrom(Class.forName("int")), false)
		assert.truthy(Class.forName("java.lang.Comparable"):isAssignableFrom(item))
		assert.truthy(unlockable:arrayType():isAssignableFrom(item:arrayType()))
		assert.truthy(Class.forName("java.lang.Number"):isAssignableFrom(Class.forName("java.lang.Integer")))
	end,

	["module and ofModule tie a class to its port, nested classes and all"] = function()
		assert.equal(Class.forName("mindustry.type.Item"):module(), Item)
		assert.equal(Class.ofModule(Item), Class.forName("mindustry.type.Item"))
		assert.equal(Class.ofModule(Rules), Class.forName("mindustry.game.Rules"))
		assert.equal(Class.forName("mindustry.game.Rules$TeamRule"):module(), (Rules :: any).TeamRule)
		assert.equal(Class.ofModule(Vec2), Class.forName("arc.math.geom.Vec2"))
		assert.equal(Class.ofModule({}), nil)
	end,

	["of gives a value's class"] = function()
		assert.equal(Class.of("x"), Class.forName("java.lang.String"))
		assert.equal(Class.of(true), Class.forName("java.lang.Boolean"))
		assert.equal(Class.of(2), Class.forName("java.lang.Integer"))
		assert.equal(Class.of(2.5), Class.forName("java.lang.Float"))
		assert.equal(Class.of({ 1, 2 }), Class.forName("[Ljava.lang.Object;"))
		assert.equal(Class.of(Vec2.new(1, 2)), Class.forName("arc.math.geom.Vec2"))
		assert.equal(Class.of(Seq.new()), Class.forName("arc.struct.Seq"))
		-- A subclass upstream doesn't have is what it extends, as Java's anonymous classes are.
		local Sub = setmetatable({}, Vec2) :: any
		Sub.__index = Sub
		assert.equal(Class.of(setmetatable({}, Sub)), Class.forName("arc.math.geom.Vec2"))
		assert.equal(Class.of(setmetatable({}, {})), nil)
	end,

	["fields come with their types, elements and flags"] = function()
		local stack = Class.forName("mindustry.type.ItemStack")
		local names = {}
		for i, f in stack:getDeclaredFields() do
			names[i] = f.name
		end
		assert.equal(table.concat(names, " "), "item amount")
		assert.equal(field(stack, "amount").type, Class.forName("int"))
		assert.equal(field(stack, "amount"):toString(), "public int mindustry.type.ItemStack.amount")
		local rules = Class.forName("mindustry.game.Rules")
		assert.equal(field(rules, "loadout").elementType, stack)
		assert.errors(function()
			Class.forName("mindustry.gen.Building"):getDeclaredFields()
		end, "not yet ported")
	end,

	["Field.set checks its value as Java does"] = function()
		local stack = ItemStack.new()
		local class = Class.forName("mindustry.type.ItemStack")
		local amount, item = field(class, "amount"), field(class, "item")
		amount:set(stack, 5)
		assert.equal(amount:get(stack), 5)
		assert.errors(function()
			amount:set(stack, nil)
		end, "java.lang.IllegalArgumentException: Can not set int field mindustry.type.ItemStack.amount to null value")
		assert.errors(function()
			item:set(stack, "copper")
		end, "Can not set mindustry.type.Item field mindustry.type.ItemStack.item to java.lang.String")
		item:set(stack, nil)
		assert.equal(item:get(stack), nil)
	end,

	["newInstance needs the constructor Java has"] = function()
		assert.equal(getmetatable(Class.forName("mindustry.type.ItemStack"):newInstance()), ItemStack :: any)
		assert.errors(function()
			Class.forName("mindustry.type.Item"):newInstance()
		end, "java.lang.NoSuchMethodException: mindustry.type.Item.<init>()")
		assert.errors(function()
			Class.forName("mindustry.ctype.Content"):newInstance()
		end, "java.lang.InstantiationException")
	end,

	["statics and constants are the module's own"] = function()
		local visibility = Class.forName("mindustry.world.meta.BuildVisibility")
		assert.equal(visibility:getStatic("shown"), BuildVisibility.shown)
		assert.errors(function()
			visibility:getStatic("nothing")
		end, "java.lang.NoSuchFieldException: nothing")
		local category = Class.forName("mindustry.type.Category")
		assert.equal(#category:getEnumConstants(), #category.data.constants)
		assert.equal(Class.of(category:getEnumConstants()[2]), category)
	end,

	["the look through all classes rests after each, and is done once"] = function()
		local rests = 0
		local function rest()
			rests += 1
		end
		-- Another copy of the module, which hasn't been asked yet.
		local fresh = loader.new("none")("src/core/java/Class")
		fresh.scan(rest)
		local classes = 0
		for _ in ClassData do
			classes += 1
		end
		assert.equal(rests, classes)
		fresh.scan(rest)
		assert.equal(fresh.ofModule({}), nil)
		assert.equal(rests, classes)
	end,

	["isInstance takes a subclass and leaves alone what Luau can't tell"] = function()
		local unlockable = Class.forName("mindustry.ctype.UnlockableContent")
		local made = setmetatable({}, Item)
		assert.equal(getmetatable(Item :: any), UnlockableContent :: any)
		assert.truthy(unlockable:isInstance(made))
		assert.equal(Class.forName("mindustry.type.Liquid"):isInstance(made), false)
		assert.truthy(Class.forName("float"):isInstance(1))
		assert.equal(Class.forName("float"):isInstance("1"), false)
		assert.equal(Class.forName("mindustry.game.Team"):isInstance(nil), false)
		assert.truthy(Class.forName("mindustry.game.Team"):isInstance(Team.sharded))
	end,

	["a module that isn't there is told from one that fails, in Lune's words and in Roblox's"] = function()
		assert.equal(Class.moduleOf("mindustry.world.NothingLikeIt"), nil)
		assert.equal(
			Class.isMissing('error requiring "../arc/func/Boolc": could not resolve child component "Boolc"'),
			true
		)
		assert.equal(Class.isMissing("Requested module experienced an error while loading"), false)
		assert.equal(Class.isMissing("Boolc: could not resolve a name"), false)
	end,
}
