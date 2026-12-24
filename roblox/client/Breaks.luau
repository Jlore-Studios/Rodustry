--!strict
-- Rodustry: original file (GPL-3.0).
-- Breaks in a frame that has much to do: making the interface, or the parts of a world that was just loaded. Roblox draws
-- nothing while a frame runs, so one of three seconds looks like a crash.
--
--   Breaks.begin()   a frame begins
--   Breaks.rest()    where the frame can wait: does so for one of Roblox's frames if there was none for LONGEST seconds
--   Breaks.beside(f) work the game doesn't wait for: runs beside its frames, SHARE seconds of it in each of Roblox's, or as
--                    many as it is given besides f
--   Breaks.give(s)   what runs beside the frames has s seconds of each from here on, whatever its share is, or without s
--                    that share again
--
-- What the game shows stays as it is meanwhile, and HostApplication begins no other frame. The core's own long work calls
-- Threads.rest, which HostApplication makes this one. Threads.beside is the other.
local Breaks = {}

-- Long enough that no frame of a game being played has a break.
Breaks.LONGEST = 0.05

-- Little enough that a frame with it is still a short one.
Breaks.SHARE = 0.004

local since = 0
local worker: thread? = nil
local works: { { run: () -> (), share: number } } = {}
local resumed, share = 0, Breaks.SHARE
local given: number? = nil

function Breaks.begin()
	since = os.clock()
end

function Breaks.rest()
	if worker ~= nil and coroutine.running() == worker then
		if os.clock() - resumed > (given or share) then
			task.wait()
			resumed = os.clock()
		end
		return
	end
	if os.clock() - since > Breaks.LONGEST and coroutine.isyieldable() then
		task.wait()
		since = os.clock()
	end
end

local function traced(fault: any): string
	return debug.traceback(tostring(fault), 2)
end

function Breaks.beside(run: () -> (), seconds: number?)
	table.insert(works, { run = run, share = seconds or Breaks.SHARE })
	if worker ~= nil then
		return
	end
	task.spawn(function()
		worker = coroutine.running()
		while works[1] ~= nil do
			-- Not in the frame that asks for it.
			task.wait()
			resumed = os.clock()
			local work = table.remove(works, 1) :: { run: () -> (), share: number }
			share = work.share
			local ok, fault = xpcall(work.run :: () -> any, traced)
			if not ok then
				warn(fault)
			end
		end
		worker = nil
	end)
end

function Breaks.give(seconds: number?)
	given = seconds
end

return Breaks
