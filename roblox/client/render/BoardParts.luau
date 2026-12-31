--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows what stands in its place and only turns from picture to picture (src/view/Board.luau). Each member of a group has a part for
-- each picture, made when that is first shown. All parts of a picture are in one array, and beside it is where they go. So a
-- group that turns to its next picture is two calls, however many are in it: the old picture's parts lie down where nobody sees them, and the new one's come
-- from there (PartBackend.backOf). Given BoardLines, those that lie in a line are one part.
--
-- They don't go away in between: Roblox keeps parts that are near each other together, and puts one that went far into that anew. All belts of a base turn
-- several times a second.
--
-- A member that comes is there at once in the picture that is shown. Its parts for the others, which nobody sees yet, are made in the frames after,
-- SOON of them in each, and at the latest when the group turns to that picture: as the camera zooms out, hundreds come in a frame.
--
-- A client that is late (`late`) shows every other picture of a group, and turns it in one of HOLDS frames that draw the world. So half as many parts
-- move, and those of the other pictures don't lie among the ones that do: they go, SOON in a frame. Once it isn't late any more they are made
-- again, as few at a time, and only when all are there does the group show all of its pictures. That begins once it wasn't late for STAYS frames
-- in a row, so that one at the border doesn't go back and forth. No picture steps back as it changes: one that goes is seen until its group turns.
local Backend = require("./Backend")
local BoardLines = require("./BoardLines")

local BoardParts = {}
BoardParts.__index = BoardParts

-- A part, and what it was told.
type Piece = {
	sprite: Backend.Sprite,
	look: Backend.Look,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	-- Whether it is among those that come in this turn, and whether it is in its place, up or down.
	comes: boolean,
	lies: boolean,
	-- Where it is in the picture that has it, or had it last.
	place: any,
}

-- A picture of a group: by member's place, its piece, its part, where that goes, and how it lies there while another picture shows.
-- late: the group's ops that it hasn't heard of yet, as it isn't shown, and how many of these it has by now.
-- boxes: how often the camera had another box by then (PartBackend.watch), which the places they lie at go by.
type Picture = {
	pieces: { Piece },
	parts: { any },
	frames: { any },
	backs: { any },
	boxes: number,
	late: { any },
	had: number,
}

type Shown = {
	-- How many of the group's ops it knows, the level it is on, and which picture it shows, from 0.
	total: number,
	level: number,
	frame: number,
	pictures: { [number]: Picture },
	seen: number,
	-- The turn in which it came to that picture, and whether it shows every other one.
	turned: number,
	halved: boolean,
}

-- What a region looks like on the screen: the backend's look, its middle, its size, its turn and whether it is mirrored.
export type Resolve = (
	region: any,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number
) -> (Backend.Look, number, number, number, number, number, boolean, boolean)

export type BoardParts = typeof(setmetatable(
	{} :: {
		-- PartBackend's, which has frameOf and send besides what Backend names.
		backend: any,
		resolve: Resolve,
		-- Has belts in a line be one part.
		lines: BoardLines.BoardLines?,
		shown: { [any]: Shown },
		-- The groups shown, in the order they came.
		order: { any },
		-- Pieces that nobody has, by their looks: those of late, and older ones, which go when they turn old again.
		spare: { [Backend.Look]: { Piece } },
		old: { [Backend.Look]: { Piece } },
		turn: number,
		-- What goes away before anything comes, in this turn.
		gone: { any },
		goneTo: { any },
		come: { Piece },
		comeParts: { any },
		comeTo: { any },
		-- Whether this client is late, which the host says, and the pieces of the pictures that it doesn't show then, which still have to go.
		late: boolean,
		going: { Piece },
		-- The turn in which it was late last, and whether it counts as late in this one.
		was: number,
		slow: boolean,
		-- How many ops of pictures that aren't shown this frame still does.
		soon: number,
		-- How many parts were made for it so far.
		made: number,
	},
	BoardParts
))

-- So many frames a piece is kept that nobody has, or up to twice as many. Then it is the backend's again (PartBackend.spare).
local KEEP = 600
-- How many ops of pictures that aren't shown a frame does, and as how many of them one counts for which no part has to be made.
local SOON, READY = 40, 1 / 8
-- In one of how many frames that draw the world a late client's groups turn.
local HOLDS = 2
-- After how many of them without being late it has all pictures again.
local STAYS = 300
BoardParts.HOLDS, BoardParts.STAYS = HOLDS, STAYS

