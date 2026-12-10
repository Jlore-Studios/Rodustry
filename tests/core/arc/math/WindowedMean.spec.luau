--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's WindowedMean (src/core/arc/math/WindowedMean.luau). Arc has no test of its own for it, so: scripts of random
-- operations Java ran on a WindowedMean of each window size (data/upstream/vectors/windowedmean.json, from
-- tools/extract/Vectors.java), replayed against the port. Each step's result and the fields after it must be Java's,
-- the floats to the bit, and the port must error where Java threw.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local WindowedMean = require("../../../../src/core/arc/math/WindowedMean")

local vectors = json.decode(fs.readFile("data/upstream/vectors/windowedmean.json"))

local float, same, show = calls.float, calls.same, calls.show

-- The ops whose argument is a float (its bits); get's is an int.
local FLOAT_ARGS = { add = true, fill = true }
-- The ops whose result is a float (its bits), and the one whose result is a float[].
local FLOAT_RESULTS = {
	mean = true,
	rawMean = true,
	oldest = true,
	latest = true,
	standardDeviation = true,
	lowest = true,
	highest = true,
	get = true,
}

local function sameFloats(got: { number }, want: { number }): boolean
	if #got ~= #want then
		return false
	end
	for i, bits in want do
		if not same(got[i], float(bits)) then
			return false
		end
	end
	return true
end

local function where(window: number, step: number, op: string): string
	return `window {window}, step {step} ({op})`
end

return {
	["each script's results and fields are Java's"] = function()
		local ops: { [string]: boolean } = {}
		for _, script in vectors.scripts do
			if script.new == "error" then
				assert.errors(function()
					WindowedMean.new(script.window)
				end, "NegativeArraySizeException")
				continue
			end
			local w = WindowedMean.new(script.window)
			for n, step in script.steps do
				local label = where(script.window, n, step.op)
				ops[step.op] = true
				local args = {}
				for i, v in step.args do
					args[i] = if FLOAT_ARGS[step.op] then float(v) else v
				end
				local method = (WindowedMean :: any)[step.op]
				if step.result == "error" then
					assert.truthy(not pcall(method, w, table.unpack(args)), `{label}: Java threw`)
				else
					local got = method(w, table.unpack(args))
					if FLOAT_RESULTS[step.op] then
						assert.truthy(
							same(got, float(step.result)),
							`{label}: {show(got)}, Java {show(float(step.result))}`
						)
					elseif step.op == "getWindowValues" then
						assert.truthy(sameFloats(got, step.result), `{label}: window values`)
					else
						assert.equal(got, step.result, label)
					end
				end
				assert.truthy(sameFloats(w.values, step.values), `{label}: values`)
				assert.equal(w.addedValues, step.addedValues, `{label}: addedValues`)
				assert.equal(w.lastValue, step.lastValue, `{label}: lastValue`)
				assert.truthy(same(w.meanField, float(step.mean)), `{label}: mean`)
				assert.equal(w.dirty, step.dirty, `{label}: dirty`)
			end
		end
		local missing = {}
		for name, value in WindowedMean do
			if type(value) == "function" and name ~= "new" and not ops[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "WindowedMean methods the scripts never run")
	end,
}
