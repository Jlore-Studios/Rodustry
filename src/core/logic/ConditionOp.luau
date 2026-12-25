--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/ConditionOp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants, each with its functions; test takes the constant first.

-- The conditions of a jump or select instruction. function takes both numbers (a Luau keyword, so it is
-- numFunction) and objFunction, which only equal and notEqual have, both objects. all is values(), by ordinal.
local Structs = require("../arc/util/Structs")

export type ConditionOp = {
	name: string,
	ordinal: number,
	symbol: string,
	numFunction: (number, number) -> boolean,
	objFunction: ((any, any) -> boolean)?,
	test: (ConditionOp, any, any) -> boolean,
}

local all: { ConditionOp } = {}
local ConditionOp: { [string]: any } = {}

-- LVar.num, inlined here.
local function num(v: any): number
	if v.isobj then
		return if v.objval ~= nil then 1 else 0
	end
	local value = v.numval
	-- NaN - NaN and inf - inf are NaN.
	return if value - value == 0 then value else 0
end

-- op:test(va, vb): whether the condition holds for two variables.
local function test(self: ConditionOp, va: any, vb: any): boolean
	if self == ConditionOp.strictEqual then
		return va.isobj == vb.isobj
			and ((va.isobj and Structs.eq(va.objval, vb.objval)) or (not va.isobj and va.numval == vb.numval))
	end
	if self.objFunction ~= nil and va.isobj and vb.isobj then
		--use object function if both are objects
		return self.objFunction(va.objval, vb.objval)
	end
	return self.numFunction(num(va), num(vb))
end

local function add(name: string, symbol: string, fn: (number, number) -> boolean, objFn: ((any, any) -> boolean)?)
	local op: any = { name = name, ordinal = #all, symbol = symbol, numFunction = fn, objFunction = objFn, test = test }
	table.insert(all, table.freeze(op))
	ConditionOp[name] = op
end

add("equal", "==", @native function(a, b)
	return math.abs(a - b) < 0.000001
end, function(a, b)
	return Structs.eq(a, b)
end)
add("notEqual", "not", function(a, b)
	return math.abs(a - b) >= 0.000001
end, function(a, b)
	return not Structs.eq(a, b)
end)
add("lessThan", "<", @native function(a, b)
	return a < b
end)
add("lessThanEq", "<=", function(a, b)
	return a <= b
end)
add("greaterThan", ">", function(a, b)
	return a > b
end)
add("greaterThanEq", ">=", function(a, b)
	return a >= b
end)
add("strictEqual", "===", function(_a, _b)
	return false
end)
add("always", "always", function(_a, _b)
	return true
end)

ConditionOp.all = table.freeze(all)

return table.freeze(ConditionOp)
