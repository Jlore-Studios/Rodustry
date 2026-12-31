--!strict
-- Rodustry: original file (GPL-3.0).
-- Breaks in a frame that has much to do: making the interface, or the parts of a world that was just loaded. Roblox draws
-- nothing while a frame runs, so one of three seconds looks like a crash.
--
--   Breaks.begin()   a frame begins
--   Breaks.rest()    where the frame can wait: does so for one of Roblox's frames if there was none for LONGEST seconds, or for LOADING
--                    while something loads
--   Breaks.rest(true)   the same before something long that has no place to rest: once a quarter of that time is over, while something loads
--   Breaks.loads(is) whether something loads: the game itself, or a world. Nobody plays then, and what is on the screen still moves
--   Breaks.loads(true, true)   the same before there is any screen of the game's: a frame has as much as Roblox itself took of the last ones, up to
--                    HIDDEN
--   Breaks.isLoading()   whether it does
--   Breaks.beside(f) work the game doesn't wait for: runs beside its frames, SHARE seconds of it in each of Roblox's, or as
--                    many as it is given besides f, or PART of a frame's time, whichever is more: where frames are long there are few of
--                    them, and it would go on for as many times longer
--   Breaks.beside(f, seconds, worth)   the same for what waits its turn by what it is worth: worth() says so whenever one is done, and the
--                    greatest is next. One that is worth DEAR has more of a frame, as it makes the next ones shorter by more than it
--                    takes. What has none comes before those, one after another
--   Breaks.slice()   where the game's frame can wait for Roblox's next one, with nothing half done: neither in what is shown nor in
--                    what the code around it still holds. Does so if the slice it runs in is over (Pace)
--   Breaks.slice("show")   the same before something long, up to the next slice(): it also waits if what is left of the slice is
--                    less than that took of late, by its name
--   Breaks.small(run, seconds)   runs what nobody waits for, with slices of so many seconds at most
--
-- What the game shows stays as it is meanwhile, and HostApplication begins no other frame. The core's own long work calls
-- Threads.rest, which HostApplication makes this one. Threads.beside is the other.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Marks = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Marks")) :: any

local Breaks = {}

-- Long enough that no frame of a game being played has a break.
Breaks.LONGEST = 0.05
-- While something loads each frame has less, so that with the longest piece between two places to rest none takes over 25 ms.
Breaks.LOADING = 0.018

-- The most before the loading screen is there, when nothing of ours moves. While Roblox itself starts its frames are long, a fifth of a second on a busy
-- computer, and with 18 ms of each the modules took 11 to 29 s for some 2 s of work. Not more, so that Roblox goes on with what it loads. 0: LOADING
-- there too, to compare.
Breaks.HIDDEN = 0.1

-- Little enough that a frame with it is still a short one.
Breaks.SHARE = 0.004
-- As a part of the last of Roblox's frames, 0 for the seconds alone (to compare), and how long that is at most: a frame in which something
-- was loaded says nothing.
Breaks.PART = 0.15
Breaks.MOST = 0.02
-- The same for work that is worth so much: a sheet that saves each picture so many sprites (src/view/Sheets). math.huge for none, to compare.
Breaks.DEAR = 200
Breaks.DEAR_PART = 0.35
Breaks.DEAR_MOST = 0.05

local since = 0
local loading = false
-- The thread of the game's frame, if it has slices.
local frame: thread? = nil
local worker: thread? = nil
type Work = { run: () -> (), share: number, worth: (() -> number)? }
local works: { Work } = {}
-- What the one that runs has of a frame, and whether it is worth DEAR.
local resumed, share, dear = 0, Breaks.SHARE, false
-- How long Roblox took for its last frame.
local last = 0

function Breaks.begin()
	since = os.clock()
end

-- Whether there is no screen of the game's yet.
local hidden = false
-- How long Roblox had the last frame for itself, and the longer of the last two: a long one and a short one can come by turns.
local gone, longer = 0, 0

