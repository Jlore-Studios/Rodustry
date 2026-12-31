--!strict
-- Rodustry: original file (GPL-3.0).
-- The units of a large crowd that are one sprite each (src/view/Wholes), on the screen. SpriteFrame gives any other sprite of a frame the one that was
-- as far down its pool in the last one, so when a unit comes into view or leaves it, all after it change places, and all are told anew. Here a unit
-- keeps its sprite for as long as it is seen, and that is told as little as can be:
--
--   where it is      once it is off by STILL of the screen's pixels, or turned by STILL_TURN degrees. Then it goes to where the unit is, so what it
--                    is off never adds up. Between two pictures too (glide)
--                    A shadow that lies apart from its unit may be off by more (slack)
--   its level        never: the whole crowd has so many (TALL), and each sprite one of them for good. So of two units that touch the same one is
--                    always on top, and that is the larger one if their types are of different sizes. A file that is flat, as the puddles' (Spills), has
--                    one level for all
--
-- Only what can be off by so little is here. The player's own unit isn't (Pictures).
local Backend = require("./Backend")

local Herd = {}
Herd.__index = Herd

-- How far a sprite may be from its unit, in the screen's pixels, and how far it may be turned from it, in degrees. A host may set them.
Herd.STILL, Herd.STILL_TURN = 2, 3
-- How many levels a crowd has: so many for its small types, and as many over them for those whose cells are at least LARGE wide, in the list's units. So
-- the legs of a small unit are never over a large one, and the two never have the same level.
local HALF, LARGE = 24, 28
Herd.TALL = HALF * 2
-- For how many frames one that no unit has is kept.
local KEEP = 600
-- Whether a unit whose cell is another takes a sprite that shows it already, and a pen has some more for that: read in each picture. False as to
-- compare. To tell a decal of another part of its image costs Roblox as much as some six parts that move, and more the more show that image.
Herd.SWAPS = true
-- A pen has up to so many sprites for each unit, and so many more, and a picture makes so many of them.
local EACH, MORE, MADE = 2, 32, 8

export type Slot = {
	sprite: Backend.Sprite,
	-- Its own number, for its level.
	number: number,
	unit: any,
	-- The frame that had it last.
	seen: number,
	x: number,
	y: number,
	level: number,
	rotation: number,
	region: any,
	color: number,
	width: number,
	height: number,
	-- Of a shadow, how far from its unit it is.
	offX: number,
	offY: number,
}

-- A sprite that no unit has, as it was told last. It lies hidden, or is to be once the picture is done, if nobody has taken it by then.
type Spare = { sprite: Backend.Sprite, region: any, color: number, width: number, height: number, taken: boolean }

-- The sprites of a sheet: those that a unit has, by it and in no order, and the others, which are hidden. Then the spares by their cell, and how
-- many they are.
type Pen = {
	look: Backend.Look,
	of: { [any]: Slot },
	all: { Slot },
	free: { Slot },
	seen: number,
	idle: number,
	spares: { [any]: { Spare } },
	spare: number,
}

export type Herd = typeof(setmetatable(
	{} :: {
		backend: Backend.Backend,
		-- By their image, those of units and those of shadows.
		pens: { [any]: Pen },
		shades: { [any]: Pen },
		order: { Pen },
		-- The last picture that had some.
		shown: number,
		number: number,
		-- What moves.
		moved: { Backend.Sprite },
		placements: { number },
		moves: number,
		-- By the number that a unit has in the list that is shown.
		sole: { [number]: Slot },
		-- The shadows, whose each is, and how far one may be off.
		cast: { Slot },
		castBy: { number },
		casts: number,
		castStill: number,
		-- What the units left for another sprite (exchange), and how many this picture may make for that.
		left: { Spare },
		makes: number,
		-- STILL in the list's units.
		still: number,
	},
	Herd
))

