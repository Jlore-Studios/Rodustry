--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Who is about in which part of the world, for the buildings that look for a target, and rest while there is none
-- (Idle.luau). The world is cut into squares. A building may rest if nobody that it could aim at is in any square that its range
-- reaches (`quiet`), and wakes when somebody comes into one of them.
--
-- Units and bullets are looked up once a tick, before the buildings are updated (`look`). That is enough: what a turret
-- finds its target by, the teams' trees of units and the group of bullets, was filled before that. Buildings tell of
-- themselves when they come and go (`built`), and so do fires (`lit`). How many burn in a square is the world's to keep
-- (Tiles.burns), since a save brings them before anybody waits.
local Zones = {}

-- How wide a square is, in world units.
local SIZE = 256
-- What a unit may be moved while the buildings are updated, and still be where it was looked for.
local MOVED = 16
-- A square's number is its row times this and its column. The world's lower left is at OFF, for what is outside of it.
local ROW, OFF = 4096, 1024

Zones.UNIT, Zones.BULLET, Zones.BUILDING, Zones.FIRE = 1, 2, 3, 4
local DERELICT = 0
-- Whose fires are.
local NOBODY = -1

type Squares = { [number]: number }
-- By kind, then by team, then by square. Of buildings how many stand there, of the rest the last look that found one.
local about: { { [number]: Squares } } = {}
-- By kind and square: who waits for one to come.
local waiting: { { [number]: { any } } } = {}
-- By kind and building: the range it waits with, once it does.
local waits: { { [any]: number } } = {}
-- Whether anybody ever asked for this kind, else it isn't looked for, and whether it was looked for since.
local wanted: { boolean }, known: { boolean } = {}, {}
local looks = 0

function Zones.reset()
	for kind = Zones.UNIT, Zones.FIRE do
		waiting[kind], waits[kind], wanted[kind], known[kind] = {}, {}, false, kind >= Zones.BUILDING
		if kind ~= Zones.BUILDING then
			about[kind] = {}
		end
	end
end
about[Zones.BUILDING] = {}
Zones.reset()

-- What a building is woken with. Idle sets it.
Zones.wake = function(_build: any) end

