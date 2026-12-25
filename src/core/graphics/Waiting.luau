--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Squares of tiles that BlockRenderer has yet to put into its trees. A world that was just loaded has them all waiting: the trees of the
-- largest take a computer a second, and all that a player sees of them is around their camera. So a square has its turn when the camera, or a
-- chunk that is cached, comes near, and most never have one.
local idiv = require("../java/Num").idiv

local Waiting = {}
Waiting.__index = Waiting

-- How many tiles a square is wide. One full of buildings takes less than a millisecond.
local SIZE = 8

export type Waiting = typeof(setmetatable(
	{} :: {
		-- In squares, and in tiles.
		across: number,
		width: number,
		height: number,
		-- Whether a square waits, row by row, and how many do.
		waits: buffer,
		count: number,
	},
	Waiting
))

-- None waits at first.
function Waiting.new(width: number, height: number): Waiting
	local across = idiv(width + SIZE - 1, SIZE)
	return setmetatable({
		across = across,
		width = width,
		height = height,
		waits = buffer.create(across * idiv(height + SIZE - 1, SIZE)),
		count = 0,
	}, Waiting)
end

-- The tile's square has something to put into a tree.
function Waiting.add(self: Waiting, x: number, y: number)
	local at = x // SIZE + y // SIZE * self.across
	if buffer.readu8(self.waits, at) == 0 then
		buffer.writeu8(self.waits, at, 1)
		self.count += 1
	end
end

function Waiting.has(self: Waiting, x: number, y: number): boolean
	return buffer.readu8(self.waits, x // SIZE + y // SIZE * self.across) ~= 0
end

-- Gives `out` each tile of the squares that wait and have one of the tiles from x1, y1 to x2, y2, of `most` squares at most. They wait no more.
-- Returns how many squares there were.
function Waiting.take(
	self: Waiting,
	tiles: any,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	most: number,
	out: (tile: any) -> ()
): number
	if self.count == 0 then
		return 0
	end
	local taken = 0
	local waits, across = self.waits, self.across
	for sy = math.max(y1, 0) // SIZE, math.min(y2, self.height - 1) // SIZE do
		for sx = math.max(x1, 0) // SIZE, math.min(x2, self.width - 1) // SIZE do
			local at = sx + sy * across
			if buffer.readu8(waits, at) == 0 then
				continue
			end
			buffer.writeu8(waits, at, 0)
			self.count -= 1
			for y = sy * SIZE, math.min(sy * SIZE + SIZE, self.height) - 1 do
				for x = sx * SIZE, math.min(sx * SIZE + SIZE, self.width) - 1 do
					out(tiles:getn(x, y))
				end
			end
			taken += 1
			if taken == most then
				return taken
			end
		end
	end
	return taken
end

return table.freeze(Waiting)
