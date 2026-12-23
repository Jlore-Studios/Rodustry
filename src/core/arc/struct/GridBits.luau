--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/struct/GridBits.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau; renames below.

-- A grid of bits, width by height, over a Bits: the bit for (x, y) is x + y * width, in Java's int arithmetic.
--
-- Renames: set(GridBits) is setGridBits, while set(x, y) and set(x, y, boolean) are set(x, y, b?). The private fields
-- width and height are widthField and heightField, since a Luau table can't have a field and a method of one name.
local Bits = require("./Bits")
local Num = require("../../java/Num")

local GridBits = {}
GridBits.__index = GridBits

type Fields = {
	bits: Bits.Bits,
	widthField: number,
	heightField: number,
}

export type GridBits = typeof(setmetatable({} :: Fields, GridBits))

-- Java's x instanceof GridBits.
function GridBits.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == GridBits
end

function GridBits.new(width: number, height: number): GridBits
	return setmetatable(
		{ bits = Bits.new(Num.imul(width, height)), widthField = width, heightField = height } :: Fields,
		GridBits
	)
end

local function index(self: GridBits, x: number, y: number): number
	return Num.int32(x + Num.imul(y, self.widthField))
end

-- Java's set(GridBits): copies as many of other's bits as both hold.
function GridBits.setGridBits(self: GridBits, other: GridBits)
	self.bits:setBits(other.bits)
end

-- Whether the bit at (x, y) is set: false outside the grid.
function GridBits.get(self: GridBits, x: number, y: number): boolean
	if x >= self.widthField or y >= self.heightField or x < 0 or y < 0 then
		return false
	end
	return self.bits:get(index(self, x, y))
end

-- Java's set(x, y), and set(x, y, b) with b given: sets the bit at (x, y), or clears it if b is false. Neither checks
-- the grid's bounds, as Java's don't: Bits grows to hold the index.
function GridBits.set(self: GridBits, x: number, y: number, b: boolean?)
	if b == false then
		self.bits:clear(index(self, x, y))
	else
		self.bits:set(index(self, x, y))
	end
end

-- Clears every bit.
function GridBits.clear(self: GridBits)
	self.bits:clear()
end

function GridBits.width(self: GridBits): number
	return self.widthField
end

function GridBits.height(self: GridBits): number
	return self.heightField
end

return GridBits
