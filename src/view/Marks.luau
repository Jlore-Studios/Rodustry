--!strict
-- Rodustry: original file (GPL-3.0).
-- The places on a map that are under attack, as one step of a draw list: a square around each, whose four sides all grow and get thinner together.
-- MinimapRenderer.drawEntities adds them where the list it draws into takes them (Panes' lists), in place of four sprites for each, and a host shows
-- them (roblox/client/render/ScreenMarks). In a fight over a base there are a hundred, and one that ended gave its sprites to the next one, that one to
-- the one after it, and so on.
--
--   marks:begin(reach, stroke, cell)         how far a square's sides are from its middle, and how thick they are, inward. cell: of all marks in one
--                                            square of the map so large only the first is kept, with the color of the last. nil: each is
--   marks:add(key, x, y, color)              in the order they are drawn. color: as a batch has it. colors has its bits, as DrawList.components takes them
--   marks:same(other)                        whether two show the same

-- A batch's color is the bits of a float.
local bits = buffer.create(4)

local Marks = {}
Marks.__index = Marks

-- Two in the same square, of so many pixels, can't be told apart: the whole of a mark is two to five.
Marks.SIDE = 2
-- From so many on it is a square of that many pixels. A large fight has 400 of them within a third of the map, one beside the other.
Marks.CROWDS = { { from = 200, side = 4 }, { from = 60, side = 3 } }

-- A key is a square's row and its column. A mark is at a building, in the world.
local COLUMNS = 65536

export type Marks = typeof(setmetatable(
	{} :: {
		name: "marks",
		count: number,
		keys: { number },
		xs: { number },
		ys: { number },
		colors: { number },
		reach: number,
		stroke: number,
		cell: number?,
		-- By key, which one it is.
		of: { [number]: number },
	},
	Marks
))

function Marks.new(): Marks
	return setmetatable({
		name = "marks" :: "marks",
		count = 0,
		keys = {},
		xs = {},
		ys = {},
		colors = {},
		reach = 0,
		stroke = 0,
		cell = nil :: number?,
		of = {},
	}, Marks)
end

-- How large the squares are for so many marks.
function Marks.sideFor(count: number): number
	for _, crowd in Marks.CROWDS do
		if count >= crowd.from then
			return crowd.side
		end
	end
	return Marks.SIDE
end

function Marks.begin(self: Marks, reach: number, stroke: number, cell: number?)
	self.count, self.reach, self.stroke, self.cell = 0, reach, stroke, cell
	table.clear(self.of)
end

function Marks.add(self: Marks, key: number, x: number, y: number, color: number)
	local cell = self.cell
	if cell ~= nil then
		key = y // cell * COLUMNS + x // cell
	end
	buffer.writef32(bits, 0, color)
	color = buffer.readu32(bits, 0)
	local before = self.of[key]
	if before ~= nil then
		self.colors[before] = color
		return
	end
	local count = self.count + 1
	self.count, self.of[key] = count, count
	self.keys[count], self.xs[count], self.ys[count], self.colors[count] = key, x, y, color
end

function Marks.same(self: Marks, other: any): boolean
	local count = self.count
	if count ~= other.count or self.reach ~= other.reach or self.stroke ~= other.stroke or self.cell ~= other.cell then
		return false
	end
	for i = 1, count do
		if
			self.keys[i] ~= other.keys[i]
			or self.xs[i] ~= other.xs[i]
			or self.ys[i] ~= other.ys[i]
			or self.colors[i] ~= other.colors[i]
		then
			return false
		end
	end
	return true
end

return Marks
