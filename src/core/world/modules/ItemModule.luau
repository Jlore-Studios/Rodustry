--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/modules/ItemModule.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the item store, its flow sampling, and its IO.

-- A class that compartmentalizes compartmentalized tile entity state: the items one Building holds.
--
-- Where the port differs from Java:
-- - total is both a field and a method in Java; here the field is totalField, and total() reads it (CLAUDE.md,
--   rule 3).
-- - has, add, remove and set each cover their overloads in one method: the one-stack forms (by id or by item) take
--   their amount as an optional second argument, an ItemModule reads by its metatable, and any other table reads
--   as a collection (an array or Seq as it is, a single stack wrapped in one). The ItemSeq forms wait for
--   ItemSeq, and get(int) and get(Item) are one method, told apart by the argument.
-- - ItemConsumer and ItemCalculator are functions.
-- - read(read) and read(read, legacy) are one method, read(read, legacy?), as BlockModule's contract says: a nil
--   legacy reads as false.
local Bits = require("../../arc/struct/Bits")
local BlockModule = require("./BlockModule")
local Interval = require("../../arc/util/Interval")
local Num = require("../../java/Num")
local WindowedMean = require("../../arc/math/WindowedMean")

local f32 = Num.f32

local ItemModule = setmetatable({}, BlockModule)
ItemModule.__index = ItemModule

export type ItemModule = typeof(setmetatable({} :: Fields, ItemModule))

type Fields = {
	-- The items held, by id + 1. Every slot is set, so #items is Java's items.length.
	items: { number },
	totalField: number,
	takeRotation: number,
	flow: { any }?,
}

-- Total number of samples of flow rate that are taken.
ItemModule.flowWindowSize = 12
-- Interval between which samples are added to the window, in ticks.
ItemModule.flowPollInterval = 10
-- Visual refresh rate of the value, in ticks. Doesn't affect values, just reduces high-frequency flickering.
ItemModule.flowVisualRefreshInterval = 15

local cacheFlow: { any }?
local cacheSums: { number }?
local displayFlow: { number }?
local cacheBits = Bits.new()
local flowTimer = Interval.new(2)

-- Vars' content, on first use: the loader the items come from.
local function content(): any
	local found = (require :: any)("../../Vars").content
	if found == nil then
		error("ItemModule: not yet ported (content)", 2)
	end
	return found
end

function ItemModule.new(): ItemModule
	local size = content():items().size
	return setmetatable(
		{
			items = table.create(size, 0),
			totalField = 0,
			takeRotation = 0,
			flow = nil,
		} :: Fields,
		ItemModule
	)
end

function ItemModule.copy(self: ItemModule): ItemModule
	local out = ItemModule.new()
	out:set(self)
	return out
end

