--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/ItemSeq.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: every overload of a method is one, told apart by its arguments.

-- A count of every item: one slot an item, plus the total. Saves and the campaign keep items this way.
--
-- The translation:
-- - Java's int[] values is a Luau array of the same length, from 1: an item's slot is its id + 1, sized by the content
--   when the ItemSeq is made, as Java's field initializer sizes it. The total field keeps its name: no method shares
--   it. A count and the total are Java's ints, which wrap.
-- - ItemSeq() and ItemSeq(Seq<ItemStack>) are new(stacks?): a Seq's stacks are added in order.
-- - The add, has and remove overloads are one method each, told apart as they run: an item and an amount, a bare item
--   (one of it), an ItemStack, an array of them, an ItemSeq, or an ItemModule (add only), each of the last three by
--   its each of item and amount. ItemModule is required inside add, as the two classes use each other.
-- - add(item, amount) past the array's end does nothing, as Java's guard does ("data patches can change item array
--   length"); the other paths index the array as Java's do and error past its end.
-- - write(json) is JsonSerializable's: json.writeValue(name, value) is Json's writeValueNamed, and the class marks
--   itself ItemSeq[Json.JsonSerializable], as a Poolable class marks itself. read's json goes unused, as
--   upstream's does.
-- - iterator() is toSeq's iterator, as upstream's is, and the for loop over an ItemSeq uses it the same way.
local Item = require("./Item")
local ItemStack = require("./ItemStack")
local Json = require("../arc/util/serialization/Json")
local Num = require("../java/Num")
local Seq = require("../arc/struct/Seq")
local Vars = require("../Vars")

local int32 = Num.int32

local ItemSeq = {}
ItemSeq.__index = ItemSeq
ItemSeq[Json.JsonSerializable] = true

export type ItemSeq = any

-- ItemModule, on first use: the two classes use each other.
local itemModuleClass: any = nil
local function ItemModule(): any
	if itemModuleClass == nil then
		itemModuleClass = (require :: any)("../world/modules/ItemModule")
	end
	return itemModuleClass
end

function ItemSeq.new(stacks: any?): ItemSeq
	local self = setmetatable({}, ItemSeq)
	self.values = table.create(Vars.content:items().size, 0)
	self.total = 0
	if stacks ~= nil then
		stacks:each(function(stack: any)
			self:add(stack)
		end)
	end
	return self
end

function ItemSeq.checkNegative(self: ItemSeq)
	for i = 1, #self.values do
		if self.values[i] < 0 then
			self.values[i] = 0
		end
	end
end

function ItemSeq.copy(self: ItemSeq): ItemSeq
	local out = ItemSeq.new()
	out.total = self.total
	for i = 1, #self.values do
		out.values[i] = self.values[i]
	end
	return out
end

function ItemSeq.each(self: ItemSeq, cons: (any, number) -> ())
	for i = 1, #self.values do
		if self.values[i] ~= 0 then
			cons(Vars.content:item(i - 1), self.values[i])
		end
	end
end

function ItemSeq.clear(self: ItemSeq)
	self.total = 0
	for i = 1, #self.values do
		self.values[i] = 0
	end
end

function ItemSeq.toSeq(self: ItemSeq): any
	local out = Seq.new()
	for i = 1, #self.values do
		if self.values[i] ~= 0 then
			out:add(ItemStack.new(Vars.content:item(i - 1), self.values[i]))
		end
	end
	return out
end

function ItemSeq.toArray(self: ItemSeq): { any }
	local result = {}
	for i = 1, #self.values do
		if self.values[i] ~= 0 then
			table.insert(result, ItemStack.new(Vars.content:item(i - 1), self.values[i]))
		end
	end
	return result
end

function ItemSeq.min(self: ItemSeq, number: number)
	for _, item in Vars.content:items() do
		self:set(item, math.min(self:get(item), number))
	end
end

-- has(item), has(ItemSeq) and has(item, amount): one method told apart by its arguments.
function ItemSeq.has(self: ItemSeq, item: any, amount: number?): boolean
	if amount ~= nil then
		return self.values[item.id + 1] >= amount
	end
	if ItemSeq.instanceOf(item) then
		for i = 1, #self.values do
			if item.values[i] > self.values[i] then
				return false
			end
		end
		return true
	end
	return self.values[item.id + 1] > 0
end

function ItemSeq.get(self: ItemSeq, item: any): number
	return self.values[item.id + 1]
end

function ItemSeq.set(self: ItemSeq, item: any, amount: number)
	self:add(item, amount - self.values[item.id + 1])
end

-- add(ItemModule), add(ItemStack[]), add(ItemSeq), add(ItemStack), add(item) and add(item, amount): one method told
-- apart by its arguments.
function ItemSeq.add(self: ItemSeq, stacks: any, amount: number?)
	if amount ~= nil then
		local item: any = stacks
		if item.id >= #self.values then
			return -- data patches can change item array length
		end
		self.values[item.id + 1] = int32(self.values[item.id + 1] + amount)
		self.total = int32(self.total + amount)
		return
	end
	if ItemModule().instanceOf(stacks) or ItemSeq.instanceOf(stacks) then
		stacks:each(function(item: any, count: number)
			self:add(item, count)
		end)
	elseif ItemStack.instanceOf(stacks) then
		self:add(stacks.item, stacks.amount)
	elseif Item.instanceOf(stacks) then
		self:add(stacks, 1)
	else
		for _, stack in stacks :: { any } do
			self:add(stack)
		end
	end
end

-- remove(ItemStack), remove(item) and remove(item, amount): one method told apart by its arguments.
function ItemSeq.remove(self: ItemSeq, stacks: any, amount: number?)
	if amount ~= nil then
		self:add(stacks, -amount)
	elseif ItemStack.instanceOf(stacks) then
		self:add(stacks.item, -stacks.amount)
	else
		self:add(stacks, -1)
	end
end

function ItemSeq.write(self: ItemSeq, json: any)
	for _, item in Vars.content:items() do
		if self.values[item.id + 1] ~= 0 then
			json:writeValueNamed(item.name, self.values[item.id + 1])
		end
	end
end

function ItemSeq.read(self: ItemSeq, _json: any, jsonData: any)
	self.total = 0
	for _, item in Vars.content:items() do
		self.values[item.id + 1] = jsonData:getInt(item.name, 0)
		self.total = int32(self.total + self.values[item.id + 1])
	end
end

function ItemSeq.toString(self: ItemSeq): string
	-- JsonIO is required here, on use: it needs this class.
	local JsonIO = (require :: any)("../io/JsonIO")
	return JsonIO.print(JsonIO.write(self))
end

function ItemSeq.iterator(self: ItemSeq): any
	return self:toSeq():iterator()
end

ItemSeq.__iter = function(self: ItemSeq): () -> (number?, any)
	return (Seq :: any).__iter(self:toSeq())
end

-- x instanceof ItemSeq.
function ItemSeq.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while type(class) == "table" do
		if rawequal(class, ItemSeq) then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

return ItemSeq
