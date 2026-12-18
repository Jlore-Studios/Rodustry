--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/PayloadStack.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: arrays are Luau arrays; with and list take Luau varargs.

-- A payload content (a block or a unit type) and an amount of it.
--
-- The translation:
-- - PayloadStack(item, amount), PayloadStack(item) and PayloadStack() are new(item?, amount?): a nil item is
--   Blocks.router and a nil amount 1, as the field initializers leave them. The router is read on first use, so
--   a stack made before the content loads holds nil, as Java's reads the unset static then.
-- - with(Object...) and list(Object...) exist to make an array and a Seq of their arguments, so they take Luau
--   varargs (item, amount, item, amount, ...), as ItemStack's do. An amount is read as Number.intValue reads it.
--   An odd count errors as Java's array access does.
-- - hashCode isn't overridden upstream, so equal stacks hash by identity, as Java's do.
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Seq = require("../arc/struct/Seq")

local PayloadStack = {}
PayloadStack.__index = PayloadStack

type Fields = {
	item: any,
	amount: number,
}
export type PayloadStack = typeof(setmetatable({} :: Fields, PayloadStack))

-- PayloadStack(item, amount), PayloadStack(item) and PayloadStack(): a nil item is the router, a nil amount 1.
function PayloadStack.new(item: any?, amount: number?): PayloadStack
	if item == nil then
		-- Blocks, on first use: it loads the content pipeline.
		item = (require :: any)("../content/Blocks").router
	end
	return setmetatable({ item = item, amount = amount or 1 }, PayloadStack)
end

-- Java's ((Number)x).intValue(), as ItemStack's reads it: an integer within 2^53 (not -0) wraps to 32 bits,
-- anything else truncates and saturates.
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

-- with(item, amount, item, amount, ...): an array of stacks.
function PayloadStack.with(...: any): { PayloadStack }
	local n = select("#", ...)
	local items = { ... }
	local stacks = table.create(Num.idiv(n, 2))
	for i = 0, n - 1, 2 do
		stacks[i // 2 + 1] = PayloadStack.new(arg(items, n, i), intValue(arg(items, n, i + 1)))
	end
	return stacks
end

-- list(item, amount, item, amount, ...): a Seq of stacks.
function PayloadStack.list(...: any): any
	local n = select("#", ...)
	local items = { ... }
	local stacks = Seq.new(Num.idiv(n, 2))
	for i = 0, n - 1, 2 do
		stacks:add(PayloadStack.new(arg(items, n, i), intValue(arg(items, n, i + 1))))
	end
	return stacks
end

function PayloadStack.compareTo(self: PayloadStack, stack: PayloadStack): number
	return self.item:compareTo(stack.item)
end

function PayloadStack.equals(self: PayloadStack, o: any): boolean
	return rawequal(self, o) or (PayloadStack.instanceOf(o) and o.amount == self.amount and self.item == o.item)
end

function PayloadStack.toString(self: PayloadStack): string
	return "BlockStack{item=" .. Obj.toString(self.item) .. ", amount=" .. Obj.toString(self.amount) .. "}"
end

-- x instanceof PayloadStack.
function PayloadStack.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while type(class) == "table" do
		if rawequal(class, PayloadStack) then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

return PayloadStack
