--!strict
-- Rodustry: original file (GPL-3.0).
-- Plans (src/core/game/Plans.luau), held to the Queue that it is, through whatever is done to both.
local assert = require("../../assert")
local Plans = require("../../../src/core/game/Plans") :: any
local Queue = require("../../../src/core/arc/struct/Queue") :: any

return {
	["it is a Queue, and knows at which tiles its plans are"] = function()
		local plans, queue = Plans.new(4), Queue.new(4)
		assert.truthy(Queue.instanceOf(plans))
		local seed = 7
		local function pick(from: number, to: number): number
			seed = (seed * 16807) % 2147483647
			return from + seed % (to - from + 1)
		end
		for turn = 1, 3000 do
			local what = pick(1, 12)
			if what <= 6 then
				local plan = { x = pick(-1, 3), y = pick(-1, 3) }
				local add = if what <= 2 then "addFirst" elseif what <= 4 then "addLast" else "add"
				plans[add](plans, plan)
				queue[add](queue, plan)
			elseif what == 12 and turn % 20 == 0 then
				plans:clear()
				queue:clear()
			elseif queue.size > 0 then
				if what == 7 then
					assert.truthy(plans:removeFirst() == queue:removeFirst())
				elseif what == 8 then
					assert.truthy(plans:removeLast() == queue:removeLast())
				elseif what == 9 then
					local index = pick(0, queue.size - 1)
					assert.truthy(plans:removeIndex(index) == queue:removeIndex(index))
				elseif what == 10 then
					local plan = queue:get(pick(0, queue.size - 1))
					assert.truthy(plans:remove(plan, true) and queue:remove(plan, true))
				else
					local x = pick(-1, 3)
					local function there(plan: any): boolean
						return plan.x == x
					end
					assert.equal(plans:removeBoolf(there), queue:removeBoolf(there))
				end
			end
			assert.equal(plans.size, queue.size)
			local at: { [string]: boolean } = {}
			local i = 0
			for _, plan in plans do
				assert.truthy(plan == queue:get(i))
				at[`{plan.x} {plan.y}`] = true
				i += 1
			end
			for x = -1, 3 do
				for y = -1, 3 do
					assert.equal(plans:has(x, y), at[`{x} {y}`] == true)
				end
			end
		end
	end,
}
