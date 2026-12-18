--!strict
-- Rodustry: original file (GPL-3.0).
-- LiquidStack (src/core/type/LiquidStack.luau): its constructors and defaults, equality, the varargs makers with
-- Number.floatValue's reading of amounts, and mult. The last test holds LiquidStacks built from the dump's liquid
-- references to Java's initialized block entries, through tools/content/parity, as ItemStack's spec holds its.

local fs = require("@lune/fs")

local assert = require("../../assert")
local ContentType = require("../../../src/core/ctype/ContentType")
local LiquidStack = require("../../../src/core/type/LiquidStack")
local Liquids = require("../../../src/core/content/Liquids")
local Obj = require("../../../src/core/java/Obj")
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars")
local lib = require("../../../tools/content/lib")
local parity = require("../../../tools/content/parity")

local built = false
local function build()
	if not built then
		parity.build()
		built = true
	end
end

-- The content the dump names ("liquid/water"), as the port holds it.
local function contentOf(ref: string): any
	local typeName, name = string.match(ref, "^([^/]+)/(.+)$")
	return Vars.content:getNamesBy(ContentType[typeName]):get(name)
end

-- A dump LiquidStack entry as the port's, the way ContentData.fill sets a ported object's fields: its $ref resolved,
-- its amount kept.
local function stackOf(entry: any): any
	return LiquidStack.new(contentOf(entry.liquid["$ref"]), entry.amount)
end

