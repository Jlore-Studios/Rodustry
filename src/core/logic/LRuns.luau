--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- What the commonest instructions of a program do, made ready once: a processor runs the same few hundred times a second. An instruction's
-- `run` (LExecutor.luau) finds out anew each time what its operation is, and whether what it senses with is an item or a property,
-- though a program doesn't change once it is loaded. Its `ready` does that when the program first runs, and gives a function that does
-- the rest: the same as `run`, which stays as upstream has it. What may change from one time to the next, the variables, is read each
-- time. A program's functions belong to its executor (LExecutor.runs), so nothing here holds a building.
local ConditionOp: any = require("./ConditionOp")
local LAccess: any = require("./LAccess")
local LogicOp: any = require("./LogicOp")
local Obj = require("../java/Obj")
local Senseable = require("./Senseable")

local LRuns = {}

type Run = (self: any, exec: any) -> ()

local noSensed = Senseable.noSensed

-- LExecutor's getNum and putNum, inlined here.
local function getNum(v: any): number
	if v.isobj then
		return if v.objval ~= nil then 1 else 0
	end
	local value: number = v.numval
	-- NaN - NaN and inf - inf are NaN.
	return if value - value == 0 then value else 0
end

local function putNum(v: any, value: number)
	if v.constant then
		return
	end
	local valid = value - value == 0
	if valid then
		v.numval = value
	end
	v.objval = nil
	v.isobj = not valid
end

function LRuns.set(self: any): Run?
	local from, to = self.from, self.to
	return function()
		if to.constant then
			return
		end
		if from.isobj then
			to.isobj = true
			to.objval = from.objval
		else
			local value: number = from.numval
			to.isobj = false
			to.numval = if value - value == 0 then value else 0
		end
	end
end

function LRuns.op(self: any): Run?
	local op, a, b, dest = self.op, self.a, self.b, self.dest
	if op == LogicOp.strictEqual then
		return nil
	elseif op == LogicOp.add then
		return function()
			putNum(dest, getNum(a) + getNum(b))
		end
	elseif op == LogicOp.sub then
		return function()
			putNum(dest, getNum(a) - getNum(b))
		end
	elseif op == LogicOp.mul then
		return function()
			putNum(dest, getNum(a) * getNum(b))
		end
	elseif op.unary then
		local work: (number) -> number = op.function1
		return function()
			putNum(dest, work(getNum(a)))
		end
	end
	local work: (number, number) -> number, ofObjects = op.function2, op.objFunction2
	if ofObjects ~= nil then
		return function()
			if a.isobj and b.isobj then
				putNum(dest, ofObjects(a.objval, b.objval))
			else
				putNum(dest, work(getNum(a), getNum(b)))
			end
		end
	end
	return function()
		putNum(dest, work(getNum(a), getNum(b)))
	end
end

function LRuns.jump(self: any): Run?
	local op, a, b, address = self.op, self.value, self.compare, self.address
	if address == -1 or op == ConditionOp.strictEqual then
		return nil
	elseif op == ConditionOp.always then
		return function(_self: any, exec: any)
			exec.counter.numval = address
		end
	end
	local test: (number, number) -> boolean, ofObjects = op.numFunction, op.objFunction
	return function(_self: any, exec: any)
		local holds
		if ofObjects ~= nil and a.isobj and b.isobj then
			holds = ofObjects(a.objval, b.objval)
		else
			holds = test(getNum(a), getNum(b))
		end
		if holds then
			exec.counter.numval = address
		end
	end
end

-- What a program senses is nearly always a constant: an item, a liquid, or a property.
function LRuns.sense(self: any): Run?
	local from, kind, to, run = self.from, self.type, self.to, self.run
	if not kind.constant or not kind.isobj or kind.objval == nil then
		return nil
	end
	local sense = kind.objval
	local content = Obj.instanceOf(sense, (require :: any)("../ctype/Content"))
	if not content and (type(sense) ~= "table" or LAccess.all[(tonumber(sense.ordinal) or -1) + 1] ~= sense) then
		return nil
	end
	local privileged = not content and sense.privileged
	return function(_self: any, exec: any)
		local target = from.objval
		if not from.isobj or type(target) ~= "table" or kind.objval ~= sense or privileged and not exec.privileged then
			run(self, exec)
			return
		end
		local senseObject = target.senseObject
		if type(senseObject) ~= "function" then
			run(self, exec)
		elseif content then
			putNum(to, target:senseContent(sense))
		else
			local found = senseObject(target, sense)
			if found == noSensed then
				putNum(to, target:sense(sense))
			elseif not to.constant then
				to.objval = found
				to.isobj = true
			end
		end
	end
end

return LRuns
