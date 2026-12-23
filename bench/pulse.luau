--!strict
-- Rodustry: original file (GPL-3.0).
-- A fixed piece of work of the port's kind: calls, tables all over memory, buffers and floats. The bench does it between
-- ticks all through a run, and how long it takes says how fast the machine was meanwhile, so that two runs can be
-- compared. It is interpreted, as most of the port is, and allocates nothing, or it would pay for the world's garbage.
local COUNT, STEPS = 40000, 20000

local scratch = buffer.create(4)
local list: { { x: number, y: number, next: number } } = {}
for i = 1, COUNT do
	list[i] = { x = i, y = 0, next = i * 7919 % COUNT + 1 }
end
local at = list[1]

local function round(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

-- How many ms it took.
return function(): number
	local started = os.clock()
	for _ = 1, STEPS do
		at.y = round(at.y * 0.5 + at.x)
		at = list[at.next]
	end
	return (os.clock() - started) * 1000
end
