--!strict
-- Rodustry: original file (GPL-3.0).
-- The units of a crowd on the small map, where each is a dot of some three pixels and most lie on others: one dot for all of a team that
-- are in the same square of SIDE pixels, in the middle of it. So a dot is a pixel or so off, and it stands for as long as somebody of the
-- team is there, with the icon and the turn of who came first. It is a step of a draw list in place of a Dots (src/view/Panes hands out
-- both), which a host shows (roblox/client/render/ScreenDots).
--
-- The squares are the world's and not the screen's: as the camera goes, all of them go with the map and none changes.
--
--   specks:begin()
--   specks:gather(units, count, x, y, size, scale, viewer, fog)     how many units are on that part of the world
--   specks:same(other)                                              whether two show the same dots

local Specks = {}
Specks.__index = Specks

-- How large a square is, in pixels.
local SIDE = 2
Specks.SIDE = SIDE
-- A dot that is larger than this, in pixels, is an icon that a player can make out, and is drawn as one (Dots).
Specks.LARGEST = 6

-- A key is a square's row, its column and the team. Units may be somewhat outside of the world.
local COLUMNS, OUTSIDE, TEAMS = 8192, 2048, 256

export type Specks = typeof(setmetatable(
	{} :: {
		name: "dots",
		count: number,
		-- Of each dot: its square and team, and a unit that is there.
		keys: { number },
		units: { any },
		-- How many units of the world a square is wide, how wide a dot is there, and whose dots lie over the others'.
		cell: number,
		width: number,
		viewer: any,
		seen: { [number]: boolean },
	},
	Specks
))

function Specks.new(): Specks
	return setmetatable({
		name = "dots" :: "dots",
		count = 0,
		keys = {},
		units = {},
		cell = 1,
		width = 0,
		viewer = nil :: any,
		seen = {},
	}, Specks)
end

function Specks.is(step: any): boolean
	return getmetatable(step) == Specks
end

function Specks.begin(self: Specks)
	self.count = 0
end

-- Whether dots so many pixels wide are small enough for this.
function Specks.fits(_self: Specks, pixels: number): boolean
	return pixels <= Specks.LARGEST
end

-- Where the middle of a key's square is, in the world.
function Specks.at(self: Specks, key: number): (number, number)
	local square = key // TEAMS
	return (square % COLUMNS - OUTSIDE + 0.5) * self.cell, (square // COLUMNS - OUTSIDE + 0.5) * self.cell
end

-- x, y: the lower left corner of what the map shows, size units wide and high, at so many pixels a unit. width: a dot's, in units. fog: whether
-- there is one, which hides units from the viewer, a team.
function Specks.gather(
	self: Specks,
	units: { any },
	count: number,
	x: number,
	y: number,
	size: number,
	scale: number,
	width: number,
	viewer: any,
	fog: boolean
): number
	local keys, first, seen, cell = self.keys, self.units, self.seen, SIDE / scale
	local right, top = x + size, y + size
	local dots, there = 0, 0
	table.clear(seen)
	for i = 1, count do
		local unit = units[i]
		local unitX, unitY = unit.x, unit.y
		if unitX > x and unitX < right and unitY > y and unitY < top then
			there += 1
			local team = unit.team
			local key = ((unitY // cell + OUTSIDE) * COLUMNS + unitX // cell + OUTSIDE) * TEAMS + team.id
			if not seen[key] and unit.type.drawMinimap and not (fog and unit:inFogTo(viewer)) then
				seen[key] = true
				dots += 1
				keys[dots], first[dots] = key, unit
			end
		end
	end
	self.count, self.cell, self.width, self.viewer = dots, cell, width, viewer
	return there
end

-- Ends them: a unit that is gone isn't held on to.
function Specks.finish(self: Specks)
	local keys, units = self.keys, self.units
	for i = #units, self.count + 1, -1 do
		keys[i], units[i] = nil :: any, nil
	end
end

function Specks.same(self: Specks, other: any): boolean
	local count = self.count
	if
		getmetatable(other) ~= Specks
		or count ~= other.count
		or self.cell ~= other.cell
		or self.width ~= other.width
		or self.viewer ~= other.viewer
	then
		return false
	end
	local keys, others = self.keys, other.keys
	for i = 1, count do
		if keys[i] ~= others[i] then
			return false
		end
	end
	return true
end

return Specks
