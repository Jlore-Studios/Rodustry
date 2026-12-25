--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/cores: the loop that every measurement runs, on one core and on many. It does what the game's flow fields do (src/core/ai/Pathfinder):
-- it takes a tile off a list, reads and writes buffers, and puts tiles back. It has no --!native, so it says what interpreted code takes.
local Work = {}

local SIDE = 128
local costs = buffer.create(SIDE * SIDE * 4)
local weights = buffer.create(SIDE * SIDE * 4)
local list: { number } = table.create(4096, 0)

-- So many tiles. Returns a number that depends on all of them.
function Work.run(steps: number): number
	local head, tail, sum = 0, 1, 0
	list[1] = 77
	for step = 1, steps do
		local tile = list[head + 1]
		head = (head + 1) % 4096
		local cost = buffer.readi32(weights, tile * 4) + 1
		for side = 0, 3 do
			local other = tile + (if side == 0 then 1 elseif side == 1 then SIDE elseif side == 2 then -1 else -SIDE)
			if other >= 0 and other < SIDE * SIDE then
				local new = cost + buffer.readi32(costs, other * 4)
				if side == step % 4 or buffer.readi32(weights, other * 4) > new then
					buffer.writei32(weights, other * 4, new % 1000)
					if side == step % 4 then
						list[tail + 1] = other
						tail = (tail + 1) % 4096
					end
				end
			end
		end
		if head == tail then
			list[tail + 1] = step % (SIDE * SIDE)
			tail = (tail + 1) % 4096
		end
		sum = (sum + cost) % 1000003
	end
	return sum
end

-- How many steps take so many ms here and now, alone.
function Work.steps(ms: number): number
	local best = math.huge
	for _ = 1, 5 do
		local began = os.clock()
		Work.run(4000)
		best = math.min(best, (os.clock() - began) * 1000)
	end
	return math.max(1, math.floor(4000 * ms / best))
end

return Work
