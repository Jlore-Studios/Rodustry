--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/LiquidStack.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: overloads renamed (below); arrays are Luau arrays.

-- A liquid and an amount of it.
--
-- The translation:
-- - LiquidStack(liquid, amount) and the serialization constructor LiquidStack() are new(liquid?, amount?): a nil
--   liquid is Liquids.water and a nil amount 0, as either constructor leaves them.
-- - equals(LiquidStack) is equalsLiquidStack, and equals(Object), which Obj.equals and the collections call, keeps
--   its name. hashCode isn't overridden upstream, so equal stacks hash by identity, as Java's do.
-- - with(Object...) and list(Object...) exist to make an array and a Seq of their arguments, so they take Luau
--   varargs (liquid, amount, liquid, amount, ...). An amount is read as Number.floatValue reads it (Num.f32). An odd
--   count errors as Java's array access does.
-- - LiquidStack[] is a Luau array; empty is a frozen empty one. mult's amounts are float products (Num.f32).
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Seq = require("../arc/struct/Seq")

local f32 = Num.f32

local LiquidStack = {}
LiquidStack.__index = LiquidStack

type Fields = {
	liquid: any,
	amount: number,
}
export type LiquidStack = typeof(setmetatable({} :: Fields, LiquidStack))

LiquidStack.empty = table.freeze({}) :: { LiquidStack }

-- LiquidStack(liquid, amount), and LiquidStack(), "serialization only", water and 0.
function LiquidStack.new(liquid: any?, amount: number?): LiquidStack
	if liquid == nil then
		-- Liquids, on first use: it loads the content pipeline.
		liquid = (require :: any)("../content/Liquids").water
	end
	return setmetatable({ liquid = liquid, amount = amount or 0 }, LiquidStack)
end

function LiquidStack.set(self: LiquidStack, liquid: any, amount: number): LiquidStack
	self.liquid = liquid
	self.amount = amount
	return self
end

function LiquidStack.copy(self: LiquidStack): LiquidStack
	return LiquidStack.new(self.liquid, self.amount)
end

-- equals(LiquidStack other).
function LiquidStack.equalsLiquidStack(self: LiquidStack, other: LiquidStack?): boolean
	return other ~= nil and other.liquid == self.liquid and other.amount == self.amount
end

-- Java's items[i] in a varargs array of n values, which throws past its end.
local function arg(items: { any }, n: number, i: number): any
	if i >= n then
		error(`Index {i} out of bounds for length {n}`, 3)
	end
	return items[i + 1]
end

function LiquidStack.mult(stacks: { LiquidStack }, amount: number): { LiquidStack }
	local copy = table.create(#stacks)
	for i = 1, #stacks do
		copy[i] = LiquidStack.new(stacks[i].liquid, f32(f32(stacks[i].amount) * f32(amount)))
	end
	return copy
end

-- with(liquid, amount, liquid, amount, ...): an array of stacks.
function LiquidStack.with(...: any): { LiquidStack }
	local n = select("#", ...)
	local items = { ... }
	local stacks = table.create(Num.idiv(n, 2))
	for i = 0, n - 1, 2 do
		stacks[i // 2 + 1] = LiquidStack.new(arg(items, n, i), f32(arg(items, n, i + 1)))
	end
	return stacks
end

-- list(liquid, amount, liquid, amount, ...): a Seq of stacks.
function LiquidStack.list(...: any): any
	local n = select("#", ...)
	local items = { ... }
	local stacks = Seq.new(Num.idiv(n, 2))
	for i = 0, n - 1, 2 do
		stacks:add(LiquidStack.new(arg(items, n, i), f32(arg(items, n, i + 1))))
	end
	return stacks
end

function LiquidStack.compareTo(self: LiquidStack, liquidStack: LiquidStack): number
	return self.liquid:compareTo(liquidStack.liquid)
end

function LiquidStack.equals(self: LiquidStack, o: any): boolean
	return rawequal(self, o) or (LiquidStack.instanceOf(o) and o.amount == self.amount and self.liquid == o.liquid)
end

function LiquidStack.toString(self: LiquidStack): string
	return "LiquidStack{liquid="
		.. Obj.toString(self.liquid)
		.. ", amount="
		.. Num.floatToString(f32(self.amount))
		.. "}"
end

-- x instanceof LiquidStack.
function LiquidStack.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while type(class) == "table" do
		if rawequal(class, LiquidStack) then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

return LiquidStack
