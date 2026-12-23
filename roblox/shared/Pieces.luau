--!strict
-- Rodustry: original file (GPL-3.0).
-- Cuts a snapshot into pieces that fit an UnreliableRemoteEvent, and puts them together again. Pieces can be lost, come
-- twice or out of order: a snapshot with a piece missing is given up when a newer one is whole, and an old one that
-- arrives late is dropped, since the newer one already shows.
--
-- A piece: the snapshot's number (u32), the piece's index (u16), how many there are (u16), then its bytes.
local Pieces = {}

-- Roblox drops an unreliable event over about 1,000 bytes. This leaves room for what it adds.
Pieces.MOST_BYTES = 900

local HEADER = 8
local BODY = Pieces.MOST_BYTES - HEADER
-- Snapshot numbers wrap around at 2^32: one is newer than another when it is less than half of that ahead.
local WRAP = 4294967296

-- The pieces of a snapshot. An empty one still has a piece.
function Pieces.cut(number: number, snapshot: buffer): { buffer }
	local length = buffer.len(snapshot)
	local count = math.max(1, math.ceil(length / BODY))
	if count > 65535 then
		error("Pieces: the snapshot is too large", 2)
	end
	local out = table.create(count)
	for i = 0, count - 1 do
		local size = math.min(BODY, length - i * BODY)
		local piece = buffer.create(HEADER + size)
		buffer.writeu32(piece, 0, number % WRAP)
		buffer.writeu16(piece, 4, i)
		buffer.writeu16(piece, 6, count)
		buffer.copy(piece, HEADER, snapshot, i * BODY, size)
		out[i + 1] = piece
	end
	return out
end

type Partial = { count: number, have: number, pieces: { [number]: buffer } }

local Joiner = {}
Joiner.__index = Joiner
Pieces.Joiner = Joiner

export type Joiner = typeof(setmetatable(
	{} :: {
		partial: { [number]: Partial },
		-- The number of the newest whole snapshot.
		newest: number?,
	},
	Joiner
))

function Joiner.new(): Joiner
	return setmetatable({ partial = {}, newest = nil :: number? }, Joiner)
end

local function newer(a: number, b: number): boolean
	local ahead = (a - b) % WRAP
	return ahead ~= 0 and ahead < WRAP / 2
end

-- Takes a piece. Returns the snapshot, and its number, when this piece makes it whole.
function Joiner.add(self: Joiner, piece: buffer): (buffer?, number?)
	local length = buffer.len(piece)
	if length < HEADER then
		return nil
	end
	local number = buffer.readu32(piece, 0)
	local index, count = buffer.readu16(piece, 4), buffer.readu16(piece, 6)
	if index >= count or (self.newest ~= nil and not newer(number, self.newest)) then
		return nil
	end
	local partial = self.partial[number]
	if partial == nil then
		partial = { count = count, have = 0, pieces = {} }
		self.partial[number] = partial
	end
	if partial.count ~= count or partial.pieces[index] ~= nil then
		return nil
	end
	partial.pieces[index] = piece
	partial.have += 1
	if partial.have < count then
		return nil
	end

	local size = 0
	for i = 0, count - 1 do
		size += buffer.len(partial.pieces[i]) - HEADER
	end
	local whole = buffer.create(size)
	local at = 0
	for i = 0, count - 1 do
		local from = partial.pieces[i]
		buffer.copy(whole, at, from, HEADER)
		at += buffer.len(from) - HEADER
	end
	self.newest = number
	for other in self.partial do
		if not newer(other, number) then
			self.partial[other] = nil
		end
	end
	return whole, number
end

return Pieces
