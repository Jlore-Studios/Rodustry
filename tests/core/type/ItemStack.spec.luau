--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemStack (src/core/type/ItemStack.luau): its constructors and defaults, equality, the varargs makers with
-- Number.intValue's reading of amounts, and mult. The content check (tests/ContentParity.spec.luau) holds the
-- base content's values after init to Java's; the last test holds ItemStacks built from the dump's item references
-- to Java's initialized block entries, through tools/content/parity.

local fs = require("@lune/fs")

local assert = require("../../assert")
local ContentType = require("../../../src/core/ctype/ContentType")
local ItemStack = require("../../../src/core/type/ItemStack")
local Items = require("../../../src/core/content/Items")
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

-- The content the dump names ("item/copper"), as the port holds it.
local function contentOf(ref: string): any
	local typeName, name = string.match(ref, "^([^/]+)/(.+)$")
	return Vars.content:getNamesBy(ContentType[typeName]):get(name)
end

-- The dump's requirement, output or result entries as ItemStacks, the way ContentData.fill sets a ported object's
-- fields: each $ref resolved, each amount kept.
local function stacksOf(value: any, many: boolean): any
	local function one(entry: any): any
		return ItemStack.new(contentOf(entry.item["$ref"]), entry.amount)
	end
	if many then
		local out = {}
		for i, entry in value do
			out[i] = one(entry)
		end
		return out
	end
	return one(value)
end