function BoardParts.new(backend: any, resolve: Resolve, lines: BoardLines.BoardLines?): BoardParts
	return setmetatable({
		backend = backend,
		resolve = resolve,
		lines = lines,
		shown = {},
		order = {},
		spare = {},
		old = {},
		turn = 0,
		gone = {},
		goneTo = {},
		come = {},
		comeParts = {},
		comeTo = {},
		late = false,
		going = {},
		was = -math.huge,
		slow = false,
		soon = SOON,
		made = 0,
	}, BoardParts)
end

local function take(self: BoardParts, look: Backend.Look): Piece
	for _, pieces in { self.spare[look] or {}, self.old[look] or {} } do
		local piece = table.remove(pieces)
		if piece ~= nil then
			return piece
		end
	end
	-- One that showed something else, of the look that has the most of them, before one is made.
	local sprite, most = nil, 0
	local from: { Piece }? = nil
	for _, all in { self.old, self.spare } do
		for _, pieces in all do
			if #pieces > most then
				from, most = pieces, #pieces
			end
		end
	end
	if from ~= nil and self.backend:setLook(from[most].sprite, look) then
		sprite = (table.remove(from) :: Piece).sprite
		self.backend:setFlip(sprite, false, false)
	else
		local before = self.backend.fresh
		sprite = self.backend:create(look)
		self.backend:setColor(sprite, 1, 1, 1, 1)
		-- The backend may have had one that waits.
		if self.backend.fresh ~= before then
			self.made += 1
		end
	end
	return {
		sprite = sprite,
		look = look,
		width = -1,
		height = -1,
		flipX = false,
		flipY = false,
		comes = false,
		lies = false,
		place = nil,
	}
end

-- Where a piece waits while another picture shows, and one that nobody has. Every piece that is hidden goes where this says.
local function waitsAt(self: BoardParts, piece: Piece, frame: any): any
	return self.backend:backOf(piece.sprite, frame)
end

-- Nobody has it any more. It lies down if it was there.
local function release(self: BoardParts, piece: Piece)
	if piece.comes then
		-- It came and leaves in the same turn.
		local n = table.find(self.come, piece) :: number
		table.remove(self.come, n)
		table.remove(self.comeParts, n)
		table.remove(self.comeTo, n)
		piece.comes = false
	elseif piece.lies then
		table.insert(self.gone, piece.sprite.part)
		table.insert(self.goneTo, waitsAt(self, piece, piece.place))
	end
	piece.lies = false
	local pieces = self.spare[piece.look]
	if pieces == nil then
		pieces = {}
		self.spare[piece.look] = pieces
	end
	table.insert(pieces, piece)
end

-- Puts a piece at the end of a picture. The caller sends it there.
local function put(
	self: BoardParts,
	picture: Picture,
	piece: Piece,
	x: number,
	y: number,
	level: number,
	rotation: number
)
	local backend, sprite = self.backend, piece.sprite
	local frame = backend:frameOf(sprite, x, y, level, rotation)
	table.insert(picture.pieces, piece)
	table.insert(picture.parts, sprite.part)
	table.insert(picture.frames, frame)
	table.insert(picture.backs, waitsAt(self, piece, frame))
	piece.lies, piece.place = true, frame
end

-- The same for a line of them (BoardLines).
local function addLine(self: BoardParts, picture: Picture, n: number, level: number, line: BoardLines.Member): Piece
	local backend, piece = self.backend, take(self, (line.looks :: { any })[n])
	local sprite, width, height = piece.sprite, math.abs(line.width), math.abs(line.height)
	-- Its image is shown from one side or the other, and so mirrored.
	if piece.width ~= line.width or piece.height ~= line.height then
		piece.width, piece.height = line.width, line.height
		backend:setSize(sprite, width, height)
		local down = line.height < 0
		backend:setPart(sprite, line.from, if down then 1 else 0, line.to, if down then 0 else 1)
	end
	put(self, picture, piece, line.x, line.y, level, line.rotation % 360)
	return piece
end

-- Adds a member at the end of a picture, the nth of its group.
local function add(self: BoardParts, picture: Picture, group: any, n: number, level: number, member: any): Piece
	if member.looks ~= nil then
		return addLine(self, picture, n, level, member)
	end
	local look, x, y, width, height, rotation, flipX, flipY =
		self.resolve(group.regions[n], member.x, member.y, member.width, member.height, member.rotation)
	local backend, piece = self.backend, take(self, look)
	local sprite = piece.sprite
	if piece.width ~= width or piece.height ~= height then
		piece.width, piece.height = width, height
		backend:setSize(sprite, width, height)
	end
	if piece.flipX ~= flipX or piece.flipY ~= flipY then
		piece.flipX, piece.flipY = flipX, flipY
		backend:setFlip(sprite, flipX, flipY)
	end
	put(self, picture, piece, x, y, level, rotation)
	return piece
