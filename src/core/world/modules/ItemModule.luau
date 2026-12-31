--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/modules/ItemModule.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data and storage; writeTo and writeItems are the port's own.

-- A building's item storage: the counts, the flow rates, and the read/write pair saves use.
--
-- The translation:
--   - Java's int[] items is a Luau array of the same length, from 1: an item's slot is its id + 1, and length() is
--     its length. The module's statics (flowWindowSize, the flow caches, the flow timer) are module locals, as
--     Java's are.
--   - The has/add/remove overloads are one method each, told apart as they run: with an amount, an item and an
--     amount (has and remove) or the repeat for add's item form; an ItemModule adds or removes module-wide; an
--     ItemSeq answers by get (has) or by its each of item and amount (add and remove); anything else iterates
--     stacks, one argument a stack per step (a Seq).
--   - has(ItemStack[], float) and the (Item, int) forms share the two-argument shape: an item with a number is a
--     count, an array with one a multiplier.
--   - ItemConsumer and ItemCalculator are Luau functions, taking an item and an amount.
--   - BlockModule's two read forms route through this one read(read, legacy?), nil reading as false, as the header
--     there says.
--   - The total field is totalField, beside total() (PQueue's sizeField), and the empty predicate isEmpty, beside
--     the empty module (CLAUDE.md, rule 3).
--   - getFlowRate multiplies the per-tick mean by 60, as Java's does.
local Bits = require("../../arc/struct/Bits")
local BlockModule = require("./BlockModule")
local ByteArrayOutputStream = require("../../java/ByteArrayOutputStream")
local Idle = require("../../entities/Idle")
local Integer = require("../../java/Integer")
local Interval = require("../../arc/util/Interval")
local Item = require("../../type/Item")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Vars = require("../../Vars")
local WindowedMean = require("../../arc/math/WindowedMean")

local room = ByteArrayOutputStream.room

local ItemModule = setmetatable({}, BlockModule)
ItemModule.__index = ItemModule

export type ItemModule = any

-- Total number of samples of flow rate that are taken.
ItemModule.flowWindowSize = 12
-- Interval between which samples are added to the window, in ticks.
ItemModule.flowPollInterval = 10
-- Visual refresh rate of the value, in ticks. Doesn't affect values, just reduces high-frequency flickering.
ItemModule.flowVisualRefreshInterval = 15

local cacheFlow: { any }? = nil
local cacheSums: { number }? = nil
local displayFlow: { number }? = nil
local cacheBits = Bits.new()
local flowTimer = Interval.new(2)

-- Whether x is an ItemModule.
local function isModule(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ItemModule then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- The buildings that rest until this changes (Idle.luau), or false.
ItemModule.watch = false
-- Those that rest until there is a kind of item in it that wasn't, or none of one that was.
ItemModule.watchKinds = false

local function stirAll(self: any)
	if self.watch then
		Idle.stir(self, true)
	end
	if self.watchKinds then
		Idle.stirKinds(self)
	end
end

-- This many of an item come (or go, less than 0) next. By the item's id, from 1.
local function stirBy(self: any, slot: number, amount: number)
	if self.watch then
		Idle.stir(self, true)
	end
	if self.watchKinds then
		local held = self.items[slot]
		if (held == 0) ~= (held + amount == 0) then
			Idle.stirKinds(self)
		end
	end
end

function ItemModule.new(): ItemModule
	local self = setmetatable({}, ItemModule)
	self.items = table.create(Vars.content:items().size, 0)
	self.totalField = 0
	self.takeRotation = 0
	self.flow = nil
	return self
end

function ItemModule.copy(self: ItemModule): ItemModule
	local out = ItemModule.new()
	out:set(self)
	return out
end

-- set(item, amount) and set(ItemModule): one method told apart by arity.
function ItemModule.set(self: ItemModule, item: any, amount: number?)
	if amount ~= nil then
		-- Logic fills the cores of a team that has all it wants in every tick, and they are full.
		if amount == self.items[item.id + 1] then
			return
		end
		stirBy(self, item.id + 1, amount - self.items[item.id + 1])
		self.totalField = Num.int32(self.totalField + amount - self.items[item.id + 1])
		self.items[item.id + 1] = amount
		return
	end
	stirAll(self)
	local other: ItemModule = item
	self.totalField = other.totalField
	self.takeRotation = other.takeRotation
	for i = 1, #self.items do
		self.items[i] = other.items[i]
	end
end

function ItemModule.updateFlow(self: ItemModule)
	-- update the flow at N fps at most
	if flowTimer:get(1, ItemModule.flowPollInterval) then
		local len = Vars.content:items().size
		if #self.items ~= len then
			local grown: { number } = table.create(len, 0)
			for i = 1, math.min(#self.items, len) do
				grown[i] = self.items[i]
			end
			self.items = grown
		end

		if self.flow == nil or #(self.flow :: { any }) ~= len or cacheSums == nil or cacheFlow == nil then
			local flows: { any } = cacheFlow or {}
			if #flows ~= #self.items then
				flows = {}
				for _ = 1, #self.items do
					table.insert(flows, WindowedMean.new(ItemModule.flowWindowSize))
				end
				cacheFlow = flows
				cacheSums = table.create(#self.items, 0)
				displayFlow = table.create(#self.items, -1)
			else
				for _, mean in flows do
					mean:reset()
				end
				local sums = cacheSums :: { number }
				for i = 1, #sums do
					sums[i] = 0
				end
				cacheBits:clear()
			end

			local shown = displayFlow :: { number }
			for i = 1, #shown do
				shown[i] = -1
			end

			self.flow = cacheFlow
		end

		local sums = cacheSums :: { number }
		local shown = displayFlow :: { number }
		local updateShown = flowTimer:get(ItemModule.flowVisualRefreshInterval)

		for i = 1, #self.items do
			local mean = (self.flow :: { any })[i]
			mean:add(sums[i])
			if sums[i] > 0 then
				cacheBits:set(i - 1)
			end
			sums[i] = 0
			if updateShown then
				shown[i] = if mean:hasEnoughData() then Num.f32(mean:mean() / ItemModule.flowPollInterval) else -1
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

-- @return a specific item's flow rate in items/s; any value < 0 means not ready.
function ItemModule.getFlowRate(self: ItemModule, item: any): number
	local shown = displayFlow
	if self.flow == nil or shown == nil then
		return -1
	end
	return Num.f32(shown[item.id + 1] * 60)
end

function ItemModule.hasFlowItem(self: ItemModule, item: any): boolean
	return self.flow ~= nil and cacheBits:get(item.id)
end

function ItemModule.each(self: ItemModule, cons: (any, number) -> ())
	for i = 1, #self.items do
		if self.items[i] ~= 0 then
			cons(Vars.content:item(i - 1), self.items[i])
		end
	end
end

function ItemModule.sum(self: ItemModule, calc: (any, number) -> number): number
	local sum = 0
	for i = 1, #self.items do
		if self.items[i] > 0 then
			sum = Num.f32(sum + Num.f32(calc(Vars.content:item(i - 1), self.items[i])))
		end
	end
	return sum
end

-- ItemSeq, on first use: the two classes use each other.
local itemSeqClass: any = nil
local function isItemSeq(x: any): boolean
	if itemSeqClass == nil then
		itemSeqClass = (require :: any)("../../type/ItemSeq")
	end
	return itemSeqClass.instanceOf(x)
end

-- has(id), has(item), has(item, amount), has(ItemStack[]), has(ItemSeq), has(Iterable) and has(ItemStack[],
-- multiplier): one method told apart by its arguments. An ItemSeq answers by get; anything else with each iterates
-- stacks; an array iterates them directly.
function ItemModule.has(self: ItemModule, stacks: any, amount: number?): boolean
	local items = self.items
	if amount ~= nil then
		-- of the two, only an item has an id
		local id = (stacks :: any).id
		if id ~= nil then
			return items[id + 1] >= amount
		end
		-- the empty module's, which reads every item as 0, is as long as the content
		local length = if self == ItemModule.empty and #items == 0 then Vars.content:items().size else #items
		for _, stack in stacks :: { any } do
			local itemId = stack.item.id
			if itemId >= length or items[itemId + 1] < Mathf.round(Num.f32(stack.amount * amount)) then
				return false
			end
		end
		return true
	end
	if type(stacks) == "number" then
		return items[stacks + 1] > 0
	end
	if Item.instanceOf(stacks) then
		return items[stacks.id + 1] > 0
	end
	if isItemSeq(stacks) or (type((stacks :: any).get) == "function" and getmetatable(stacks) == nil) then
		-- An ItemSeq: answers by get, upstream's has(ItemSeq). A Seq answers below, by iteration.
		for _, item in Vars.content:items() do
			if not self:has(item, (stacks :: any):get(item)) then
				return false
			end
		end
		return true
	end
	for _, stack in stacks :: { any } do
		if not self:has(stack.item, stack.amount) then
			return false
		end
	end
	return true
end

-- Returns true if this entity has at least one of each item in each stack.
function ItemModule.hasOne(self: ItemModule, stacks: { any }): boolean
	for _, stack in stacks do
		if not self:has(stack.item, 1) then
			return false
		end
	end
	return true
end

-- isEmpty, as the empty predicate: the static empty module keeps its name (CLAUDE.md, rule 3).
function ItemModule.isEmpty(self: ItemModule): boolean
	return self.totalField == 0
end

function ItemModule.total(self: ItemModule): number
	return self.totalField
end

function ItemModule.any(self: ItemModule): boolean
	return self.totalField > 0
end

function ItemModule.first(self: ItemModule): any?
	for i = 1, #self.items do
		if self.items[i] > 0 then
			return Vars.content:item(i - 1)
		end
	end
	return nil
end

function ItemModule.take(self: ItemModule): any?
	for i = 1, #self.items do
		local index = i + self.takeRotation
		if index > #self.items then
			index -= #self.items
		end
		if self.items[index] > 0 then
			stirBy(self, index, -1)
			self.items[index] -= 1
			self.totalField = Num.int32(self.totalField - 1)
			self.takeRotation = index
			return Vars.content:item(index - 1)
		end
	end
	return nil
end

function ItemModule.get(self: ItemModule, item: any): number
	local id = if type(item) == "number" then item else item.id
	return self.items[id + 1]
end

-- What take gives after that many takes and as many adds of what they gave, without a look at it: its rotation goes on
-- as theirs would (Idle.luau).
function ItemModule.turn(self: ItemModule, times: number)
	local held = 0
	for _, count in self.items do
		held += if count > 0 then 1 else 0
	end
	if held == 0 then
		return
	end
	for _ = 1, times % held + (if times >= held then held else 0) do
		self:next()
	end
end

-- The item that take would give next, which stays. A take after it goes on from there.
function ItemModule.next(self: ItemModule): any?
	local items = self.items
	for i = 1, #items do
		local index = i + self.takeRotation
		if index > #items then
			index -= #items
		end
		if items[index] > 0 then
			self.takeRotation = index
			return Vars.content:item(index - 1)
		end
	end
	return nil
end

-- add(Iterable), add(ItemSeq), add(ItemModule) and add(item, amount): one method told apart by its arguments. An
-- ItemSeq answers pairs of item and amount; anything else with each iterates stacks.
function ItemModule.add(self: ItemModule, stacks: any, amount: number?)
	if amount ~= nil then
		self:addAt(stacks.id, amount)
		return
	end
	if isModule(stacks) then
		for i = 0, stacks:length() - 1 do
			self:addAt(i, stacks.items[i + 1])
		end
		return
	end
	local adding: any = stacks
	if type(adding.each) == "function" then
		adding:each(function(item: any, count: number?)
			if count ~= nil then
				self:add(item, count)
			else
				self:add(item.item, item.amount)
			end
		end)
	else
		for _, stack in adding do
			self:add(stack.item, stack.amount)
		end
	end
end

function ItemModule.addAt(self: ItemModule, index: number, amount: number)
	stirBy(self, index + 1, amount)
	self.items[index + 1] += amount
	local total = self.totalField + amount
	-- the amount may be negative: a core that is overfull gets less back than nothing (ConstructBuild.deconstruct)
	self.totalField = if total > Integer.MAX_VALUE or total < Integer.MIN_VALUE then Num.int32(total) else total
	local sums = cacheSums
	if self.flow ~= nil and sums ~= nil then
		sums[index + 1] += amount
	end
end

function ItemModule.handleFlow(self: ItemModule, item: any, amount: number)
	local sums = cacheSums
	if self.flow ~= nil and sums ~= nil then
		sums[item.id + 1] += amount
	end
end

function ItemModule.undoFlow(self: ItemModule, item: any)
	local sums = cacheSums
	if self.flow ~= nil and sums ~= nil then
		sums[item.id + 1] -= 1
	end
end

-- remove(item, amount), remove(ItemStack[]), remove(ItemSeq), remove(Iterable) and remove(ItemStack): one method
-- told apart as add's are, with a bare stack last.
function ItemModule.remove(self: ItemModule, stacks: any, amount: number?)
	if amount ~= nil then
		local item: any = stacks
		local have = math.min(amount, self.items[item.id + 1])
		stirBy(self, item.id + 1, -have)
		self.items[item.id + 1] -= have
		local total = self.totalField - have
		self.totalField = if total < Integer.MIN_VALUE or total > Integer.MAX_VALUE then Num.int32(total) else total
		return
	end
	local s: any = stacks
	if type(s.each) == "function" then
		s:each(function(item: any, count: number?)
			if count ~= nil then
				self:remove(item, count)
			else
				self:remove(item.item, item.amount)
			end
		end)
	elseif s.item ~= nil then
		self:remove(s.item, s.amount)
	else
		for _, stack in s do
			self:remove(stack.item, stack.amount)
		end
	end
end

function ItemModule.clear(self: ItemModule)
	stirAll(self)
	for i = 1, #self.items do
		self.items[i] = 0
	end
	self.totalField = 0
end

function ItemModule.checkArrayCapacity(self: ItemModule, size: number)
	stirAll(self)
	if #self.items ~= size then
		local grown: { number } = table.create(size, 0)
		for i = 1, math.min(#self.items, size) do
			grown[i] = self.items[i]
		end
		self.items = grown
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

-- Not upstream's: what write writes, straight into a ByteArrayOutputStream (BuildingComp.writeAllTo).
function ItemModule.writeTo(self: ItemModule, out: any)
	ItemModule.writeItems(self.items, out)
end

-- The same of amounts by item, for whoever keeps a module's elsewhere (BeltFlow.luau).
function ItemModule.writeItems(items: { number }, out: any)
	local start = room(out, 2 + 6 * #items)
	local buf, at = out.buf, start + 2
	for i, amount in items do
		if amount > 0 then
			-- item ID, item amount
			buffer.writeu16(buf, at, bit32.byteswap(i - 1) // 65536)
			buffer.writeu32(buf, at + 2, bit32.byteswap(amount))
			at += 6
		end
	end
	buffer.writeu16(buf, start, bit32.byteswap((at - start) // 6) // 65536)
	out.count = at
end

function ItemModule.read(self: ItemModule, read: any, legacy: boolean?)
	stirAll(self)
	local useLegacy = if legacy == nil then false else legacy
	for i = 1, #self.items do
		self.items[i] = 0
	end
	local count = if useLegacy then read:ub() else read:s()
	self.totalField = 0
	for _ = 1, count do
		local itemid = if useLegacy then read:ub() else read:s()
		local itemamount = read:i()
		local item = Vars.content:item(itemid)
		if item ~= nil then
			self.items[item.id + 1] = itemamount
			self.totalField = Num.int32(self.totalField + itemamount)
		end
	end
end

function ItemModule.toString(self: ItemModule): string
	local parts = { "ItemModule{" }
	local any = false
	for i = 1, #self.items do
		if self.items[i] ~= 0 then
			table.insert(parts, Vars.content:items():get(i - 1).name .. ":" .. self.items[i] .. ",")
			any = true
		end
	end
	if any then
		parts[#parts] = string.sub(parts[#parts], 1, -2)
	end
	table.insert(parts, "}")
	return table.concat(parts)
end

-- The empty item module: no items, as new makes with no content. Set here, not by new, which reads the content. Every
-- item's amount reads as 0: Java makes this one after the content, with a place for each item.
local none = (setmetatable({}, {
	__index = function(): number
		return 0
	end,
}) :: any) :: { number }
ItemModule.empty = setmetatable({ items = none, totalField = 0, takeRotation = 0, flow = nil }, ItemModule)

function ItemModule.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ItemModule then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ItemModule