return {
	["new defaults a nil item to copper and a nil amount to 0"] = function()
		build()
		local plain = ItemStack.new()
		assert.equal(plain.item, Items.copper)
		assert.equal(plain.amount, 0)
		local five = ItemStack.new(nil, 5)
		assert.equal(five.item, Items.copper)
		assert.equal(five.amount, 5)
		local lead = ItemStack.new(Items.lead)
		assert.equal(lead.item, Items.lead)
		assert.equal(lead.amount, 0)
	end,

	["set mutates and returns the stack, copy makes an equal one"] = function()
		build()
		local stack = ItemStack.new(Items.copper, 1)
		assert.truthy(rawequal(stack:set(Items.lead, 2), stack))
		assert.equal(stack.item, Items.lead)
		assert.equal(stack.amount, 2)
		local copy = stack:copy()
		assert.truthy(not rawequal(copy, stack))
		assert.equal(copy.item, Items.lead)
		assert.equal(copy.amount, 2)
		assert.truthy(stack:equalsItemStack(copy) and copy:equalsItemStack(stack))
	end,

	["equalsItemStack compares item and amount, equals takes any object"] = function()
		build()
		local stack = ItemStack.new(Items.copper, 35)
		local same = ItemStack.new(Items.copper, 35)
		assert.truthy(stack:equalsItemStack(same))
		assert.truthy(not stack:equalsItemStack(ItemStack.new(Items.copper, 36)))
		assert.truthy(not stack:equalsItemStack(ItemStack.new(Items.lead, 35)))
		assert.truthy(not stack:equalsItemStack(nil))
		assert.truthy(stack:equals(stack))
		assert.truthy(stack:equals(same), "an equal stack")
		assert.truthy(Obj.equals(stack, same), "through Obj, as the collections call it")
		assert.truthy(not stack:equals(ItemStack.new(Items.copper, 36)))
		assert.truthy(not stack:equals("copper: 35"))
		assert.truthy(not stack:equals(nil))
		assert.truthy(Seq.with(stack):contains(same), "a Seq finds an equal stack")
		assert.truthy(not Seq.with(stack):contains(ItemStack.new(Items.lead, 35)))
	end,

	["mult scales each amount and rounds, leaving the stacks alone"] = function()
		build()
		local stacks = ItemStack.with(Items.copper, 75, Items.lead, 10)
		local doubled = ItemStack.mult(stacks, 2)
		assert.equal(#doubled, 2)
		assert.equal(doubled[1].item, Items.copper)
		assert.equal(doubled[1].amount, 150)
		assert.equal(doubled[2].amount, 20)
		assert.truthy(not rawequal(doubled[1], stacks[1]), "a new stack")
		assert.equal(stacks[1].amount, 75, "the input keeps its amount")
		-- Java's Mathf.round on the exact float product: halves round up, negatives toward zero.
		assert.equal(ItemStack.mult(ItemStack.with(Items.copper, 75), 0.5)[1].amount, 38)
		assert.equal(ItemStack.mult(ItemStack.with(Items.copper, 75), 1.5)[1].amount, 113)
		assert.equal(ItemStack.mult(ItemStack.with(Items.copper, 75), -0.5)[1].amount, -37)
		assert.equal(ItemStack.mult(ItemStack.with(Items.copper, 1), 0.1)[1].amount, 0)
		assert.equal(ItemStack.mult({}, 2), {}, "nothing in, nothing out")
	end,

	["with makes an array and list a Seq of the pairs"] = function()
		build()
		assert.equal(ItemStack.with(), {})
		local stacks = ItemStack.with(Items.copper, 35)
		assert.equal(#stacks, 1)
		assert.equal(stacks[1].item, Items.copper)
		assert.equal(stacks[1].amount, 35)
		local seq = ItemStack.list(Items.copper, 35, Items.lead, 25)
		assert.equal(seq.size, 2)
		assert.equal(seq:get(0).item, Items.copper)
		assert.equal(seq:get(0).amount, 35)
		assert.equal(seq:get(1).item, Items.lead)
		assert.equal(seq:get(1).amount, 25)
		assert.equal(ItemStack.list().size, 0)
	end,

	["an amount reads as Number.intValue: an integer wraps, anything else truncates"] = function()
		build()
		local function amountOf(value: number): number
			return ItemStack.with(Items.copper, value)[1].amount
		end
		assert.equal(amountOf(2 ^ 32), 0, "a Long wraps")
		assert.equal(amountOf(2 ^ 40), 0)
		assert.equal(amountOf(-1), -1)
		assert.equal(amountOf(2.7), 2, "a Float truncates toward zero")
		assert.equal(amountOf(-2.7), -2)
		assert.equal(amountOf(0.5), 0)
		assert.equal(amountOf(-0.0), 0)
		assert.equal(amountOf(2 ^ 52 + 2), 2, "a Long below 2^53 still wraps")
		assert.equal(amountOf(2 ^ 53 - 2), -2)
		assert.equal(amountOf(2 ^ 53), 2147483647, "past 2^53 even an integer reads as a Float")
		assert.equal(amountOf(-(2 ^ 53)), -2147483648)
		assert.equal(amountOf(0 / 0), 0, "NaN is 0")
		assert.equal(amountOf(math.huge), 2147483647, "an infinite Float saturates")
		assert.equal(amountOf(-math.huge), -2147483648)
	end,

	["an odd count errors as Java's array access does"] = function()
		build()
		assert.errors(function()
			ItemStack.with(Items.copper)
		end, "Index 1 out of bounds for length 1")
		assert.errors(function()
			ItemStack.with(Items.copper, 35, Items.lead)
		end, "Index 3 out of bounds for length 3")
		assert.errors(function()
			ItemStack.list(Items.copper)
		end, "Index 1 out of bounds for length 1")
	end,

	["copyArray copies each stack"] = function()
		build()
		local stacks = ItemStack.with(Items.copper, 35, Items.lead, 25)
		local copy = ItemStack.copyArray(stacks)
		assert.equal(#copy, 2)
		assert.truthy(not rawequal(copy[1], stacks[1]))
		assert.truthy(copy[1]:equalsItemStack(stacks[1]))
		assert.truthy(copy[2]:equalsItemStack(stacks[2]))
		assert.equal(ItemStack.copyArray({}), {})
	end,

	["compareTo orders by item, toString names it"] = function()
		build()
		local copper = ItemStack.new(Items.copper, 35)
		local lead = ItemStack.new(Items.lead, 35)
		assert.truthy(Items.copper.id < Items.lead.id, "the dump's ids")
		assert.equal(copper:compareTo(lead), -1)
		assert.equal(lead:compareTo(copper), 1)
		assert.equal(copper:compareTo(ItemStack.new(Items.copper, 1)), 0, "the amount doesn't order")
		assert.equal(Obj.compareTo(copper, lead), -1, "through Obj, as a sort calls it")
		assert.equal(copper:toString(), "copper: 35")
		assert.equal(Obj.toString(lead), "lead: 35")
	end,

	["instanceOf walks the class chain, and empty is a frozen empty array"] = function()
		build()
		local stack = ItemStack.new(Items.copper, 1)
		assert.truthy(ItemStack.instanceOf(stack))
		local Sub = setmetatable({}, ItemStack)
		Sub.__index = Sub
		assert.truthy(ItemStack.instanceOf(setmetatable({}, Sub)), "a subclass instance")
		assert.truthy(not ItemStack.instanceOf(Items.copper))
		assert.truthy(not ItemStack.instanceOf({}))
		assert.truthy(not ItemStack.instanceOf("copper: 1"))
		assert.truthy(not ItemStack.instanceOf(nil))
		assert.truthy(table.isfrozen(ItemStack.empty))
		assert.equal(#ItemStack.empty, 0)
	end,

	["equal stacks hash by identity, as Java's do without a hashCode"] = function()
		build()
		local first = ItemStack.new(Items.copper, 35)
		local second = ItemStack.new(Items.copper, 35)
		assert.truthy(first:equals(second))
		assert.truthy(Obj.hashCode(first) ~= Obj.hashCode(second))
	end,

	["every block requirement, output and result is Java's initialized one"] = function()
		build()
		local decoded = lib.decode(fs.readFile(`{parity.SOURCE}/block.json`))
		local entries = decoded.entries
		local stacks = 0
		for _, entry in entries do
			for _, field in { "requirements", "outputItem", "results" } do
				local expected = entry[field]
				-- outputItem is null (lib.NULL) where the block outputs a liquid or nothing.
				if expected ~= nil and expected ~= lib.NULL then
					local actual = stacksOf(expected, field ~= "outputItem")
					assert.equal(parity.compare(expected, actual), nil, `{entry.name}.{field}`)
					stacks += if field == "outputItem" then 1 else #expected
				end
			end
		end
		assert.equal(#entries, 447, "the dump's blocks")
		assert.equal(stacks, 729, "their ItemStacks")
	end,
}
