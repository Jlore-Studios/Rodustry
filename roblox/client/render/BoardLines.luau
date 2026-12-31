--!strict
-- Rodustry: original file (GPL-3.0).
-- Belts that lie in a line as one part. A board's groups (src/view/Board.luau) have a member for each belt, and BoardParts has a part for each
-- member and picture. What Roblox takes to draw a frame goes by how many parts are on the screen, and most belts of a base are in lines. So a group is
-- told on with other members: where several of its own stand one behind the other, turned alike, there is one for all of them, which shows as
-- much as it needs of an image that has the picture LONG times in a row.
--
--   lines:see(group, left, bottom, right, top, pixels)   the group to show in place of this one, in this frame. The box is what is seen
--   lines:finish()                                       ends a frame: what wasn't seen in it is no longer known
--   lines:reset()                                        images are made anew
--
-- A line ends where a multiple of LONG tiles does, so that each has few others to look after. One that comes is a member by itself, as before, and
-- so nothing is late. Those that come side by side in one frame, as when a camera zooms out, are a line at once if its image is loaded, even
-- a sharper one: a part for each that a line soon takes the place of would be made for nothing. Other lines are only made where nothing
-- came or went for STILL frames, a few in each frame. Where a belt of one goes or is turned,
-- the line goes in that same frame and the others are two shorter ones. Only those that went out of sight may leave a line as it
-- is, as the camera flies on: nobody sees them, and the line goes once they would be seen and aren't there.
--
-- The images are made of the sprites' pixels, as sharp as the screen has use for: Roblox makes no smaller pictures of such an image, and one
-- that is much too sharp would shimmer. Until they are there, and where they can't be, there are no lines.
local BoardLines = {}
BoardLines.__index = BoardLines

-- How many belts are in a line at most.
local LONG = 16
-- For how many frames nothing of it may have come or gone, and how many lines a frame makes, and one in which belts come or go.
local STILL, MAKES, MOVING = 20, 4, 1
-- For how many frames what a line takes the place of stays under it, which shows the same: Roblox may need some to load the image.
local OVERLAP = 10
-- By how many halves an image may be less sharp than the sprite.
local HALVES = 2
-- For how many frames in a row a less sharp image has to do before the lines get it: as a camera zooms out and in again, all would be made anew each time.
local BLUNT = 30
-- How many units belts may be off a line.
local FINE = 64

export type Pixels = { data: buffer, width: number, height: number }

export type Images = {
	-- Gives the pixels of a region, or nil if there are none.
	read: (region: any, ready: (pixels: Pixels?) -> ()) -> (),
	-- Makes an image of pixels, four bytes each from its top left. ready isn't called if that can't be.
	make: (width: number, height: number, pixels: buffer, ready: (object: any) -> ()) -> (),
}

-- What stands in the group that is told on: a member of the board, or a line.
export type Member = {
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	-- Of a line: what each picture shows, and how much of its image, as Backend.setPart has it.
	looks: { any }?,
	from: number,
	to: number,
}

-- under: what is still there of what it takes the place of, until so many frames were.
type Line = { member: Member, first: number, last: number, looks: { any }, under: { Member }, over: number }

-- So many tiles in a row, in which lines are: by place, from 0, the board's member there and the line that shows it.
type Cell = {
	key: number,
	among: { [number]: any },
	at: { [number]: any },
	lines: { [number]: Line },
	-- The last frame in which something came or went.
	since: number,
	queued: boolean,
	-- How many of its lines show something that isn't there, out of sight.
	stale: boolean,
	-- Where place 0 is, and how far on the next one, turned as they are.
	x: number,
	y: number,
	dx: number,
	dy: number,
}

type Told = {
	regions: { any },
	frame: number,
	members: { Member },
	ops: { Member | number },
	total: number,
}

type Known = {
	-- How many of the group's ops it knows, and its members by place.
	total: number,
	mirror: { any },
	out: Told,
	-- Where each is that is told on, and what a member of the board is there.
	placeOf: { [Member]: number },
	single: { [any]: Member },
	-- The cell of each and its place there, if it can be in a line.
	cellOf: { [any]: Cell },
	inCell: { [any]: number },
	-- By the size of what is in them, and then by where they are and how they are turned.
	cells: { [number]: { [number]: Cell } },
	queue: { Cell },
	stale: { Cell },
	-- Those that came in this frame and have nothing that shows them yet.
	fresh: { any },
	-- The lines that have something under them.
	covers: { Line },
	-- By how many halves its images are less sharp now, and for how many frames less sharp ones would have done.
	halves: number,
	blunt: number,
	seen: number,
}

