--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemModule (src/core/world/modules/ItemModule.luau): storage, queries, the overloads, flow, and the read/write
-- pair saves use.

local assert = require("../../../assert")
local DataInputStream = require("../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../src/core/java/DataOutputStream")
local Items = require("../../../../src/core/content/Items")
local ItemModule = require("../../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Reads = require("../../../../src/core/arc/util/io/Reads")
local ReusableByteInStream = require("../../../../src/core/arc/util/io/ReusableByteInStream")
local ReusableByteOutStream = require("../../../../src/core/arc/util/io/ReusableByteOutStream")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")
local Writes = require("../../../../src/core/arc/util/io/Writes")

local function loadBase()
	Vars.init()
	Items.load()
end

local function stocked(): any
	loadBase()
	local m = ItemModule.new()
	m:add(Items.copper, 10)
	m:add(Items.lead, 5)
	return m
end

-- A write into bytes, read back by a fresh module.
local function roundTrip(m: any, legacy: boolean?): any
	local out = ReusableByteOutStream.new()
	local w = Writes.new(DataOutputStream.new(out))
	m:write(w)
	local bytes = out:toByteArray()
	local instream = ReusableByteInStream.new()
	instream:setBytes(bytes)
	local back = ItemModule.new()
	back:read(Reads.new(DataInputStream.new(instream)), legacy)
	return back
end

-- An ItemSeq stand-in: answers get, iterates pairs.
local function itemSeq(pairs: { { any } }): any
	return {
		get = function(_self: any, item: any): number
			for _, pair in pairs do
				if pair[1] == item then
					return pair[2]
				end
			end
			return 0
		end,
		each = function(_self: any, cons: (any, number) -> ())
			for _, pair in pairs do
				cons(pair[1], pair[2])
			end
		end,
	}
end

return {
	["new is empty, copy copies, and set sets"] = function()
		loadBase()
		local m = ItemModule.new()
		assert.equal(m:length(), Vars.content:items().size)
		assert.equal(m:isEmpty(), true)
		assert.equal(m:any(), false)
		assert.equal(m:total(), 0)
		assert.equal(m:get(Items.copper), 0)
		assert.truthy(ItemModule.instanceOf(m))
		assert.equal(ItemModule.empty:get(Items.copper), 0)
		assert.equal(ItemModule.empty:has(Items.copper, 1), false)
		assert.equal(ItemModule.empty:has(Items.copper, 0), true)

		m:set(Items.copper, 7)
		assert.equal(m:get(Items.copper), 7)
		assert.equal(m:total(), 7)
		assert.equal(m:isEmpty(), false)

		local out: any = m:copy()
		assert.truthy(out ~= m)
		assert.equal(out:get(Items.copper), 7)
		assert.equal(out:total(), 7)
		out:set(Items.copper, 1)
		assert.equal(m:get(Items.copper), 7)

		local other = ItemModule.new()
		other:set(m)
		assert.equal(other:get(Items.copper), 7)
		assert.equal(other:total(), 7)
	end,

	["add gets, removes clamp, and the totals follow"] = function()
		local m = stocked()
		assert.equal(m:get(Items.copper), 10)
		assert.equal(m:get(0), 10)
		assert.equal(m:total(), 15)

		m:remove(Items.copper, 3)
		assert.equal(m:get(Items.copper), 7)
		m:remove(Items.copper, 100)
		assert.equal(m:get(Items.copper), 0)
		assert.equal(m:total(), 5)

		m:clear()
		assert.equal(m:total(), 0)
		assert.equal(m:isEmpty(), true)

		m:add(Items.copper, 4)
		m:add(Items.copper, 6)
		assert.equal(m:get(Items.copper), 10)
	end,

	["has reads ids, items, stacks, multipliers and ones"] = function()
		local m = stocked()
		assert.equal(m:has(0), true)
		assert.equal(m:has(1), true)
		assert.equal(m:has(2), false)
		assert.equal(m:has(Items.copper), true)
		assert.equal(m:has(Items.copper, 10), true)
		assert.equal(m:has(Items.copper, 11), false)
		assert.equal(m:has({ ItemStack.new(Items.copper, 5), ItemStack.new(Items.lead, 5) }), true)
		assert.equal(m:has({ ItemStack.new(Items.copper, 11) }), false)
		assert.equal(m:has({ ItemStack.new(Items.copper, 5) }, 2), true)
		assert.equal(m:has({ ItemStack.new(Items.copper, 6) }, 2), false)
		assert.equal(m:hasOne({ ItemStack.new(Items.copper, 1) }), true)
		assert.equal(m:hasOne({ ItemStack.new(Items.thorium, 1) }), false)
		assert.equal(m:has(itemSeq({ { Items.copper, 5 } })), true)
		assert.equal(m:has(itemSeq({ { Items.copper, 11 } })), false)
		assert.equal(m:has(Seq.with(ItemStack.new(Items.lead, 5))), true)
		assert.equal(m:has(Seq.with(ItemStack.new(Items.lead, 6))), false)
	end,

	["add and remove take modules, seqs and stacks"] = function()
		loadBase()
		local m = ItemModule.new()
		m:add(Seq.with(ItemStack.new(Items.copper, 3), ItemStack.new(Items.lead, 2)))
		assert.equal(m:get(Items.copper), 3)
		assert.equal(m:get(Items.lead), 2)

		m:add(itemSeq({ { Items.copper, 4 } }))
		assert.equal(m:get(Items.copper), 7)

		local other = ItemModule.new()
		other:add(Items.copper, 1)
		m:add(other)
		assert.equal(m:get(Items.copper), 8)

		m:remove(Seq.with(ItemStack.new(Items.copper, 3)))
		assert.equal(m:get(Items.copper), 5)
		m:remove(itemSeq({ { Items.copper, 2 } }))
		assert.equal(m:get(Items.copper), 3)
		m:remove(ItemStack.new(Items.copper, 1))
		assert.equal(m:get(Items.copper), 2)
		m:remove({ ItemStack.new(Items.copper, 2), ItemStack.new(Items.lead, 2) })
		assert.equal(m:get(Items.copper), 0)
		assert.equal(m:get(Items.lead), 0)
	end,

	["first, take, each, sum and toString"] = function()
		local m = stocked()
		assert.truthy(m:first() == Items.copper)
		assert.truthy(m:take() == Items.copper)
		assert.equal(m:get(Items.copper), 9)

		local seen = {}
		m:each(function(item: any, amount: number)
			seen[item.name] = amount
		end)
		assert.equal(seen, { copper = 9, lead = 5 })

		assert.equal(
			m:sum(function(_item: any, amount: number)
				return amount * 2
			end),
			28
		)
		assert.equal(m:toString(), "ItemModule{copper:9,lead:5}")

		m:clear()
		assert.equal(m:first(), nil)
		assert.equal(m:take(), nil)
		assert.equal(m:toString(), "ItemModule{}")
	end,

	["take rotates past empty slots"] = function()
		loadBase()
		local m = ItemModule.new()
		m:add(Items.lead, 1)
		assert.truthy(m:take() == Items.lead)
		assert.equal(m:take(), nil)
	end,

	["checkArrayCapacity grows, shrinks and stops the flow"] = function()
		loadBase()
		local m = ItemModule.new()
		m:add(Items.copper, 9)
		m:checkArrayCapacity(30)
		assert.equal(m:length(), 30)
		assert.equal(m:get(Items.copper), 9)
		m:checkArrayCapacity(2)
		assert.equal(m:length(), 2)
		assert.equal(m:get(Items.copper), 9)
		m:stopFlow()
	end,

	["flow rates run per second once the window fills"] = function()
		loadBase()
		local oldTime = Time.time
		Time.time = 0
		local ok, err = pcall(function()
			local m = ItemModule.new()
			local copper = Items.copper
			m:updateFlow()
			assert.equal(m.flow, nil)

			m:add(copper, 5)
			Time.time = 10
			m:updateFlow()
			assert.truthy(m.flow ~= nil)
			assert.equal(m:getFlowRate(copper), -60)

			m:add(copper, 30)
			m:handleFlow(copper, 0)
			Time.time = 20
			m:updateFlow()
			assert.equal(m:hasFlowItem(copper), true)
			assert.equal(m:getFlowRate(copper), -60)

			for t = 30, 120, 10 do
				Time.time = t
				m:add(copper, 30)
				m:updateFlow()
			end

			Time.time = 220
			m:add(copper, 30)
			m:updateFlow()
			-- A full window of 30s: 30 a tick is 3 a tick displayed, 180 a second.
			assert.equal(m:getFlowRate(copper), 180)

			m:undoFlow(copper)
			m:stopFlow()
			assert.equal(m:getFlowRate(copper), -1)
			assert.equal(m:hasFlowItem(copper), false)
		end)
		Time.time = oldTime
		if not ok then
			error(err, 0)
		end
	end,

	["write and read round-trip, skipping the unknown"] = function()
		local m = stocked()
		local back: any = roundTrip(m)
		assert.equal(back:get(Items.copper), 10)
		assert.equal(back:get(Items.lead), 5)
		assert.equal(back:total(), 15)

		local out = ReusableByteOutStream.new()
		local w = Writes.new(DataOutputStream.new(out))
		w:b(2)
		w:b(0)
		w:i(10)
		w:b(1)
		w:i(5)
		local bytes = out:toByteArray()
		local instream = ReusableByteInStream.new()
		instream:setBytes(bytes)
		local legacy: any = ItemModule.new()
		legacy:read(Reads.new(DataInputStream.new(instream)), true)
		assert.equal(legacy:get(Items.copper), 10)
		assert.equal(legacy:get(Items.lead), 5)

		m:clear()
		local cleared: any = roundTrip(m)
		assert.equal(cleared:total(), 0)
		assert.equal(cleared:isEmpty(), true)
	end,

	-- A core that its team's rules keep full (fillItems) holds half of an int's range of each item, so its total
	-- goes round: parity's made-up worlds hold it to Java's.
	["the total wraps as an int does"] = function()
		loadBase()
		local half = 1073741823
		local m: any = ItemModule.new()
		for _, item in { Items.copper, Items.lead, Items.graphite } do
			m:set(item, half)
		end
		assert.equal(m:total(), -1073741827)
		assert.equal(m:any(), false)
		assert.equal((roundTrip(m) :: any):total(), -1073741827)

		m:add(Items.titanium, half)
		assert.equal(m:total(), -4)
		m:remove(Items.titanium, half)
		assert.equal(m:total(), -1073741827)
		m:add(Items.titanium, half)
		m:add(Items.scrap, half)
		m:add(Items.coal, half)
		assert.equal(m:total(), 2147483642)
		m:add(Items.sand, 6)
		assert.equal(m:total(), -2147483648)
		m:take()
		assert.equal(m:total(), 2147483647)
	end,

	-- Who takes a block apart gives such a core the room it has for each item, and that is less than nothing.
	["the total wraps when less than nothing is added or removed"] = function()
		loadBase()
		local half = 1073741823
		local m: any = ItemModule.new()
		for _, item in { Items.copper, Items.lead, Items.graphite } do
			m:set(item, half)
		end
		m:add(Items.lead, -half)
		assert.equal(m:total(), 2147483646)
		m:add(Items.coal, -5)
		m:add(Items.sand, 6)
		assert.equal(m:total(), 2147483647)
		m:remove(Items.coal, 10)
		assert.equal(m:get(Items.coal), 0)
		assert.equal(m:total(), -2147483644)
	end,
}
