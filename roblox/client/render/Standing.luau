--!strict
-- Rodustry: original file (GPL-3.0).
-- A kept list whose sprites stand in the world where they are, as a chunk of cached blocks does: up to a thousand of them, which all came as the
-- camera first saw a corner of the chunk, and all went as it saw the last of it. Each time that was the longest frame of a flight.
--
--   lay(run)      has run say all that the list shows (say), and holds that against what stands there. What is the same stays, as the
--                 rest of a chunk does when one building of it changes
--   fill(...)     puts in place whatever is in the box that is seen, and of the rest, those near the box first, as many as that leaves of so
--                 many in a frame: so most stand there before they are seen
--   leave(...)    for a frame that doesn't have the list: only what is in the box goes. The rest stays where it is, since nobody sees it,
--                 and what doesn't move costs nothing. A camera that comes back finds it there
--   cede(...)     one picture shows some of it from now on (Plates), and their sprites go. As soon as the list has one of those no more, or
--                 has something new under one, the picture goes and all of them are back, in the same frame
--
-- Levels are counted from the list's own lowest: a list that comes to lie higher is laid no second time.
local Backend = require("./Backend")

local Standing = {}
Standing.__index = Standing

type Item = {
	look: Backend.Look,
	x: number,
	y: number,
	-- How far the sprite reaches from its middle, however it is turned.
	reach: number,
	level: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number,
	-- What it shows of an image that repeats, or of a sheet.
	part: { number }?,
	-- Its sprite, once it has one, and at which level that is, or nil if it isn't in the world.
	sprite: Backend.Sprite?,
	at: number?,
	-- Whether a picture shows it, so that it has nowhere to be, and whether the last list hadn't got it yet.
	ceded: boolean,
	fresh: boolean,
	-- Another in the same place, while two lists are held against each other.
	next: Item?,
}

-- What shows some of it in place of their sprites (Plates).
export type Picture = {
	place: (self: any, level: number) -> (),
	drop: (self: any) -> (),
}

export type Standing = typeof(setmetatable(
	{} :: {
		backend: Backend.Backend,
		items: { Item },
		-- Those that aren't where they are to be. The nearest are last.
		due: { Item },
		-- What the last list had, by look and place, while the next one is laid.
		before: { [Backend.Look]: { [number]: Item } },
		base: number,
		-- How many levels it takes.
		tall: number,
		-- How many have a sprite.
		made: number,
		-- The box around all of it.
		left: number,
		bottom: number,
		right: number,
		top: number,
		picture: Picture?,
		-- How many lists were laid, and whether it is over.
		version: number,
		over: boolean,
	},
	Standing
))

-- Places are told apart to a 64th of a unit, in one number.
local FINE, ACROSS = 64, 2 ^ 26
-- The level of a picture that isn't shown: far below the ground.
local AWAY = -300000

function Standing.new(backend: Backend.Backend): Standing
	return setmetatable({
		backend = backend,
		items = {},
		due = {},
		before = {},
		base = 0,
		tall = 0,
		made = 0,
		left = math.huge,
		bottom = math.huge,
		right = -math.huge,
		top = -math.huge,
		picture = nil :: Picture?,
		version = 0,
		over = false,
	}, Standing)
end

local function placeOf(x: number, y: number): number
	return math.round(x * FINE) * ACROSS + math.round(y * FINE)
end

local function samePart(a: { number }?, b: { number }?): boolean
	if a == nil or b == nil then
		return a == b
	end
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

-- One more that the list shows. part is only read.
function Standing.say(
	self: Standing,
	look: Backend.Look,
	x: number,
	y: number,
	level: number,
	rotation: number,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	color: number,
	alpha: number,
	part: { number }?
)
	local places, place = self.before[look], placeOf(x, y)
	local was, last = if places ~= nil then places[place] else nil, nil :: Item?
	while was ~= nil do
		if
			was.x == x
			and was.y == y
			and was.rotation == rotation
			and was.width == width
			and was.height == height
			and was.flipX == flipX
			and was.flipY == flipY
			and was.color == color
			and was.alpha == alpha
			and samePart(was.part, part)
		then
			-- Nobody else gets it.
			if last ~= nil then
				last.next = was.next
			else
				places[place] = was.next :: any
			end
			was.next, was.level = nil, level
			table.insert(self.items, was)
			return
		end
		last, was = was, was.next
	end
	table.insert(self.items, {
		look = look,
		x = x,
		y = y,
		reach = math.sqrt(width * width + height * height) / 2,
		level = level,
		rotation = rotation,
		width = width,
		height = height,
		flipX = flipX,
		flipY = flipY,
		color = color,
		alpha = alpha,
		part = if part ~= nil then table.clone(part) else nil,
		sprite = nil,
		at = nil,
		ceded = false,
		fresh = true,
		next = nil,
	})