function Herd.new(backend: Backend.Backend): Herd
	return setmetatable({
		backend = backend,
		pens = {} :: any,
		shades = {} :: any,
		order = {},
		shown = 0,
		number = 0,
		moved = {},
		placements = {},
		moves = 0,
		sole = {},
		cast = {},
		castBy = {},
		casts = 0,
		castStill = 0,
		left = {},
		makes = 0,
		still = 0,
	}, Herd)
end

-- Before each picture that has some. frame: its number. pixels: how many of the screen's go to one of the list's units.
-- adds: whether there may be more sprites than units, for their next steps (exchange). Without that there are none, and each unit's own is told.
function Herd.begin(self: Herd, frame: number, pixels: number, adds: boolean?)
	self.shown = frame
	self.moves, self.casts, self.makes = 0, 0, if adds == false then 0 else MADE
	self.still = Herd.STILL / pixels
	table.clear(self.sole)
end

local function penOf(self: Herd, texture: any, shades: boolean): Pen
	local pens = if shades then self.shades else self.pens
	local pen = pens[texture.object]
	if pen == nil then
		pen = {
			look = { kind = "image", object = texture.object, u = 0, v = 0, u2 = 1, v2 = 1, cells = true } :: Backend.Look,
			of = {} :: any,
			all = {},
			free = {},
			seen = 0,
			idle = 0,
			spares = {} :: any,
			spare = 0,
		}
		pens[texture.object] = pen
		table.insert(self.order, pen)
	end
	return pen
end

