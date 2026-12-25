--!strict
-- Rodustry: original file (GPL-3.0).
-- Which teams have anybody in which part of the world. Whoever looks for an enemy asks here first, and then only the trees of
-- those teams that can have one in reach: in a round with 16 teams, most looks go through 15 trees and find nobody.
--
-- The world is cut into squares twice, fine ones for short looks and broad ones for long looks. A square knows the teams that have
-- somebody in it, by their ids. What is in here may be more than there is, and never less: a square that names a team only means that
-- its tree has to be asked.
--
-- BlockIndexer has one of these for the buildings of its trees (`put`). For the units that are in the teams' trees there is one for all
-- (`note`), made by Teams.updateTeamStats. A unit moves on after it was noted, and a look goes by where it is now. So each is noted with
-- MARGIN around it, and whatever moves a unit tells of it (`moved`): one that went further is noted again where it is.
-- Only numbers are kept, by a unit's id, so nothing here holds a world.
local Squares = {}
Squares.__index = Squares

-- How wide a square is, in world units, and how long a look may be for the fine ones.
local FINE, BROAD, SHORT = 64, 256, 192
-- A square's number is its row times this and its column, from the middle on. What is further out than FAR counts as there.
local ROW, OFF, FAR = 65536, 32768, 2000000
-- A look over more squares a side than this asks every tree.
local MOST = 12
-- How far a unit may go from where it was noted until it is noted again.
local MARGIN = 16
-- How many changes of buildings are kept.
local LOG = 256
-- After so many ticks all units are noted anew, and where they once were is forgotten.
local KEPT = 64

type Fields = {
	-- By square the first of its teams, in the lists below, where each leads to the next.
	fine: { [number]: number },
	broad: { [number]: number },
	team: { number },
	next: { number },
	-- How many of a team are in it. Of units, whether any was.
	count: { number },
	used: number,
	-- By team the last look that found it, and how many looks there were.
	seen: { [number]: number },
	looks: number,
	-- How many buildings came or left, counted on from one world to the next, and the last LOG of them (`changed`): the one with number n is
	-- at n % LOG + 1. What was found before `over` is to be looked for again.
	puts: number,
	over: number,
	logBy: { number },
	logTeam: { number },
	logX: { number },
	logY: { number },
	logHalf: { number },
	logRank: { number },
	logId: { number },
}
export type Squares = typeof(setmetatable({} :: Fields, Squares))

function Squares.new(): Squares
	return setmetatable(
		{
			fine = {},
			broad = {},
			team = {},
			next = {},
			count = {},
			used = 0,
			seen = {},
			looks = 0,
			puts = 0,
			over = 0,
			logBy = {},
			logTeam = {},
			logX = {},
			logY = {},
			logHalf = {},
			logRank = {},
			logId = {},
		} :: Fields,
		Squares
	)
end

function Squares.clear(self: Squares)
	table.clear(self.fine)
	table.clear(self.broad)
	self.used = 0
	self:expire()
end

-- Whatever was found (`holds`) is to be looked for again.
function Squares.expire(self: Squares)
	self.puts += 1
	self.over = self.puts
end

-- A building came (`by` is 1) or left (-1): whose it is, where its middle is, half its size, its block's priority and its id.
function Squares.changed(
	self: Squares,
	by: number,
	team: number,
	x: number,
	y: number,
	half: number,
	rank: number,
	id: number
)
	self.puts += 1
	local at = self.puts % LOG + 1
	self.logBy[at], self.logTeam[at], self.logId[at], self.logRank[at] = by, team, id, rank
	self.logX[at], self.logY[at], self.logHalf[at] = x, y, half
end

-- Whether somebody of this team who looks from here for the building of an enemy that has the highest priority, and of those for the nearest,
-- finds what was found when `puts` was this number: one with this id, priority and distance, or nobody if the id is nil.
function Squares.holds(
	self: Squares,
	puts: number,
	team: number,
	x: number,
	y: number,
	range: number,
	id: number?,
	rank: number,
	distance: number
): boolean
	local now = self.puts
	if puts < self.over or now - puts > LOG then
		return false
	end
	local bys, teams, ids, ranks = self.logBy, self.logTeam, self.logId, self.logRank
	for change = puts + 1, now do
		local at = change % LOG + 1
		if bys[at] < 0 then
			if ids[at] == id then
				return false
			end
		elseif teams[at] ~= team and (id == nil or ranks[at] >= rank) then
			-- With a unit more than it may take: distances are rounded.
			local reach = (if id == nil or ranks[at] > rank then range else distance) + self.logHalf[at] + 1
			local dx, dy = self.logX[at] - x, self.logY[at] - y
			if not (dx * dx + dy * dy > reach * reach) then
				return false
			end
		end
	end
	return true
end

local function add(
	self: Squares,
	first: { [number]: number },
	size: number,
	team: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
	by: number
)
	local teams, nexts, count = self.team, self.next, self.count
	local from, to = left // size + OFF, right // size + OFF
	for row = bottom // size + OFF, top // size + OFF do
		for at = row * ROW + from, row * ROW + to do
			local entry = first[at]
			while entry ~= nil and entry ~= 0 and teams[entry] ~= team do
				entry = nexts[entry]
			end
			if entry == nil or entry == 0 then
				entry = self.used + 1
				self.used = entry
				teams[entry], nexts[entry], count[entry] = team, first[at] or 0, 0
				first[at] = entry
			end
			count[entry] += by
		end
	end
