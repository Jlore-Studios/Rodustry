--!strict
-- Rodustry: original file (GPL-3.0).
-- Where a client shows what moves, in each frame of the screen, while the game's own frame takes several of those
-- (roblox/client/Pace). The game says where everything is as its frame begins, and that is never touched here. What is shown
-- is worked out from it, by the time:
--
--   - What others move (units, bullets), and the camera, is shown a little late: it goes from where it was to where the game has it,
--     at the speed it had, and arrives as the game's next frame has its places. If that comes late it waits there. So it never
--     goes further than it did, and never back.
--   - The player's own unit isn't late: it goes on as it went (Ahead). Where the game then has it elsewhere, what is shown gets
--     there within a few frames, without a jump, unless it is so far that it was put there.
--
--   - A camera that follows the player's unit goes by that: only what it is off it is late. So the unit stands still on the screen as
--     it flies.
--
--   glides:aim(at, now, x, y, height, unit)   the game has its places as of the time `at`, in seconds, and the camera is at x and
--                                  y. It follows unit, an Ahead, or nothing
--   glides:adopt(list, now)        a list is about to be shown: what its entities own is moved to where they are shown
--   glides:advance(now, seconds)   a frame of the screen: from here on, x and y are the places, by the list's entities, and eye
--                                  is the camera
--
-- With a game whose frame is done in the screen's own, as in a small world, all is shown just where the game has it.
local Glides = {}
Glides.__index = Glides

local Ahead = {}
Ahead.__index = Ahead
Glides.Ahead = Ahead

-- How fast what is shown makes up for being late, or how much slower time goes for it: a twentieth, which nobody sees.
local CATCHES_UP = 0.05
-- What is shown is never later than this, in seconds.
local LATEST = 0.25
-- For how many of the game's frames the least time that was left over is looked at, before it is made up for, but for SPARE seconds
-- of it: a wait is seen at once, and a hundredth of a second later isn't.
local LOOKS = 30
local SPARE = 0.008
-- Times that are as near as this are the same: they are sums of the frames' lengths.
local SAME = 1e-6
-- How soon a wrong guess is put right, in seconds: by then a third of it is left.
local RIGHTS = 0.06
-- What is further off than this, in world units, didn't go there: it was put there. In a frame of the game's that holds more time than
-- LONG seconds things go further, up to one of LONGEST: after more, nothing was shown for a while.
Ahead.FAR = 48
local LONG, LONGEST = 4 / 60, 17 / 60

function Glides.far(seconds: number): number
	return if seconds > LONGEST then Ahead.FAR else Ahead.FAR * math.max(1, seconds / LONG)
end

export type Ahead = typeof(setmetatable(
	{} :: {
		-- Whether it has a place, and where the game had it, when, and how far it goes in a second.
		known: boolean,
		x: number,
		y: number,
		at: number,
		vx: number,
		vy: number,
		-- How far from there it is shown, at the time `at`.
		offX: number,
		offY: number,
		-- When it was last asked for: if not after `at`, nobody has seen a guess, and nothing is to be put right.
		asked: number,
	},
	Ahead
))

function Ahead.new(): Ahead
	return setmetatable({ known = false, x = 0, y = 0, at = 0, vx = 0, vy = 0, offX = 0, offY = 0, asked = 0 }, Ahead)
end

-- Where it is shown at a time.
function Ahead.where(self: Ahead, at: number): (number, number)
	local since = at - self.at
	if since <= 0 then
		return self.x + self.offX, self.y + self.offY
	end
	self.asked = at
	local left = math.exp(-since / RIGHTS)
	return self.x + self.vx * since + self.offX * left, self.y + self.vy * since + self.offY * left
end

