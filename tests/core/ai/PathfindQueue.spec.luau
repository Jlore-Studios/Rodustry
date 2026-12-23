--!strict
-- Rodustry: original file (GPL-3.0).
-- PathfindQueue (src/core/ai/PathfindQueue.luau) against Java's: data/upstream/vectors/pathfindqueue.json replays random
-- runs of adds, polls, peeks and clears, and compares the arrays after each.

local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local Num = require("../../../src/core/java/Num")
local PathfindQueue = require("../../../src/core/ai/PathfindQueue")

local cases: any = json.decode(fs.readFile("data/upstream/vectors/pathfindqueue.json"))

return {
	["every operation leaves what Java's leaves"] = function()
		for c, case in cases do
			local queue = if c == 1 then PathfindQueue.new() else PathfindQueue.new(case.capacity)
			for i, step in case.ops do
				local op = step.op
				local at = `case {c}, op {i} ({op[1]})`
				if op[1] == "add" then
					assert.equal(queue:add(op[2], Num.intBitsToFloat(Num.int32(op[3]))), op[4], at)
				elseif op[1] == "poll" then
					assert.equal(queue:poll(), op[2], at)
				elseif op[1] == "peek" then
					assert.equal(queue:peek(), op[2], at)
					assert.equal(queue:empty(), op[3], at)
				else
					queue:clear()
				end
				assert.equal(queue.capacity, step.length, at .. ": length")
				assert.equal(queue.size, #step.queue, at .. ": size")
				for j, want in step.queue do
					assert.equal(buffer.readi32(queue.queue, (j - 1) * 4), want, `{at}: queue[{j - 1}]`)
					assert.equal(buffer.readu32(queue.weights, (j - 1) * 4), step.weights[j], `{at}: weights[{j - 1}]`)
				end
			end
		end
	end,

	["a weight is rounded to a float before it is compared"] = function()
		local queue = PathfindQueue.new()
		queue:add(1, 0.1)
		-- The same float as 0.1's, though a larger double: it stays behind.
		queue:add(2, 0.10000000001)
		queue:add(3, 0.09999999999)
		assert.equal(queue:poll(), 1)
	end,

	["a negative capacity errors, as Java's array does"] = function()
		assert.errors(function()
			PathfindQueue.new(-1)
		end)
	end,
}