-- set(other) copies the module; set(item, amount) replaces the stack.
function ItemModule.set(self: ItemModule, a: any, b: number?)
	if b ~= nil then
		self.totalField += b - self.items[a.id + 1]
		self.items[a.id + 1] = b
		return
	end
	local other = a :: ItemModule
	self.totalField = other.totalField
	self.takeRotation = other.takeRotation
	table.move(other.items, 1, #self.items, 1, self.items)
end

function ItemModule.updateFlow(self: ItemModule)
	-- Update the flow at N fps at most.
	if flowTimer:get(1, ItemModule.flowPollInterval) then
		local len = content():items().size
		if #self.items ~= len then
			local resized = table.create(len, 0)
			table.move(self.items, 1, math.min(#self.items, len), 1, resized)
			self.items = resized
		end

		if self.flow == nil or #self.flow ~= len or cacheSums == nil or cacheFlow == nil then
			if cacheFlow == nil or #cacheFlow ~= #self.items then
				local fresh: { any } = {}
				for _ = 1, #self.items do
					table.insert(fresh, WindowedMean.new(ItemModule.flowWindowSize))
				end
				cacheFlow = fresh
				cacheSums = table.create(#self.items, 0)
				displayFlow = table.create(#self.items, -1)
			else
				for _, mean in cacheFlow do
					mean:reset()
				end
				for i = 1, #(cacheSums :: { number }) do
					(cacheSums :: { number })[i] = 0
				end
				cacheBits:clear()

				for i = 1, #(displayFlow :: { number }) do
					(displayFlow :: { number })[i] = -1
				end
			end

			self.flow = cacheFlow
		end

		local updateFlow = flowTimer:get(ItemModule.flowVisualRefreshInterval)

		-- Established above: the poll branch leaves every cache set.
		local flow = self.flow :: { any }
		local sums = cacheSums :: { number }
		local display = displayFlow :: { number }
		for i = 0, len - 1 do
			flow[i + 1]:add(sums[i + 1])
			if sums[i + 1] > 0 then
				cacheBits:set(i)
			end
			sums[i + 1] = 0

			if updateFlow then
				display[i + 1] = flow[i + 1]:hasEnoughData() and f32(flow[i + 1]:mean() / ItemModule.flowPollInterval)
					or -1
			end
		end
	end
end

function ItemModule.stopFlow(self: ItemModule)
	self.flow = nil
end

function ItemModule.length(self: ItemModule): number
	return #self.items
end

-- A specific item's flow rate in items/s; any value < 0 means not ready.
function ItemModule.getFlowRate(self: ItemModule, item: any): number
	return self.flow == nil and -1 or displayFlow ~= nil and displayFlow[item.id + 1] * 60 or -1
end

function ItemModule.hasFlowItem(self: ItemModule, item: any): boolean
	return self.flow ~= nil and cacheBits:get(item.id)
end

function ItemModule.each(self: ItemModule, cons: (any, number) -> ())
	local items = content():items()
	for i = 0, #self.items - 1 do
		if self.items[i + 1] ~= 0 then
			cons(items:get(i), self.items[i + 1])
		end
	end
end

function ItemModule.sum(self: ItemModule, calc: (any, number) -> number): number
	local sum = 0
	local items = content():items()
	for i = 0, #self.items - 1 do
		if self.items[i + 1] > 0 then
			sum += calc(items:get(i), self.items[i + 1])
		end
	end
	return sum
end

-- Java's Math.round(float): the closest int, ties rounding up. Used for the multiplier form.
local function roundFloat(value: number): number
	return Num.toInt(math.floor(f32(value) + 0.5))
end

-- A collection of stacks to iterate: an array or Seq as it is, a single stack wrapped in one.
local function asStacks(stacks: any): any
	if type(stacks) == "table" and stacks.item ~= nil then
		return { stacks }
	end
	return stacks
end

-- has(id) and has(id, amount) read by id; has(item) and has(item, amount) read the item's id; has(stacks) and
-- has(stacks, multiplier) read every stack, scaled when a multiplier is given; has(module) reads the module's
-- totals. The ItemSeq forms wait for ItemSeq.
function ItemModule.has(self: ItemModule, a: any, b: number?): boolean
	if type(a) == "number" then
		return if b == nil then self.items[a + 1] > 0 else self.items[a + 1] >= b
	end
	if getmetatable(a) == ItemModule then
		local other = a :: ItemModule
		for i = 0, #self.items - 1 do
			if not self:has(i, other.items[i + 1]) then
				return false
			end
		end
		return true
	end
	if a.id ~= nil and a.item == nil then
		return if b == nil then self.items[a.id + 1] > 0 else self.items[a.id + 1] >= b
	end
	for _, stack in asStacks(a) do
		local amount = if b == nil then stack.amount else roundFloat(stack.amount * b)
		if not self:has(stack.item, amount) then
			return false
		end
	end
	return true
end

function ItemModule.hasOne(self: ItemModule, stacks: { any }): boolean
	for _, stack in asStacks(stacks) do
		if not self:has(stack.item, 1) then
			return false
		end
	end
	return true
end

function ItemModule.empty(self: ItemModule): boolean
	return self.totalField == 0
end

function ItemModule.total(self: ItemModule): number
	return self.totalField
end

function ItemModule.any(self: ItemModule): boolean
	return self.totalField > 0
end

function ItemModule.first(self: ItemModule): any
	for i = 0, #self.items - 1 do
		if self.items[i + 1] > 0 then
			return content():item(i)
		end
	end
	return nil
end

function ItemModule.take(self: ItemModule): any
	for i = 0, #self.items - 1 do
		local index = i + self.takeRotation
		if index >= #self.items then
			index -= #self.items
		end
		if self.items[index + 1] > 0 then
			self.items[index + 1] -= 1
			self.totalField -= 1
			self.takeRotation = index + 1
			return content():item(index)
		end
	end
	return nil
end

-- get(id) reads by id; get(item) reads the item's id.
function ItemModule.get(self: ItemModule, a: any): number
	if type(a) == "number" then
		return self.items[a + 1]
	end
	return self.items[a.id + 1]
end

-- add(item, amount) and add(id, amount) add one stack; add(stacks) adds every stack; add(module) adds the
-- module's totals. The ItemSeq form waits for ItemSeq.
function ItemModule.add(self: ItemModule, a: any, b: number?)
	if b ~= nil then
		local id = if type(a) == "number" then a else a.id
		self.items[id + 1] += b
		self.totalField += b
		if self.flow ~= nil then
			-- Set with the caches: flow is never set without them.
			(cacheSums :: { number })[id + 1] += b
		end
		return
	end
	if getmetatable(a) == ItemModule then
		local other = a :: ItemModule
		for i = 0, #other.items - 1 do
			self:add(i, other.items[i + 1])
		end
		return
	end
	for _, stack in asStacks(a) do
		self:add(stack.item, stack.amount)
	end
end

-- Adds one item's flow without adding it, for networks that only pass items through.
function ItemModule.handleFlow(self: ItemModule, item: any, amount: number)
	if self.flow ~= nil then
		-- Set with the caches: flow is never set without them.
		(cacheSums :: { number })[item.id + 1] += amount
	end
end

function ItemModule.undoFlow(self: ItemModule, item: any)
	if self.flow ~= nil then
		-- Set with the caches: flow is never set without them.
		(cacheSums :: { number })[item.id + 1] -= 1
	end
end

-- remove(item, amount) removes one stack; remove(stacks) removes every stack, a single stack reading as one.
-- The ItemSeq form waits for ItemSeq.
function ItemModule.remove(self: ItemModule, a: any, b: number?)
	if b ~= nil then
		local id = if type(a) == "number" then a else a.id
		local amount = math.min(b, self.items[id + 1])

		self.items[id + 1] -= amount
		self.totalField -= amount
		return
	end
	for _, stack in asStacks(a) do
		self:remove(stack.item, stack.amount)
	end
end

function ItemModule.clear(self: ItemModule)
	for i = 1, #self.items do
		self.items[i] = 0
	end
	self.totalField = 0
end

function ItemModule.checkArrayCapacity(self: ItemModule, size: number)
	if #self.items ~= size then
		self.items = table.create(size, 0)
	end
	cacheFlow = nil
	cacheSums = nil
	displayFlow = nil
	self.flow = nil
end

function ItemModule.write(self: ItemModule, write: any)
	local amount = 0
	for _, item in self.items do
		if item > 0 then
			amount += 1
		end
	end

	write:s(amount)

	for i = 0, #self.items - 1 do
		if self.items[i + 1] > 0 then
			write:s(i) -- item ID
			write:i(self.items[i + 1]) -- item amount
		end
	end
end

function ItemModule.read(self: ItemModule, read: any, legacy: boolean?)
	-- Just in case, reset items.
	for i = 1, #self.items do
		self.items[i] = 0
	end
	local count = if legacy then read:ub() else read:s()
	self.totalField = 0

	for _ = 1, count do
		local itemid = if legacy then read:ub() else read:s()
		local itemamount = read:i()
		local item = content():item(itemid)
		if item ~= nil then
			self.items[item.id + 1] = itemamount
			self.totalField += itemamount
		end
	end
end

function ItemModule.toString(self: ItemModule): string
	local res = { "ItemModule{" }
	local items = content():items()
	local any = false
	for i = 0, #self.items - 1 do
		if self.items[i + 1] ~= 0 then
			table.insert(res, items:get(i).name .. ":" .. self.items[i + 1] .. ",")
			any = true
		end
	end
	if any then
		res[#res] = string.sub(res[#res], 1, -2)
	end
	table.insert(res, "}")
	return table.concat(res)
end

ItemModule.__tostring = ItemModule.toString

return ItemModule