export type BoardLines = typeof(setmetatable(
	{} :: {
		images: Images,
		-- By a group's regions, then by halves: what each picture's lines show, once all are there.
		looks: { [any]: { [number]: { any } } },
		asked: { [any]: { [number]: boolean } },
		-- By what a line's pictures show, the first frame in which a line did.
		since: { [any]: number },
		known: { [any]: Known },
		frame: number,
		left: number,
	},
	BoardLines
))

function BoardLines.new(images: Images): BoardLines
	return setmetatable({
		images = images,
		looks = setmetatable({}, { __mode = "k" }) :: any,
		asked = setmetatable({}, { __mode = "k" }) :: any,
		since = setmetatable({}, { __mode = "k" }) :: any,
		known = {},
		frame = 0,
		left = MAKES,
	}, BoardLines)
end

local function half(from: Pixels): Pixels
	local width, height = from.width // 2, from.height // 2
	local data = buffer.create(width * height * 4)
	for row = 0, height - 1 do
		for column = 0, width - 1 do
			local red, green, blue, alpha = 0, 0, 0, 0
			for n = 0, 3 do
				local at = ((row * 2 + n // 2) * from.width + column * 2 + n % 2) * 4
				local own = buffer.readu8(from.data, at + 3)
				red += buffer.readu8(from.data, at) * own
				green += buffer.readu8(from.data, at + 1) * own
				blue += buffer.readu8(from.data, at + 2) * own
				alpha += own
			end
			local to = (row * width + column) * 4
			if alpha > 0 then
				buffer.writeu8(data, to, math.round(red / alpha))
				buffer.writeu8(data, to + 1, math.round(green / alpha))
				buffer.writeu8(data, to + 2, math.round(blue / alpha))
				buffer.writeu8(data, to + 3, math.round(alpha / 4))
			end
		end
	end
	return { data = data, width = width, height = height }
end

local function row(from: Pixels): buffer
	local data, wide = buffer.create(from.width * LONG * from.height * 4), from.width * 4
	for down = 0, from.height - 1 do
		for n = 0, LONG - 1 do
			buffer.copy(data, (down * LONG + n) * wide, from.data, down * wide, wide)
		end
	end
	return data
end

-- What lines of such pictures show, or nil while that isn't there.
local function looksOf(self: BoardLines, regions: { any }, halves: number): { any }?
	local known, asked = self.looks[regions], self.asked[regions]
	if known == nil then
		known, asked = {}, {}
		self.looks[regions], self.asked[regions] = known, asked
	end
	if known[halves] ~= nil or asked[halves] then
		return known[halves]
	end
	asked[halves] = true
	local looks, count = {}, 0
	for n, region in regions do
		self.images.read(region, function(pixels: Pixels?)
			if pixels == nil or pixels.width % 2 ^ halves ~= 0 or pixels.height % 2 ^ halves ~= 0 then
				return
			end
			local small: Pixels = pixels
			for _ = 1, halves do
				small = half(small)
			end
			self.images.make(small.width * LONG, small.height, row(small), function(object: any)
				looks[n] = { kind = "image", object = object, u = 0, v = 0, u2 = 1, v2 = 1, cells = true }
				count += 1
				if count == #regions and self.asked[regions] == asked then
					known[halves] = looks
				end
			end)
		end)
	end
	return known[halves]
end

local function come(own: Known, member: Member)
	local out = own.out
	table.insert(out.members, member)
	own.placeOf[member] = #out.members
	table.insert(out.ops, member)
	out.total += 1
end

local function go(own: Known, member: Member)
	local out = own.out
	local members, place = out.members, own.placeOf[member]
	local last = members[#members]
	members[place], own.placeOf[last] = last, place
	members[#members] = nil
	own.placeOf[member] = nil
	table.insert(out.ops, place)
	out.total += 1
end

local function alone(own: Known, member: any)
	local new = {
		x = member.x,
		y = member.y,
		width = member.width,
		height = member.height,
		rotation = member.rotation,
		looks = nil,
		from = 0,
		to = 1,
	}
	own.single[member] = new
	come(own, new)
end

-- What a line may show at once: images that were on the screen for long enough to be loaded, as sharp as those that are wanted, or sharper.
local function ready(self: BoardLines, own: Known, regions: { any }): { any }?
	local known = self.looks[regions]
	if known == nil then
		return nil
	end
	for halves = own.halves, 0, -1 do
		local looks = known[halves]
		local since = if looks ~= nil then self.since[looks] else nil
		if since ~= nil and self.frame - since >= OVERLAP then
			return looks
		end
	end
	return nil
end

local function touch(self: BoardLines, own: Known, cell: Cell)
	cell.since = self.frame
	if not cell.queued then
		cell.queued = true
		table.insert(own.queue, cell)
	end
end

-- What is under a line goes.
local function bare(own: Known, line: Line)
	for _, member in line.under do
		go(own, member)
	end
	table.clear(line.under)
end

-- A line of what is in a cell from one place to another, under which so much is still there.
local function draw(
	self: BoardLines,
	own: Known,
	cell: Cell,
	first: number,
	last: number,
	looks: { any },
	under: { Member },
	over: number
)
	local like, count = cell.at[first], last - first + 1
	local middle, flipped = (first + last) / 2, like.width < 0
	local member: Member = {
		x = cell.x + cell.dx * middle,
		y = cell.y + cell.dy * middle,
		width = like.width * count,
		height = like.height,
		rotation = like.rotation,
		looks = looks,
		from = if flipped then count / LONG else 0,
		to = if flipped then 0 else count / LONG,
	}
	self.since[looks] = self.since[looks] or self.frame
	local new: Line = { member = member, first = first, last = last, looks = looks, under = under, over = over }
	if #under > 0 then
		table.insert(own.covers, new)
	end
	for place = first, last do
		cell.lines[place] = new
	end
	come(own, member)
end

-- A line goes, and who is still there is a shorter one. Where its image may not be loaded yet, each is by itself.
local function part(self: BoardLines, own: Known, cell: Cell, line: Line)
	local loaded = #line.under == 0
	go(own, line.member)
	bare(own, line)
	for place = line.first, line.last do
		cell.lines[place] = nil
	end
	local first = line.first
	while first <= line.last do
		if cell.at[first] == nil then
			first += 1
			continue
		end
		local last = first
		while loaded and last < line.last and cell.at[last + 1] ~= nil do
			last += 1
		end
		if last > first then
			draw(self, own, cell, first, last, line.looks, {}, 0)
		else
			alone(own, cell.at[first])
		end
		first = last + 1
	end
	touch(self, own, cell)
end

local function round(value: number): number
	return math.floor(value * FINE + 0.5)
end

local function join(self: BoardLines, own: Known, member: any)
	local width, turn = math.abs(member.width), member.rotation % 360
	if turn % 90 ~= 0 or width == 0 then
		alone(own, member)
		return
	end
	local dx, dy =
		if turn == 0 then 1 elseif turn == 180 then -1 else 0, if turn == 90 then 1 elseif turn == 270 then -1 else 0
	local along, across = member.x * dx + member.y * dy, member.x * dy - member.y * dx
	local tile = math.floor(along / width)
	local place, number = tile % LONG, tile // LONG
	-- As numbers: many come in a frame as the camera flies. A world is less than 2^20 of the FINE parts wide to either side.
	local size = round(member.width) * 2 ^ 20 + round(member.height)
	local cells = own.cells[size]
	if cells == nil then
		cells = {}
		own.cells[size] = cells
	end
	local key = (((round(across) + 2 ^ 20) * 2 ^ 12 + round(along - tile * width)) * 2 ^ 14 + number + 2 ^ 13) * 4
		+ turn // 90
	local cell = cells[key]
	if cell == nil then
		cell = {
			key = key,
			among = cells,
			at = {},
			lines = {},
			since = 0,
			queued = false,
			stale = false,
			x = member.x - dx * width * place,
			y = member.y - dy * width * place,
			dx = dx * width,
			dy = dy * width,
		}
		cells[key] = cell
	end
	if cell.at[place] ~= nil then
		-- Two in one place.
		alone(own, member)
		return
	end
	cell.at[place] = member
	own.cellOf[member], own.inCell[member] = cell, place
	if cell.lines[place] == nil then
		table.insert(own.fresh, member)
	end
	touch(self, own, cell)
end

-- Has those that came in this frame be seen: as a line where some are side by side, if that can be, and else each by itself.
local function settle(self: BoardLines, own: Known, regions: { any })
	local fresh = own.fresh
	if #fresh == 0 then
		return
	end
	local looks = ready(self, own, regions)
	for _, one in fresh do
		local cell, place = own.cellOf[one], own.inCell[one]
		-- It may have left again, or be in a line by now.
		if cell == nil or cell.lines[place] ~= nil or own.single[one] ~= nil then
			continue
		end
		local first, last = place, place
		local function free(at: number): boolean
			local other = cell.at[at]
			return other ~= nil and cell.lines[at] == nil and own.single[other] == nil
		end
		while looks ~= nil and first > 0 and free(first - 1) do
			first -= 1
		end
		while looks ~= nil and last < LONG - 1 and free(last + 1) do
			last += 1
		end
		if looks ~= nil and last > first then
			draw(self, own, cell, first, last, looks, {}, 0)
		else
			alone(own, one)
		end
	end
	table.clear(fresh)
end

local function leave(self: BoardLines, own: Known, member: any, seen: (x: number, y: number, reach: number) -> boolean)
	local cell, place, single = own.cellOf[member], own.inCell[member], own.single[member]
	own.cellOf[member], own.inCell[member], own.single[member] = nil, nil, nil
	if single ~= nil then
		go(own, single)
	end
	if cell == nil then
		return
	end
	cell.at[place] = nil
	local line = cell.lines[place]
	if line == nil then
		touch(self, own, cell)
	elseif seen(member.x, member.y, math.max(math.abs(member.width), math.abs(member.height)) / 2) then
		part(self, own, cell, line)
	elseif not cell.stale then
		cell.stale = true
		table.insert(own.stale, cell)
	end
end

-- Looks after lines that show something which isn't there: it has to be out of sight, and one that has nothing else goes.
local function look(self: BoardLines, own: Known, seen: (x: number, y: number, reach: number) -> boolean)
	local stale = own.stale
	for n = #stale, 1, -1 do
		local cell = stale[n]
		local still = false
		for place = 0, LONG - 1 do
			local line = cell.lines[place]
			if line == nil or line.first ~= place then
				continue
			end
			local gone, there = false, false
			local reach = math.max(math.abs(cell.dx + cell.dy), math.abs(line.member.height)) / 2
			local wrong = false
			for at = line.first, line.last do
				if cell.at[at] ~= nil then
					there = true
				else
					gone = true
					wrong = wrong or seen(cell.x + cell.dx * at, cell.y + cell.dy * at, reach)
				end
			end
			if gone and (wrong or not there) then
				part(self, own, cell, line)
			elseif gone then
				still = true
			end
		end
		if not still then
			cell.stale = false
			stale[n] = stale[#stale]
			stale[#stale] = nil
		end
	end
end

-- Whether a line has nothing in it that isn't there.
local function whole(cell: Cell, line: Line): boolean
	for place = line.first, line.last do
		if cell.at[place] == nil then
			return false
		end
	end
	return true
end

-- Makes the lines of a cell, up to as many as this frame still may. Returns whether all are there.
local function lay(self: BoardLines, own: Known, cell: Cell, looks: { any }): boolean
	local first = 0
	while first < LONG do
		local line = cell.lines[first]
		if cell.at[first] == nil or line ~= nil and not whole(cell, line) then
			first = if line ~= nil then line.last + 1 else first + 1
			continue
		end
		local last = first
		while last + 1 < LONG and cell.at[last + 1] ~= nil do
			local other = cell.lines[last + 1]
			if other ~= nil and not whole(cell, other) then
				break
			end
			last += 1
		end
		if last > first and (line == nil or line.first ~= first or line.last ~= last or line.looks ~= looks) then
			if self.left <= 0 then
				return false
			end
			self.left -= 1
			local under: { Member } = {}
			for place = first, last do
				local other = cell.lines[place]
				if other ~= nil and other.first == place then
					bare(own, other)
					table.insert(under, other.member)
				end
				local single = own.single[cell.at[place]]
				if single ~= nil then
					table.insert(under, single)
					own.single[cell.at[place]] = nil
				end
			end
			draw(self, own, cell, first, last, looks, under, self.frame + OVERLAP)
		end
		first = last + 1
	end
	return true
end

local function make(self: BoardLines, own: Known, regions: { any })
	local queue = own.queue
	if #queue == 0 or self.left <= 0 then
		return
	end
	local looks = looksOf(self, regions, own.halves)
	if looks == nil then
		return
	end
	local n = 1
	while n <= #queue and self.left > 0 do
		local cell = queue[n]
		if self.frame - cell.since >= STILL and lay(self, own, cell, looks) then
			cell.queued = false
			if next(cell.at) == nil and next(cell.lines) == nil then
				cell.among[cell.key] = nil
			end
			queue[n] = queue[#queue]
			queue[#queue] = nil
		else
			n += 1
		end
	end
end

local function begin(self: BoardLines, group: any): Known
	local own: Known = {
		total = -1,
		mirror = {},
		out = { regions = group.regions, frame = group.frame, members = {}, ops = {}, total = 0 },
		placeOf = {},
		single = {},
		cellOf = {},
		inCell = {},
		cells = {},
		queue = {},
		stale = {},
		fresh = {},
		covers = {},
		halves = 0,
		-- At first there is nothing to make anew.
		blunt = BLUNT,
		seen = self.frame,
	}
	return own
end

function BoardLines.see(
	self: BoardLines,
	group: any,
	left: number,
	bottom: number,
	right: number,
	top: number,
	pixels: number
): Told
	local own = self.known[group]
	local missed = own == nil or own.total ~= group.total and own.total ~= group.total - #group.ops
	if missed then
		own = begin(self, group)
		self.known[group] = own
	end
	own.seen = self.frame
	local out, mirror = own.out, own.mirror
	table.clear(out.ops)
	out.frame = group.frame
	local function seen(x: number, y: number, reach: number): boolean
		return x + reach > left and x - reach < right and y + reach > bottom and y - reach < top
	end
	if missed then
		for _, member in group.members do
			table.insert(mirror, member)
			join(self, own, member)
		end
	elseif own.total ~= group.total then
		self.left = math.min(self.left, MOVING)
		for _, op in group.ops do
			if type(op) == "number" then
				local member = mirror[op]
				mirror[op] = mirror[#mirror]
				mirror[#mirror] = nil
				leave(self, own, member, seen)
			else
				table.insert(mirror, op)
				join(self, own, op)
			end
		end
	end
	own.total = group.total
	-- How sharp the sprites are for the size they have here, and so how many of their pixels are for one of the screen.
	local halves, first = 0, mirror[1]
	if first ~= nil then
		local sharp = BoardLines.sharpness(group.regions[1], first)
		while halves < HALVES and sharp / 2 ^ (halves + 1) >= pixels do
			halves += 1
		end
	end
	if halves <= own.halves then
		own.blunt = 0
	else
		own.blunt += 1
		if own.blunt <= BLUNT then
			halves = own.halves
		end
	end
	if halves ~= own.halves then
		own.halves, own.blunt = halves, 0
		for _, cells in own.cells do
			for _, cell in cells do
				if not cell.queued and next(cell.lines) ~= nil then
					cell.queued = true
					table.insert(own.queue, cell)
				end
			end
		end
	end
	settle(self, own, group.regions)
	local covers = own.covers
	for n = #covers, 1, -1 do
		if self.frame >= covers[n].over or #covers[n].under == 0 then
			bare(own, covers[n])
			covers[n] = covers[#covers]
			covers[#covers] = nil
		end
	end
	if #own.stale > 0 then
		look(self, own, seen)
	end
	make(self, own, group.regions)
	return out
end

-- How many pixels a member's picture has to a unit.
function BoardLines.sharpness(region: any, member: any): number
	return math.abs(region.width / member.width)
end

function BoardLines.finish(self: BoardLines)
	for group, own in self.known do
		if own.seen ~= self.frame then
			self.known[group] = nil
		end
	end
	self.frame += 1
	self.left = MAKES
end

function BoardLines.reset(self: BoardLines)
	table.clear(self.known)
	table.clear(self.looks)
	table.clear(self.asked)
	table.clear(self.since)
end

return BoardLines
