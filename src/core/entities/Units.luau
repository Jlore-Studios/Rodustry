--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Units.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by their arguments, and a client may look through a list (TeamData.look).

-- Utility class for unit and team interactions.
--
-- The translation:
--   - Java's overloads are one method each, told apart by their arguments. A null team is nil, so nearby(nil, x, y, w, h,
--     cons) is every present team, as there:
--       anyEntities(tile, ground?), (x, y, size) and (x, y, w, h, ground or check)
--       invalidateTarget(target, team, x, y, range?) and (target, targeter, range)
--       closestTarget(team, x, y, range, unitPred?, tilePred?) and (team, x, y, range, sourceTeam, unitPred, tilePred)
--       closest(team, x, y, predicate) and (team, x, y, range, predicate, sort?)
--       count(x, y, size, filter) and (x, y, w, h, filter)
--       nearby(team, x, y, w, h, cons), (team, x, y, radius, cons), (x, y, w, h, cons) and (rect, cons)
--       nearbyEnemies(team, x, y, w, h, cons), (team, x, y, radius, cons) and (team, rect, cons)
--   - Sortf and BuildingPriorityf are functions: cost(unit, x, y) and priority(build).
--   - The statics that a search writes its result to are shared by every search, as Java's are, so a predicate that
--     searches disturbs the search it is called from.
--   - The @Remote methods are what Java's Call runs on the server. Sending them is transport.
--   - findEnemyTile and its kin ask Vars.indexer, whose findEnemyTile takes (team, x, y, range, pred) and (team, x, y,
--     range, priority, pred, source?).
local Call = require("../gen/Call")
local Core = require("../arc/Core")
local EntityProcess = require("./EntityProcess")
local Effect = require("./Effect")
local Fx = require("../content/Fx")
local Marks = require("./Marks")
local Groups = require("../gen/Groups")
local Num = require("../java/Num")
local Rect = require("../arc/math/geom/Rect")
local Sized = require("./Sized")
local Squares = require("./Squares")
local Team = require("../game/Team")
local UnitSorts = require("./UnitSorts")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local Units = {}

type Cons = (any) -> ()
type Boolf = (any) -> boolean
export type Sortf = (unit: any, x: number, y: number) -> number
export type BuildingPriorityf = (build: any) -> number

local INT_MAX = 2147483647
local FLOAT_MAX = 3.4028234663852886e38

-- The components of what has none.
local NOTHING: { [string]: boolean } = table.freeze({}) :: any

local unitSquares = Squares.units
local hitrect = Rect.new()
local result: any = nil
local cdist, cpriority = 0, 0
-- Whether a search met one that was as good as the best so far: which of them is found goes by the order.
local even = false
local intResult = 0
local buildResult: any = nil

-- Vars needs the content, which needs this module's users, so it is required on first use.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local function indexer(): any
	return vars().indexer
end

--prevents allocations in anyEntities
local anyEntityGround = false
local aeX, aeY, aeW, aeH = 0, 0, 0, 0
local function anyEntityLambda(unit: any): boolean
	if (unit:isGrounded() and not unit.type.allowLegStep) == anyEntityGround then
		unit:hitboxTile(hitrect)
		return hitrect:overlaps(aeX, aeY, aeW, aeH)
	end
	return false
end

local UnitSyncContainer = {}
UnitSyncContainer.__index = UnitSyncContainer
Units.UnitSyncContainer = UnitSyncContainer

function UnitSyncContainer.new(unit: any?): any
	return setmetatable({ unit = unit }, UnitSyncContainer)
end

function Units.notifyUnitSpawn(unit: any)
	if vars().net:server() then
		Call.unitSpawn(UnitSyncContainer.new(unit))
	end
end

--syncs a unit spawn so that it appears immediately without waiting for a snapshot
function Units.unitSpawn(_container: any)
	--doesn't actually do anything, reading calls add()
end

local function destroyLater(unit: any)
	Core.app:post(function()
		Call.unitDestroy(unit.id)
	end)
end

function Units.unitCapDeath(unit: any?)
	if unit ~= nil then
		Marks.lost(unit)
		unit.dead = true
		Fx.unitCapKill:at(unit)
		destroyLater(unit)
	end
end

function Units.unitEnvDeath(unit: any?)
	if unit ~= nil then
		Marks.lost(unit)
		unit.dead = true
		Fx.unitEnvKill:at(unit)
		destroyLater(unit)
	end
