--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemModule (src/core/world/modules/ItemModule.luau) against ItemModule.java: the store, its queries and edits,
-- the write/read round-trips (modern and legacy), and the flow sampling under a controlled clock.

local assert = require("../../../assert")
local ByteArrayInputStream = require("../../../../src/core/java/ByteArrayInputStream")
local DataInputStream = require("../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../src/core/java/DataOutputStream")
local ItemModule = require("../../../../src/core/world/modules/ItemModule")
local Reads = require("../../../../src/core/arc/util/io/Reads")
local ReusableByteOutStream = require("../../../../src/core/arc/util/io/ReusableByteOutStream")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")
local Writes = require("../../../../src/core/arc/util/io/Writes")

local built: any = nil
local function setup()
	Vars.init()
	if built == nil then
		Vars.content:createBaseContent()
		built = Vars.content
	else
		Vars.content = built
	end
end

local function copperLead(): (any, any)
	setup()
	return Vars.content:item("copper"), Vars.content:item("lead")
end

local function withTime(fn: () -> ())
	local saved = Time.time
	local ok, err = pcall(fn)
	Time.time = saved
	if not ok then
		error(err, 0)
	end
end

local function writeBytes(mod: any): buffer
	local out = ReusableByteOutStream.new()
	local w = Writes.new(DataOutputStream.new(out))
	mod:write(w)
	return out:toByteArray()
end

local function readBytes(bytes: buffer): any
	return Reads.new(DataInputStream.new(ByteArrayInputStream.new(bytes)))
end