return {
	["new defaults a nil liquid to water and a nil amount to 0"] = function()
		build()
		local plain = LiquidStack.new()
		assert.equal(plain.liquid, Liquids.water)
		assert.equal(plain.amount, 0)
		local five = LiquidStack.new(nil, 5)
		assert.equal(five.liquid, Liquids.water)
		assert.equal(five.amount, 5)
		local slag = LiquidStack.new(Liquids.slag)
		assert.equal(slag.liquid, Liquids.slag)
		assert.equal(slag.amount, 0)
	end,

	["set mutates and returns the stack, copy makes an equal one"] = function()
		build()
		local stack = LiquidStack.new(Liquids.water, 1)
		assert.truthy(rawequal(stack:set(Liquids.slag, 2.5), stack))
		assert.equal(stack.liquid, Liquids.slag)
		assert.equal(stack.amount, 2.5)
		local copy = stack:copy()
		assert.truthy(not rawequal(copy, stack))
		assert.equal(copy.liquid, Liquids.slag)
		assert.equal(copy.amount, 2.5)
		assert.truthy(stack:equalsLiquidStack(copy) and copy:equalsLiquidStack(stack))
	end,

	["equalsLiquidStack compares liquid and amount, equals takes any object"] = function()
		build()
		local stack = LiquidStack.new(Liquids.water, 0.5)
		local same = LiquidStack.new(Liquids.water, 0.5)
		assert.truthy(stack:equalsLiquidStack(same))
		assert.truthy(not stack:equalsLiquidStack(LiquidStack.new(Liquids.water, 0.25)))
		assert.truthy(not stack:equalsLiquidStack(LiquidStack.new(Liquids.slag, 0.5)))
		assert.truthy(not stack:equalsLiquidStack(nil))
		assert.truthy(stack:equals(stack))
		assert.truthy(stack:equals(same), "an equal stack")
		assert.truthy(Obj.equals(stack, same), "through Obj, as the collections call it")
		assert.truthy(not stack:equals(LiquidStack.new(Liquids.water, 0.25)))
		assert.truthy(not stack:equals("water"))
		assert.truthy(not stack:equals(nil))
		assert.truthy(Seq.with(stack):contains(same), "a Seq finds an equal stack")
	end,

	["mult scales each amount as a float product, leaving the stacks alone"] = function()
		build()
		local stacks = LiquidStack.with(Liquids.water, 0.2, Liquids.slag, 1.5)
		local tripled = LiquidStack.mult(stacks, 3)
		assert.equal(#tripled, 2)
		assert.equal(tripled[1].liquid, Liquids.water)
		-- Java's float products: 0.2f * 3f and 1.5f * 3f, to the bit.
		assert.equal(tripled[1].amount, 0.6000000238418579)
		assert.equal(tripled[2].amount, 4.5)
		assert.truthy(not rawequal(tripled[1], stacks[1]), "a new stack")
		assert.equal(stacks[1].amount, 0.20000000298023224, "the input keeps its amount")
		assert.equal(LiquidStack.mult({}, 2), {}, "nothing in, nothing out")
	end,

	["with makes an array and list a Seq of the pairs, amounts as floats"] = function()
		build()
		assert.equal(LiquidStack.with(), {})
		local stacks = LiquidStack.with(Liquids.water, 0.1)
		assert.equal(#stacks, 1)
		assert.equal(stacks[1].liquid, Liquids.water)
		-- Number.floatValue of the double 0.1 is the float 0.1f.
		assert.equal(stacks[1].amount, 0.10000000149011612)
		local seq = LiquidStack.list(Liquids.water, 2, Liquids.slag, 0.5)
		assert.equal(seq.size, 2)
		assert.equal(seq:get(0).liquid, Liquids.water)
		assert.equal(seq:get(0).amount, 2)
		assert.equal(seq:get(1).liquid, Liquids.slag)
		assert.equal(seq:get(1).amount, 0.5)
		assert.equal(LiquidStack.list().size, 0)
	end,

	["an odd count errors as Java's array access does"] = function()
		build()
		assert.errors(function()
			LiquidStack.with(Liquids.water)
		end, "Index 1 out of bounds for length 1")
		assert.errors(function()
			LiquidStack.list(Liquids.water, 1, Liquids.slag)
		end, "Index 3 out of bounds for length 3")
	end,

	["compareTo orders by liquid, toString writes Java's record form"] = function()
		build()
		local water = LiquidStack.new(Liquids.water, 2.5)
		local slag = LiquidStack.new(Liquids.slag, 2.5)
		assert.truthy(Liquids.water.id < Liquids.slag.id, "the dump's ids")
		assert.equal(water:compareTo(slag), -1)
		assert.equal(slag:compareTo(water), 1)
		assert.equal(water:compareTo(LiquidStack.new(Liquids.water, 1)), 0, "the amount doesn't order")
		assert.equal(water:toString(), "LiquidStack{liquid=water, amount=2.5}")
		assert.equal(
			LiquidStack.new(Liquids.water, 0.20000000298023224):toString(),
			"LiquidStack{liquid=water, amount=0.2}"
		)
	end,

	["instanceOf walks the class chain, and empty is a frozen empty array"] = function()
		build()
		local stack = LiquidStack.new(Liquids.water, 1)
		assert.truthy(LiquidStack.instanceOf(stack))
		local Sub = setmetatable({}, LiquidStack)
		Sub.__index = Sub
		assert.truthy(LiquidStack.instanceOf(setmetatable({}, Sub)), "a subclass instance")
		assert.truthy(not LiquidStack.instanceOf(Liquids.water))
		assert.truthy(not LiquidStack.instanceOf({}))
		assert.truthy(not LiquidStack.instanceOf(nil))
		assert.truthy(table.isfrozen(LiquidStack.empty))
		assert.equal(#LiquidStack.empty, 0)
	end,

	["equal stacks hash by identity, as Java's do without a hashCode"] = function()
		build()
		local first = LiquidStack.new(Liquids.water, 0.5)
		local second = LiquidStack.new(Liquids.water, 0.5)
		assert.truthy(first:equals(second))
		assert.truthy(Obj.hashCode(first) ~= Obj.hashCode(second))
	end,

	["every block liquid output is Java's initialized one"] = function()
		build()
		local decoded = lib.decode(fs.readFile(`{parity.SOURCE}/block.json`))
		local entries = decoded.entries
		local stacks = 0
		for _, entry in entries do
			if entry.outputLiquid ~= nil and entry.outputLiquid ~= lib.NULL then
				assert.equal(
					parity.compare(entry.outputLiquid, stackOf(entry.outputLiquid)),
					nil,
					`{entry.name}.outputLiquid`
				)
				stacks += 1
			end
			if entry.outputLiquids ~= nil and entry.outputLiquids ~= lib.NULL then
				-- A $same holds the very outputLiquid stack (ContentData's fill keeps that identity); here its
				-- values are compared, so the alias is expanded to them.
				local expected = {}
				local actual = {}
				for i, stack in entry.outputLiquids do
					local aliased = if stack["$same"] ~= nil then entry.outputLiquid else stack
					expected[i] = aliased
					actual[i] = stackOf(aliased)
					stacks += 1
				end
				assert.equal(parity.compare(expected, actual), nil, `{entry.name}.outputLiquids`)
			end
		end
		assert.equal(#entries, 447, "the dump's blocks")
		assert.equal(stacks, 20, "their LiquidStacks")
	end,
}
