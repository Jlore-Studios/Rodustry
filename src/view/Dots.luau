--!strict
-- Rodustry: original file (GPL-3.0).
-- The units on the small map as one step of a draw list, in place of a sprite and a color for each. MinimapRenderer.drawEntities adds
-- them where the list it draws into takes them (Panes' lists), and a host shows them (roblox/client/render/ScreenDots). What each is comes
-- to the same as Draw.rect's record of it: where it is, how large, its turn and its color.
--
--   dots:begin()
--   dots:add(unit, region, x, y, width, height, rotation, color)     in the order they are drawn
--   dots:same(other)                                                 whether two show the same
--
-- whole says that they are those of the map over the whole screen, where a unit is an icon of some 15 pixels: they aren't cut at an edge, and
-- are dragged with the map as one.

local writef32 = buffer.writef32

local Dots = {}
Dots.__index = Dots

-- For each: its left and its bottom edge, its width, its height, its turn, and its color as a batch has it.
local STRIDE = 24
Dots.STRIDE = STRIDE

export type Dots = typeof(setmetatable(
	{} :: {
		name: "dots",
		count: number,
		units: { any },
		regions: { any },
		data: buffer,
		room: number,
		whole: boolean,
	},
	Dots
))

function Dots.new(): Dots
	return setmetatable({
		name = "dots" :: "dots",
		count = 0,
		units = {},
		regions = {},
		data = buffer.create(16 * STRIDE),
		room = 16,
		whole = false,
	}, Dots)
end

function Dots.begin(self: Dots)
	self.count = 0
end

function Dots.add(
	self: Dots,
	unit: any,
	region: any,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	color: number
)
	local count = self.count
	if count == self.room then
		self.room = count * 2
		local more = buffer.create(self.room * STRIDE)
		buffer.copy(more, 0, self.data)
		self.data = more
	end
	local data, at = self.data, count * STRIDE
	count += 1
	self.count = count
	self.units[count], self.regions[count] = unit, region
	writef32(data, at, x - width / 2)
	writef32(data, at + 4, y - height / 2)
	writef32(data, at + 8, width)
	writef32(data, at + 12, height)
	writef32(data, at + 16, rotation)
	writef32(data, at + 20, color)
end

-- Ends them: a unit that is gone isn't held on to.
function Dots.finish(self: Dots)
	local units, regions = self.units, self.regions
	for i = #units, self.count + 1, -1 do
		units[i], regions[i] = nil, nil
	end
end

function Dots.same(self: Dots, other: Dots): boolean
	local count = self.count
	-- The other may be a Specks.
	if getmetatable(other :: any) ~= Dots or count ~= other.count then
		return false
	end
	for i = 1, count do
		if self.units[i] ~= other.units[i] or self.regions[i] ~= other.regions[i] then
			return false
		end
	end
	return buffer.readstring(self.data, 0, count * STRIDE) == buffer.readstring(other.data, 0, count * STRIDE)
end

return Dots
