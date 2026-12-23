--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LogicScript.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an instruction limit in place of the timeout, as the core has no clock.

-- A script run once, start to end. (Upstream: this isn't used in the game yet.)
--
-- The translation: upstream stops a run after 200 ms of real time. The same program has to give the same world
-- everywhere, so a run stops after maxInstructions instructions instead, runLogicScript's default limit.
local LAssembler = require("./LAssembler")
local LExecutor = require("./LExecutor")
local Num = require("../java/Num")

local LogicScript = { maxInstructions = 100000 }
LogicScript.__index = LogicScript

export type LogicScript = typeof(setmetatable(
	{} :: { executor: LExecutor.LExecutor, resetVars: boolean, script: string },
	LogicScript
))

function LogicScript.new(code: string): LogicScript
	local executor = LExecutor.new()
	executor:load(LAssembler.assemble(code, true))
	return setmetatable({ executor = executor, resetVars = false, script = code }, LogicScript)
end

-- Runs the script once. It does not loop. Execution time is limited.
function LogicScript.run(self: LogicScript)
	local executor = self.executor
	--reset every variable to null at the start of execution.
	if self.resetVars then
		for _, v in executor.vars do
			v.isobj = true
			v.objval = nil
		end
	end

	executor.counter:setnum(0)

	local counter = executor.counter
	local instructions = executor.instructions
	local count = 0

	while counter.numval >= 0 and counter.numval < #instructions and not executor.stop do
		counter.isobj = false
		local current = instructions[Num.toInt(counter.numval) + 1]
		counter.numval += 1
		current:run(executor)

		count += 1
		if count >= LogicScript.maxInstructions then
			break
		end
	end
end

return LogicScript