function Breaks.loads(is: boolean, unseen: boolean?)
	loading, hidden = is, is and unseen == true
end

-- How much a frame does before it rests while something loads.
local function holds(): number
	return if hidden then math.max(Breaks.LOADING, math.min(longer, Breaks.HIDDEN)) else Breaks.LOADING
end

function Breaks.isLoading(): boolean
	return loading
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

-- How long a slice may be now, if that is less than the frame gives.
local longest = math.huge

function Breaks.small(run: () -> (), seconds: number)
	local before = till
	longest = seconds
	till = math.min(till, os.clock() + seconds)
	local ok, fault = xpcall(run :: () -> any, debug.traceback)
	longest = math.huge
	till = math.max(till, before)
	if not ok then
		error(fault, 0)
	end
end

-- Whether a frame waits at a slice's end. If not, it waits for something of Roblox's.
function Breaks.waits(thread: thread): boolean
	return thread == waiting
end

-- The next frame has no slices.
function Breaks.whole()
	frame, waiting, till, long, longest = nil, nil, math.huge, nil, math.huge
end

-- Has a frame go on until a time (os.clock).
function Breaks.resume(thread: thread, ends: number)
	start = os.clock()
	frame, waiting, till = thread, nil, math.min(ends, start + longest)
	local ok, fault = coroutine.resume(thread)
	till = math.huge
	if not ok then
		error(debug.traceback(thread, tostring(fault)), 0)
	end
end

-- The worker waits for Roblox's next frame.
local function nextFrame()
	last = task.wait() or 0
	resumed = os.clock()
end

-- How many seconds what isn't the game's own may take of a frame after one that was so long, if it has `least` in any case.
function Breaks.shareOf(least: number, length: number, worthy: boolean?): number
	if worthy and Breaks.PART > 0 then
		return math.max(least, math.min(length * Breaks.DEAR_PART, Breaks.DEAR_MOST))
	end
	return math.max(least, math.min(length * Breaks.PART, Breaks.MOST))
end

-- Whether the worker has had its share of this one.
local function spent(): boolean
	return os.clock() - resumed > Breaks.shareOf(share, last, dear)
end

-- The work that is next.
local function pick(): Work
	local best, most = 1, -math.huge
	dear = false
	for i, work in works do
		if work.worth == nil then
			best, dear = i, false
			break
		end
		local worth = work.worth()
		if worth > most then
			best, most, dear = i, worth, worth >= Breaks.DEAR
		end
	end
	return table.remove(works, best) :: Work
end

function Breaks.rest(alone: boolean?)
	if worker ~= nil and coroutine.running() == worker then
		if spent() then
			nextFrame()
		end
		return
	end
	local ends = if loading then holds() else Breaks.LONGEST
	if loading and alone == true then
		ends /= 4
	end
	local now = os.clock()
	if now - since > ends and coroutine.isyieldable() then
		Marks.away("frames")
		task.wait()
		Marks.back()
		since = os.clock()
		longer, gone = math.max(gone, since - now), since - now
	end
end

local function traced(fault: any): string
	return debug.traceback(tostring(fault), 2)
end

function Breaks.beside(run: () -> (), seconds: number?, worth: (() -> number)?)
	table.insert(works, { run = run, share = seconds or Breaks.SHARE, worth = worth })
	if worker ~= nil and coroutine.status(worker) ~= "dead" then
		-- Roblox can have ended it, for a piece of work of many seconds.
		return
	end
	task.spawn(function()
		worker = coroutine.running()
		-- Not in the frame that asks for it.
		nextFrame()
		while works[1] ~= nil do
			local work = pick()
			share = work.share
			local ok, fault = xpcall(work.run :: () -> any, traced)
			if not ok then
				warn(fault)
			end
			if works[1] ~= nil and spent() then
				nextFrame()
			end
		end
		worker = nil
	end)
end

return Breaks
