--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Where the units that turrets aim at have been, tick by tick, written down once for all the turrets that look at the same one. A turret
-- that has its target and waits for its next shot does nothing but turn after it. So it rests (AimRest.luau, Idle.luau), and what
-- it would have done is worked out from here when it wakes or somebody asks.
--
-- A unit is looked up once a tick, just before the buildings are updated: that is where a turret sees it in that tick, since nothing but a
-- processor and a shield (BaseShield) moves a unit while buildings are updated, and they tell (`lost`). A turret has to know at once when its target dies, leaves or
-- changes its team, too, which a shot of the turret before it may bring about. Whoever does that to a unit calls `lost`. What nobody
-- told of is noticed before the next pass (`look`).
--
-- A building that is a target stays where it is, so nothing is written down of one (`still`): only who follows it, to wake them when it
-- dies, goes or changes its team.
local Sized = require("./Sized")

local Marks = {}

-- Of so many passes a unit's places are kept, more than any turret rests for with a target.
local KEPT = 64
Marks.KEPT = KEPT
-- Ticks shorter than this would make more passes of a rest than are kept.
Marks.SHORTEST = 0.5

-- What most units that walk stay under in most ticks.
local SMOOTH = 1
Marks.SMOOTH = SMOOTH

-- What a unit has in its field `mark` while turrets follow it.
export type Mark = {
	-- of a building its hitSize, which goes by what is on its tile: when it goes something else is there already. Of the rest only `team` and `by`
	-- are used then
	still: number?,
	-- by pass % KEPT + 1
	xs: { number },
	ys: { number },
	deltaXs: { number },
	deltaYs: { number },
	-- how far it has come up to each pass, and how much its speed has changed, in world units a tick
	ways: { number },
	sways: { number },
	-- its speed
	speeds: { number },
	-- the last pass in which it came farther than SMOOTH, or in which its speed changed by more than SMOOTH / 50
	rough: number,
	-- the last one
	speedX: number,
	speedY: number,
	team: any,
	-- the turrets, each of which has the unit in its field `follows`
	by: { any },
}

-- What a building is woken with. Idle sets it.
Marks.wake = function(_build: any) end

-- Has a turret follow a unit, or a building, and no other. True if it did so before: then the unit's places are known from the last pass on.
function Marks.follow(units: { any }, build: any, unit: any): boolean
	if build.follows == unit then
		return true
	end
	Marks.leave(build)
	local mark: Mark? = unit.mark
	if not mark then
		mark = {
			still = if unit.components.BuildingComp then Sized.hitSize(unit) else nil,
			xs = {},
			ys = {},
			deltaXs = {},
			deltaYs = {},
			ways = {},
			sways = {},
			speeds = {},
			rough = 0,
			speedX = 0,
			speedY = 0,
			team = unit.team,
			by = {},
		}
		unit.mark = mark
		table.insert(units, unit)
	end
	table.insert((mark :: Mark).by, build)
	build.follows = unit
	return false
end

-- Has it follow nobody. It is awake, or about to be.
function Marks.leave(build: any)
	local unit = build.follows
	if not unit then
		return
	end
	build.follows = false
	local by = (unit.mark :: Mark).by
	local at = table.find(by, build)
	if at ~= nil then
		by[at] = by[#by]
		by[#by] = nil
	end
end

-- The unit is about to be no target any more, or to be elsewhere, or has just become so: wakes all that follow it.
function Marks.lost(unit: any)
	local mark: Mark? = unit.mark
	if not mark then
		return
	end
	local by = mark.by
	for i = #by, 1, -1 do
		local build = by[i]
		by[i] = nil
		Marks.wake(build)
		build.follows = false
	end
end

-- Before a pass over the buildings, which `units` is of: those that are gone, or that nobody follows, leave the list.
function Marks.look(units: { any }, delta: number)
	for i = #units, 1, -1 do
		local unit = units[i]
		local mark: Mark = unit.mark
		local there = if mark.still then unit.tile.build == unit else unit.added
		if delta < Marks.SHORTEST or unit.dead or not there or unit.team ~= mark.team then
			Marks.lost(unit)
		end
		if #mark.by == 0 then
			unit.mark = false
			units[i] = units[#units]
			units[#units] = nil
		end
	end
end

-- As that pass begins: where they are in it.
function Marks.note(units: { any }, pass: number, delta: number)
	local slot, last = pass % KEPT + 1, (pass - 1) % KEPT + 1
	for _, unit in units do
		local mark: Mark = unit.mark
		if mark.still then
			continue
		end
		local x, y, speedX, speedY = unit.x, unit.y, unit.deltaX / delta, unit.deltaY / delta
		local dx, dy = x - (mark.xs[last] or x), y - (mark.ys[last] or y)
		local step = math.sqrt(dx * dx + dy * dy)
		dx, dy = speedX - mark.speedX, speedY - mark.speedY
		local jolt = math.sqrt(dx * dx + dy * dy)
		mark.ways[slot], mark.sways[slot] = (mark.ways[last] or 0) + step, (mark.sways[last] or 0) + jolt
		if step > SMOOTH or jolt > SMOOTH / 50 then
			mark.rough = pass
		end
		mark.speeds[slot] = math.sqrt(speedX * speedX + speedY * speedY)
		mark.speedX, mark.speedY = speedX, speedY
		mark.xs[slot], mark.ys[slot] = x, y
		mark.deltaXs[slot], mark.deltaYs[slot] = unit.deltaX, unit.deltaY
	end
end

return Marks
