--!strict
-- Rodustry: original file (GPL-3.0).
-- The clock of a client that is measured. It stands while something is done that Roblox does in no time of ours, or before the game
-- starts: decoding a page of sprites, compiling a module, writing into an image.
--
--   clock.now()              seconds, as os.clock's
--   clock.outside(f, ...)    f(...), in no time
local clock = {}

local away = 0

function clock.now(): number
	return os.clock() - away
end

-- What one inside of another took is in the outer one's. One that ends with an error counts for nothing.
local function back(since: number, before: number, ...: any): ...any
	away = before + (os.clock() - since)
	return ...
end

function clock.outside(run: (...any) -> ...any, ...: any): ...any
	return back(os.clock(), away, run(...))
end

return clock