-- The game has it at a place as of a time, and it goes so far in a second. now: the time that is shown.
function Ahead.set(self: Ahead, x: number, y: number, vx: number, vy: number, at: number, now: number)
	local guessed = self.known and (self.asked > self.at or self.offX ~= 0 or self.offY ~= 0)
	local offX, offY = 0, 0
	if guessed then
		local wasX, wasY = self:where(now)
		local since, far = now - at, Glides.far(at - self.at)
		offX, offY = wasX - (x + vx * since), wasY - (y + vy * since)
		if offX * offX + offY * offY > far * far or (offX + offY) * 0 ~= 0 then
			offX, offY = 0, 0
		else
			-- It is what is left of it now.
			local left = math.exp(-since / RIGHTS)
			offX, offY = offX / left, offY / left
		end
	end
	self.known = true
	self.x, self.y, self.vx, self.vy, self.at = x, y, vx, vy, at
	self.offX, self.offY = offX, offY
end

function Ahead.forget(self: Ahead)
	self.known, self.asked, self.at = false, 0, 0
end

export type Eye = { x: number, y: number, height: number }

export type Glides = typeof(setmetatable(
	{} :: {
		-- The entities of the picture that is shown, where they are shown, and where they go, by their numbers in it.
		entities: { any },
		count: number,
		x: { number },
		y: { number },
		toX: { number },
		toY: { number },
		-- The time that is shown, and the one that the game has its places of.
		shown: number,
		till: number,
		-- The least time that was left over as the game's next places came, of late, and how many times it was looked at.
		spare: number,
		looked: number,
		-- What of it can be made up for, in seconds.
		late: number,
		-- Where the camera is shown and how much of the world it sees from top to bottom, and where it goes.
		eye: Eye,
		toEye: Eye,
		-- What the camera follows, how far from that it is shown, and how far from it the game has it.
		follows: Ahead?,
		offX: number,
		offY: number,
		toOffX: number,
		toOffY: number,
		-- What the player moves: by entity, or nil. The caller sets it.
		ahead: (entity: any) -> Ahead?,
	},
	Glides
))

local function none(_entity: any): Ahead?
	return nil
end

function Glides.new(ahead: ((entity: any) -> Ahead?)?): Glides
	return setmetatable({
		entities = {},
		count = 0,
		x = {},
		y = {},
		toX = {},
		toY = {},
		shown = 0,
		till = 0,
		spare = math.huge,
		looked = 0,
		late = 0,
		eye = { x = 0, y = 0, height = 0 },
		toEye = { x = 0, y = 0, height = 0 },
		follows = nil,
		offX = 0,
		offY = 0,
		toOffX = 0,
		toOffY = 0,
		ahead = ahead or none,
	}, Glides)
end

-- The game's camera is elsewhere.
function Glides.look(self: Glides, x: number, y: number, height: number)
	local eye, toEye = self.eye, self.toEye
	toEye.x, toEye.y, toEye.height = x, y, height
	local follows = self.follows
	self.toOffX = if follows ~= nil then x - follows.x else x
	self.toOffY = if follows ~= nil then y - follows.y else y
	if math.abs(x - eye.x) > height or math.abs(y - eye.y) > height or eye.height == 0 then
		eye.x, eye.y, eye.height = x, y, height
		self.offX, self.offY = self.toOffX, self.toOffY
	end
end

-- The camera is shown at a place at a time, whatever it was at.
function Glides.put(self: Glides, x: number, y: number, height: number, at: number)
	local eye, follows = self.eye, self.follows
	local fromX, fromY = 0, 0
	if follows ~= nil then
		fromX, fromY = follows:where(at)
	end
	eye.x, eye.y, eye.height = x, y, height
	self.offX, self.offY = x - fromX, y - fromY
end

