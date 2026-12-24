--!strict
-- Rodustry: original file (GPL-3.0).
-- How much of each of Roblox's frames the game's own may have (Pace), so that a player has 60 a second. Pace gives the game all of its
-- budget, and with it the game has more frames than anyone sees, while Roblox's come late for it. So whoever is late gives back as much
-- as they are late by: the game then has fewer frames, never less than one in GAP seconds, and what moves glides on in each of
-- Roblox's as before (Stage.between).
--
--   share:frame(seconds, used, games)   one of Roblox's frames took so long, in which the game had `used` seconds, and so many of
--                                       its frames ended
--   share.spared                        what the game gives back of its budget, in seconds
--
-- It is found by trying. What was given back stays only if frames are shorter for it: where the graphics card or the screen is what
-- they wait for, the game takes it all again. Once frames are on time a little is taken back now and then, and if they are late for
-- it, the next try comes after twice the time.
local Share = {}
Share.__index = Share

-- What a frame is to take, and from when on it is late: frames of a screen with 60 pictures a second differ by some.
Share.AIM = 1 / 60
Share.LATE = 1 / 58.5
-- How far apart the game's frames may become for this, in seconds. The world is drawn in every other one (Turns).
Share.GAP = 1 / 30
-- For how long frames are looked at before anything is decided, in seconds. One longer than LONGEST isn't late, but loads.
local LOOKED, LONGEST = 0.5, 0.25
-- A frame that is so many times as long as the middle one counts for no more: a single long one makes a second late, and no share of the
-- game's would have helped it. And how many looks in a row have to be late before the first is given back.
local ODD, LATE_LOOKS = 1.5, 2
-- What is less than that isn't worth a change, and how much is taken back at a time.
local LEAST, BACK = 0.0003, 0.0005
-- What frames have to be shorter by, as a part of what the game gave back, and how many times in a row they have to be found not to be: a
-- second in which something else took long says nothing.
local HELPS, SURE = 1 / 3, 4
-- Of how many looks the mean cost of a frame of the game's is: one look's can be a third off. A look that is so much dearer than the mean
-- is believed at once, as when a fight begins, but only for as long as it lasts: costs jump, and the dearest would hold back all others.
local MEAN, DEARER = 8, 1.15
-- For how long frames are on time before some is taken back, and after how long it is tried again where it was no help: at first and at
-- most, in seconds.
local SOON, SELDOM = 4, 64
local AGAIN, RARELY = 10, 160

export type Share = typeof(setmetatable(
	{} :: {
		spared: number,
		-- What was looked at so far: how long, how many frames, what the game had of them, and how many of its own ended.
		seconds: number,
		frames: { number },
		used: number,
		games: number,
		-- What a frame took and what the game had of it before it gave something back, until it is known whether that helps.
		before: { took: number, used: number, doubts: number }?,
		-- What a frame of the game's costs on average of late, 0 before it is known.
		cost: number,
		-- How many looks in a row were late.
		late: number,
		-- How long there was room, whether some was just taken back, and how long it waits for that.
		room: number,
		tried: boolean,
		patience: number,
		-- For how long nothing is given back, and for how long after the next time that it doesn't help.
		rests: number,
		again: number,
	},
	Share
))

function Share.new(): Share
	return setmetatable({
		spared = 0,
		seconds = 0,
		frames = {},
		used = 0,
		games = 0,
		before = nil :: any,
		cost = 0,
		late = 0,
		room = 0,
		tried = false,
		patience = SOON,
		rests = 0,
		again = AGAIN,
	}, Share)
end

-- What was looked at until now is of something else.
local function look(self: Share)
	self.seconds, self.used, self.games = 0, 0, 0
	table.clear(self.frames)
end

-- What a frame took of those that were looked at.
local function usual(frames: { number }): number
	table.sort(frames)
	local most, sum = frames[(#frames + 1) // 2] * ODD, 0
	for _, seconds in frames do
		sum += math.min(seconds, most)
	end
	return sum / #frames
end

-- What it has learned is of another world, or of when the game had more to do for the player.
function Share.forget(self: Share)
	look(self)
	self.spared, self.before, self.cost, self.late = 0, nil, 0, 0
	self.room, self.tried, self.patience, self.rests, self.again = 0, false, SOON, 0, AGAIN
end

-- budget: what the game may have at most.
function Share.frame(self: Share, seconds: number, used: number, games: number, budget: number)
	if seconds > LONGEST then
		look(self)
		self.before = nil
		return
	end
	self.seconds += seconds
	table.insert(self.frames, seconds)
	self.used += used
	self.games += games
	if self.seconds < LOOKED then
		return
	end
	local looked, took, had = self.seconds, usual(self.frames), self.used / #self.frames
	local dear = 0
	if self.games > 0 then
		local cost = self.used / self.games
		self.cost = if self.cost == 0 then cost else self.cost + (cost - self.cost) / MEAN
		dear = if cost > self.cost * DEARER then cost else self.cost
	end
	-- What it is given now, and what it had over that: a piece that can't be cut ends when it ends.
	local has = budget - self.spared
	local over = math.max(0, had - has)
	-- With less, its frames would be further apart than GAP.
	local least = if self.cost > 0 then math.max(self.cost, dear) * took / Share.GAP - over else budget
	look(self)
	self.rests = math.max(0, self.rests - looked)
	local before = self.before
	self.before = nil
	if before ~= nil and before.used - had > LEAST and before.took - took < (before.used - had) * HELPS then
		before.doubts += 1
		if before.doubts < SURE then
			self.before = before
			return
		end
		self.spared, self.rests = 0, self.again
		self.again = math.min(self.again * 2, RARELY)
		self.room, self.tried = 0, false
		return
	end
	if before ~= nil and before.used - had > LEAST then
		-- It helps here, so the next doubt is a new one.
		self.again = AGAIN
	end
	if has < least then
		self.spared = math.max(0, budget - least)
	end
	if took > Share.LATE then
		self.late += 1
		if self.tried then
			self.patience = math.min(self.patience * 2, SELDOM)
		end
		self.room, self.tried = 0, false
		local share = math.max(least, math.min(had, has) - (took - Share.AIM))
		if
			self.rests <= 0
			and (self.spared > 0 or self.late >= LATE_LOOKS)
			and budget - self.spared - share > LEAST
		then
			self.spared = budget - share
			self.before = { took = took, used = had, doubts = 0 }
		end
		return
	end
	self.late = 0
	if self.tried then
		-- It was right.
		self.tried, self.patience = false, SOON
	end
	if self.spared > 0 then
		self.room += looked
		if self.room >= self.patience then
			self.spared = math.max(0, self.spared - BACK)
			self.room, self.tried = 0, true
		end
	end
end

return Share