end

local function removedUnit(uid: number): any?
	local unit = Groups.unit:getByID(uid)

	--if there's no unit don't add it later and get it stuck as a ghost
	local netClient = vars().netClient
	if netClient ~= nil then
		netClient:addRemovedEntity(uid)
	end
	return unit
end

function Units.unitDeath(uid: number)
	local unit = removedUnit(uid)
	if unit ~= nil then
		unit:killed()
	end
end

--destroys immediately
function Units.unitDestroy(uid: number)
	local unit = removedUnit(uid)
	if unit ~= nil then
		unit:destroy()
	end
end

function Units.unitDespawn(unit: any?)
	if unit == nil then
		return
	end
	Fx.unitDespawn:at(unit.x, unit.y, 0, unit)
	unit:remove()
end

-- Removes a unit after spawning the death effects.
function Units.unitSafeDeath(unit: any?)
	if unit == nil then
		return
	end
	unit.type.deathExplosionEffect:at(unit.x, unit.y, f32(unit.hitSize / 8))
	local shake = if unit.type.deathShake < 0 then f32(unit.hitSize / 3) else unit.type.deathShake
	Effect.shake(shake, shake, unit)
	unit.type.deathSound:at(unit, 1, unit.type.deathSoundVolume)
	unit:remove()
end

-- Whether a new instance of a unit of this team can be created.
function Units.canCreate(team: any, type_: any): boolean
	return not type_.useUnitCap or (team:data():countType(type_) < Units.getCap(team) and not type_:isBanned())
end

function Units.getCap(team: any): number
	local state = vars().state
	local rules = state.rules
	--wave team has no cap
	if
		(team == rules.waveTeam and not rules.pvp)
		or (state:isCampaign() and team == rules.waveTeam)
		or rules.disableUnitCap
		or team.ignoreUnitCap
	then
		return INT_MAX
	end
	return math.max(0, if rules.unitCapVariable then Num.int32(rules.unitCap + team:data().unitCap) else rules.unitCap)
end

-- The unit cap as a string, substituting the infinity symbol instead of MAX_VALUE.
function Units.getStringCap(team: any): string
	local cap = Units.getCap(team)
	return if cap >= INT_MAX - 1 then "∞" else string.format("%d", cap)
end

-- Whether this player can interact with a specific tile. If either of these are null, returns true.
function Units.canInteract(player: any?, tile: any?): boolean
	return player == nil or tile == nil or tile:interactable(player.team) or vars().state.rules.editor
end

function Units.isHittable(target: any?, air: boolean, ground: boolean): boolean
	if target == nil then
		return false
	elseif EntityProcess.is(target, "BuildingComp") then
		return ground
	end
	return EntityProcess.is(target, "UnitComp") and target:checkTarget(air, ground)
end

-- Validates a target, for something of a team at a position: whether the target is invalid. range is the maximum
-- distance from the target the targeter can be for it to be valid.
function Units.invalidateTarget(target: any?, a: any, b: number, c: number?, d: number?): boolean
	if c == nil then
		return Units.invalidateTarget(target, a.team, a.x, a.y, b)
	end
	local team, x, y, range = a, b, c, if d == nil then FLOAT_MAX else d
	if target == nil then
		return true
	end
	-- EntityProcess.is, with one look at the target's components
	local is: { [string]: boolean } = if type(target) == "table" and type(target.components) == "table"
		then target.components
		else NOTHING
	if range ~= FLOAT_MAX then
		local extra = if is.BuildingComp or is.HitboxComp then f32(Sized.hitSize(target) / 2) else 0
		if not target:within(x, y, f32(range + extra)) then
			return true
		end
	end
	return (is.TeamComp and target.team == team)
		or (is.HealthComp and not target:isValid())
		or (is.UnitComp and not target:targetable(team))
		or false
end