return {
	["new sizes the store to the content, zeroed"] = function()
		setup()
		local mod = ItemModule.new()
		assert.equal(mod:length(), Vars.content:items().size)
		assert.equal(mod:total(), 0)
		assert.equal(mod:empty(), true)
		assert.equal(mod:any(), false)
		assert.equal(mod:first(), nil)
		assert.equal(mod:get(0), 0)
	end,

	["new without content errors, naming content"] = function()
		local V: any = Vars
		local saved = V.content
		V.content = nil
		local ok, err = pcall(ItemModule.new)
		V.content = saved
		assert.truthy(not ok, "expected an error")
		assert.errors(function()
			error(err, 0)
		end, "ItemModule: not yet ported (content)")
	end,

	["the base game's first items are copper and lead"] = function()
		local copper, lead = copperLead()
		assert.equal(copper.name, "copper")
		assert.equal(lead.name, "lead")
		assert.equal(copper.id, 0)
		assert.equal(lead.id, 1)
	end,

	["add, get, has and remove follow the amounts"] = function()
		local copper, lead = copperLead()
		local mod = ItemModule.new()
		mod:add(copper, 10)
		mod:add(lead.id, 4)
		assert.equal(mod:get(copper), 10)
		assert.equal(mod:get(0), 10)
		assert.equal(mod:get(lead), 4)
		assert.equal(mod:total(), 14)
		assert.equal(mod:empty(), false)
		assert.equal(mod:any(), true)
		assert.equal(mod:has(copper), true)
		assert.equal(mod:has(copper, 10), true)
		assert.equal(mod:has(copper, 11), false)
		assert.equal(mod:has(0), true)
		assert.equal(mod:has(0, 10), true)
		assert.equal(mod:has(0, 11), false)
		mod:remove(copper, 3)
		assert.equal(mod:get(copper), 7)
		assert.equal(mod:total(), 11)
		-- Removing more than held empties the stack.
		mod:remove(lead.id, 99)
		assert.equal(mod:get(lead), 0)
		assert.equal(mod:total(), 7)
		-- Setting replaces the stack, moving the total.
		mod:set(copper, 2)
		assert.equal(mod:get(copper), 2)
		assert.equal(mod:total(), 2)
	end,

	["stacks add, remove and match as collections"] = function()
		local copper, lead = copperLead()
		local mod = ItemModule.new()
		mod:add({ { item = copper, amount = 3 }, { item = lead, amount = 5 } })
		assert.equal(mod:total(), 8)
		assert.equal(mod:has({ { item = copper, amount = 3 }, { item = lead, amount = 5 } }), true)
		assert.equal(mod:has({ { item = copper, amount = 4 } }), false)
		-- The multiplier scales each stack, rounding half up as Java's Math.round does.
		assert.equal(mod:has({ { item = copper, amount = 1 } }, 2), true)
		assert.equal(mod:has({ { item = copper, amount = 2 } }, 2), false)
		assert.equal(mod:has({ { item = copper, amount = 2 } }, 1.5), true)
		assert.equal(mod:has({ { item = copper, amount = 3 } }, 1.5), false)
		assert.equal(mod:hasOne({ { item = copper, amount = 99 }, { item = lead, amount = 1 } }), true)
		local empty = ItemModule.new()
		assert.equal(empty:hasOne({ { item = copper, amount = 1 } }), false)
		mod:remove({ { item = copper, amount = 1 }, { item = lead, amount = 2 } })
		assert.equal({ mod:get(copper), mod:get(lead) }, { 2, 3 })
		-- A single stack reads as one.
		mod:remove({ item = copper, amount = 1 })
		assert.equal(mod:get(copper), 1)
		assert.equal(mod:has({ item = lead, amount = 3 }), true)
		mod:add({ item = lead, amount = 2 })
		assert.equal(mod:get(lead), 5)
	end,

	["modules add and match as totals"] = function()
		local copper, lead = copperLead()
		local mod, other = ItemModule.new(), ItemModule.new()
		mod:add(copper, 10)
		other:add(copper, 4)
		other:add(lead, 6)
		assert.equal(mod:has(other), false)
		mod:add(other)
		assert.equal({ mod:get(copper), mod:get(lead) }, { 14, 6 })
		assert.equal(mod:has(other), true)
		local third = ItemModule.new()
		third:add(copper, 14)
		third:add(lead, 6)
		assert.equal(mod:has(third), true)
	end,

	["copy and set duplicate the store"] = function()
		local copper, _ = copperLead()
		local mod = ItemModule.new()
		mod:add(copper, 10)
		local copy = mod:copy()
		assert.equal({ copy:get(copper), copy:total() }, { 10, 10 })
		copy:add(copper, 1)
		assert.equal(mod:get(copper), 10)
		local out = ItemModule.new()
		out:set(copy)
		assert.equal({ out:get(copper), out:total() }, { 11, 11 })
	end,

	["clear empties, and checkArrayCapacity regrows zeroed"] = function()
		local copper, _ = copperLead()
		local mod = ItemModule.new()
		mod:add(copper, 10)
		mod:clear()
		assert.equal(mod:total(), 0)
		assert.equal(mod:first(), nil)
		local size = mod:length()
		mod:checkArrayCapacity(size + 2)
		assert.equal(mod:length(), size + 2)
		assert.equal(mod:get(size + 1), 0)
		mod:checkArrayCapacity(size)
		assert.equal(mod:length(), size)
	end,

	["take walks the ids in order, first returns the lowest"] = function()
		local copper, lead = copperLead()
		local mod = ItemModule.new()
		mod:add(lead, 1)
		mod:add(copper, 2)
		assert.equal(mod:first(), copper)
		assert.equal(mod:take(), copper)
		assert.equal(mod:take(), lead)
		assert.equal(mod:take(), copper)
		assert.equal(mod:take(), nil)
		assert.equal(mod:total(), 0)
	end,

	["each visits the nonzero stacks, sum folds them"] = function()
		local copper, lead = copperLead()
		local mod = ItemModule.new()
		mod:add(copper, 10)
		mod:add(lead, 4)
		local seen = {}
		mod:each(function(item: any, amount: number)
			table.insert(seen, { item.name, amount })
		end)
		assert.equal(seen, { { "copper", 10 }, { "lead", 4 } })
		assert.equal(
			mod:sum(function(item: any, amount: number)
				return (if item == copper then 2 else 3) * amount
			end),
			2 * 10 + 3 * 4
		)
	end,

	["write then read round-trips the nonzero stacks"] = function()
		local copper, lead = copperLead()
		local mod = ItemModule.new()
		mod:add(copper, 300)
		mod:add(lead, 4)
		local back = ItemModule.new()
		back:read(readBytes(writeBytes(mod)))
		assert.equal({ back:get(copper), back:get(lead), back:total() }, { 300, 4, 304 })
		-- Reading resets first.
		back:remove(copper, 300)
		local fuller = ItemModule.new()
		fuller:add(lead, 1)
		back:read(readBytes(writeBytes(fuller)))
		assert.equal({ back:get(copper), back:get(lead) }, { 0, 1 })
	end,

	["read takes Java's legacy bytes, skipping unknown ids"] = function()
		setup()
		local out = ReusableByteOutStream.new()
		local dos = DataOutputStream.new(out)
		local w = Writes.new(dos)
		-- Two stacks: copper x300, then an id no content knows, which Java skips.
		dos:writeByte(2)
		dos:writeByte(0)
		w:i(300)
		dos:writeByte(200)
		w:i(9)
		local mod = ItemModule.new()
		mod:read(readBytes(out:toByteArray()), true)
		local copper = Vars.content:item("copper")
		assert.equal(mod:get(copper), 300)
		assert.equal(mod:total(), 300)
		-- Modern shorts start with a zero byte, which the legacy path reads as a zero count.
		local modernBytes = writeBytes((function()
			local stocked = ItemModule.new()
			stocked:add(copper, 300)
			return stocked
		end)())
		local modern = ItemModule.new()
		modern:read(readBytes(modernBytes), true)
		assert.equal(modern:total(), 0)
	end,

	["the flow samples each poll, reporting per second after a window"] = function()
		local copper, lead = copperLead()
		withTime(function()
			local mod = ItemModule.new()
			-- Before the first poll there is no flow.
			Time.time = 0
			mod:updateFlow()
			assert.equal(mod:getFlowRate(copper), -1)
			assert.equal(mod:hasFlowItem(copper), false)
			-- Ten items a poll for more than a window: six a second.
			for tick = 1, 15 do
				Time.time = tick * 10
				mod:add(copper, 10)
				mod:updateFlow()
			end
			assert.equal(mod:getFlowRate(copper), 60)
			assert.equal(mod:hasFlowItem(copper), true)
			-- An item nothing passed through reads a zero rate, but has no flow item.
			assert.equal(mod:getFlowRate(lead), 0)
			assert.equal(mod:hasFlowItem(lead), false)
			-- Passing items through counts without storing.
			mod:handleFlow(lead, 7)
			mod:undoFlow(lead)
			Time.time = 160
			mod:updateFlow()
			mod:stopFlow()
			assert.equal(mod:getFlowRate(copper), -1)
		end)
	end,

	["toString names the nonzero stacks"] = function()
		local copper, lead = copperLead()
		local mod = ItemModule.new()
		assert.equal(tostring(mod), "ItemModule{}")
		mod:add(lead, 4)
		mod:add(copper, 10)
		assert.equal(tostring(mod), "ItemModule{copper:10,lead:4}")
	end,
}
