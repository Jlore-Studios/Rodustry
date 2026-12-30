--!strict
-- Rodustry: original file (GPL-3.0).
-- Buildings that stand as an image: a chunk of cached blocks (BlockRenderer.cacheChunk: walls, routers, sorters, containers, pipes without
-- what flows in them) is hundreds of sprites, and what Roblox takes to draw a frame goes by how many stand on the screen. So once nothing of a
-- chunk has changed for STILL seconds it is baked into one, as the floor is and by what bakes the floor, and its sprites go (Standing.cede).
--
--   plates:see(standing)              SpriteFrame: this frame shows it
--   plates:finish(pixels, free)       ends a frame, in which a unit has so many of the screen's pixels. free: whether nothing else waits to be
--                                     baked, which comes first
--   plates:forget(x, y)               all are sprites again, from the next frame on
--
-- A player never sees an old building. Where one of a chunk's goes or looks otherwise, the image goes in that same frame, and what is there
-- now stands as sprites until it has been still again. One that is only new is a sprite over the image. What isn't in a chunk's list never
-- was in its image: cracks, what moves, turns or glows, the light of a status, power lines.
--
-- What stays a sprite: what sticks out of the image, what an image can't show (a glyph, a part that repeats, a turn that isn't a right angle),
-- and whatever lies over one of those.
--
-- Images are as sharp as the screen has use for, and less so if else all that is seen would take more than the limit. They are content that
-- can't be edited soon after, and the canvases are the floor's, so none of the 80 MB that a client has for images it can edit are for these.
local ChunkGrid = require("./ChunkGrid")
local FloorBaker = require("./FloorBaker")
local Standing = require("./Standing")

local Plates = {}
Plates.__index = Plates

-- For how many seconds nothing of a chunk may have changed, and how long one that couldn't be baked waits.
local STILL, AGAIN = 3, 5
-- How many sprites have to go for an image to be worth it.
local LEAST = 12
-- How many frames and seconds the sprites stay over their image, which Roblox may need some to load.
local OVERLAP, OVERLAP_SECONDS = 10, 1 / 6
-- How many pixels to a unit an image has, and at least.
local SHARP, BLUNT = 4, 1
-- What one is wide and high, in units, and what its edges are on: the middle between two tiles.
local UNITS, TILE = ChunkGrid.CHUNK * 8, 8
-- After how many frames out of sight one that has no image is no longer noted.
local LOST = 600
-- The level of what isn't shown: far below the ground.
local AWAY = -300000

type Item = any
type Picture = Standing.Picture & { baker: any, chunk: any, sharp: number, weight: number }

type Record = {
	standing: Standing.Standing,
	-- Which list of it this knows, and since when it is there.
	version: number,
	since: number,
	-- The last frame it was seen in.
	seen: number,
	-- What of it can be in an image, in the order it is drawn in, once that was asked, and how many of these no image shows.
	which: { Item }?,
	gain: number,
	-- The frame and the time from which on its new image takes the sprites' place.
	coming: { picture: Picture, which: { [Item]: boolean }, frame: number, at: number }?,
	-- The list that has something whose pixels can't be read.
	failed: number,
}

export type Options = {
	-- How many images as sharp as can be there may be, at most. One with half as many pixels to a unit counts for a quarter.
	limit: number,
	-- Lets a frame go by.
	pause: (() -> ())?,
	-- The time in seconds: os.clock without it.
	now: (() -> number)?,
}

export type Plates = typeof(setmetatable(
	{} :: {
		baker: FloorBaker.FloorBaker,
		limit: number,
		pause: (() -> ())?,
		now: () -> number,
		records: { Record },
		of: { [Standing.Standing]: Record },
		frame: number,
		-- What all the images weigh, and whether one is being made.
		weight: number,
		busy: boolean,
	},
	Plates
))

function Plates.new(baker: any, options: Options): Plates
	return setmetatable({
		baker = baker,
		limit = options.limit,
		pause = options.pause,
		now = options.now or os.clock,
		records = {},
		of = {},
		frame = 0,
		weight = 0,
		busy = false,
	}, Plates)
end

local function pictureOf(record: Record): Picture?
	return record.standing.picture :: any
end

local function dropComing(record: Record)
	local coming = record.coming
	if coming ~= nil then
		record.coming = nil
		coming.picture:drop()
	end
end