-- Returns whether there are any entities on this tile, or in this square or rectangle. With a check, only the units it
-- accepts count. Note that this checks the tile hitbox, not the standard hitbox.
function Units.anyEntities(a: any, b: any?, c: number?, d: number?, e: any?): boolean
	if type(a) == "table" then
		local size = a:block().size * vars().tilesize
		local ground = if b == nil then true else b
		return Units.anyEntities(f32(a:drawx() - size / 2), f32(a:drawy() - size / 2), size, size, ground)
	end
	local x, y, width = a, b :: number, c :: number
	if d == nil then
		local half = f32(width / 2)
		return Units.anyEntities(f32(x - half), f32(y - half), width, width, true)
	end
	local height = d
	if type(e) == "function" then
		return Units.nearbyCheck(x, y, width, height, function(unit: any): boolean
			if e(unit) then
				unit:hitboxTile(hitrect)

				return hitrect:overlaps(x, y, width, height)
			end
			return false
		end)
	end

	anyEntityGround = if e == nil then true else e
	aeX = x
	aeY = y
	aeW = width
	aeH = height

	return Units.nearbyCheck(x, y, width, height, anyEntityLambda)
end

-- Returns the nearest damaged tile.
function Units.findDamagedTile(team: any, x: number, y: number): any?
	return indexer():getDamaged(team):minFloatf(function(b: any): number
		return b:dst2(x, y)
	end)
end

-- Returns the nearest ally tile in a range.
function Units.findAllyTile(team: any, x: number, y: number, range: number, pred: Boolf): any?
	return indexer():findTile(team, x, y, range, pred)
end

-- Returns the nearest enemy tile in a range. For a keeper see BlockIndexer.findEnemyTile.
function Units.findEnemyTile(team: any, x: number, y: number, range: number, pred: Boolf, keeper: any?): any?
	if team == Team.derelict then
		return nil
	end

	if keeper ~= nil then
		return indexer():findEnemyTile(team, x, y, range, pred, nil, nil, keeper)
	end
	return indexer():findEnemyTile(team, x, y, range, pred)
end

-- Returns the closest building of the provided team that matches the predicate.
function Units.closestBuilding(team: any, wx: number, wy: number, range: number, pred: Boolf): any?
	buildResult = nil
	cdist = 0

	local buildings = team:data().buildingTree
	if buildings == nil then
		return nil
	end
	local size = f32(range * 2)
	buildings:intersect(f32(wx - range), f32(wy - range), size, size, function(b: any)
		if pred(b) then
			local dst = f32(b:dst(wx, wy) - f32(b:hitSize() / 2))
			if dst <= range and (buildResult == nil or dst <= cdist) then
				cdist = dst
				buildResult = b
			end
		end
	end)

	local found = buildResult
	buildResult = nil

	return found
end

-- Iterates through all buildings in a range.
function Units.nearbyBuildings(x: number, y: number, range: number, cons: Cons)
	indexer():allBuildings(x, y, range, cons)
end

local function isValid(unit: any): boolean
	return unit:isValid()
end

local function always(_: any): boolean
	return true
end

-- Returns the closest target enemy. First, units are checked, then tile entities.
function Units.closestTarget(team: any, x: number, y: number, range: number, a: any, b: any, c: Boolf?): any?
	local sourceTeam: any, unitPred: Boolf, tilePred: Boolf = nil, a or isValid, b or always
	if c ~= nil then
		sourceTeam, unitPred, tilePred = a, b, c
	end
	if team == Team.derelict then
		return nil
	end

	local unit = Units.closestEnemy(team, x, y, range, unitPred)
	if unit ~= nil then
		return unit
	end
	return indexer():findEnemyTile(team, x, y, range, UnitSorts.buildingDefault, tilePred, sourceTeam)
end

-- Returns the closest target enemy. First, units are checked, then buildings.
function Units.bestTarget(
	team: any,
	x: number,
	y: number,
	range: number,
	unitPred: Boolf,
	tilePred: Boolf,
	sort: Sortf,
	keeper: any?
): any?
	if team == Team.derelict then
		return nil
	end

	local unit = Units.bestEnemy(team, x, y, range, unitPred, sort)
	if unit ~= nil then
		return unit
	end
	return Units.findEnemyTile(team, x, y, range, tilePred, keeper)
end

-- nearbyEnemies, but in any order, and one may come twice: where teams' trees wait to be filled (Teams.MANY), few looks need one.
-- Returns whether it was the right order.
local function eachEnemy(team: any, x: number, y: number, size: number, cons: Cons): boolean
	local teams = vars().state.teams
	local right, top = f32(x + size), f32(y + size)
	local others, look = Squares.anyUnit(teams.number, team, x, y, right, top)
	if look == 0 then
		Units.nearbyEnemies(team, x, y, size, size, cons)
		return true
	elseif others then
		local seen = unitSquares.seen
		for _, other in teams.present.items do
			if other.team ~= team and (seen[other.team.id] or 0) >= look and other.units.size > 0 then
				if not other:listed(x, y, right, top, cons) then
					other:tree():intersect(x, y, size, size, cons)
				end
			end
		end
	end
	return false
