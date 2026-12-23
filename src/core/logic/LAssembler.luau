--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LAssembler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- "Compiles" a sequence of statements into instructions.
--
-- The translation: instructions is a Luau array. putConst's Object is a
-- number where Java's is a Number. A hidden constant's name is Java's text of the double.
local Character = require("../java/Character")
local Color = require("../arc/graphics/Color")
local Colors = require("../arc/graphics/Colors")
local JavaString = require("../java/JavaString")
local LParser = require("./LParser")
local LVar = require("./LVar")
local Long = require("../java/Long")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local OrderedMap = require("../arc/struct/OrderedMap")
local Seq = require("../arc/struct/Seq")
local StringBuilder = require("../java/StringBuilder")
local Strings = require("../arc/util/Strings")
local Vars = require("../Vars")

local LAssembler = {}
LAssembler.__index = LAssembler

type Fields = {
	privileged: boolean,
	-- Maps names to variable.
	vars: OrderedMap.OrderedMap,
	-- All instructions to be executed.
	instructions: { any },
}

export type LAssembler = typeof(setmetatable({} :: Fields, LAssembler))

local NAN = 0 / 0

-- Parsers of statements the game doesn't know, by name: each takes the line's tokens, a Luau array.
LAssembler.customParsers = ObjectMap.new()

function LAssembler.new(): LAssembler
	local self = setmetatable({ privileged = false, vars = OrderedMap.new(), instructions = {} } :: Fields, LAssembler)
	--instruction counter
	self:putVar("@counter").isobj = false
	--currently controlled unit
	self:putConst("@unit", nil)
	--reference to self
	self:putConst("@this", nil)
	return self
end

function LAssembler.assemble(data: string?, privileged: boolean): LAssembler
	local asm = LAssembler.new()
	local st = LAssembler.read(data, privileged)

	asm.privileged = privileged

	local instructions = {}
	for _, l in st do
		local instruction = l:build(asm)
		if instruction ~= nil then
			table.insert(instructions, instruction)
		end
	end
	asm.instructions = instructions
	return asm
end

function LAssembler.write(statements: Seq.Seq): string
	local out = StringBuilder.new()
	for _, s in statements do
		s:write(out)
		out:append("\n")
	end

	return out:toString()
end

-- Parses a sequence of statements from a string.
function LAssembler.read(text: string?, privileged: boolean): Seq.Seq
	--don't waste time parsing null/empty text
	if text == nil or text == "" then
		return Seq.new()
	end
	return LParser.new(text, privileged):parse()
end

-- A variable by name. This may be a constant variable referring to a number or object. symbol is the string literal,
-- numeric literal, or variable name. Leading or trailing spaces are not allowed.
function LAssembler.var(self: LAssembler, symbol: string): LVar.LVar
	local constVar = Vars.logicVars:get(symbol, self.privileged)
	if constVar ~= nil then
		return constVar
	end

	--string case
	if #symbol > 1 and string.sub(symbol, 1, 1) == '"' and string.sub(symbol, -1) == '"' then
		return self:putConst("___" .. symbol, LAssembler.unescape(string.sub(symbol, 2, -2)))
	end

	--use a positive invalid number if number might be negative, else use a negative invalid number
	local value = self:parseDouble(symbol)

	if value ~= value then
		return self:putVar(symbol)
	else
		if value == math.huge or value == -math.huge then
			value = 0
		end
		--this creates a hidden const variable with the specified value
		return self:putConst("___" .. Num.doubleToString(value), value)
	end
end

-- Decodes \n, \", \\ and uXXXX escape sequences in a string literal's contents (quotes already stripped).
function LAssembler.unescape(s: string): string
	if string.find(s, "\\", 1, true) == nil then
		return s
	end

	local chars, length = JavaString.toChars(s)
	local out = StringBuilder.new(length)
	local i = 0
	while i < length do
		local c = buffer.readu16(chars, 2 * i)
		if c == 92 and i + 1 < length then
			local next = buffer.readu16(chars, 2 * (i + 1))
			if next == 110 then
				out:appendChar(10)
				i += 2
				continue
			elseif next == 34 or next == 92 then
				out:appendChar(next)
				i += 2
				continue
			elseif next == 117 and i + 5 < length then
				local value = 0
				for j = i + 2, i + 5 do
					local digit = Character.digit(buffer.readu16(chars, 2 * j), 16)
					if digit < 0 then
						error(`NumberFormatException: For input string: "{s}"`, 0)
					end
					value = value * 16 + digit
				end
				out:appendChar(value)
				i += 6
				continue
			end
		end
		out:appendChar(c)
		i += 1
	end
	return out:toString()