function Plates.see(self: Plates, standing: Standing.Standing)
	local record = self.of[standing]
	if record == nil then
		record = {
			standing = standing,
			version = -1,
			since = 0,
			seen = 0,
			which = nil,
			gain = 0,
			coming = nil,
			failed = -1,
		}
		self.of[standing] = record
		table.insert(self.records, record)
	end
	record.seen = self.frame
	if record.version ~= standing.version then
		record.version, record.since, record.which = standing.version, self.now(), nil
		-- What is about to come shows what was there before.
		dropComing(record)
	end
	local coming = record.coming
	if coming ~= nil then
		coming.picture:place(standing.base)
	end
end

-- Where an image of a standing list begins: its left and its bottom, on a line between two tiles, with as much beside the list on either side.
local function corner(from: number, to: number): number
	return math.floor(((from + to - UNITS) / 2 + TILE / 2) / TILE + 0.5) * TILE - TILE / 2
end

local function placeOf(standing: Standing.Standing): (number, number)
	local left, bottom, right, top = math.huge, math.huge, -math.huge, -math.huge
	for _, item in standing.items do
		local across, up = Standing.extent(item :: any)
		left, right = math.min(left, item.x - across), math.max(right, item.x + across)
		bottom, top = math.min(bottom, item.y - up), math.max(top, item.y + up)
	end
	return corner(left, right), corner(bottom, top)
end

-- Notes what of a list can be in its image.
local function ask(record: Record)
	local standing = record.standing
	local which: { Item }, others: { Item }, gain = {}, {}, 0
	local left, bottom = 0, 0
	if #standing.items > 0 then
		left, bottom = placeOf(standing)
	end
	for _, item: Item in standing.items :: any do
		local look, across, up = item.look, Standing.extent(item)
		local fits = (look.kind == "rect" or (look.kind == "image" and look.image ~= nil))
			and look.object == nil
			and item.part == nil
			and item.rotation % 90 == 0
			and item.x - across >= left
			and item.y - up >= bottom
			and item.x + across <= left + UNITS
			and item.y + up <= bottom + UNITS
		if fits then
			for _, other in others do
				if Standing.meet(item, other) then
					fits = false
					break
				end
			end
		end
		if fits then
			table.insert(which, item)
			gain += if item.ceded then 0 else 1
		else
			table.insert(others, item)
		end
	end
	record.which, record.gain = which, gain
end

-- What stands, as a draw list that FloorBaker paints.
local Sheet = { SPRITE = 1 }
Sheet.__index = Sheet

function Sheet.kind(): number
	return 1
end

function Sheet.source(self: any, i: number): any
	return self.textures[i + 1]
end

function Sheet.uv(self: any, i: number): (number, number, number, number)
	local look = self.items[i + 1].look
	return look.u, look.v, look.u2, look.v2
end

function Sheet.rect(self: any, i: number): (number, number, number, number, number)
	local item = self.items[i + 1]
	return item.x,
		item.y,
		if item.flipX then -item.width else item.width,
		if item.flipY then -item.height else item.height,
		item.rotation
end

function Sheet.color(self: any, i: number): number
	local item = self.items[i + 1]
	return bit32.bor(bit32.band(item.color, 0xffffff), bit32.lshift(math.round(item.alpha * 255), 24))
end

function Sheet.components(color: number): (number, number, number, number)
	return bit32.band(color, 255), bit32.extract(color, 8, 8), bit32.extract(color, 16, 8), bit32.rshift(color, 24)
end

