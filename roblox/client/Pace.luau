--!strict
-- Rodustry: original file (GPL-3.0).
-- When the work of a frame is done. One of the game's frames is a lot of work, and one of Roblox's can only be shown once what runs
-- in it is over. So the game's runs in slices: a thread of its own, which goes on in each of Roblox's frames for BUDGET seconds
-- and then waits, at a place where nothing is half done (Breaks.slice). Beside it, in each of Roblox's frames, what the player looks
-- at moves (Stage.between), which touches nothing of the game's.
--
--   local pace = Pace.new(run, between)
--   pace:step(seconds)        on RenderStepped
--
--   run(seconds)              the game's frame, of all the time since its last one began: its clock goes by the real time. It
--                             should not error: if it does, step does too, and the next one begins after it
--   between(seconds, at)      a frame of the screen, so many seconds after the last, at that time
--
-- A frame of the game's that is over with time to spare is followed by the next one at once, if time went by since it began. So in
-- a small world each of Roblox's frames has one of the game's, whole, as if there were no slices.
--
-- No client falls behind for ever: a game's frame ends within `most` of Roblox's, however much is left of it. That is as many as
-- there is time for: if the game's frames then are more than LIMIT seconds apart on average, it is one less, until a client so slow
-- that its own frames are longer than that has the game's whole, one in each. Now and then more are tried again.
--
-- In a server's game a late client's may hold more time each: pace.longest, which the host sets (Longer).
--
-- And no client is late for more of the game's frames than it needs: if Roblox's come late, the game has less of each (Share).
--
--   pace:hurry()              the player pressed something: the game has all of its budget until the frame that hears it is over
--   pace.eager                whether it has that now anyway. The host sets it
--   pace.apartness            how many seconds the game's frames are to be apart at least now, for a world that nobody looks at (Backdrop). 0: none.
--                             The host sets it
--   pace.died                 what is to be done after Roblox ended a frame, as it does with one that runs for many seconds ("Script
--                             timeout"). Whatever catches that has no time left either, so what is to be done after a frame that failed
--                             is done before the next one, which begins all the same. The host sets it
local Breaks = require("./Breaks")
local Share = require("./Share")

local Pace = {}
Pace.__index = Pace

-- How many seconds of each of Roblox's frames the game's may take. math.huge: each of its frames runs whole, as it is asked for.
Pace.BUDGET = 0.006
-- How far apart the game's frames may be on average, in seconds: nearly as much as its clock can pass in one (LONGEST).
Pace.LIMIT = 0.065
-- What the game's clock can pass in one: Vars.maxDeltaClient ticks. What one is late over that is the next one's, so that nothing runs
-- slower for it, up to as much again. After more, or if every frame is whole, it gets all of it at once, and its clock loses the rest.
Pace.LONGEST = 4 / 60
-- Of how many of the game's frames the average is.
local MEAN = 5
-- How many of Roblox's frames one of the game's may take at the start, and at most: a screen can have 240 a second.
local FIRST, MOST = 3, 12
-- After how many seconds more are tried, the first time and at most: each time that it fails, twice as many. A try costs little: the
-- game's frames are as long as they were, and what Roblox does between the slices longer.
local SOON, LATE = 0.5, 4
-- Or at once, as soon as the game's frames cost so much less than when there were too many, as after a world has loaded or a fight is
-- over: a slow second must not mean slow ones after it.
local CHEAPER = 0.8

export type Pace = typeof(setmetatable(
	{} :: {
		run: (seconds: number) -> (),
		between: (seconds: number, at: number) -> (),
		-- The frame that is under way, and how much of the real time has gone by, and went by since it began.
		thread: thread?,
		longest: number,
		time: number,
		owed: number,
		-- How long this one of Roblox's is.
		seconds: number,
		-- When the one that is under way began, by that time, and in how many of Roblox's frames it had a slice.
		began: number,
		-- What time it is for the game in it.
		clock: number,
		slices: number,
		-- Whether they have slices now.
		sliced: boolean,
		-- How far apart they are of late.
		apart: number,
		-- Whether the one that is under way had something in it that slices don't help.
		hung: boolean,
		excused: boolean,
		-- What it cost so far, and what the last two did. They come in two kinds, one that draws the world and one that draws the
		-- interface.
		spent: number,
		cost: number,
		costBefore: number,
		-- What they cost on average of late, and did as it last took one less.
		typical: number,
		dear: number,
		-- In how many of Roblox's frames it has to end, when one more is tried, and how long after the last time.
		most: number,
		tries: number,
		waits: number,
		-- How much less than BUDGET it has, and what of the last one of Roblox's frames the game had, and how many of its own ended.
		share: Share.Share,
		used: number,
		ended: number,
		-- Whether a frame began and didn't come to its end.
		broken: boolean,
		-- Whether a press waits to be heard, or its frame is under way.
		hurries: "asked" | "heard" | nil,
		eager: (() -> boolean)?,
		apartness: (() -> number)?,
		died: (() -> ())?,
		-- Whether this one of Roblox's frames gives the game all of its budget for one of the two.
		full: boolean,
	},
	Pace
))

function Pace.new(run: (seconds: number) -> (), between: (seconds: number, at: number) -> ()): Pace
	return setmetatable({
		run = run,
		between = between,
		thread = nil :: thread?,
		longest = Pace.LONGEST,
		time = 0,
		owed = 0,
		seconds = 0,
		began = 0,
		clock = 0,
		slices = 0,
		sliced = false,
		apart = 0,
		hung = false,
		excused = false,
		spent = 0,
		cost = 0,
		costBefore = 0,
		typical = 0,
		dear = 0,
		most = FIRST,
		tries = 0,
		waits = SOON,
		share = Share.new(),
		used = 0,
		ended = 0,
		broken = false,
		hurries = nil :: any,
		eager = nil :: any,
		apartness = nil :: any,
		died = nil :: any,
		full = false,
	}, Pace)
end

function Pace.hurry(self: Pace)
	self.hurries = "asked"
end

-- What the game has of this one of Roblox's frames, if it is to end in time. BUDGET may have become less than what is given back of it.
local function has(self: Pace): number
	return if self.full then Pace.BUDGET else math.max(Pace.BUDGET - self.share.spared, Pace.BUDGET / 8)
end

-- How far apart the game's frames are to be now, in seconds.
function Pace.rests(self: Pace): number
	return if self.apartness ~= nil then self.apartness() else 0
end

-- Whether the next one waits for that.
local function waits(self: Pace): boolean
	-- One of Roblox's that is a hair short of it counts.
	return self.time - self.began < self:rests() - self.seconds / 4
end

-- How many seconds the game's frame has in this one of Roblox's.
function Pace.budget(self: Pace): number
	local left = self.most - self.slices
	if left <= 1 then
		return math.huge
	end
	return math.max(has(self), (math.max(self.cost, self.costBefore) - self.spent) / left)
end

-- A frame of the game's begins, so many seconds after the last one did, which took `slices` of Roblox's.
local function learn(self: Pace, seconds: number)
	local hung = self.hung
	self.hung = false
	if hung and not self.excused then
		-- One that waited, or whose piece no slice has room for, as while something loads, says nothing of how many to take. If
		-- each has such a piece, it does.
		self.excused = true
		return
	end
	self.excused = false
	if self:rests() > 0 then
		-- They are as far apart as they are to be.
		return
	end
	self.apart += (math.min(seconds, Pace.LIMIT * 2) - self.apart) / MEAN
	if self.apart > Pace.LIMIT and self.slices > 1 then
		self.apart = Pace.LIMIT / 2
		self.dear = self.typical
		self.most = math.max(1, math.min(self.most, self.slices) - 1)
		self.waits = if self.time < self.tries + self.waits then math.min(self.waits * 2, LATE) else SOON
		self.tries = self.time + self.waits
	elseif
		(self.time >= self.tries or self.typical < self.dear * CHEAPER)
		and self.most < MOST
		and self.slices >= self.most
	then
		-- Two may miss the screen's next picture each time where three don't.
		self.most = math.max(self.most + 1, FIRST)
		self.tries = self.time + self.waits
	end
end

-- What it has learned is of another world.
function Pace.forget(self: Pace)
	self.most, self.apart, self.tries, self.waits = FIRST, 0, self.time + SOON, SOON
	self.dear = 0
	self.share:forget()
end

function Pace.step(self: Pace, seconds: number)
	self.time += seconds
	self.seconds = seconds
	self.sliced = Pace.BUDGET ~= math.huge
	if if self.thread ~= nil then coroutine.status(self.thread) == "dead" else self.broken then
		-- A frame that is over has said so (frame). This one can't have, or what it runs failed too as it saw to its fault.
		self.thread, self.hurries, self.broken = nil, nil, false
		if self.died ~= nil then
			self.died()
		end
	end
	local thread = self.thread
	if thread == nil or Breaks.waits(thread) then
		self.owed += seconds
	else
		-- It waits for something of Roblox's, as the server's answer, and goes on by itself. That time isn't the game's.
		self.began += seconds
		self.hung = true
	end
	if not self.sliced then
		if thread ~= nil and Breaks.waits(thread) then
			-- It began when frames had slices: the rest of it is one.
			Breaks.resume(thread, math.huge)
		end
		if self.thread == nil and not waits(self) then
			self.thread = coroutine.running()
			Breaks.whole()
			self:frame()
		end
	else
		-- What the last one of Roblox's took is known now. One that had all for the player's sake says nothing of what is enough.
		if not self.full then
			self.share:frame(seconds, self.used, self.ended, Pace.BUDGET)
		end
		self.used, self.ended = 0, 0
		self.full = self.hurries ~= nil or (self.eager ~= nil and self.eager())
		self:slice()
	end
	self.between(seconds, self.time)
end

-- Runs the game's frame, or as much of it as this one of Roblox's has room for, and of the next.
function Pace.slice(self: Pace)
	-- What a frame that is over leaves is the next one's, which then has not had one of Roblox's for itself.
	local left, whole = has(self), true
	while left > 0 do
		if self.thread == nil then
			if self.time <= self.began or waits(self) then
				return
			end
			learn(self, self.time - self.began)
			self.slices, self.spent = 0, 0
			self.thread = coroutine.create(function()
				self:frame()
			end)
		elseif not Breaks.waits(self.thread :: thread) then
			return
		end
		local room = if whole then self:budget() else left
		if whole then
			self.slices += 1
		end
		local since = os.clock()
		Breaks.resume(self.thread :: thread, since + room)
		local took = os.clock() - since
		self.spent += took
		self.used += took
		self.hung = self.hung or (took > Pace.LIMIT and room < Pace.LIMIT)
		left -= took
		whole = false
		if self.thread ~= nil then
			-- It may have waited before its time was over, as what comes next is long.
			return
		end
		self.ended += 1
		self.costBefore, self.cost = self.cost, self.spent
		self.typical += (self.spent - self.typical) / MEAN
	end
end

local function traced(fault: any): string
	return debug.traceback(tostring(fault), 2)
end

function Pace.frame(self: Pace)
	local seconds, left = self.owed, 0
	if self.most > 1 and self.sliced and seconds < self.longest * 2 then
		left = math.max(0, seconds - self.longest)
	end
	self.owed, self.began, self.clock = left, self.time, self.time - left
	if self.hurries == "asked" then
		self.hurries = "heard"
	end
	Breaks.begin()
	-- Said before, since there may be no time to say it after.
	self.broken = true
	local ok, fault = xpcall(self.run :: (number) -> any, traced, seconds - left)
	self.broken = not ok
	-- Whatever went wrong, the next one begins.
	self.thread = nil
	if self.hurries == "heard" then
		self.hurries = nil
	end
	if not ok then
		error(fault, 0)
	end
end

return Pace