end

local function free(self: Standing, sprite: Backend.Sprite)
	local backend = self.backend
	self.made -= 1
	(backend.spare or backend.destroy)(backend, sprite)
end

-- Notes which aren't where they are to be. Those near a place are last.
local function look(self: Standing, x: number, y: number)
	local due, base = self.due, self.base
	table.clear(due)
	for _, item in self.items do
		if item.at ~= base + item.level and not item.ceded then
			table.insert(due, item)
		end
	end
	if #due > 1 then
		local far: { [Item]: number } = {}
		for n, item in due do
			-- Of two that are as far, the one that the list has first comes first.
			far[item] = (item.x - x) ^ 2 + (item.y - y) ^ 2 + n / 1e6
		end
		table.sort(due, function(a: Item, b: Item): boolean
			return far[a] > far[b]
		end)
	end
end

-- How far a sprite reaches from its middle, to each side and up and down.
function Standing.extent(item: Item): (number, number)
	local turn = item.rotation % 180
	if turn == 0 then
		return item.width / 2, item.height / 2
	elseif turn == 90 then
		return item.height / 2, item.width / 2
	end
	return item.reach, item.reach
end

-- Whether two of them lie over each other, and don't just touch.
function Standing.meet(a: Item, b: Item): boolean
	local acrossA, upA = Standing.extent(a)
	local acrossB, upB = Standing.extent(b)
	return math.abs(a.x - b.x) < acrossA + acrossB - 0.01 and math.abs(a.y - b.y) < upA + upB - 0.01
end

-- Whether something came that lies under what the picture shows. What is over it can stay a sprite: the picture is below all of them.
local function buried(self: Standing): boolean
	local fresh: { Item } = {}
	for _, item in self.items do
		if item.fresh then
			table.insert(fresh, item)
		elseif item.ceded then
			for _, other in fresh do
				if Standing.meet(item, other) then
					return true
				end
			end
		end
	end
	return false
end

-- The picture goes, and its sprites are to come back.
local function regain(self: Standing)
	local picture = self.picture
	if picture ~= nil then
		self.picture = nil
		picture:drop()
		for _, item in self.items do
			item.ceded = false
		end
	end
end

-- The same between two frames, for what the camera is at x, y: the next one has them.
function Standing.regain(self: Standing, x: number, y: number)
	regain(self)
	look(self, x, y)
end