local function sheetOf(items: { Item }): any
	local textures = {}
	for n, item in items do
		textures[n] = { name = if item.look.kind == "rect" then "white" else item.look.image }
	end
	return setmetatable({ items = items, textures = textures, count = #items }, Sheet)
end

local function newPicture(self: Plates, chunk: any, sharp: number): Picture
	local baker = self.baker
	local picture: any = { baker = baker, chunk = chunk, sharp = sharp, weight = (sharp / SHARP) ^ 2 }
	function picture.place(_self: any, level: number)
		baker:place(chunk, level)
	end
	function picture.drop(_self: any)
		baker:drop(chunk)
		self.weight -= picture.weight
	end
	self.weight += picture.weight
	return picture
end

local function make(self: Plates, record: Record, sharp: number)
	local standing, version, which = record.standing, record.version, record.which :: { Item }
	local left, bottom = placeOf(standing)
	-- As ChunkGrid.center has it.
	local chunk: any = { x = (left + TILE / 2) / UNITS, y = (bottom + TILE / 2) / UNITS }
	local ok, lost = self.baker:bake(chunk, { sheetOf(which) }, self.pause, sharp)
	if not ok then
		record.since = self.now() + AGAIN - STILL
		return
	end
	if lost then
		record.failed = version
	end
	if lost or standing.over or standing.version ~= version or self.of[standing] ~= record then
		self.baker:drop(chunk)
		return
	end
	local set = {}
	for _, item in which do
		set[item] = true
	end
	local picture = newPicture(self, chunk, sharp)
	picture:place(standing.base)
	record.coming = { picture = picture, which = set, frame = self.frame + OVERLAP, at = self.now() + OVERLAP_SECONDS }
end

local function take(self: Plates, n: number)
	local record = self.records[n]
	dropComing(record)
	self.of[record.standing] = nil
	table.remove(self.records, n)
end

-- How sharp an image is to be, if so many are seen.
local function sharpness(self: Plates, count: number, pixels: number): number
	local sharp = SHARP
	while sharp > BLUNT and sharp / 2 >= pixels and count * (sharp / SHARP) ^ 2 > self.limit do
		sharp /= 2
	end
	return sharp
end

-- Has room for one more that weighs so much, once this one's own is gone. Those go that weren't seen for the longest time, and none that is on the screen.
local function room(self: Plates, own: Record, given: number): boolean
	local picture = pictureOf(own)
	local weight = given - if picture ~= nil then picture.weight else 0
	while self.weight + weight > self.limit do
		local last: Record? = nil
		for _, record in self.records do
			if record.seen < self.frame and pictureOf(record) ~= nil and (last == nil or record.seen < last.seen) then
				last = record
			end
		end
		if last == nil then
			return false
		end
		local standing = last.standing
		standing:regain((standing.left + standing.right) / 2, (standing.bottom + standing.top) / 2)
		last.which = nil
	end
	return true
end

function Plates.finish(self: Plates, pixels: number, free: boolean)
	local now, count = self.now(), 0
	for n = #self.records, 1, -1 do
		local record = self.records[n]
		local standing, coming = record.standing, record.coming
		local seen = record.seen == self.frame
		if standing.over or (not seen and self.frame - record.seen > LOST and pictureOf(record) == nil) then
			take(self, n)
			continue
		end
		if coming ~= nil then
			if self.frame >= coming.frame and now >= coming.at then
				record.coming = nil
				standing:cede(coming.picture, coming.which)
				record.gain = 0
				if not seen then
					coming.picture:place(AWAY)
				end
			elseif not seen then
				coming.picture:place(AWAY)
			end
		end
		if seen and (pictureOf(record) ~= nil or record.which == nil or #record.which >= LEAST) then
			count += 1
		end
	end
	if free and not self.busy then
		local sharp = sharpness(self, count, pixels)
		local best: Record?, most = nil, 0
		for _, record in self.records do
			if
				record.seen ~= self.frame
				or record.coming ~= nil
				or record.failed == record.version
				or now - record.since < STILL
				or #record.standing.items < LEAST
			then
				continue
			end
			if record.which == nil then
				-- One a frame.
				ask(record)
				best = nil
				break
			end
			local picture = pictureOf(record)
			local gain = if picture ~= nil and picture.sharp < sharp then #record.which :: { Item } else record.gain
			if gain >= LEAST and gain > most then
				best, most = record, gain
			end
		end
		if best ~= nil and not room(self, best, (sharp / SHARP) ^ 2) then
			-- One that is sharper than it need be now makes room for it.
			best = nil
			for _, record in self.records do
				local picture = pictureOf(record)
				if
					record.seen == self.frame
					and record.coming == nil
					and record.which ~= nil
					and record.failed ~= record.version
					and picture ~= nil
					and picture.sharp > sharp
				then
					best = record
					break
				end
			end
		end
		if best ~= nil then
			local record = best
			self.busy = true
			coroutine.wrap(function()
				local ok, why: any = pcall(make, self, record, sharp)
				self.busy = false
				if not ok then
					record.failed = record.version
					error(why, 0)
				end
			end)()
		end
	end
	self.frame += 1
end

-- Has all be sprites again. The camera is at x, y.
function Plates.forget(self: Plates, x: number, y: number)
	for n = #self.records, 1, -1 do
		local record = self.records[n]
		take(self, n)
		if pictureOf(record) ~= nil then
			record.standing:regain(x, y)
		end
	end
end

return Plates
