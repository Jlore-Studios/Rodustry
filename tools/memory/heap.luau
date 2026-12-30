--!strict
-- Rodustry: original file (GPL-3.0).
-- How much Luau has in use, once what nobody holds is gone. Lune can't have its collector run ("collect" is not among what
-- collectgarbage takes), so this makes garbage until the collector has gone over everything.
local heap = {}

-- The collector does a step for each piece that is made, however large that is, and a step frees some 2 KB: with larger pieces
-- than this the garbage grows faster than it goes.
local PIECE, EACH = 512, 1000
-- More garbage than any cycle takes, in KB: 2 GB, and so many times what was in use before.
local MOST, TIMES = 2 * 1048576, 16
-- Without an end, a mistake here takes all of the machine's memory. So it ends as well where more than heap.most is in use.
-- While the collector goes over a heap the garbage grows by up to as much as the heap has: 1.6 GB were seen over 2 GB. So there is
-- room for that and GROWS, in KB. CEILING is the end for any heap: half of what CI's machines have.
local GROWS, CEILING = 2 * 1048576, 8 * 1048576

-- How much may be in use, in KB, while the collector goes over what was before.
function heap.most(before: number): number
	return math.min(2 * before + GROWS, CEILING)
end

-- Makes garbage until a table that nobody holds is gone, which takes the collector to the end of a cycle, and returns the
-- least that was in use meanwhile, in KB: the collector frees after it has marked, so that is where the one before it ended.
local function cycle(): number
	local gone: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	gone[{}] = true
	local before = gcinfo() :: number
	local least, most = before, heap.most(before)
	for _ = 1, (MOST + TIMES * before) * 1024 // (PIECE * EACH) do
		for _ = 1, EACH do
			local _ = buffer.create(PIECE)
		end
		local now = gcinfo() :: number
		least = math.min(least, now)
		if next(gone) == nil then
			return least
		end
		if now > most then
			break
		end
	end
	error("heap: the collector doesn't get to the end")
end

-- Has the collector free all that nobody holds. What held something by a weak table, or was let go as a cycle was on its way, needs one or two more.
function heap.collect(): number
	cycle()
	cycle()
	return cycle()
end

-- What is in use then, in MB.
function heap.size(): number
	heap.collect()
	return cycle() / 1024
end

return table.freeze(heap)
