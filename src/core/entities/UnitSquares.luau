--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Where the units of all teams are while the bullets are held against them (EntityCollisions.collideEntityGroup). Java's bullet asks the
-- tree of units of each team but its own, in every tick, and of a hundred that ask some ninety find nobody: with sixteen teams that is
-- fifteen trees each. Here a pass over the bullets first puts the box of every unit into the squares of the map that it touches, and a
-- bullet whose box meets no box of another team asks no tree.
--
-- One that does meet a box asks the trees as in Java, so whom it hits and in what order is up to them. The other way around nothing is
-- missed: a tree gives only units whose box overlaps the bullet's now, and all that are in the trees are in here, where they are now. What
-- a hit runs may move a unit. So after one (`touched`) every unit is looked at again before the next question is answered, and
-- if one is elsewhere all are put in anew.
--
-- A client whose bullets are all in one part of the map says which (begin): then only the units there are put in, and `among` says whom a bullet's box
-- meets, for which no tree is filled. Whom a bullet hurts is for the server to say, so they come in any order.
--
-- Nothing of the world stays in here after the pass: finish() lets go of the units.
local UnitSquares = {}

-- World units a side. A unit is in one or two of them, and the way of a bullet in a tick too.
local SQUARE, ROW = 32, 65536
-- What is farther out than any map isn't put in, nor is a bullet's box that is in more squares a side than this looked up.
local FAR, SPAN = 1000000, 6

-- By row and column, the last box that is in a square, and by box in a square the one before it. 0 is none.
local lasts: { [number]: number } = {}
local befores: { number } = {}
-- Which unit such a box is of.
local owners: { number } = {}
local boxes = 0

-- By unit: who it is, its team's id, and its box as it was put in.
local units: { any } = {}
local teams: { number } = {}
local xs: { number } = {}
local ys: { number } = {}
local sizes: { number } = {}
local count = 0

-- Teams.present, for as long as a pass lasts.
local present: any = nil
-- Whether all are where they were put in, whether one may have moved since, and whether nobody can say.
local filled, moved, unknown = false, false, false
-- The edges of what is put in, and whether a client gave them.
local west, south, east, north = -math.huge, -math.huge, math.huge, math.huge
local bounded = false

local function fill(): boolean
	table.clear(lasts)
	table.clear(units)
	boxes, count = 0, 0
	for _, data in present.items do
		local tree, members = data.unitTree, data.units
		-- One that waits to be asked (Teams) will have these, or fewer.
		if not data.treeWaits then
			if tree == nil or tree.totalObjects == 0 then
				continue
			elseif tree.totalObjects > members.size then
				-- TeamData.units has the same as the tree, or more
				return false
			end
		end
		local team = data.team.id
		for _, unit in members.items do
			local x, y, size = unit.x, unit.y, unit.hitSize
			if not (math.abs(x) < FAR and math.abs(y) < FAR and size < FAR) then
				return false
			end
			-- a little more than its box, whose corners Java rounds
			local reach = size / 2 + 1
			if bounded and (x + reach < west or x - reach > east or y + reach < south or y - reach > north) then
				continue
			end
			count += 1
			units[count], teams[count], xs[count], ys[count], sizes[count] = unit, team, x, y, size
			local left, right = (x - reach) // SQUARE, (x + reach) // SQUARE
			for row = (y - reach) // SQUARE, (y + reach) // SQUARE do
				for at = row * ROW + left, row * ROW + right do
					boxes += 1
					owners[boxes] = count
					befores[boxes] = lasts[at] or 0
					lasts[at] = boxes
				end
			end
		end
	end
	return true
end

-- Whether every unit is where it was put in.
local function still(): boolean
	for i, unit in units do
		if unit.x ~= xs[i] or unit.y ~= ys[i] or unit.hitSize ~= sizes[i] then
			return false
		end
	end
	return true
end

-- A pass begins, over bullets of a world with these teams (Teams.present), which on a client are all within these edges.
function UnitSquares.begin(teamsPresent: any, left: number?, bottom: number?, right: number?, top: number?)
	present = teamsPresent
	bounded = left ~= nil
	west, south = left or -math.huge, bottom or -math.huge
	east, north = right or math.huge, top or math.huge
	filled, moved, unknown = false, false, false
end

-- Something has been hit, which may have moved a unit.
function UnitSquares.touched()
	moved = true
end

-- A pass is over.
function UnitSquares.finish()
	filled, moved, unknown = false, false, true
	table.clear(units)
	present, count = nil, 0
end

-- After `empty` has said no for a client's bullet: adds to `out` who that isn't of this team has a box that overlaps the rectangle. False if only the trees can
-- tell.
function UnitSquares.among(x: number, y: number, width: number, height: number, team: number, out: any): boolean
	if not (bounded and filled) or moved then
		return false
	end
	local left, right = x // SQUARE, (x + width) // SQUARE
	local bottom, top = y // SQUARE, (y + height) // SQUARE
	if not (right - left < SPAN and top - bottom < SPAN) then
		return false
	end
	local from = out.size
	for row = bottom, top do
		for at = row * ROW + left, row * ROW + right do
			local box = lasts[at] or 0
			while box ~= 0 do
				local i = owners[box]
				if teams[i] ~= team then
					local half, ux, uy = sizes[i] / 2, xs[i], ys[i]
					if ux + half > x and ux - half < x + width and uy + half > y and uy - half < y + height then
						-- It may be in several of these squares.
						local unit, known = units[i], false
						for n = from + 1, out.size do
							known = known or out.items[n] == unit
						end
						if not known then
							out:add(unit)
						end
					end
				end
				box = befores[box]
			end
		end
	end
	return true
end

-- Whether no unit of a team other than this one has a box that overlaps a rectangle. False if nobody can say.
function UnitSquares.empty(x: number, y: number, width: number, height: number, team: number): boolean
	if not filled or moved then
		if unknown then
			return false
		end
		if not filled or not still() then
			filled = fill()
			if not filled then
				unknown = true
				return false
			end
		end
		moved = false
	end
	local left, right = x // SQUARE, (x + width) // SQUARE
	local bottom, top = y // SQUARE, (y + height) // SQUARE
	if not (right - left < SPAN and top - bottom < SPAN and math.abs(x) < FAR and math.abs(y) < FAR) then
		return false
	end
	for row = bottom, top do
		for at = row * ROW + left, row * ROW + right do
			local box = lasts[at] or 0
			while box ~= 0 do
				local unit = owners[box]
				if teams[unit] ~= team then
					local reach, ux, uy = sizes[unit] / 2 + 1, xs[unit], ys[unit]
					if ux + reach > x and ux - reach < x + width and uy + reach > y and uy - reach < y + height then
						return false
					end
				end
				box = befores[box]
			end
		end
	end
	return true
end

return UnitSquares