end

-- Returns the closest enemy of this team. Filter by predicate.
function Units.closestEnemy(team: any, x: number, y: number, range: number, predicate: Boolf): any?
	if team == Team.derelict then
		return nil
	end

	result = nil
	cdist = 0
	cpriority = -99999

	local size, range2 = f32(range * 2), f32(range * range)
	local function consider(e: any)
		-- Upstream asks this last. None of the questions changes anything, and most units aren't nearer than one that was found.
		local dx, dy = f32(e.x - x), f32(e.y - y)
		local dst2 = f32(f32(f32(dx * dx) + f32(dy * dy)) - f32(e.hitSize * e.hitSize))
		local priority = e.type.targetPriority
		if
			dst2 < range2
			and (result == nil or dst2 < cdist or priority > cpriority)
			and priority >= cpriority
			and not (e.dead or not predicate(e) or e.team == Team.derelict or not e:targetable(team) or e:inFogTo(team))
		then
			result = e
			cdist = dst2
			cpriority = priority
		elseif dst2 == cdist and priority == cpriority and e ~= result then
			even = true
		end
	end
	even = false
	if not eachEnemy(team, f32(x - range), f32(y - range), size, consider) and even then
		result, cdist, cpriority = nil, 0, -99999
		Units.nearbyEnemies(team, f32(x - range), f32(y - range), size, size, consider)
	end

	return result
end

-- Returns the closest enemy of this team using a custom comparison function. Filter by predicate.
function Units.bestEnemy(team: any, x: number, y: number, range: number, predicate: Boolf, sort: Sortf): any?
	if team == Team.derelict then
		return nil
	end

	result = nil
	cdist = 0
	cpriority = -99999

	local size, plain = f32(range * 2), sort == UnitSorts.closest
	local function consider(e: any)
		-- Upstream asks this with the rest of it. How far a unit is comes first, as in closestEnemy.
		local dx, dy = f32(x - e.x), f32(y - e.y)
		local dst2 = f32(f32(dx * dx) + f32(dy * dy))
		local reach = f32(range + f32(e.hitSize / 2))
		if not (dst2 < f32(reach * reach)) then
			return
		elseif plain and result ~= nil then
			local rank = e.type.targetPriority
			if rank < cpriority or (rank == cpriority and dst2 >= cdist) then
				even = even or (dst2 == cdist and rank == cpriority and e ~= result)
				return
			end
		end
		if e.dead or not predicate(e) or e.team == Team.derelict or not e:targetable(team) or e:inFogTo(team) then
			return
		end

		local cost = sort(e, x, y)
		local priority = e.type.targetPriority
		if (result == nil or cost < cdist or priority > cpriority) and priority >= cpriority then
			result = e
			cdist = cost
			cpriority = priority
		elseif not (cost > cdist) and priority == cpriority and e ~= result then
			-- as good, or neither better nor worse, if it is no number
			even = true
		end
	end
	even = false
	if not eachEnemy(team, f32(x - range), f32(y - range), size, consider) and even then
		result, cdist, cpriority = nil, 0, -99999
		Units.nearbyEnemies(team, f32(x - range), f32(y - range), size, size, consider)
	end

	return result
end

-- What closest's searches keep: the unit with the lowest cost, the first of equals.
local function keepClosest(e: any, cost: number)
	if result == nil or cost < cdist then
		result = e
		cdist = cost
	end
end

-- Returns the closest ally of this team, in a range if there is one, by distance or by sort. Filter by predicate.
function Units.closest(team: any, x: number, y: number, a: any, b: Boolf?, sort: Sortf?): any?
	result = nil
	cdist = 0

	if b == nil then
		local predicate: Boolf = a
		for _, e in Groups.unit do
			if not predicate(e) or e.team ~= team then
				continue
			end

			keepClosest(e, e:dst2(x, y))
		end
		return result
	end

	local predicate = b
	Units.nearby(team, x, y, a, function(e: any)
		if not e:isValid() or not predicate(e) then
			return
		end

		keepClosest(e, if sort == nil then e:dst2(x, y) else sort(e, x, y))
	end)

	return result
end

