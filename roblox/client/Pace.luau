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
--                             may not error
--   between(seconds, at)      a frame of the screen, so many seconds after the last, at that time
--
-- A frame of the game's that is over with time to spare is followed by the next one at once, if time went by since it began. So in
-- a small world each of Roblox's frames has one of the game's, whole, as if there were no slices.
--
-- No client falls behind for ever: a game's frame that would take more than LONGEST seconds at this rate has larger slices. On a
-- client so slow that its own frames are longer than that, each has a whole one.
local Breaks = require("./Breaks")

local Pace = {}
Pace.__index = Pace

-- How many seconds of each of Roblox's frames the game's may take. math.huge: each of its frames runs whole, as it is asked for.
Pace.BUDGET = 0.006
-- How long a frame of the game's may take from its beginning to its end, in seconds. Its clock can't pass more than
-- Vars.maxDeltaClient ticks in one, 0.067 seconds.
Pace.LONGEST = 0.05
-- Of how many frames the mean cost is taken. They come in two kinds, one that draws the world and one that draws the interface.
local MEAN = 8

export type Pace = typeof(setmetatable(
	{} :: {
		run: (seconds: number) -> (),
		between: (seconds: number, at: number) -> (),
		-- The frame that is under way, and how much of the real time has gone by, and went by since it began.
		thread: thread?,
		time: number,
		owed: number,
		-- When the one that is under way began, by that time.
		began: number,
		-- What it cost so far, and one costs on average.
		spent: number,
		cost: number,
		-- How long one of Roblox's frames is of late.
		length: number,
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
		began = 0,
		spent = 0,
		cost = 0,
		length = 1 / 60,
	}, Pace)
end

-- How many seconds the game's frame has in this one of Roblox's.
function Pace.budget(self: Pace): number
	local most = math.max(1, math.floor(Pace.LONGEST / self.length))
	-- One that costs more than it should has to end too.
	return math.max(Pace.BUDGET, math.max(self.cost, self.spent) / most)
end

function Pace.step(self: Pace, seconds: number)
	self.time += seconds
	self.length += (math.min(seconds, 0.25) - self.length) / MEAN
	local thread = self.thread
	if thread == nil or Breaks.waits(thread) then
		self.owed += seconds
	end
	-- Else it waits for something of Roblox's, as the server's answer, and goes on by itself. That time isn't the game's.
	if Pace.BUDGET == math.huge then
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
	local left = self:budget()
	local till = os.clock() + left
	while left > 0 do
		if self.thread == nil then
			if self.owed <= 0 then
				return
			end
			self.thread = coroutine.create(function()
				self:frame()
			end)
		elseif not Breaks.waits(self.thread :: thread) then
			return
		end
		Breaks.resume(self.thread :: thread, till)
		local over = till - os.clock()
		self.spent += left - over
		left = over
		if self.thread == nil then
			self.cost += (self.spent - self.cost) / MEAN
			self.spent = 0
		end
	end
end

function Pace.frame(self: Pace)
	local seconds = self.owed
	self.owed, self.began = 0, self.time
	Breaks.begin()
	self.run(seconds)
	self.thread = nil
end

return Pace
