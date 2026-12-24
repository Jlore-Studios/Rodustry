--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows what stands in its place and only turns from picture to picture (src/view/Board.luau). Each member of a group has a part for
-- each picture, made when that is first shown. All parts of a picture are in one array, and beside it is where they go. So a
-- group that turns to its next picture is two calls, however many are in it: the old picture's parts go away, the new one's come.
-- What is carried over it is CarriedParts'.
local Backend = require("./Backend")
local CarriedParts = require("./CarriedParts")
local Pieces = require("./Pieces")

local BoardParts = {}
BoardParts.__index = BoardParts

type Piece = Pieces.Piece

-- A picture of a group: by member's place, its piece, its part and where that goes.
type Picture = { pieces: { Piece }, parts: { any }, frames: { any } }

type Shown = {
	-- How many of the group's ops it knows, the level it is on, and which picture it shows, from 0.
	total: number,
	level: number,
	frame: number,
	pictures: { [number]: Picture },
	-- As many times where parts wait as the group has members.
	away: { any },
	seen: number,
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
		shown: { [any]: Shown },
		-- The groups shown, in the order they came.
		order: { any },
		pieces: Pieces.Pieces,
		carried: CarriedParts.CarriedParts,
		turn: number,
		-- What goes away before anything comes, in this turn.
		gone: { any },
		goneTo: { any },
		come: { Piece },
		comeParts: { any },
		comeTo: { any },
	},
	BoardParts
))

function BoardParts.new(backend: any, resolve: Resolve): BoardParts
	local pieces = Pieces.new(backend)
	return setmetatable({
		backend = backend,
		resolve = resolve,
		shown = {},
		order = {},
		pieces = pieces,
		carried = CarriedParts.new(backend, pieces, resolve :: any),
		turn = 0,
		gone = {},
		goneTo = {},
		come = {},
		comeParts = {},
		comeTo = {},
	}, BoardParts)
end

-- Nobody has it any more. It goes away if it was on the screen.
local function release(self: BoardParts, piece: Piece, visible: boolean)
	if piece.comes then
		-- It came and leaves in the same turn.
		local n = table.find(self.come, piece) :: number
		table.remove(self.come, n)
		table.remove(self.comeParts, n)
		table.remove(self.comeTo, n)
		piece.comes = false
	elseif visible then
		table.insert(self.gone, piece.sprite.part)
		table.insert(self.goneTo, self.backend.AWAY)
	end
	self.pieces:give(piece)
end

-- Adds a member at the end of a picture.
local function add(self: BoardParts, picture: Picture, region: any, level: number, member: any): Piece
	local look, x, y, width, height, rotation, flipX, flipY =
		self.resolve(region, member.x, member.y, member.width, member.height, member.rotation)
	local piece = self.pieces:take(look, width, height, flipX, flipY)
	local sprite = piece.sprite
	table.insert(picture.pieces, piece)
	table.insert(picture.parts, sprite.part)
	table.insert(picture.frames, self.backend:frameOf(sprite, x, y, level, rotation))
	return piece
end

-- A picture of a group with all its members, made if it isn't there.
local function pictureOf(self: BoardParts, shown: Shown, group: any, n: number): Picture
	local picture = shown.pictures[n]
	if picture == nil then
		picture = { pieces = {}, parts = {}, frames = {} }
		shown.pictures[n] = picture
		for _, member in group.members do
			add(self, picture, group.regions[n], shown.level, member)
		end
	end
	return picture
end

local function forget(self: BoardParts, shown: Shown)
	for n, picture in shown.pictures do
		for _, piece in picture.pieces do
			release(self, piece, n == shown.frame + 1)
		end
	end
	table.clear(shown.pictures)
	table.clear(shown.away)
	shown.frame = -1
end

-- What changed in a group since the last frame.
local function follow(self: BoardParts, shown: Shown, group: any)
	local away, AWAY = shown.away, self.backend.AWAY
	for _, op in group.ops do
		if type(op) == "number" then
			for n, picture in shown.pictures do
				release(self, picture.pieces[op], n == shown.frame + 1)
				for _, list: any in { picture.pieces, picture.parts, picture.frames } :: { any } do
					list[op] = list[#list]
					list[#list] = nil
				end
			end
			away[#away] = nil
		else
			-- By number: in which order they take from the spare ones makes no difference to what is seen.
			for n = 1, #group.regions do
				local picture = shown.pictures[n]
				if picture ~= nil then
					local piece = add(self, picture, group.regions[n], shown.level, op)
					if n == shown.frame + 1 then
						piece.comes = true
						table.insert(self.come, piece)
						table.insert(self.comeParts, piece.sprite.part)
						table.insert(self.comeTo, picture.frames[#picture.frames])
					end
				end
			end
			table.insert(away, AWAY)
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

-- Shows a board's step on a level.
function BoardParts.see(self: BoardParts, step: any, level: number)
	local backend = self.backend
	for _, group in step.groups do
		local shown = self.shown[group]
		if shown == nil then
			shown = { total = -1, level = level, frame = -1, pictures = {}, away = {}, seen = 0 }
			self.shown[group] = shown
			table.insert(self.order, group)
		end
		shown.seen = self.turn
		if shown.total ~= group.total or shown.level ~= level then
			if shown.level == level and shown.total == group.total - #group.ops then
				follow(self, shown, group)
			else
				forget(self, shown)
				shown.level = level
				for _ = 1, #group.members do
					table.insert(shown.away, backend.AWAY)
				end
			end
			shown.total = group.total
		end
		flush(self)
		if shown.frame ~= group.frame and #group.members > 0 then
			local before = shown.pictures[shown.frame + 1]
			local picture = pictureOf(self, shown, group, group.frame + 1)
			if before ~= nil then
				backend:send(before.parts, shown.away)
			end
			backend:send(picture.parts, picture.frames)
			shown.frame = group.frame
		end
	end
end

-- Shows what is carried, over all that is where it is.
function BoardParts.carry(self: BoardParts, step: any, levels: any, still: number)
	self.carried:see(step, levels, still)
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
	self.carried:finish()
	self.turn += 1
	self.pieces:finish()
end

function BoardParts.destroy(self: BoardParts)
	for _, group in self.order do
		forget(self, self.shown[group])
	end
	table.clear(self.shown)
	table.clear(self.order)
	flush(self)
	self.carried:destroy()
	self.pieces:destroy()
end

return BoardParts