end

function LAssembler.parseDouble(self: LAssembler, symbol: string): number
	--fail fast for obvious non-numbers
	if symbol == "" or not self:isNumStart(string.byte(symbol)) then
		return NAN
	end

	--parse hex/binary syntax
	local two, three = string.sub(symbol, 1, 2), string.sub(symbol, 1, 3)
	if two == "0b" then
		return self:parseHexOrBin(false, symbol, true, 2)
	elseif three == "+0b" then
		return self:parseHexOrBin(false, symbol, true, 3)
	elseif three == "-0b" then
		return self:parseHexOrBin(true, symbol, true, 3)
	elseif two == "0x" then
		return self:parseHexOrBin(false, symbol, false, 2)
	elseif three == "+0x" then
		return self:parseHexOrBin(false, symbol, false, 3)
	elseif three == "-0x" then
		return self:parseHexOrBin(true, symbol, false, 3)
	elseif two == "%[" and string.sub(symbol, -1) == "]" and #symbol > 3 then
		return self:parseNamedColor(symbol)
	elseif string.sub(symbol, 1, 1) == "%" then
		local length = JavaString.length(symbol)
		if length == 7 or length == 9 then
			return self:parseColor(symbol)
		end
	end

	return Strings.parseDouble(symbol, NAN)
end

function LAssembler.isNumStart(_self: LAssembler, c: number): boolean
	--note that 'e10' isn't a valid number; '%ffffff' is. Hex numbers start with '0x'.
	return c >= 48 and c <= 57 or c == 46 or c == 45 or c == 43 or c == 37
end

--parses *unsigned* hex or bin number, including negative ones (0xffffffffffffffff as -1)
--detects overflow by input length and uses bit manipulation to avoid signed arithmetics
function LAssembler.parseHexOrBin(
	_self: LAssembler,
	negative: boolean,
	s: string,
	binary: boolean,
	offset: number
): number
	local chars, finish = JavaString.toChars(s)
	if offset >= finish then
		return NAN
	end

	local pos = offset
	while pos < finish and buffer.readu16(chars, 2 * pos) == 48 do
		pos += 1 --skip leading zeros to avoid incorrect overflow detection
	end

	local shift = if binary then 1 else 4
	if finish - pos > 64 // shift then
		return NAN
	end

	local hi, lo = 0, 0
	local radix = bit32.lshift(1, shift)
	while pos < finish do
		local digit = Character.digit(buffer.readu16(chars, 2 * pos), radix)
		if digit < 0 then
			return NAN
		end
		hi, lo = Long.shl(hi, lo, shift)
		lo = bit32.bor(lo, digit)
		pos += 1
	end
	if negative then
		hi, lo = Long.neg(hi, lo)
	end
	return Long.toNumber(hi, lo)
end

function LAssembler.parseColor(_self: LAssembler, symbol: string): number
	local r = Strings.parseInt(symbol, 16, 0, 1, 3)
	local g = Strings.parseInt(symbol, 16, 0, 3, 5)
	local b = Strings.parseInt(symbol, 16, 0, 5, 7)
	local a = if JavaString.length(symbol) == 9 then Strings.parseInt(symbol, 16, 0, 7, 9) else 255

	return Color.toDoubleBitsInt(r, g, b, a)
end

function LAssembler.parseNamedColor(_self: LAssembler, symbol: string): number
	local color = Colors.get(string.sub(symbol, 3, -2))

	return if color == nil then NAN else Color.toDoubleBits(color)
end

-- Adds a constant value by name.
function LAssembler.putConst(self: LAssembler, name: string, value: any): LVar.LVar
	local var = self:putVar(name)
	if type(value) == "number" then
		var.isobj = false
		var.numval = value
		var.objval = nil
	else
		var.isobj = true
		var.objval = value
	end
	var.constant = true
	return var
end

-- Registers a variable name mapping.
function LAssembler.putVar(self: LAssembler, name: string): LVar.LVar
	local existing = self.vars:get(name)
	if existing ~= nil then
		return existing
	end
	--variables are null objects by default
	local var = LVar.new(name)
	var.isobj = true
	self.vars:put(name, var)
	return var
end

function LAssembler.getVar(self: LAssembler, name: string): LVar.LVar?
	return self.vars:get(name)
end

return LAssembler
