--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/ItemStack.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: overloads renamed (below); arrays are Luau arrays.

-- An item and an amount of it.
--
-- The translation:
-- - ItemStack(item, amount) and the serialization constructor ItemStack() are new(item?, amount?): a nil item is
--   Items.copper and a nil amount 0, as either constructor leaves them.
-- - equals(ItemStack) is equalsItemStack, and equals(Object), which Obj.equals and the collections call, keeps its
--   name. hashCode isn't overridden upstream, so equal stacks hash by identity, as Java's do.
-- - The static copy(ItemStack[]) shares its name with the instance's copy(): it is copyArray.
-- - with(Object...) and list(Object...) exist to make an array and a Seq of their arguments, so they take Luau varargs
--   (item, amount, item, amount, ...). An amount is read as Number.intValue reads it (Obj's rules: an integer wraps
--   to 32 bits, anything else truncates). An odd count errors as Java's array access does.
-- - ItemStack[] is a Luau array; empty is a frozen empty one.
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Seq = require("../arc/struct/Seq")

local f32 = Num.f32

local ItemStack = {}
ItemStack.__index = ItemStack

type Fields = {
	item: any,
	amount: number,
}
export type ItemStack = typeof(setmetatable({} :: Fields, ItemStack))

ItemStack.empty = table.freeze({}) :: { ItemStack }

local itemsModule: any = nil

-- ItemStack(item, amount), whose nil item is copper, and ItemStack(), "serialization only", copper and 0.
function ItemStack.new(item: any?, amount: number?): ItemStack
	if item == nil then
		-- Items, on first use: it loads the content pipeline.
		if itemsModule == nil then
			itemsModule = (require :: any)("../content/Items")
		end
		item = itemsModule.copper
	end
	return setmetatable({ item = item, amount = amount or 0 }, ItemStack)
end

function ItemStack.set(self: ItemStack, item: any, amount: number): ItemStack
	self.item = item
	self.amount = amount
	return self
end

function ItemStack.copy(self: ItemStack): ItemStack
	return ItemStack.new(self.item, self.amount)
end

-- equals(ItemStack other).
function ItemStack.equalsItemStack(self: ItemStack, other: ItemStack?): boolean
	return other ~= nil and other.item == self.item and other.amount == self.amount
end

-- Java's ((Number)x).intValue(), by Obj's rules for which box a number is: an integer within 2^53 (not -0) is an
-- Integer or a Long, which wraps, and anything else a Float, which truncates and saturates.
local function intValue(x: number): number
	if x == math.floor(x) and math.abs(x) < 2 ^ 53 and (x ~= 0 or 1 / x > 0) then
		return Num.int32(x)
	end
	return Num.toInt(x)
end

-- Java's items[i] in a varargs array of n values, which throws past its end.
local function arg(items: { any }, n: number, i: number): any
	if i >= n then
		error(`Index {i} out of bounds for length {n}`, 3)
	end
	return items[i + 1]
end

function ItemStack.mult(stacks: { ItemStack }, amount: number): { ItemStack }
	local copy = table.create(#stacks)
	for i = 1, #stacks do
		copy[i] = ItemStack.new(stacks[i].item, Mathf.round(f32(f32(stacks[i].amount) * amount)))
	end
	return copy
end

-- with(item, amount, item, amount, ...): an array of stacks.
function ItemStack.with(...: any): { ItemStack }
	local n = select("#", ...)
	local items = { ... }
	local stacks = table.create(Num.idiv(n, 2))
	for i = 0, n - 1, 2 do
		stacks[i // 2 + 1] = ItemStack.new(arg(items, n, i), intValue(arg(items, n, i + 1)))
	end
	return stacks
end

-- list(item, amount, item, amount, ...): a Seq of stacks.
function ItemStack.list(...: any): any
	local n = select("#", ...)
	local items = { ... }
	local stacks = Seq.new(Num.idiv(n, 2))
	for i = 0, n - 1, 2 do
		stacks:add(ItemStack.new(arg(items, n, i), intValue(arg(items, n, i + 1))))
	end
	return stacks
end

-- copy(ItemStack[] stacks).
function ItemStack.copyArray(stacks: { ItemStack }): { ItemStack }
	local out = table.create(#stacks)
	for i = 1, #stacks do
		out[i] = stacks[i]:copy()
	end
	return out
end

function ItemStack.compareTo(self: ItemStack, itemStack: ItemStack): number
	return self.item:compareTo(itemStack.item)
end

function ItemStack.equals(self: ItemStack, o: any): boolean
	return rawequal(self, o) or (ItemStack.instanceOf(o) and o.amount == self.amount and self.item == o.item)
end

function ItemStack.toString(self: ItemStack): string
	return Obj.toString(self.item) .. ": " .. Obj.toString(self.amount)
end

-- x instanceof ItemStack.
function ItemStack.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while type(class) == "table" do
		if rawequal(class, ItemStack) then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

return ItemStack
