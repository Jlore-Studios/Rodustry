--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemSeq (src/core/type/ItemSeq.luau): the counts and their total, the overloads, conversion to stacks, the
-- ItemModule pairings, and the Json write/read pair saves and campaign state use.

local assert = require("../../assert")
local ItemModule = require("../../../src/core/world/modules/ItemModule")
local ItemSeq = require("../../../src/core/type/ItemSeq")
local ItemStack = require("../../../src/core/type/ItemStack")
local Items = require("../../../src/core/content/Items")
local Json = require("../../../src/core/arc/util/serialization/Json")
local JsonReader = require("../../../src/core/arc/util/serialization/JsonReader")
local JsonWriter = require("../../../src/core/arc/util/serialization/JsonWriter")
local Seq = require("../../../src/core/arc/struct/Seq")
local Vars = require("../../../src/core/Vars")

local function build()
	Vars.init()
	Items.load()
end

local function stocked(): any
	build()
	local seq = ItemSeq.new()
	seq:add(Items.copper, 10)
	seq:add(Items.lead, 5)
	return seq
end

return {
	["new is empty, one slot an item"] = function()
		build()
		local seq = ItemSeq.new()
		assert.equal(#seq.values, Vars.content:items().size)
		assert.equal(seq.total, 0)
		assert.equal(seq:get(Items.copper), 0)
		assert.equal(seq:has(Items.copper), false)
		assert.truthy(ItemSeq.instanceOf(seq))
		assert.equal(seq:toArray(), {})
		assert.equal(seq:toSeq().size, 0)
	end,

	["add, set and remove keep the total, and may go negative"] = function()
		local seq = stocked()
		assert.equal(seq.total, 15)
		seq:add(Items.copper)
		assert.equal(seq:get(Items.copper), 11)
		seq:remove(Items.copper)
		seq:remove(Items.copper, 4)
		assert.equal(seq:get(Items.copper), 6)
		seq:remove(ItemStack.new(Items.lead, 7))
		assert.equal(seq:get(Items.lead), -2)
		assert.equal(seq.total, 4)

		seq:set(Items.lead, 3)
		assert.equal(seq:get(Items.lead), 3)
		assert.equal(seq.total, 9)

		-- checkNegative zeroes the slots and leaves the total, as upstream's does.
		seq:remove(Items.lead, 5)
		seq:checkNegative()
		assert.equal(seq:get(Items.lead), 0)
		assert.equal(seq.total, 4)

		seq:clear()
		assert.equal(seq.total, 0)
		assert.equal(seq:get(Items.copper), 0)
	end,

	["the stack, array, Seq and ItemSeq forms of add"] = function()
		build()
		local seq = ItemSeq.new(Seq.with(ItemStack.new(Items.copper, 3), ItemStack.new(Items.lead, 2)))
		assert.equal(seq:get(Items.copper), 3)
		assert.equal(seq:get(Items.lead), 2)
		assert.equal(seq.total, 5)

		seq:add(ItemStack.new(Items.copper, 1))
		seq:add({ ItemStack.new(Items.copper, 1), ItemStack.new(Items.thorium, 4) })
		assert.equal(seq:get(Items.copper), 5)
		assert.equal(seq:get(Items.thorium), 4)

		local other = ItemSeq.new()
		other:add(Items.copper, 10)
		other:add(Items.lead, -1)
		seq:add(other)
		assert.equal(seq:get(Items.copper), 15)
		assert.equal(seq:get(Items.lead), 1)
	end,

	["has reads an item, an amount and another ItemSeq"] = function()
		local seq = stocked()
		assert.equal(seq:has(Items.copper), true)
		assert.equal(seq:has(Items.thorium), false)
		assert.equal(seq:has(Items.copper, 10), true)
		assert.equal(seq:has(Items.copper, 11), false)

		local want = ItemSeq.new()
		want:add(Items.copper, 10)
		want:add(Items.lead, 5)
		assert.equal(seq:has(want), true)
		want:add(Items.lead, 1)
		assert.equal(seq:has(want), false)
	end,

	["copy copies, each visits the nonzero, and the stacks convert both ways"] = function()
		local seq = stocked()
		seq:add(Items.thorium, -1)

		local copy: any = seq:copy()
		assert.truthy(copy ~= seq)
		assert.equal(copy.total, seq.total)
		assert.equal(copy:get(Items.thorium), -1)
		copy:add(Items.copper, 1)
		assert.equal(seq:get(Items.copper), 10)

		local seen = {}
		seq:each(function(item: any, amount: number)
			seen[item.name] = amount
		end)
		assert.equal(seen, { copper = 10, lead = 5, thorium = -1 })

		local array = seq:toArray()
		assert.equal(#array, 3)
		assert.equal(array[1].item, Items.copper)
		assert.equal(array[1].amount, 10)
		assert.equal(array[3].item, Items.thorium)
		assert.equal(array[3].amount, -1)

		local asSeq = seq:toSeq()
		assert.equal(asSeq.size, 3)
		assert.equal(asSeq:get(1).item, Items.lead)

		local names = {}
		for _, stack in seq do
			table.insert(names, stack.item.name)
		end
		assert.equal(names, { "copper", "lead", "thorium" })

		local it = seq:iterator()
		assert.truthy(it:hasNext())
		assert.equal(it:next().item, Items.copper)
	end,

	["min caps every item"] = function()
		local seq = stocked()
		seq:min(6)
		assert.equal(seq:get(Items.copper), 6)
		assert.equal(seq:get(Items.lead), 5)
		assert.equal(seq.total, 11)
	end,

	["an ItemModule and an ItemSeq add, hold and take from each other"] = function()
		build()
		local seq = stocked()
		local m = ItemModule.new()
		m:add(Items.copper, 20)

		assert.equal(m:has(seq), false, "no lead held")
		m:add(seq)
		assert.equal(m:get(Items.copper), 30)
		assert.equal(m:get(Items.lead), 5)
		assert.equal(m:has(seq), true)

		m:remove(seq)
		assert.equal(m:get(Items.copper), 20)
		assert.equal(m:get(Items.lead), 0)

		local fromModule = ItemSeq.new()
		fromModule:add(m)
		assert.equal(fromModule:get(Items.copper), 20)
		assert.equal(fromModule.total, 20)
	end,

	["the Json pair writes the held items and reads them back"] = function()
		local seq = stocked()
		local json = Json.new(JsonWriter.OutputType.json)
		assert.equal(json:toJson(seq, ItemSeq), '{"copper":10,"lead":5}')

		local value = JsonReader.new():parse("{copper:3,thorium:7}")
		local back = ItemSeq.new()
		back:add(Items.lead, 9)
		back:read(json, value)
		assert.equal(back:get(Items.copper), 3)
		assert.equal(back:get(Items.thorium), 7)
		assert.equal(back:get(Items.lead), 0, "unwritten items read as 0")
		assert.equal(back.total, 10)
	end,

	["add past the array's end does nothing, as Java's guard does"] = function()
		local seq = stocked()
		seq:add({ id = #seq.values }, 5)
		seq:add({ id = #seq.values + 3 }, 5)
		assert.equal(seq.total, 15)
		assert.equal(#seq.values, Vars.content:items().size)
	end,

	["only an ItemSeq is an instance of it"] = function()
		assert.equal(ItemSeq.instanceOf(stocked()), true)
		assert.equal(ItemSeq.instanceOf({}), false)
		assert.equal(ItemSeq.instanceOf("copper"), false)
	end,

	["toString is its Json, printed"] = function()
		assert.equal(stocked():toString(), "{\ncopper: 10\nlead: 5\n}")
	end,
}
