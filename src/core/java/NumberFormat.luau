--!strict
-- Rodustry: original file (GPL-3.0).
-- java.text.NumberFormat.getInstance(locale), which MessageFormat writes a number with: "#,##0.###", at most three
-- decimals, rounded half to even, and a separator between each three digits, in the locale's symbols. A number is
-- formatted as Java's double: a float has its double's value, and a whole one reads as the int does.
--
-- The symbols are Java 21's (CLDR 42), from tools/extract/VectorsArc.java, for the languages upstream has a bundle in:
-- a bundle only ever formats in its own locale. Any other language errors "not yet ported".
--
-- Java takes a double's digits from its old FloatingDecimal, not from Double.toString: up to 2^53 those round to three
-- decimals as the exact value does, but past it they are neither the exact value's digits nor the shortest ones
-- (1e23 is 99,999,999,999,999,990,000,000), so large values are written out here as FloatingDecimal does.
local FloatingDecimal = require("./FloatingDecimal")
local Locale = require("./Locale")

local NumberFormat = {}
NumberFormat.__index = NumberFormat

type Symbols = { group: string, decimal: string, minus: string, nan: string }
export type NumberFormat = typeof(setmetatable({} :: { symbols: Symbols }, NumberFormat))

local NBSP, NARROW_NBSP, MINUS = utf8.char(0xa0), utf8.char(0x202f), utf8.char(0x2212)

local function symbols(group: string, decimal: string, minus: string?, nan: string?): Symbols
	return table.freeze({ group = group, decimal = decimal, minus = minus or "-", nan = nan or "NaN" })
end

local COMMAS = symbols(",", ".")
local DOTS = symbols(".", ",")
local SPACES = symbols(NBSP, ",")
local SPACES_MINUS = symbols(NBSP, ",", MINUS)

-- By language, or by language and country where a country's differ.
local SYMBOLS: { [string]: Symbols } = table.freeze({
	[""] = COMMAS,
	be = SPACES,
	bg = SPACES,
	ca = DOTS,
	cs = SPACES,
	da = DOTS,
	de = DOTS,
	en = COMMAS,
	es = DOTS,
	et = SPACES_MINUS,
	eu = symbols(".", ",", MINUS),
	fi = symbols(NBSP, ",", MINUS, "epäluku"),
	fil = COMMAS,
	fr = symbols(NARROW_NBSP, ","),
	hu = SPACES,
	id_ID = DOTS,
	it = DOTS,
	ja = COMMAS,
	ko = COMMAS,
	lt = SPACES_MINUS,
	nl = DOTS,
	nl_BE = DOTS,
	pl = SPACES,
	pt_BR = DOTS,
	pt_PT = SPACES,
	ro = DOTS,
	-- Upstream's joke language, which Java doesn't know: the root's.
	router = COMMAS,
	ru = symbols(NBSP, ",", nil, `не{NBSP}число`),
	sr = DOTS,
	sv = SPACES_MINUS,
	th = COMMAS,
	tk = symbols(NBSP, ",", nil, `san{NBSP}däl`),
	tr = DOTS,
	uk_UA = SPACES,
	vi = DOTS,
	zh_CN = COMMAS,
	zh_TW = symbols(",", ".", nil, "非數值"),
})

function NumberFormat.getInstance(locale: Locale.Locale): NumberFormat
	local found = SYMBOLS[locale:toString()]
	if found == nil then
		error(`Not yet ported: number formats in the locale {locale:toString()}`, 2)
	end
	return setmetatable({ symbols = found }, NumberFormat)
end

-- Natural numbers as arrays of base 10^7 digits, the lowest first, for values past 2^63.
local BASE = 10000000

type Big = { number }

