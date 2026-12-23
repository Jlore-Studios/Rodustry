--!strict
-- Rodustry: original file (GPL-3.0).
-- Breaks in a frame that has much to do: making the interface, or the parts of a world that was just loaded. Roblox draws
-- nothing while a frame runs, so one of three seconds looks like a crash.
--
--   Breaks.begin()   a frame begins
--   Breaks.rest()    where the frame can wait: does so for one of Roblox's frames if there was none for LONGEST seconds
--
-- What the game shows stays as it is meanwhile, and HostApplication begins no other frame. The core's own long work calls
-- Threads.rest, which HostApplication makes this one.
local Breaks = {}

-- Long enough that no frame of a game being played has a break.
Breaks.LONGEST = 0.05

local since = 0

function Breaks.begin()
	since = os.clock()
end

function Breaks.rest()
	if os.clock() - since > Breaks.LONGEST and coroutine.isyieldable() then
		task.wait()
		since = os.clock()
	end
end

return Breaks