-- Wakes those that wait at a square for one that isn't of their team, and forgets who is gone.
local function come(kind: number, team: number, at: number)
	local list = waiting[kind][at]
	if list == nil then
		return
	end
	local wake = Zones.wake
	for i = #list, 1, -1 do
		local build = list[i]
		if waits[kind][build] == nil then
			list[i] = list[#list]
			list[#list] = nil
		elseif build.team.id ~= team then
			wake(build)
		end
	end
end

local function squaresOf(kind: number, team: number): Squares
	local teams = about[kind]
	local squares = teams[team]
	if squares == nil then
		squares = {}
		teams[team] = squares
	end
	return squares
end

-- Somebody of `kind` is at x, y and reaches `far` from there.
local function see(kind: number, squares: Squares, team: number, x: number, y: number, far: number)
	for row = (y - far) // SIZE + OFF, (y + far) // SIZE + OFF do
		for column = (x - far) // SIZE + OFF, (x + far) // SIZE + OFF do
			local at = row * ROW + column
			local last = squares[at]
			if last ~= looks then
				squares[at] = looks
				if last ~= looks - 1 then
					come(kind, team, at)
				end
			end
		end
	end
end

local function lookFor(kind: number, group: any)
	known[kind] = true
	local teams = about[kind]
	for _, entity in group.array.items do
		local team = entity.team.id
		see(kind, teams[team] or squaresOf(kind, team), team, entity.x, entity.y, entity.hitSize)
	end
end

-- Whether somebody waits for bullets, which go far in a few ticks.
function Zones.wantsBullets(): boolean
	return wanted[Zones.BULLET]
end

-- Before the buildings are updated: where everybody is now.
function Zones.look(groups: any)
	looks += 1
	if wanted[Zones.UNIT] then
		lookFor(Zones.UNIT, groups.unit)
	end
	if wanted[Zones.BULLET] then
		lookFor(Zones.BULLET, groups.bullet)
	end
end

-- A fire starts at x, y, or ends there (count is -1). `burns` has how many burn in each square.
function Zones.lit(burns: Squares, x: number, y: number, count: number)
	local at = (y // SIZE + OFF) * ROW + x // SIZE + OFF
	local burnt = burns[at] or 0
	burns[at] = burnt + count
	if burnt == 0 then
		come(Zones.FIRE, NOBODY, at)
	end
end

-- A building joins its team's tree (count is 1), or leaves it (-1).
function Zones.built(build: any, team: number, count: number)
	local squares = squaresOf(Zones.BUILDING, team)
	local x, y, far = build.x, build.y, build.block.size * 4
	for row = (y - far) // SIZE + OFF, (y + far) // SIZE + OFF do
		for column = (x - far) // SIZE + OFF, (x + far) // SIZE + OFF do
			local at = row * ROW + column
			local stood = squares[at] or 0
			squares[at] = stood + count
			if stood == 0 then
				come(Zones.BUILDING, team, at)
			end
		end
	end
	if count < 0 then
		for kind, waited in waits do
			local range = waited[build]
			if range ~= nil then
				waited[build] = nil
				-- Perhaps nobody ever comes to where it waited.
				far = range + MOVED
				for row = (y - far) // SIZE + OFF, (y + far) // SIZE + OFF do
					for column = (x - far) // SIZE + OFF, (x + far) // SIZE + OFF do
						local list = waiting[kind][row * ROW + column]
						local at = if list ~= nil then table.find(list, build) else nil
						if at ~= nil then
							list[at] = list[#list]
							list[#list] = nil
						end
					end
				end
			end
		end
	end
end

-- No building stands anywhere.
function Zones.cleared()
	about[Zones.BUILDING] = {}
	Zones.reset()
end

-- From now on one of this kind that comes within `range` wakes a building.
local function await(build: any, kind: number, range: number)
	local waited = waits[kind]
	if (waited[build] or -1) >= range then
		return
	end
	waited[build] = range
	local lists = waiting[kind]
	local x, y, far = build.x, build.y, range + MOVED
	for row = (y - far) // SIZE + OFF, (y + far) // SIZE + OFF do
		for column = (x - far) // SIZE + OFF, (x + far) // SIZE + OFF do
			local at = row * ROW + column
			local list = lists[at]
			if list == nil then
				lists[at] = { build }
			elseif table.find(list, build) == nil then
				table.insert(list, build)
			end
		end
	end
end

-- Whether none of this kind that isn't of the building's own team is in the squares that `range` reaches. From then on one
-- that comes wakes it. `derelict` is whether buildings that are nobody's count.
function Zones.quiet(build: any, kind: number, range: number, derelict: boolean?): boolean
	if not known[kind] then
		-- They are looked for from the next tick on.
		wanted[kind] = true
		return false
	end
	local own = build.team.id
	local x, y, far = build.x, build.y, range + MOVED
	local top, right = (y + far) // SIZE + OFF, (x + far) // SIZE + OFF
	local left = (x - far) // SIZE + OFF
	for team, squares in about[kind] do
		if team == own or (kind == Zones.BUILDING and team == DERELICT and not derelict) then
			continue
		end
		for row = (y - far) // SIZE + OFF, top do
			for at = row * ROW + left, row * ROW + right do
				local last = squares[at]
				if last ~= nil and (if kind == Zones.BUILDING then last > 0 else last >= looks) then
					return false
				end
			end
		end
	end

	await(build, kind, range)
	return true
end

-- Whether a fire may burn in the reach of a building: whether one does in any square that its range reaches.
function Zones.burning(build: any, burns: Squares, range: number): boolean
	local x, y, far = build.x, build.y, range + MOVED
	for row = (y - far) // SIZE + OFF, (y + far) // SIZE + OFF do
		for column = (x - far) // SIZE + OFF, (x + far) // SIZE + OFF do
			if (burns[row * ROW + column] or 0) > 0 then
				return true
			end
		end
	end
	return false
end

-- Whether none does. From then on one that starts there wakes it.
function Zones.unlit(build: any, burns: Squares, range: number): boolean
	if Zones.burning(build, burns, range) then
		return false
	end
	await(build, Zones.FIRE, range)
	return true
end

return Zones