local function bigScale(a: Big, k: number): Big
	local out = table.create(#a + 1)
	local carry = 0
	for i, digit in a do
		local v = digit * k + carry
		out[i] = v % BASE
		carry = v // BASE
	end
	while carry > 0 do
		table.insert(out, carry % BASE)
		carry //= BASE
	end
	return out
end

local function bigPow(base: number, exponent: number): Big
	local out: Big = { 1 }
	for _ = 1, exponent do
		out = bigScale(out, base)
	end
	return out
end

local function bigCompare(a: Big, b: Big): number
	if #a ~= #b then
		return if #a < #b then -1 else 1
	end
	for i = #a, 1, -1 do
		if a[i] ~= b[i] then
			return if a[i] < b[i] then -1 else 1
		end
	end
	return 0
end

local function bigAdd(a: Big, b: Big): Big
	local out = {}
	local carry = 0
	for i = 1, math.max(#a, #b) do
		local v = (a[i] or 0) + (b[i] or 0) + carry
		out[i] = v % BASE
		carry = v // BASE
	end
	if carry > 0 then
		table.insert(out, carry)
	end
	return out
end

-- a - b, for a >= b.
local function bigSub(a: Big, b: Big): Big
	local out = {}
	local borrow = 0
	for i = 1, #a do
		local v = a[i] - (b[i] or 0) - borrow
		borrow = if v < 0 then 1 else 0
		out[i] = v + borrow * BASE
	end
	while #out > 0 and out[#out] == 0 do
		out[#out] = nil
	end
	return out
end

-- A whole number's digits, plus one.
local function increment(digits: string): string
	local rest, digit, nines = string.match(digits, "^(.-)([0-8]?)(9*)$")
	return rest :: string
		.. string.format("%d", (tonumber(digit :: string) or 0) + 1)
		.. string.rep("0", #(nines :: string))
end

-- FloatingDecimal's digits of a double past 2^63, and how many digits its whole part has. It writes digits until what
-- is left is within half the gap to the next double, but always two at least.
local function largeDigits(x: number): (string, number)
	local fraction, exponent = math.frexp(x)
	-- x is mantissa * 2^shift; the value and half the gap are doubled below so the half gap stays whole.
	local mantissa, shift = fraction * 2 ^ 53, exponent - 53
	local two = bigPow(2, shift)
	local value = bigAdd(bigScale(two, mantissa % BASE), {})
	value = bigAdd(value, bigScale(bigScale(two, mantissa // BASE % BASE), BASE))
	value = bigAdd(value, bigScale(bigScale(bigScale(two, mantissa // BASE // BASE), BASE), BASE))
	-- Below a power of two the doubles are half as far apart, and Java takes the smaller gap on both sides.
	local gap = if fraction == 0.5 then two else bigScale(two, 2)
	value = bigScale(value, 4)
	-- The power of ten at or below x.
	local whole = 1
	local unit = bigScale({ 1 }, 4)
	while bigCompare(bigScale(unit, 10), value) <= 0 do
		unit = bigScale(unit, 10)
		whole += 1
	end
	local ten = bigScale(unit, 10)

	local digits: { number } = {}
	local low, high = false, false
	repeat
		local digit = 0
		while bigCompare(value, unit) >= 0 do
			value = bigSub(value, unit)
			digit += 1
		end
		table.insert(digits, digit)
		value = bigScale(value, 10)
		gap = bigScale(gap, 10)
		if #digits > 1 then
			low = bigCompare(value, gap) < 0
			high = bigCompare(bigAdd(value, gap), ten) > 0
		end
	until low or high

	local up = high
	if low and high then
		local half = bigCompare(bigScale(value, 2), ten)
		up = half > 0 or (half == 0 and digits[#digits] % 2 == 1)
	end
	local text = table.concat(digits)
	if up then
		text = increment(text)
		whole += #text - #digits
	end
	return text, whole
end

-- How many of a whole number's last digits FloatingDecimal rounds away, half up, when the doubles near it are 2^gap
-- apart: insignificantDigitsForPow2(gap - 1).
local function insignificantDigits(gap: number): number
	return if gap <= 2 then 0 else math.floor((gap - 1) * math.log10(2))
end

-- A positive finite number's digits before and after the point, at most three after.
local function digitsOf(x: number): (string, string)
	if x < 2 ^ 53 then
		-- FloatingDecimal's digits when three decimals hold them all, and the exact value rounded when they don't. Past
		-- 10^14 a double has fewer than three good decimals, so its digits end before the exact value's would.
		local fixed = string.format("%.3f", x)
		if x >= 2 ^ 43 then
			for decimals = 0, 2 do
				local shorter = string.format(`%.{decimals}f`, x)
				if FloatingDecimal.parseDouble(shorter) == x then
					fixed = shorter
					break
				end
			end
		end
		local whole, decimals = string.match(fixed, "^(%d+)%.?(%d*)$")
		return whole :: string, (string.gsub(decimals :: string, "0+$", ""))
	elseif x < 2 ^ 63 then
		local text = string.format("%.0f", x)
		local _, exponent = math.frexp(x)
		local drop = insignificantDigits(exponent - 1 - 53)
		if drop > 0 then
			local kept = string.sub(text, 1, -drop - 1)
			if (string.byte(text, -drop) :: number) >= 53 then
				kept = increment(kept)
			end
			text = kept .. string.rep("0", drop)
		end
		return text, ""
	end
	local digits, whole = largeDigits(x)
	return digits .. string.rep("0", whole - #digits), ""
end

function NumberFormat.format(self: NumberFormat, x: number): string
	local s = self.symbols
	if x ~= x then
		return s.nan
	end
	local sign = if x < 0 or (x == 0 and 1 / x < 0) then s.minus else ""
	x = math.abs(x)
	if x == math.huge then
		return sign .. "∞"
	end
	local whole, decimals = digitsOf(x)
	local first = (#whole - 1) % 3 + 1
	local groups = { string.sub(whole, 1, first) }
	for i = first + 1, #whole, 3 do
		table.insert(groups, string.sub(whole, i, i + 2))
	end
	return sign .. table.concat(groups, s.group) .. (if decimals == "" then "" else s.decimal .. decimals)
end

return NumberFormat
