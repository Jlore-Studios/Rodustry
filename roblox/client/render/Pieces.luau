--!strict
-- Rodustry: original file (GPL-3.0).
-- The sprites of what is on a board (src/view/Board.luau), each kept by whoever shows it until it gives it back, and then for a while
-- for the next who needs one that looks the same.
local Backend = require("./Backend")

local Pieces = {}
Pieces.__index = Pieces

-- A sprite, and what it was told.
export type Piece = {
	sprite: Backend.Sprite,
	look: Backend.Look,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean,
	-- Whether it is among those that come in this turn.
	comes: boolean,
}

export type Pieces = typeof(setmetatable(
	{} :: {
		-- PartBackend's, which has frameOf and send besides what Backend names.
		backend: any,
		-- Pieces that nobody has, by their looks: those of late, and older ones, which go when they turn old again.
		spare: { [Backend.Look]: { Piece } },
		old: { [Backend.Look]: { Piece } },
		turn: number,
	},
	Pieces
))

-- So many frames a piece is kept that nobody has, or up to twice as many.
local KEEP = 600

function Pieces.new(backend: any): Pieces
	return setmetatable({ backend = backend, spare = {}, old = {}, turn = 0 }, Pieces)
end

-- One of this look, size and turn of its image.
function Pieces.take(
	self: Pieces,
	look: Backend.Look,
	width: number,
	height: number,
	flipX: boolean,
	flipY: boolean
): Piece
	local backend = self.backend
	local piece: Piece? = nil
	for _, all in { self.spare, self.old } do
		local pieces = all[look]
		if piece == nil and pieces ~= nil then
			piece = table.remove(pieces)
		end
	end
	if piece == nil then
		local sprite = backend:create(look)
		backend:setColor(sprite, 1, 1, 1, 1)
		piece =
			{ sprite = sprite, look = look, width = -1, height = -1, flipX = false, flipY = false, comes = false } :: Piece
	end
	local taken = piece :: Piece
	if taken.width ~= width or taken.height ~= height then
		taken.width, taken.height = width, height
		backend:setSize(taken.sprite, width, height)
	end
	if taken.flipX ~= flipX or taken.flipY ~= flipY then
		taken.flipX, taken.flipY = flipX, flipY
		backend:setFlip(taken.sprite, flipX, flipY)
	end
	return taken
end

-- Nobody shows it any more. Where it is on the screen is for the giver to end.
function Pieces.give(self: Pieces, piece: Piece)
	local pieces = self.spare[piece.look]
	if pieces == nil then
		pieces = {}
		self.spare[piece.look] = pieces
	end
	table.insert(pieces, piece)
end

-- A frame has gone by.
function Pieces.finish(self: Pieces)
	self.turn += 1
	if self.turn % KEEP == 0 then
		for _, pieces in self.old do
			for _, piece in pieces do
				self.backend:destroy(piece.sprite)
			end
		end
		self.old, self.spare = self.spare, {}
	end
end

-- Destroys all that were given back.
function Pieces.destroy(self: Pieces)
	for _, all in { self.spare, self.old } do
		for _, pieces in all do
			for _, piece in pieces do
				self.backend:destroy(piece.sprite)
			end
		end
		table.clear(all)
	end
end

return Pieces