-- Has a picture show these and no others of what stands there, each of which it has as it is. It lies under all of the sprites. The one
-- before it goes.
function Standing.cede(self: Standing, picture: Picture, which: { [Item]: boolean })
	local backend, before = self.backend, self.picture
	local gone = {}
	local due = self.due
	for _, item in self.items do
		local ceded = which[item] == true
		if ceded and item.at ~= nil then
			item.at = nil
			table.insert(gone, item.sprite)
		elseif item.ceded and not ceded then
			table.insert(due, item)
		end
		item.ceded = ceded
	end
	local keep = 0
	for n = 1, #due do
		local item = due[n]
		if not item.ceded then
			keep += 1
			due[keep] = item
		end
	end
	for n = #due, keep + 1, -1 do
		due[n] = nil
	end
	self.picture = picture
	picture:place(self.base)
	if before ~= nil then
		before:drop()
	end
	if #gone > 0 then
		local hideAll = backend.hideAll
		if hideAll ~= nil then
			hideAll(backend, gone, #gone)
		else
			for _, sprite in gone do
				backend:hide(sprite)
			end
		end
	end
end

-- Has run say what the list shows now, and return how many levels that takes. The camera is at x, y.
function Standing.lay(self: Standing, base: number, x: number, y: number, run: () -> number)
	local before, old = self.before, self.items
	for n = #old, 1, -1 do
		local item = old[n]
		local places = before[item.look]
		if places == nil then
			places = {}
			before[item.look] = places
		end
		local place = placeOf(item.x, item.y)
		item.next = places[place]
		places[place] = item
	end
	self.items = {}
	self.base, self.tall = base, run()
	table.clear(before)
	-- Which of the old ones are in the new list.
	local stays: { [Item]: boolean } = {}
	local left, bottom, right, top = math.huge, math.huge, -math.huge, -math.huge
	for _, item in self.items do
		stays[item] = true
		left, right = math.min(left, item.x - item.reach), math.max(right, item.x + item.reach)
		bottom, top = math.min(bottom, item.y - item.reach), math.max(top, item.y + item.reach)
	end
	self.left, self.bottom, self.right, self.top = left, bottom, right, top
	local broken = false
	for _, item in old do
		item.next = nil
		if not stays[item] then
			broken = broken or item.ceded
			if item.sprite ~= nil then
				free(self, item.sprite)
				item.sprite, item.at = nil, nil
			end
		end
	end
	if self.picture ~= nil and (broken or buried(self)) then
		regain(self)
	end
	for _, item in self.items do
		item.fresh = false
	end
	self.version += 1
	look(self, x, y)
end

-- The same list, over another level.
function Standing.rise(self: Standing, base: number, x: number, y: number)
	if base ~= self.base then
		self.base = base
		look(self, x, y)
	end
end

local function make(self: Standing, item: Item): Backend.Sprite
	local backend = self.backend
	local sprite = backend:create(item.look)
	self.made += 1
	item.sprite = sprite
	backend:setSize(sprite, item.width, item.height)
	if item.flipX or item.flipY then
		backend:setFlip(sprite, item.flipX, item.flipY)
	end
	local color = item.color
	backend:setColor(
		sprite,
		bit32.extract(color, 0, 8) / 255,
		bit32.extract(color, 8, 8) / 255,
		bit32.extract(color, 16, 8) / 255,
		item.alpha
	)
	local part = item.part
	if part ~= nil then
		backend:setPart(sprite, part[1], part[2], part[3], part[4])
	end
	return sprite
end

-- Puts all in place that is in a box, and of the others as many as there may still be in this frame. What moves is added to these, after so
-- many. comes: how many of those in the box that have no sprite yet get one, the nearest first, or all without it. Returns how many there are
-- then, how many there may still be of the others, and how many got one in the box or, if some have to wait, nil.
function Standing.fill(
	self: Standing,
	left: number,
	bottom: number,
	right: number,
	top: number,
	most: number,
	moved: { Backend.Sprite },
	placements: { number },
	moves: number,
	comes: number?
): (number, number, number?)
	local picture = self.picture
	if picture ~= nil then
		picture:place(self.base)
	end
	local due = self.due
	local count = #due
	if count == 0 then
		return moves, most, 0
	end
	local base, keep = self.base, 0
	-- How many in the box have to wait.
	local wait, came = 0, 0
	if comes ~= nil then
		for _, item in due do
			local x, y, reach = item.x, item.y, item.reach
			if
				item.sprite == nil
				and x + reach >= left
				and x - reach <= right
				and y + reach >= bottom
				and y - reach <= top
			then
				came += 1
			end
		end
		wait = math.max(0, came - comes)
	end
	local late = wait > 0
	local others = count - most
	for n = 1, count do
		local item = due[n]
		local x, y, reach = item.x, item.y, item.reach
		if x + reach < left or x - reach > right or y + reach < bottom or y - reach > top then
			if n <= others then
				keep += 1
				due[keep] = item
				continue
			end
		elseif wait > 0 and item.sprite == nil then
			wait -= 1
			keep += 1
			due[keep] = item
			continue
		end
		local sprite, level = item.sprite or make(self, item), base + item.level
		item.at = level
		moves += 1
		moved[moves] = sprite
		local at = moves * 4 - 4
		placements[at + 1], placements[at + 2], placements[at + 3], placements[at + 4] = x, y, level, item.rotation
	end
	for n = count, keep + 1, -1 do
		due[n] = nil
	end
	return moves, math.max(0, most - (count - keep)), if late then nil else came
end

-- The frame doesn't have the list: what is in the box goes. Nothing is, where the camera just went on.
function Standing.leave(self: Standing, left: number, bottom: number, right: number, top: number)
	local picture = self.picture
	if picture ~= nil then
		picture:place(AWAY)
	end
	if self.left > right or self.right < left or self.bottom > top or self.top < bottom then
		return
	end
	local backend, gone = self.backend, {}
	for _, item in self.items do
		local x, y, reach = item.x, item.y, item.reach
		if item.at ~= nil and x + reach >= left and x - reach <= right and y + reach >= bottom and y - reach <= top then
			item.at = nil
			table.insert(gone, item.sprite)
			table.insert(self.due, item)
		end
	end
	if #gone == 0 then
		return
	end
	local hideAll = backend.hideAll
	if hideAll ~= nil then
		hideAll(backend, gone, #gone)
	else
		for _, sprite in gone do
			backend:hide(sprite)
		end
	end
end

-- Gives up to so many of its sprites back. Returns whether it has none left. Nothing may be laid after that.
function Standing.release(self: Standing, most: number): boolean
	self.over = true
	regain(self)
	local items = self.items
	for n = #items, 1, -1 do
		local item = items[n]
		if item.sprite ~= nil then
			if most <= 0 then
				return false
			end
			most -= 1
			free(self, item.sprite)
		end
		items[n] = nil
	end
	table.clear(self.due)
	return true
end

function Standing.destroy(self: Standing)
	self.over = true
	regain(self)
	for _, item in self.items do
		if item.sprite ~= nil then
			self.backend:destroy(item.sprite)
		end
	end
	table.clear(self.items)
	table.clear(self.due)
	self.made = 0
end

return Standing