end

-- A picture of a group with all its members, made if it isn't there.
local function pictureOf(self: BoardParts, shown: Shown, group: any, n: number): Picture
	local picture = shown.pictures[n]
	if picture == nil then
		picture = { pieces = {}, parts = {}, frames = {}, backs = {}, boxes = self.backend.boxes, late = {}, had = 0 }
		shown.pictures[n] = picture
		for _, member in group.members do
			add(self, picture, group, n, shown.level, member)
		end
	end
	return picture
end

local function forget(self: BoardParts, shown: Shown)
	for _, picture in shown.pictures do
		for _, piece in picture.pieces do
			release(self, piece)
		end
	end
	table.clear(shown.pictures)
	shown.frame = -1
end

-- Has a picture hear of one of the group's ops. sent: the caller sends all of it to its place now.
local function hear(self: BoardParts, shown: Shown, group: any, n: number, picture: Picture, op: any, sent: boolean?)
	if type(op) == "number" then
		release(self, picture.pieces[op])
		for _, list: any in { picture.pieces, picture.parts, picture.frames, picture.backs } :: { any } do
			list[op] = list[#list]
			list[#list] = nil
		end
		return
	end
	local piece = add(self, picture, group, n, shown.level, op)
	if not sent then
		local to = if n == shown.frame + 1 then picture.frames else picture.backs
		piece.comes = true
		table.insert(self.come, piece)
		table.insert(self.comeParts, piece.sprite.part)
		table.insert(self.comeTo, to[#to])
	end
end

-- Has one that isn't shown hear of up to so many of those that it hasn't, or of all if it is to be sent now. Returns how many it did, by what they cost.
local function catchUp(self: BoardParts, shown: Shown, group: any, n: number, picture: Picture, most: number?): number
	local late, to = picture.late, picture.had
	local cost = 0
	while to < #late and (most == nil or cost < most) do
		to += 1
		local made = self.made
		hear(self, shown, group, n, picture, late[to], most == nil)
		cost += if self.made > made then 1 else READY
	end
	picture.had = to
	if to == #late and to > 0 then
		table.clear(late)
		picture.had = 0
	end
	return cost
end

-- The group is on another level, as there is one more under it now: all keep their parts. What isn't shown gets there when it is.
local function lift(self: BoardParts, shown: Shown, level: number)
	local backend = self.backend
	for n, picture in shown.pictures do
		for _, list in { picture.frames, picture.backs } do
			for i, frame in list do
				list[i] = backend:lifted(frame, level - shown.level)
			end
		end
		if n == shown.frame + 1 then
			backend:send(picture.parts, picture.frames)
		end
	end
	shown.level = level
end

-- What changed in a group since the last frame.
local function follow(self: BoardParts, shown: Shown, group: any)
	for _, op in group.ops do
		-- By number: in which order they take from the spare ones makes no difference to what is seen.
		for n = 1, #group.regions do
			local picture = shown.pictures[n]
			if picture == nil then
				continue
			elseif n == shown.frame + 1 then
				hear(self, shown, group, n, picture, op)
			else
				table.insert(picture.late, op)
			end
		end
	end
end

-- Whether a group shows only every other of its pictures: once a client is late, and until all of them are there again.
local function halve(self: BoardParts, shown: Shown, group: any): boolean
	local count = #group.regions
	if not shown.halved then
		-- With two there would be nothing left that turns.
		shown.halved = self.slow and count > 2 and count % 2 == 0
	elseif not self.slow then
		local whole = true
		for n = 2, count, 2 do
			local picture = shown.pictures[n]
			if picture == nil then
				-- It hears of all that is there as of what comes (catchUp).
				picture = {
					pieces = {},
					parts = {},
					frames = {},
					backs = {},
					boxes = self.backend.boxes,
					late = table.clone(group.members),
					had = 0,
				}
				shown.pictures[n] = picture
			end
			whole = whole and #picture.late == 0
		end
		shown.halved = not whole
	end
	return shown.halved
end

-- Lets go of the pictures that a late client doesn't show.
local function drop(self: BoardParts, shown: Shown, count: number)
	for n = 2, count, 2 do
		local picture = shown.pictures[n]
		if picture ~= nil and n ~= shown.frame + 1 then
			shown.pictures[n] = nil
			table.move(picture.pieces, 1, #picture.pieces, #self.going + 1, self.going)
		end
	end
end

-- Sends what goes away, and after it what comes in the place of it.
local function flush(self: BoardParts)
	local gone, come = self.gone, self.come
	if #gone > 0 then
		self.backend:send(gone, self.goneTo)
		table.clear(gone)
		table.clear(self.goneTo)
	end
	if #come > 0 then
		self.backend:send(self.comeParts, self.comeTo)
		for _, piece in come do
			piece.comes = false
		end
		table.clear(come)
		table.clear(self.comeParts)
		table.clear(self.comeTo)
	end
end

-- Shows a board's step on a level. The box is what is seen, and pixels how many of the screen's go to a unit.
function BoardParts.see(
	self: BoardParts,
	step: any,
	level: number,
	left: number?,
	bottom: number?,
	right: number?,
	top: number?,
	pixels: number?
)
	local backend, lines = self.backend, self.lines
	if self.late then
		self.was = self.turn
	end
	self.slow = self.turn - self.was < STAYS
	for _, its in step.groups do
		local group = its
		if lines ~= nil and left ~= nil then
			group = lines:see(its, left, bottom :: number, right :: number, top :: number, pixels or 1)
		end
		local shown = self.shown[group]
		if shown == nil then
			shown = { total = -1, level = level, frame = -1, pictures = {}, seen = 0, turned = 0, halved = false }
			self.shown[group] = shown
			table.insert(self.order, group)
		end
		shown.seen = self.turn
		if shown.level ~= level then
			lift(self, shown, level)
		end
		if shown.total ~= group.total then
			if shown.total == group.total - #group.ops then
				follow(self, shown, group)
			else
				forget(self, shown)
			end
			shown.total = group.total
		end
		flush(self)
		local frame, halved = group.frame, halve(self, shown, group)
		if halved and frame ~= shown.frame then
			local held = shown.frame >= 0 and shown.frame % 2 == 0 and self.turn - shown.turned < HOLDS
			frame = if held then shown.frame else frame - frame % 2
		end
		if shown.frame ~= frame and #group.members > 0 then
			local before = shown.pictures[shown.frame + 1]
			local picture = pictureOf(self, shown, group, frame + 1)
			catchUp(self, shown, group, frame + 1, picture)
			-- One that left may be another's now.
			flush(self)
			if before ~= nil then
				if before.boxes ~= backend.boxes then
					before.boxes = backend.boxes
					for i, piece in before.pieces do
						before.backs[i] = waitsAt(self, piece, before.frames[i])
					end
				end
				backend:send(before.parts, before.backs)
			end
			backend:send(picture.parts, picture.frames)
			shown.frame, shown.turned = frame, self.turn
		end
		if halved and self.slow then
			drop(self, shown, #group.regions)
		end
		-- The one that comes next first.
		for ahead = 1, #group.regions - 1 do
			local n = (shown.frame + ahead) % #group.regions + 1
			local picture = shown.pictures[n]
			if picture ~= nil and self.soon > 0 then
				self.soon -= catchUp(self, shown, group, n, picture, self.soon)
			end
		end
	end
end

-- The frame has been told: what no step had goes.
function BoardParts.finish(self: BoardParts)
	local order = self.order
	for n = #order, 1, -1 do
		local shown = self.shown[order[n]]
		if shown.seen ~= self.turn then
			forget(self, shown)
			self.shown[order[n]] = nil
			table.remove(order, n)
		end
	end
	flush(self)
	local going = self.going
	for _ = 1, math.min(#going, SOON) do
		self.backend:spare((table.remove(going) :: Piece).sprite)
	end
	if self.lines ~= nil then
		self.lines:finish()
	end
	self.turn += 1
	self.soon = SOON
	if self.turn % KEEP == 0 then
		for _, pieces in self.old do
			for _, piece in pieces do
				self.backend:spare(piece.sprite)
			end
		end
		self.old, self.spare = self.spare, {}
	end
end

function BoardParts.destroy(self: BoardParts)
	for _, group in self.order do
		forget(self, self.shown[group])
	end
	table.clear(self.shown)
	table.clear(self.order)
	if self.lines ~= nil then
		self.lines:reset()
	end
	flush(self)
	for _, all in { self.spare, self.old } do
		for _, pieces in all do
			for _, piece in pieces do
				self.backend:destroy(piece.sprite)
			end
		end
		table.clear(all)
	end
	for _, piece in self.going do
		self.backend:destroy(piece.sprite)
	end
	table.clear(self.going)
end

return BoardParts