-- Has a slot take a spare that shows a cell already, and leaves its own sprite for the next one that wants what that shows. Its number stays, and so its
-- level. Returns whether it did, and how many sprites may still be made.
local function exchange(self: Herd, pen: Pen, slot: Slot, region: any, may: number): (boolean, number)
	local waiting = pen.spares[region]
	local spare = if waiting ~= nil then table.remove(waiting) else nil
	if spare == nil and (self.makes <= 0 or may <= 0 or pen.spare + #pen.free >= #pen.all * (EACH - 1) + MORE) then
		return false, may
	end
	-- What it has now is what another may want in this very picture.
	local own: Spare = {
		sprite = slot.sprite,
		region = slot.region,
		color = slot.color,
		width = slot.width,
		height = slot.height,
		taken = false,
	}
	table.insert(self.left, own)
	local others = pen.spares[own.region]
	if others == nil then
		others = {}
		pen.spares[own.region] = others
	end
	table.insert(others, own)
	pen.spare += 1
	if spare == nil then
		self.makes -= 1
		slot.sprite, slot.region = self.backend:create(pen.look), nil
		slot.color, slot.width, slot.height = -1, -1, -1
		return true, may - 1
	end
	spare.taken = true
	pen.spare -= 1
	slot.sprite, slot.region = spare.sprite, spare.region
	slot.color, slot.width, slot.height = spare.color, spare.width, spare.height
	return true, may
end

-- Shows a file (DrawList.File) of units, whose numbers are a list's, on the levels from `base`: those whose middle is in the box or so near it that
-- they reach into it. At most `left` sprites are made. Returns how many of those are left, and whether one had to wait.
function Herd.show(
	self: Herd,
	file: any,
	list: any,
	base: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
	may: number
): (number, boolean)
	local slack = file.slack
	local shades, flat = slack ~= 1, file.flat
	local backend, frame, still, turnStill = self.backend, self.shown, self.still * slack, Herd.STILL_TURN * slack
	local entityX, entityY, cast, castBy, casts = list.entityX, list.entityY, self.cast, self.castBy, self.casts
	if shades then
		self.castStill = still
	end
	local moved, placements, moves, sole = self.moved, self.placements, self.moves, self.sole
	local regions, xs, ys, turns = file.regions, file.xs, file.ys, file.turns
	local colors, owners = file.colors, file.owners
	local entities, waits, swaps = list.entities, false, Herd.SWAPS
	for n = 1, file.runs do
		local from, to = file.starts[n], if n < file.runs then file.starts[n + 1] - 1 else file.count
		local width, height, reach = file.widths[n], file.heights[n], file.reaches[n]
		local least, most, lowest, highest = left - reach, right + reach, bottom - reach, top + reach
		local pen = penOf(self, regions[from].texture, shades)
		local of, seen = pen.of, 0
		local floor = if flat then base + regions[from].lift elseif width >= LARGE then base + HALF else base
		for i = from, to do
			local x, y = xs[i], ys[i]
			if not (x >= least and x <= most and y >= lowest and y <= highest) then
				continue
			end
			local owner = owners[i]
			local unit = entities[owner]
			local slot = of[unit]
			local fresh = slot == nil
			if fresh then
				slot = table.remove(pen.free) :: any
				if slot == nil then
					if may <= 0 then
						waits = true
						continue
					end
					may -= 1
					self.number += 1
					slot = {
						sprite = backend:create(pen.look),
						number = self.number,
						unit = unit,
						seen = 0,
						x = 0,
						y = 0,
						level = 0,
						rotation = 0,
						region = nil,
						color = -1,
						width = -1,
						height = -1,
						offX = 0,
						offY = 0,
					}
				end
				slot.unit = unit
				of[unit] = slot
				table.insert(pen.all, slot)
			end
			local region = regions[i]
			if swaps and not fresh and slot.region ~= region then
				fresh, may = exchange(self, pen, slot, region, may)
			end
			seen += 1
			slot.seen = frame
			if shades then
				casts += 1
				cast[casts], castBy[casts] = slot, owner
				slot.offX, slot.offY = x - entityX[owner], y - entityY[owner]
			else
				sole[owner] = slot
			end
			if slot.width ~= width or slot.height ~= height then
				slot.width, slot.height = width, height
				backend:setSize(slot.sprite, width, height)
			end
			local color = colors[i]
			if slot.color ~= color then
				slot.color = color
				backend:setColor(
					slot.sprite,
					color % 256 / 255,
					color // 256 % 256 / 255,
					color // 65536 % 256 / 255,
					color // 16777216 / 254
				)
			end
			if slot.region ~= region then
				slot.region = region
				backend:setPart(slot.sprite, region.u, region.v, region.u2, region.v2)
			end
			local level, turn = if flat then floor else floor + slot.number % HALF, turns[i] % 360
			local dx, dy, turned = x - slot.x, y - slot.y, turn - slot.rotation
			if
				dx > still
				or dx < -still
				or dy > still
				or dy < -still
				or ((turned > turnStill or turned < -turnStill) and turned < 360 - turnStill and turned > turnStill - 360)
				or slot.level ~= level
				or fresh
			then
				slot.x, slot.y, slot.level, slot.rotation = x, y, level, turn
				moves += 1
				moved[moves] = slot.sprite
				local at = moves * 4
				placements[at - 3], placements[at - 2], placements[at - 1], placements[at] = x, y, level, turn
			end
		end
		pen.seen += seen
	end
	self.moves, self.casts = moves, casts
	return may, waits
end

local function hide(backend: Backend.Backend, sprites: { Backend.Sprite })
	local hideAll = backend.hideAll
	if #sprites == 0 then
		return
	elseif hideAll ~= nil then
		hideAll(backend, sprites, #sprites)
	else
		for _, sprite in sprites do
			backend:hide(sprite)
		end
	end
end

local function destroySpares(self: Herd, pen: Pen)
	for _, waiting in pen.spares do
		for _, spare in waiting do
			self.backend:destroy(spare.sprite)
		end
	end
	table.clear(pen.spares)
	pen.spare = 0
end

-- After each picture: what no unit in it has goes, and what moved is sent there.
function Herd.finish(self: Herd, frame: number)
	local backend = self.backend
	if #self.left > 0 then
		local gone: { Backend.Sprite } = {}
		for _, spare in self.left do
			if not spare.taken then
				table.insert(gone, spare.sprite)
			end
		end
		table.clear(self.left)
		hide(backend, gone)
	end
	if self.shown ~= frame then
		self.moves, self.casts = 0, 0
		table.clear(self.sole)
	end
	-- Before any sprite goes for good: `moved` is one list for all pens.
	if self.moves > 0 then
		backend:move(self.moved, self.placements, self.moves)
		self.moves = 0
	end
	for _, pen in self.order do
		local all, free = pen.all, pen.free
		if pen.seen < #all then
			local gone: { Backend.Sprite } = {}
			for n = #all, 1, -1 do
				local slot = all[n]
				if slot.seen ~= frame then
					if pen.of[slot.unit] == slot then
						pen.of[slot.unit] = nil
					end
					slot.unit = nil
					all[n] = all[#all]
					all[#all] = nil
					table.insert(free, slot)
					table.insert(gone, slot.sprite)
				end
			end
			hide(backend, gone)
		end
		pen.seen = 0
		-- The spares go with the last unit, or once they are more than its units want.
		pen.idle = if #free > 0 or pen.spare > #all * (EACH - 1) + MORE or #all == 0 then pen.idle + 1 else 0
		if pen.idle > KEEP then
			pen.idle = 0
			for _, slot in free do
				backend:destroy(slot.sprite)
			end
			table.clear(free)
			if pen.spare > #all * (EACH - 1) + MORE or #all == 0 then
				destroySpares(self, pen)
			end
			-- It may have one of them, and what is in it was sent.
			table.clear(self.moved)
		end
	end
	for n = #self.order, 1, -1 do
		local pen = self.order[n]
		if #pen.all == 0 and #pen.free == 0 and pen.spare == 0 then
			table.remove(self.order, n)
			local object = pen.look.object
			if self.pens[object] == pen then
				self.pens[object] = nil :: any
			else
				self.shades[object] = nil :: any
			end
		end
	end
end

-- Between two pictures: moves the shadows, whose units are at xs and ys now, or where they are without those. SpriteFrame moves the units (glide). moved and placements have so many
-- already. Returns how many they have then.
function Herd.glide(
	self: Herd,
	entities: { any },
	xs: { number }?,
	ys: { number }?,
	moved: { Backend.Sprite },
	placements: { number },
	moves: number
): number
	local still, castBy = self.castStill, self.castBy
	for n = 1, self.casts do
		local slot, owner = self.cast[n], castBy[n]
		local x, y
		if xs ~= nil and ys ~= nil then
			x, y = xs[owner] + slot.offX, ys[owner] + slot.offY
		else
			local unit = entities[owner]
			x, y = unit.x + slot.offX, unit.y + slot.offY
		end
		local dx, dy = x - slot.x, y - slot.y
		if (dx > still or dx < -still or dy > still or dy < -still) and (dx + dy) * 0 == 0 then
			slot.x, slot.y = x, y
			moves += 1
			moved[moves] = slot.sprite
			local at = moves * 4
			placements[at - 3], placements[at - 2], placements[at - 1], placements[at] = x, y, slot.level, slot.rotation
		end
	end
	return moves
end

-- How many sprites there are.
function Herd.count(self: Herd): number
	local count = 0
	for _, pen in self.order do
		count += #pen.all + #pen.free + pen.spare
	end
	return count
end

function Herd.destroy(self: Herd)
	for _, pen in self.order do
		destroySpares(self, pen)
		for _, slot in pen.all do
			self.backend:destroy(slot.sprite)
		end
		for _, slot in pen.free do
			self.backend:destroy(slot.sprite)
		end
	end
	table.clear(self.order)
	table.clear(self.pens)
	table.clear(self.shades)
	table.clear(self.cast)
	table.clear(self.sole)
	table.clear(self.moved)
	self.moves, self.casts = 0, 0
end

return Herd