end

-- Somebody of a team comes (`by` is 1), or leaves (-1), whose box has these edges.
function Squares.put(self: Squares, team: number, left: number, bottom: number, right: number, top: number, by: number)
	left, right = math.clamp(left - 1, -FAR, FAR), math.clamp(right + 1, -FAR, FAR)
	bottom, top = math.clamp(bottom - 1, -FAR, FAR), math.clamp(top + 1, -FAR, FAR)
	add(self, self.fine, FINE, team, left, bottom, right, top, by)
	add(self, self.broad, BROAD, team, left, bottom, right, top, by)
end

-- Whether anybody who isn't of this team may be in the rectangle with these edges, and the number of this look: a team may have somebody
-- there if `seen` has that number for it, or a higher one, since another look may begin before the first is done. The number is 0, below
-- all others, if this can't say: then all may.
@native
function Squares.look(
	self: Squares,
	team: number,
	left: number,
	bottom: number,
	right: number,
	top: number
): (boolean, number)
	local first, size = self.fine, FINE
	if not (right - left <= SHORT and top - bottom <= SHORT) then
		first, size = self.broad, BROAD
	end
	left, right = math.clamp(left, -FAR, FAR), math.clamp(right, -FAR, FAR)
	bottom, top = math.clamp(bottom, -FAR, FAR), math.clamp(top, -FAR, FAR)
	local from, to = left // size + OFF, right // size + OFF
	local low, high = bottom // size + OFF, top // size + OFF
	if not (to - from < MOST and high - low < MOST) then
		return true, 0
	end
	local teams, nexts, count, seen = self.team, self.next, self.count, self.seen
	local look, others = self.looks + 1, false
	self.looks = look
	for row = low, high do
		for at = row * ROW + from, row * ROW + to do
			local entry = first[at]
			while entry ~= nil and entry ~= 0 do
				if count[entry] > 0 then
					local id = teams[entry]
					seen[id] = look
					if id ~= team then
						others = true
					end
				end
				entry = nexts[entry]
			end
		end
	end
	return others, look
end

--#region the units

local units = Squares.new()
Squares.units = units
-- By a unit's id where it was noted, how large it was, and for which team's tree.
local xs: { [number]: number }, ys: { [number]: number } = {}, {}
local sizes: { [number]: number }, teamOf: { [number]: number } = {}, {}
-- Whose units these are: the number of a Teams, or 0 for nobody's. And for how many ticks they were kept.
local owner, last, ticks = 0, 0, 0

-- A number for a Teams of its own.
function Squares.owner(): number
	last += 1
	return last
end

local function mark(id: number, team: number, x: number, y: number, size: number)
	xs[id], ys[id], sizes[id], teamOf[id] = x, y, size, team
	-- One that is nowhere is in nobody's reach.
	if x == x and y == y then
		local far = size / 2 + MARGIN + 1
		local left, right = math.clamp(x - far, -FAR, FAR), math.clamp(x + far, -FAR, FAR)
		local bottom, top = math.clamp(y - far, -FAR, FAR), math.clamp(y + far, -FAR, FAR)
		add(units, units.fine, FINE, team, left, bottom, right, top, 1)
		add(units, units.broad, BROAD, team, left, bottom, right, top, 1)
	end
end

local function clear(of: number)
	units:clear()
	table.clear(xs)
	table.clear(ys)
	table.clear(sizes)
	table.clear(teamOf)
	owner, ticks = of, 0
end

-- The units of this Teams are noted next.
function Squares.begin(of: number)
	ticks += 1
	if owner ~= of or ticks >= KEPT then
		clear(of)
	end
end

-- Nobody's units are noted from now on.
function Squares.drop()
	if next(teamOf) ~= nil or owner ~= 0 then
		clear(0)
	end
end

-- A unit is in this team's tree from now on.
function Squares.note(unit: any, team: number)
	local id, x, y, size = unit.id, unit.x, unit.y, unit.hitSize
	if
		teamOf[id] ~= team
		or not (math.abs(x - xs[id]) <= MARGIN and math.abs(y - ys[id]) <= MARGIN and size <= sizes[id])
	then
		mark(id, team, x, y, size)
	end
end

-- An entity was moved, or grew. One that isn't in a team's tree isn't looked for either.
@native
function Squares.moved(entity: any)
	local id = entity.id
	local team = teamOf[id]
	if team ~= nil then
		local x, y, size = entity.x, entity.y, entity.hitSize
		if type(size) ~= "number" then
			-- a building, say, with the id of a unit of another world
			return
		end
		if not (math.abs(x - xs[id]) <= MARGIN and math.abs(y - ys[id]) <= MARGIN and size <= sizes[id]) then
			mark(id, team, x, y, size)
		end
	end
end

-- Whose units are noted: the number of a Teams, or 0.
function Squares.owned(): number
	return owner
end

-- Units came into a tree without being noted.
function Squares.forget()
	owner = 0
end

-- look, for the units of this Teams. A null team is nobody's: all are others.
function Squares.anyUnit(
	of: number?,
	team: any,
	left: number,
	bottom: number,
	right: number,
	top: number
): (boolean, number)
	if of == nil or of ~= owner then
		return true, 0
	end
	return units:look(if team == nil then -1 else team.id, left, bottom, right, top)
end

--#endregion

return Squares
