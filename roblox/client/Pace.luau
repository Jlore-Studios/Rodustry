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
local Breaks = require("./Breaks")

local Pace = {}
Pace.__index = Pace

-- How many seconds of each of Roblox's frames the game's may take. math.huge: each of its frames runs whole, as it is asked for.
Pace.BUDGET = 0.006
-- How far apart the game's frames may be on average, in seconds.
Pace.LIMIT = 0.06
-- What the game's clock can pass in one: Vars.maxDeltaClient ticks. What one is late over that is the next one's, so that nothing runs
-- slower for it, up to as much again. After more, or if every frame is whole, it gets all of it at once, and its clock loses the rest.
Pace.LONGEST = 4 / 60
-- Of how many of the game's frames the average is.
local MEAN = 4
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
		time: number,
		owed: number,
		-- How long this one of Roblox's is.
		seconds: number,
		-- When the one that is under way began, by that time, and in how many of Roblox's frames it had a slice.
		began: number,
		-- What time it is for the game in it.
		clock: number,
		slices: number,
		slicesBefore: number,
		-- In how many it has to end, and what it will cost if it is as the last one of its kind.
		may: number,
		will: number,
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
	},
	Pace
))

function Pace.new(run: (seconds: number) -> (), between: (seconds: number, at: number) -> ()): Pace
	return setmetatable({
		run = run,
		between = between,
		thread = nil :: thread?,
		time = 0,
		owed = 0,
		seconds = 0,
		began = 0,
		clock = 0,
		slices = 0,
		slicesBefore = 0,
		may = FIRST,
		will = 0,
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
	}, Pace)
end

-- How many seconds the game's frame has in this one of Roblox's.
function Pace.budget(self: Pace): number
	if self.most <= 1 or self.time - self.began >= Pace.LIMIT then
		return math.huge
	end
	-- One that costs more than the last of its kind did goes on with slices as long as those. All of the rest in one would be the longest
	-- frame of them all, and it is most often the one with a new picture.
	return math.max(Pace.BUDGET, self.will / self.may, (self.will - self.spent) / math.max(1, self.may - self.slices))
end

-- What a frame that begins may take: of two and a half, the one that costs more has three and the other two.
local function allow(self: Pace)
	-- The one before the last was of its kind.
	local will, other = self.costBefore, self.cost
	self.may = if will > other then math.ceil(self.most) else math.floor(self.most)
	self.will = will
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
	self.apart += (math.min(seconds, Pace.LIMIT * 2) - self.apart) / MEAN
	if self.apart > Pace.LIMIT and self.most > 1 and math.max(self.slices, self.slicesBefore) > 1 then
		self.apart = Pace.LIMIT / 2
		self.dear = self.typical
		local most = math.min(self.most, math.max(self.slices, self.slicesBefore))
		-- One less of three, two and a half, two or one and a half is a large part of them.
		self.most = math.max(1, most - (if most <= FIRST then 0.5 else 1))
		self.waits = if self.time < self.tries + self.waits then math.min(self.waits * 2, LATE) else SOON
		self.tries = self.time + self.waits
	elseif
		(self.time >= self.tries or self.typical < self.dear * CHEAPER)
		and self.most < MOST
		and self.slices >= self.may
	then
		-- Two may miss the screen's next picture each time where three don't.
		self.most = math.max(math.floor(self.most) + 1, FIRST)
		self.tries = self.time + self.waits
	end
end

-- What it has learned is of another world.
function Pace.forget(self: Pace)
	self.most, self.apart, self.tries, self.waits = FIRST, 0, self.time + SOON, SOON
	self.dear = 0
end

function Pace.step(self: Pace, seconds: number)
	self.time += seconds
	self.seconds = seconds
	self.sliced = Pace.BUDGET ~= math.huge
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
		if self.thread == nil then
			self.thread = coroutine.running()
			Breaks.whole()
			self:frame()
		end
	else
		self:slice()
	end
	self.between(seconds, self.time)
end

-- Runs the game's frame, or as much of it as this one of Roblox's has room for, and of the next.
function Pace.slice(self: Pace)
	-- What a frame that is over leaves is the next one's, which then has not had one of Roblox's for itself.
	local left, whole = Pace.BUDGET, true
	while left > 0 do
		if self.thread == nil then
			if self.time <= self.began then
				return
			end
			learn(self, self.time - self.began)
			allow(self)
			self.slicesBefore, self.slices, self.spent = self.slices, 0, 0
			self.thread = coroutine.create(function()
				self:frame()
			end)
		elseif not Breaks.waits(self.thread :: thread) then
			return
		end
		local has = if whole then self:budget() else left
		if whole then
			self.slices += 1
		end
		local since = os.clock()
		Breaks.resume(self.thread :: thread, since + has)
		local took = os.clock() - since
		self.spent += took
		self.hung = self.hung or (took > Pace.LIMIT and has < Pace.LIMIT)
		left -= took
		whole = false
		if self.thread ~= nil then
			-- It may have waited before its time was over, as what comes next is long.
			return
		end
		self.costBefore, self.cost = self.cost, self.spent
		self.typical += (self.spent - self.typical) / MEAN
	end
end

local function traced(fault: any): string
	return debug.traceback(tostring(fault), 2)
end

function Pace.frame(self: Pace)
	local seconds, left = self.owed, 0
	if self.most > 1 and self.sliced and seconds < Pace.LONGEST * 2 then
		left = math.max(0, seconds - Pace.LONGEST)
	end
	self.owed, self.began, self.clock = left, self.time, self.time - left
	Breaks.begin()
	local ok, fault = xpcall(self.run :: (number) -> any, traced, seconds - left)
	-- Whatever went wrong, the next one begins.
	self.thread = nil
	if not ok then
		error(fault, 0)
	end
end

return Pace
