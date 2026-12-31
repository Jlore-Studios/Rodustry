--!strict
-- Rodustry: original file (GPL-3.0).
-- When a server runs its ticks, and how many at once. One that keeps up runs one on each Heartbeat, 60 a second. One that doesn't has fewer
-- and longer updates, as upstream's has (Vars.maxDeltaServer): 30 even ones of two ticks a second for one that needs 20 ms for each, in
-- place of some 45 that come as they can and are now one tick long and now two. That leaves the server room, so one long tick is made up
-- for at once.
--
--   local count, length = beats:advance(seconds)    so many seconds since the last Heartbeat: how many updates now, each of so many ticks
--   beats:took(seconds)                             what one of them took
--   beats.length                                    how many ticks an update has now, 1 while the server keeps up
--
-- It goes by what was measured. Updates become longer when both the Heartbeats came late for a second and the updates alone filled them,
-- so never on a server that keeps up, whatever a single one takes. They become shorter once they would have had room for some seconds.
-- If that was wrong, it waits twice as long before the next try.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FixedStep = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("FixedStep")) :: any

local Beats = {}
Beats.__index = Beats

Beats.TICKS_PER_SECOND = 60
-- The most ticks of one Heartbeat, which is the longest update there is (docs/API.md). Time past them is dropped.
Beats.LONGEST = 4
-- And the most that it settles on, so that there is room for what is still due of the updates before.
Beats.SETTLED = 3
-- A Heartbeat is late when this many ticks have passed since the last one. Those of a server that keeps up are never quite
-- a tick apart, so now and then none is due and then two: these run one by one, and the game is as if on time.
Beats.LATE = 1.25

-- For how long it looks before it decides, in seconds, and how many looks in a row have to say that updates are to be longer. A Heartbeat
-- longer than PAUSE isn't late: something else stopped the server.
local LOOKED, LOOKS, PAUSE = 0.5, 2, 0.25
-- What is so many times as long as the middle one counts for no more: a single long update doesn't make a slow server.
local ODD = 1.5
-- In parts of a tick: how far apart Heartbeats are when they come late, and how much of that the updates have to have taken for them to be
-- the reason. An update that takes more than FULL of its own length doesn't fit, and one that would take less than ROOM of a shorter one does.
local APART, FILLED, FULL, ROOM = 1.05, 0.8, 0.95, 0.75
-- How much sooner than its ticks are due a long update may begin, and how much sooner after the last one than those take, in ticks. A
-- Heartbeat is as near as it gets, and Roblox doesn't say when the next one comes after a long one: with these the updates are as even as they
-- can be if it comes at once, and quite even if it comes when it would have.
local EARLY, SOONER = 0.25, 0.35
-- For how many seconds there has to be room, at first and at most, and after how many the shorter ones were right.
local SOON, SELDOM, RIGHT = 2, 64, 10

export type Beats = typeof(setmetatable(
	{} :: {
		length: number,
		step: any,
		-- Ticks since the last update began.
		since: number,
		-- What was looked at so far, in seconds: for how long, how far apart the Heartbeats were, and what each update took.
		looked: number,
		apart: { number },
		costs: { number },
		-- How many looks in a row said longer, for how many seconds there was room, and for how many there has to be.
		full: number,
		room: number,
		patience: number,
		-- For how many seconds it has had shorter updates than before. Nil if that was found right.
		tried: number?,
	},
	Beats
))

function Beats.new(): Beats
	return setmetatable({
		length = 1,
		step = FixedStep.new(Beats.TICKS_PER_SECOND, Beats.LONGEST),
		since = 0,
		looked = 0,
		apart = {},
		costs = {},
		full = 0,
		room = 0,
		patience = SOON,
		tried = nil :: number?,
	}, Beats)
end

-- What they are on average, where one that is far longer than the middle one counts for less.
local function usual(list: { number }): number
	if #list == 0 then
		return 0
	end
	table.sort(list)
	local most, sum = list[(#list + 1) // 2] * ODD, 0
	for _, seconds in list do
		sum += math.min(seconds, most)
	end
	return sum / #list
end

local function forget(self: Beats)
	self.looked = 0
	table.clear(self.apart)
	table.clear(self.costs)
end

local function change(self: Beats, length: number)
	self.length = length
	self.full, self.room = 0, 0
	-- A long update may have begun before its time.
	self.step.pending = math.max(self.step.pending, 0)
end

-- Whether updates are as long as they should be, once it has looked for long enough.
local function judge(self: Beats, seconds: number)
	if seconds > PAUSE then
		forget(self)
		return
	end
	self.looked += seconds
	table.insert(self.apart, seconds)
	if self.looked < LOOKED then
		return
	end
	local looked, length = self.looked, self.length
	local apart, cost = usual(self.apart) * Beats.TICKS_PER_SECOND, usual(self.costs) * Beats.TICKS_PER_SECOND
	forget(self)
	if self.tried ~= nil then
		self.tried += looked
		if self.tried >= RIGHT then
			self.tried, self.patience = nil, SOON
		end
	end
	local full
	if length == 1 then
		full = apart > APART and cost >= FILLED
	else
		full = cost > FULL * length
	end
	if full and length < Beats.SETTLED then
		self.room = 0
		self.full += 1
		if self.full >= LOOKS then
			if self.tried ~= nil then
				self.tried, self.patience = nil, math.min(self.patience * 2, SELDOM)
			end
			change(self, math.clamp(math.ceil(cost / FULL), length + 1, Beats.SETTLED))
		end
		return
	end
	self.full = 0
	if length > 1 and cost <= ROOM * (length - 1) then
		self.room += looked
		if self.room >= self.patience then
			self.tried = 0
			change(self, length - 1)
		end
	else
		self.room = 0
	end
end

function Beats.took(self: Beats, seconds: number)
	table.insert(self.costs, seconds)
end

function Beats.advance(self: Beats, seconds: number): (number, number)
	judge(self, seconds)
	local step, ticks = self.step, seconds * Beats.TICKS_PER_SECOND
	self.since += ticks
	if self.length == 1 then
		local due = step:advance(seconds)
		if due == 0 then
			return 0, 1
		end
		self.since = 0
		if ticks >= Beats.LATE then
			return 1, due
		end
		return due, 1
	end
	step.pending += seconds
	local pending = step.pending / step.length
	if self.since < self.length - SOONER or pending < self.length - EARLY then
		return 0, self.length
	end
	-- What is still due of the updates before goes into this one.
	local due = math.max(math.floor(pending + EARLY), self.length)
	step.pending -= due * step.length
	if due > Beats.LONGEST then
		step.dropped += due - Beats.LONGEST
		due = Beats.LONGEST
	end
	self.since = 0
	return 1, due
end

return Beats
