--!strict
-- Rodustry: original file (GPL-3.0).
-- Breaks in a frame that has much to do: making the interface, or the parts of a world that was just loaded. Roblox draws
-- nothing while a frame runs, so one of three seconds looks like a crash.
--
--   Breaks.begin()   a frame begins
--   Breaks.rest()    where the frame can wait: does so for one of Roblox's frames if there was none for LONGEST seconds
--   Breaks.beside(f) work the game doesn't wait for: runs beside its frames, SHARE seconds of it in each of Roblox's, or as
--                    many as it is given besides f
--   Breaks.slice()   where the game's frame can wait for Roblox's next one, with nothing half done: neither in what is shown nor in
--                    what the code around it still holds. Does so if the slice it runs in is over (Pace)
--   Breaks.slice("show")   the same before something long, up to the next slice(): it also waits if what is left of the slice is
--                    less than that took of late, by its name
--
-- What the game shows stays as it is meanwhile, and HostApplication begins no other frame. The core's own long work calls
-- Threads.rest, which HostApplication makes this one. Threads.beside is the other.
local Breaks = {}

-- Long enough that no frame of a game being played has a break.
Breaks.LONGEST = 0.05

-- Little enough that a frame with it is still a short one.
Breaks.SHARE = 0.004

local since = 0
-- The thread of the game's frame, if it has slices.
local frame: thread? = nil
local worker: thread? = nil
local works: { { run: () -> (), share: number } } = {}
local resumed, share = 0, Breaks.SHARE

function Breaks.begin()
	since = os.clock()
end

-- The game's frame that waits at a slice's end, and when the one that runs now is over.
local waiting: thread? = nil
local till = math.huge
-- When this slice began, the long thing that runs and since when, and how long each took of late.
local start = 0
local long: string?, longSince = nil, 0
local took: { [string]: number } = {}

function Breaks.slice(name: string?)
	if till == math.huge then
		return
	end
	local now = os.clock()
	if long ~= nil then
		local spent = now - longSince
		took[long] += (spent - took[long]) / 4
		long = nil
	end
	local over = now >= till
	if name ~= nil then
		local will = took[name]
		if will == nil then
			will = 0
			took[name] = 0
		end
		-- One that no slice has room for has the better part of one.
		over = over or (now + will > till and now - start > (till - start) / 4)
	end
	if over and coroutine.isyieldable() then
		local thread = coroutine.running()
		if thread == frame then
			waiting = thread
			coroutine.yield()
			now = os.clock()
			-- What runs in a slice isn't a long wait for a player.
			since = now
		end
	end
	if name ~= nil then
		long, longSince = name, now
	end
end

-- Whether a frame waits at a slice's end. If not, it waits for something of Roblox's.
function Breaks.waits(thread: thread): boolean
	return thread == waiting
end

-- The next frame has no slices.
function Breaks.whole()
	frame, waiting, till, long = nil, nil, math.huge, nil
end

-- Has a frame go on until a time (os.clock).
function Breaks.resume(thread: thread, ends: number)
	frame, waiting, till = thread, nil, ends
	start = os.clock()
	local ok, fault = coroutine.resume(thread)
	till = math.huge
	if not ok then
		error(debug.traceback(thread, tostring(fault)), 0)
	end
end

function Breaks.rest()
	if worker ~= nil and coroutine.running() == worker then
		if os.clock() - resumed > share then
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
	if worker ~= nil and coroutine.status(worker) ~= "dead" then
		-- Roblox can have ended it, for a piece of work of many seconds.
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

return Breaks