-- Returns the closest ally of this team. Filter by predicate. Unlike the closest() function, this only guarantees that
-- unit hitboxes overlap the range.
function Units.closestOverlap(team: any, x: number, y: number, range: number, predicate: Boolf): any?
	result = nil
	cdist = 0

	local size = f32(range * 2)
	Units.nearby(team, f32(x - range), f32(y - range), size, size, function(e: any)
		if not e:isValid() or not predicate(e) then
			return
		end

		keepClosest(e, e:dst2(x, y))
	end)

	return result
end

-- How many units the filter accepts in this square (centered) or this rectangle.
function Units.count(x: number, y: number, width: number, a: any, b: Boolf?): number
	if b == nil then
		local half = f32(width / 2)
		return Units.count(f32(x - half), f32(y - half), width, width, a)
	end
	local filter = b
	intResult = 0
	Groups.unit:intersect(x, y, width, a, function(v: any)
		if filter(v) then
			intResult += 1
		end
	end)
	return intResult
end

-- Whether any units exist in this rectangle.
function Units.any(x: number, y: number, width: number, height: number, filter: Boolf): boolean
	return Groups.unit:intersectBoolf(x, y, width, height, filter)
end

-- Iterates over all units in a rectangle, or in a circle around a position: a team's, or every present team's for nil.
-- Without a team, over all units in a rectangle.
function Units.nearby(a: any, b: any, c: number?, d: any, e: any, f: Cons?)
	if type(b) == "function" then
		local rect: Rect.Rect = a
		Units.nearby(rect.x, rect.y, rect.width, rect.height, b)
	elseif type(a) == "number" then
		Groups.unit:intersect(a, b, c :: number, d, e)
	elseif f == nil then
		local x, y, radius, cons = b, c :: number, d :: number, e :: Cons
		local size = f32(radius * 2)
		Units.nearby(a, f32(x - radius), f32(y - radius), size, size, function(unit: any)
			if unit:within(x, y, f32(radius + f32(unit.hitSize / 2))) then
				cons(unit)
			end
		end)
	elseif a ~= nil then
		a:data():tree():intersect(b, c, d, e, f)
	else
		for _, other in vars().state.teams.present do
			other:tree():intersect(b, c, d, e, f)
		end
	end
end

-- Iterates over all units in a rectangle. Returns whether a unit was found.
function Units.nearbyCheck(x: number, y: number, width: number, height: number, cons: Boolf): boolean
	return Groups.unit:intersectBoolf(x, y, width, height, cons)
end

-- Iterates over all units that are enemies of this team, in a rectangle or a circle.
function Units.nearbyEnemies(team: any, a: any, b: any, c: number?, d: any?, e: Cons?)
	if type(b) == "function" then
		local rect: Rect.Rect = a
		Units.nearbyEnemies(team, rect.x, rect.y, rect.width, rect.height, b)
		return
	elseif e == nil then
		local x, y, radius, cons = a, b, c :: number, d :: Cons
		local size = f32(radius * 2)
		Units.nearbyEnemies(team, f32(x - radius), f32(y - radius), size, size, function(u: any)
			if u:within(x, y, f32(radius + f32(u.hitSize / 2))) then
				cons(u)
			end
		end)
		return
	end

	local teams = vars().state.teams
	local others, look = Squares.anyUnit(teams.number, team, a, b, a + (c :: number), b + d)
	if not others then
		return
	end
	local data, seen = teams.present, unitSquares.seen
	local i = 0
	while i < data.size do
		local other = data.items[i + 1]
		-- only the trees of those that may have a unit there
		if other.team ~= team and (seen[other.team.id] or 0) >= look then
			-- nearby(other.team, a, b, c, d, e)
			if not other:look(a, b, c, d, e) then
				local tree = other.unitTree or other:tree()
				if tree.totalObjects > 0 then
					tree:intersect(a, b, c, d, e)
				end
			end
		end
		i += 1
	end
end

-- Whether there is an enemy in this rectangle.
function Units.nearEnemy(team: any, x: number, y: number, width: number, height: number): boolean
	local data = vars().state.teams.present
	for i = 1, data.size do
		local other = data.items[i]
		if other.team ~= team and other.team ~= Team.derelict then
			if other:tree():any(x, y, width, height) then
				return true
			end
			if other.turretTree ~= nil and other.turretTree:any(x, y, width, height) then
				return true
			end
		end
	end
	return false
end

return Units
