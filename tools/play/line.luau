--!strict
-- Rodustry: original file (GPL-3.0).
-- A player's bad connection, between tools/play's client and its server. LINE says what it is like, in milliseconds and percent:
--
--   LINE="delay=200 jitter=40 loss=5 stall=1000 every=8000"
--
--   delay    how long everything takes, each way. A ping of 400 is delay=200
--   jitter   and up to so much longer, each event by itself
--   loss     how many of a hundred don't come. What Roblox sends unreliably is gone, a whole tick's. What it sends reliably comes again, one way there
--            and back and a bit later, and what was sent after it waits for that, since those come in order
--   stall    for so long, once in `every`, nothing goes through. What was sent then comes at the end of it, all at once
--   rate     how many KB a second come down. What is sent meanwhile waits. None is as many as there are
--
--   local line = Line.new(text)      nil without a text
--   line:down(tick, fired)           what the server sent in this tick, and what of all that has come by now
--   line:up(tick, intents)           the same for what the client sends, which is all reliable
--
-- Chance goes by the tick and the way, so two versions of the game lose the same moments, however many events they send.
local Line = {}
Line.__index = Line

type Event = { at: number, number: number, what: any }
type Way = { coming: { Event }, last: number }

export type Line = typeof(setmetatable(
	{} :: {
		set: { [string]: number },
		seed: number,
		ways: { down: Way, loose: Way, up: Way },
		-- When what is on its way down has all left the server, for a line with a rate.
		busy: number,
		lost: number,
		again: number,
		count: number,
	},
	Line
))

function Line.new(text: string?): Line?
	if text == nil or text == "" then
		return nil
	end
	local set: { [string]: number } = { delay = 0, jitter = 0, loss = 0, stall = 0, every = 8000, rate = 0 }
	for name, value in string.gmatch(text, "(%l+)=([%d.]+)") do
		assert(set[name], `LINE: no {name}`)
		set[name] = tonumber(value) :: number
	end
	return setmetatable({
		set = set,
		seed = 7,
		ways = { down = { coming = {}, last = 0 }, loose = { coming = {}, last = 0 }, up = { coming = {}, last = 0 } },
		busy = 0,
		lost = 0,
		again = 0,
		count = 0,
	}, Line)
end

local function chance(self: Line): number
	self.seed = self.seed * 48271 % 2147483647
	return self.seed / 2147483647
end

-- What falls from here on is this tick's, on this way.
local function begin(self: Line, tick: number, way: number)
	self.seed = (tick * 7919 + way * 104729) % 2147483646 + 1
	for _ = 1, 3 do
		chance(self)
	end
end

-- When something sent now comes, in ms.
local function arrival(self: Line, now: number): number
	local set = self.set
	local at = now + set.delay + chance(self) * set.jitter
	if set.stall > 0 then
		-- The first one comes in the middle of a round, not as somebody joins.
		local into = (at + set.every / 2) % set.every
		if into < set.stall then
			at += set.stall - into
		end
	end
	return at
end

local function put(self: Line, way: Way, at: number, what: any)
	self.count += 1
	table.insert(way.coming, { at = at, number = self.count, what = what })
end

local function reliably(self: Line, way: Way, now: number, what: any)
	local at = arrival(self, now)
	while chance(self) * 100 < self.set.loss do
		self.again += 1
		at = arrival(self, at + self.set.delay + 50)
	end
	way.last = math.max(way.last, at)
	put(self, way, way.last, what)
end

local function come(way: Way, now: number): { any }
	local out, left = {}, {}
	table.sort(way.coming, function(a: Event, b: Event): boolean
		return if a.at == b.at then a.number < b.number else a.at < b.at
	end)
	for _, event in way.coming do
		if event.at <= now then
			table.insert(out, event.what)
		else
			table.insert(left, event)
		end
	end
	way.coming = left
	return out
end

local function size(what: any): number
	if type(what) == "buffer" then
		return buffer.len(what)
	elseif type(what) == "string" then
		return #what
	elseif type(what) ~= "table" then
		return 8
	end
	local all = 0
	for _, value in what do
		all += size(value)
	end
	return all
end

function Line.down(self: Line, tick: number, fired: { any }): { any }
	local now = tick * 1000 / 60
	begin(self, tick, 1)
	-- All that is sent unreliably in one tick comes or doesn't: what else was sent has no part in it.
	local loses = chance(self) * 100 < self.set.loss
	for _, one in fired do
		local from = now
		if self.set.rate > 0 then
			self.busy = math.max(self.busy, now) + size(one.args) / self.set.rate
			from = self.busy
		end
		if one.remote ~= "Snapshots" then
			reliably(self, self.ways.down, from, one)
		elseif loses then
			self.lost += 1
		else
			put(self, self.ways.loose, arrival(self, from), one)
		end
	end
	local out = come(self.ways.down, now)
	for _, one in come(self.ways.loose, now) do
		table.insert(out, one)
	end
	return out
end

function Line.up(self: Line, tick: number, intents: { any }): { any }
	local now = tick * 1000 / 60
	begin(self, tick, 2)
	for _, intent in intents do
		reliably(self, self.ways.up, now, intent)
	end
	return come(self.ways.up, now)
end

return Line
