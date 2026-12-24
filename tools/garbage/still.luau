--!strict
-- Rodustry: original file (GPL-3.0).
-- Luau's collector, stopped, and what it costs. Lune has no call for either.
--
-- After each cycle the collector rests until twice as much is in use as was left then. So with a buffer of a gigabyte in use it rests
-- while the next gigabyte is allocated, and nothing is freed: what is in use then says what was allocated, and a time has nothing of
-- the collector's in it.
local still = {}

-- The most that Luau makes in one piece, in bytes.
local BALLAST = 2 ^ 30
-- What the garbage is made of that takes the collector on. Larger pieces come faster than it works (tools/memory/heap).
local PIECE, PIECES = 512, 1000
local held: buffer? = nil

-- What is in use, in bytes.
function still.bytes(): number
	return collectgarbage("count") * 1024
end

local function garbage()
	for _ = 1, PIECES do
		local _ = buffer.create(PIECE)
	end
end

-- Has nothing freed until close to a gigabyte was allocated.
function still.stop()
	if held == nil then
		held = buffer.create(BALLAST)
	end
	-- To the end of two cycles: the first may have begun without the buffer.
	for _ = 1, 2 do
		local gone: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
		gone[{}] = true
		while next(gone) ~= nil do
			garbage()
		end
	end
	-- The table goes once the collector has marked. Then it frees, some for each piece that is made, until there is nothing left.
	local quiet = 0
	while quiet < 20 do
		local before = still.bytes()
		garbage()
		quiet = if still.bytes() - before >= PIECES * PIECE then quiet + 1 else 0
	end
end

export type Cost = {
	-- What is in use without any garbage, in MB.
	live: number,
	-- What the collector takes for a MB of garbage, in ms, over whole cycles.
	each: number,
	-- What it takes to make a MB of small tables, in ms.
	making: number,
	-- The longest that the collector worked in one piece, in ms: as long stands whoever it interrupts.
	longest: number,
}

-- Ms for a MB of small tables, over so many of them.
local function tables(megabytes: number): number
	local began = os.clock()
	for i = 1, megabytes * 2 ^ 20 // 160 do
		local _ = { i, i, i }
		local _ = { x = i }
	end
	return (os.clock() - began) * 1000 / megabytes
end

-- With what is in memory now. Whatever the collector has to do for garbage goes by how much there is of it: it goes over all that is in
-- use once for each time that as much was allocated. To be asked before the collector was ever stopped: a gigabyte that is given back has
-- the allocator stand for some 20 ms, which would be the longest piece. Leaves the collector stopped.
function still.cost(): Cost
	assert(held == nil, "the collector was stopped before")
	-- Four times what is in use, garbage and all, is two cycles or more.
	local live = still.bytes()
	local megabytes = math.max(200, live * 4 // 2 ^ 20)
	local running, longest = 0, 0
	for _ = 1, megabytes // 20 do
		running += tables(20) / (megabytes // 20)
		live = math.min(live, still.bytes())
	end
	for _ = 1, live * 3 // PIECE do
		local began = os.clock()
		local _ = buffer.create(PIECE)
		longest = math.max(longest, os.clock() - began)
	end
	still.stop()
	local making = tables(200)
	still.stop()
	return { live = live / 2 ^ 20, each = running - making, making = making, longest = longest * 1000 }
end

return table.freeze(still)