-- The game's frame that began at a time has its places, and its camera is at (x, y). One that went further than it sees was put
-- there, as by a click on the minimap. now: the time that is shown. follows: what the camera goes along with, which has its place.
function Glides.aim(self: Glides, at: number, now: number, x: number, y: number, height: number, follows: Ahead?)
	if (follows :: any) ~= self.follows then
		-- It is shown where it was.
		self.follows = follows
		self:put(self.eye.x, self.eye.y, self.eye.height, now)
	end
	self:look(x, y, height)
	local left = self.till - self.shown
	self.spare = math.min(self.spare, left)
	self.looked += 1
	if self.looked >= LOOKS then
		self.late, self.spare, self.looked = math.max(self.spare - SPARE, 0), math.huge, 0
	end
	local FAR = Glides.far(at - self.till)
	self.till = math.max(at, self.shown)
	if self.till - self.shown > LATEST then
		self.shown = self.till - LATEST
	end
	local entities, xs, ys, toX, toY = self.entities, self.x, self.y, self.toX, self.toY
	for n = 1, self.count do
		local entity = entities[n]
		local goX, goY = entity.x, entity.y
		toX[n], toY[n] = goX, goY
		local dx, dy = goX - xs[n], goY - ys[n]
		if dx > FAR or dx < -FAR or dy > FAR or dy < -FAR then
			-- It was put there.
			xs[n], ys[n] = goX, goY
		end
	end
end

-- Shows everything where it is at a time that has come.
function Glides.advance(self: Glides, at: number, seconds: number)
	local left = self.till - self.shown
	if self.late > 0 then
		local gains = math.min(seconds * CATCHES_UP, self.late)
		self.late -= gains
		seconds += gains
	end
	local arrives = left <= seconds + SAME
	local part = if arrives then 1 else seconds / left
	self.shown = if arrives then self.till else self.shown + seconds
	local eye, toEye = self.eye, self.toEye
	self.offX += (self.toOffX - self.offX) * part
	self.offY += (self.toOffY - self.offY) * part
	eye.height += (toEye.height - eye.height) * part
	local follows: any = self.follows
	if part == 1 and (follows == nil or (follows.at == at and follows.offX == 0 and follows.offY == 0)) then
		-- Just there, without what adding and taking away rounds.
		eye.x, eye.y, eye.height = toEye.x, toEye.y, toEye.height
	elseif follows == nil then
		eye.x, eye.y = self.offX, self.offY
	else
		local x, y = follows:where(at)
		eye.x, eye.y = x + self.offX, y + self.offY
	end
	local entities, xs, ys, toX, toY, ahead = self.entities, self.x, self.y, self.toX, self.toY, self.ahead
	for n = 1, self.count do
		local own = ahead(entities[n])
		if own ~= nil then
			xs[n], ys[n] = own:where(at)
		elseif part == 1 then
			xs[n], ys[n] = toX[n], toY[n]
		else
			local x, y = xs[n], ys[n]
			xs[n], ys[n] = x + (toX[n] - x) * part, y + (toY[n] - y) * part
		end
	end
end

-- Takes over the entities of a finished list (DrawList), before it is shown: those that the last one had stay where they
-- are shown, and all that they own in the new one goes there. at: the time that is shown.
function Glides.adopt(self: Glides, list: any, at: number)
	local places: { [any]: number } = {}
	for n = 1, self.count do
		-- Of one that drew twice, the last.
		places[self.entities[n]] = n
	end
	local count, entities, drawnX, drawnY = list.owned, list.entities, list.entityX, list.entityY
	local xs, ys, toX, toY =
		table.create(count, 0), table.create(count, 0), table.create(count, 0), table.create(count, 0)
	local moved = false
	for n = 1, count do
		local entity = entities[n]
		local x, y = drawnX[n], drawnY[n]
		toX[n], toY[n] = x, y
		local own, before = self.ahead(entity), places[entity]
		if own ~= nil then
			x, y = own:where(at)
		elseif before ~= nil then
			x, y = self.x[before], self.y[before]
		end
		if (x + y) * 0 ~= 0 then
			x, y = drawnX[n], drawnY[n]
		end
		xs[n], ys[n] = x, y
		moved = moved or x ~= drawnX[n] or y ~= drawnY[n]
	end
	if moved then
		list:shift(xs, ys)
	end
	self.entities, self.count = table.move(entities, 1, count, 1, table.create(count)), count
	self.x, self.y, self.toX, self.toY = xs, ys, toX, toY
end

-- The world is gone, or isn't shown.
function Glides.clear(self: Glides)
	self.entities, self.count = {}, 0
	self.x, self.y, self.toX, self.toY = {}, {}, {}, {}
	self.eye.height, self.follows = 0, nil
end

return Glides
