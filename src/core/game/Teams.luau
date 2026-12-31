--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/game/Teams.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: what needs the world is required on first use, a client may look through the units without a tree (look), and a base may fall over some updates (FALLS).

-- Class for various team-based utilities: each team's cores, units, buildings and enemies.
--
-- The translation:
--   - TeamData's Team[] coreEnemies is a Luau array. Its int[] typeCounts is one too, from 1: a type's slot is its
--     id + 1, and length checks use # as Java's do its length. Its Seq<Unit>[] unitsByType is one the same way, with false
--     where Java's has null, so that # is its length.
--   - TeamData's Seq fields keep Java's order: Seq.new(false) is unordered, as upstream's are.
--   - getBuildings fills the miss itself: the port's map get takes a value, not the supplier Java's does.
--   - BlockPlan is Teams.BlockPlan: its shorts are Num.int16, as Java's (short) casts are.
--   - What the methods below need of the world (UnitPayload, Call, the groups) is required on first use: it reads Vars.
--   - A lambda Java compares by identity isn't one here: build::kill is a closure over the building.
--   - buildAi and rtsAi are nil until Logic makes them, as Java's are.
--   - updateTeamStats goes over all 256 teams twice a tick, and nearly all have nothing, so it leaves out those whose data nobody ever
--     asked for, where upstream makes it, and of the others clears only what isn't clear. (bench/)
--   - In a server's game a client counts when a unit came, went or changed its team, and else every COUNT ticks; and it fills a team's tree of units once
--     somebody asks for it, which mostly nobody does (TeamData.treeWaits).
--   - With many teams (MANY) a server fills a team's tree when somebody asks for it too, with the units in the order and at the places in which Java puts them there
--     (TeamData.xs). Squares.luau knows which teams have units where, so few trees are asked.
--   - With FALLS a base that falls turns derelict over some updates (Teams.fall). What isn't yet is so in a save (asFallen).
--   - destroyPayload tells the clients that the unit died, as UnitComp.kill does. In Java they keep it until the next world.
local ContentType = require("../ctype/ContentType")
local EntityProcess = require("../entities/EntityProcess")
local Geometry = require("../arc/math/geom/Geometry")
local IntIntMap = require("../arc/struct/IntIntMap")
local IntSeq = require("../arc/struct/IntSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local Plans = require("./Plans")
local QuadTree = require("../arc/math/geom/QuadTree")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Squares = require("../entities/Squares")
local Team = require("./Team")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")

-- Lazy: GameState requires Teams, and Vars requires GameState, so a
-- top-level Vars require would cycle (GameState -> Teams -> Vars -> GameState)
-- and hang module loading. Every use below goes through this accessor.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

local callModule: any = nil
local function call(): any
	if callModule == nil then
		callModule = (require :: any)("../gen/Call")
	end
	return callModule
end

local groupsModule: any = nil
local function groups(): any
	if groupsModule == nil then
		groupsModule = (require :: any)("../gen/Groups")
	end
	return groupsModule
end

local unitPayloadModule: any = nil
local function unitPayload(): any
	if unitPayloadModule == nil then
		unitPayloadModule = (require :: any)("../world/blocks/payloads/UnitPayload")
	end
	return unitPayloadModule
end

-- Vars.tilesize
local tilesize = 8
-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local derelictBuffer = IntSeq.new()
-- With FALLS, those that scheduleDerelict was told of instead.
local fallen: { any } = {}
local clusterChunkSize = 70

local Teams = {}
Teams.__index = Teams

export type Teams = any
export type TeamData = any

-- x instanceof CoreBuild.
local function isCore(x: any): boolean
	local CoreBuild = (require :: any)("../world/blocks/storage/CoreBlock").CoreBuild
	return (require :: any)("../entities/Building").instanceOf(x, CoreBuild)
end

-- Forward: Teams.get makes these.
local TeamData: any

function Teams.new(): Teams
	local self: any = setmetatable({
		-- Maps team IDs to team data.
		map = {},
		-- Active teams.
		active = Seq.new(),
		-- Teams with block or unit presence.
		present = Seq.new(),
		-- Current boss units.
		bosses = Seq.new(),
		-- Whose units Squares has.
		number = Squares.owner(),
		-- With FALLS: buildings that are still to turn derelict, in order, how many of them have, and of whom each that hasn't is.
		falls = {},
		fell = 0,
		falling = {},
		-- And which of them are to be destroyed as soon as they are derelict.
		dying = {},
	}, Teams)
	self.active:add(self:get(Team.crux))
	return self
end

function Teams.closestEnemyCore(_self: Teams, x: number, y: number, team: any): any?
	local closest: any = nil
	local closestDst = Num.f32(3.4028235e38) -- Float.MAX_VALUE

	for _, enemy in team:data().coreEnemies do
		local cores = enemy:cores()
		for i = 1, cores.size do
			local core = cores.items[i]
			local dx, dy
			if core.hasPlace then
				dx, dy = f32(core.x - x), f32(core.y - y)
			else
				dx, dy = f32(core:getX() - x), f32(core:getY() - y)
			end
			local dst = f32(f32(dx * dx) + f32(dy * dy))
			if closestDst > dst then
				closest = core
				closestDst = dst
			end
		end
	end
	return closest
end

function Teams.closestCore(self: Teams, x: number, y: number, team: any): any?
	return Geometry.findClosest(x, y, self:get(team).cores)
end

local rulesModule: any = nil

function Teams.anyEnemyCoresWithinBuildRadius(self: Teams, team: any, x: number, y: number): boolean
	if rulesModule == nil then
		rulesModule = (require :: any)("./Rules")
	end
	local Rules = rulesModule
	local rules = vars().state.rules
	for _, data in self.active do
		if team ~= data.team and data.team:rules().protectCores then
			for _, tile in data.cores do
				if tile:within(x, y, Rules.buildRadius(rules, tile.team) + vars().tilesize) then
					return true
				end
			end
		end
	end
	return false
end

function Teams.anyEnemyCoresWithin(self: Teams, team: any, x: number, y: number, radius: number): boolean
	for _, data in self.active do
		if team ~= data.team and data.team:rules().protectCores then
			for _, tile in data.cores do
				if tile:within(x, y, radius) then
					return true
				end
			end
		end
	end
	return false
end

function Teams.eachEnemyCore(self: Teams, team: any, ret: (any) -> ())
	for _, data in self.active do
		if team ~= data.team then
			for _, tile in data.cores do
				ret(tile)
			end
		end
	end
end

-- Returns team data by type.
function Teams.get(self: Teams, team: any): any
	local data = self.map[team.id + 1]
	if data ~= nil then
		return data
	end
	data = TeamData.new(team)
	self.map[team.id + 1] = data
	return data
end

function Teams.getOrNull(self: Teams, team: any): any?
	return self.map[team.id + 1]
end

function Teams.playerCores(self: Teams): any
	return self:get(vars().state.rules.defaultTeam).cores
end

-- Do not modify!
function Teams.cores(self: Teams, team: any): any
	return self:get(team).cores
end

-- Returns whether a team is active, e.g. whether it has any cores remaining.
function Teams.isActive(self: Teams, team: any): boolean
	-- the enemy wave team is always active
	return self:get(team):active()
end

function Teams.canInteract(_self: Teams, team: any, other: any): boolean
	return team == other or other == Team.derelict
end

-- Do not modify.
function Teams.getActive(self: Teams): any
	self.active:removeAll(function(t: any)
		return not t:active()
	end)
	return self.active
end

function Teams.updateActive(self: Teams, team: any)
	local data = self:get(team)
	-- register in active list if needed
	if data:active() and not self.active:contains(data) then
		self.active:add(data)
		self:updateEnemies()
	end
end

function Teams.registerCore(self: Teams, core: any)
	local data = self:get(core.team)
	-- add core if not present
	if not data.cores:contains(core) then
		data.cores:add(core)
	end

	-- register in active list if needed
	if data:active() and not self.active:contains(data) then
		self.active:add(data)
		self:updateEnemies()
	end
end

function Teams.unregisterCore(self: Teams, entity: any)
	local data = self:get(entity.team)
	data.cores:remove(entity)
	-- unregister in active list
	if not data:active() then
		self.active:remove(data)
		self:updateEnemies()
	end
end

function Teams.count(self: Teams, unit: any)
	unit.team:data():updateCount(unit.type, 1)
	self:countPayloads(unit)
end

-- The units that a unit carries, each counted. A part of upstream's count.
function Teams.countPayloads(self: Teams, unit: any)
	if EntityProcess.is(unit, "PayloadComp") then
		for _, payload in unit.payloads do
			if unitPayload().instanceOf(payload) then
				self:count(payload.unit)
			end
		end
	end
end

-- TeamData.active, with the rules at hand.
local function isActive(data: any, rules: any): boolean
	return (data.team == rules.waveTeam and rules.waves)
		or data.cores.size > 0
		or data.buildings.size > 0
		or (data.team == Team.neoplastic and data.units.size > 0)
end

-- The data of the teams that have any, by their id, as updateTeamStats goes over them.
local datas: { any } = {}

local function byId(a: any, b: any): boolean
	return a.team.id < b.team.id
end

-- How often, in ticks, a client counts though the same units are in the same teams: until then a new boss, a payload, or the first building of
-- a team isn't in the statistics.
Teams.COUNT = 10
-- With so many teams a server notes where the units are (Squares), and fills a team's tree once somebody asks for it. With fewer that costs
-- more than it saves (docs/lanes/targets.md).
Teams.MANY = 5
-- A list of more units than this isn't gone through one by one (TeamData.listed).
Teams.LISTED = 64
-- How many looks for a team's units a client in a server's game answers from their list after each updateTeamStats before it fills their tree
-- (TeamData.look): the tree of 400 costs as much as some ten looks. A client may set it, also while the game runs.
Teams.LOOKS = 0
-- How many buildings of a base that falls turn derelict in one update, or 0 for all of them in the one that it falls in, as upstream has it: a base of
-- 6,000 takes a server half a second. A host may set it before a world begins. It changes in which update a building falls, and so the game's state.
Teams.FALLS = 0

-- Which of a base's buildings fall first: what shoots, then what has no power, then the rest, so that few of its updates walk its power network.
local function turn(build: any): number
	return if build.block.attacks then 1 elseif build.power == nil then 2 else 3
end

-- With FALLS: these fall in the next updates, in that order, and else in the one that they are in.
function Teams.queueFall(self: Teams, builds: { any })
	local turns: { { any } } = { {}, {}, {} }
	for _, build in builds do
		table.insert(turns[turn(build)], build)
	end
	local falls = self.falls
	for _, list in turns do
		table.move(list, 1, #list, #falls + 1, falls)
	end
end

-- Once an update of the server's: the next FALLS of them.
function Teams.fall(self: Teams)
	local falls, falling = self.falls, self.falling
	if #falls == 0 then
		return
	end
	local positions: { number } = {}
	local doomed: { any } = {}
	local dying = self.dying
	local at, most = self.fell, if Teams.FALLS > 0 then Teams.FALLS else math.huge
	while at < #falls and #positions < most do
		at += 1
		local build = falls[at]
		-- It may be gone by now, or have been given to somebody.
		if build.team == falling[build] and build.tile.build == build then
			table.insert(positions, build:pos())
			if dying[build] then
				table.insert(doomed, build)
			end
		end
		falling[build], dying[build] = nil, nil
	end
	self.fell = at
	if at >= #falls then
		self.falls, self.fell = {}, 0
	end
	if #positions > 0 then
		call().setTeams(positions, Team.derelict)
	end
	for _, build in doomed do
		build:kill()
	end
end

-- Runs `write`, which writes a save, with those that are still to fall as derelict as the save's reader will find them: nobody is there to go on with it.
function Teams.asFallen(self: Teams, write: () -> ())
	if next(self.falling) == nil then
		write()
		return
	end
	local teams: { [any]: any } = table.clone(self.falling)
	for build, team in teams do
		if build.team == team then
			build.team = Team.derelict
		else
			teams[build] = nil
		end
	end
	-- in one go: the game may not go on with these teams
	local ok, problem = pcall(Threads.restingBy :: any, nil, write)
	for build, team in teams do
		build.team = team
	end
	if not ok then
		error(problem, 0)
	end
end

-- A team's tree is made anew by the next that asks for it. That may be never, and so it doesn't hold its units until then.
local function putAside(data: any)
	local tree = data.unitTree
	if tree ~= nil then
		tree:clear()
		data.unitTree, data.spareTree = nil, tree
	end
end

-- A unit goes into its team's tree, as data:tree():insert(unit) puts it there: the tree is filled when somebody asks for it, and most are
-- never asked. By then the units have moved, so where each was is noted.
local function noteUnit(data: any, unit: any)
	local at = data.units.size
	if at == 1 then
		data.treeWaits = true
		putAside(data)
		if data.xs == nil then
			data.xs, data.ys, data.sizes = {}, {}, {}
		end
	end
	data.xs[at], data.ys[at], data.sizes[at] = unit.x, unit.y, unit.hitSize
end

-- The edges of the trees as the units were noted. Java leaves out who is beyond them.
local edges = Rect.new()

local isBoss: any = nil

-- Whether any status is applied to a unit, or it can't be seen, as of one that has an isBoss of its own.
local function mayBeBoss(unit: any): boolean
	if isBoss == nil then
		isBoss = (require :: any)("../entities/comp/StatusComp").isBoss
	end
	if unit.isBoss ~= isBoss then
		return true
	end
	local applied = unit.applied
	local bits = applied ~= nil and applied.bits
	return not bits or bits[1] ~= 0 or bits[2] ~= 0 or bits[3] ~= nil
end

-- trees: whether the units go into their teams' trees.
local function count(self: Teams, trees: boolean)
	-- Whether they wait there until somebody asks. Few teams' trees are all asked for.
	local late = trees and self.present.size >= Teams.MANY
	self.present:clear()
	self.bosses:clear()

	local state = vars().state
	-- those that team:data() asks
	local teams = state.teams

	local map = teams.map
	if state.rules.waves then
		-- the one that is active with nothing at all
		teams:get(state.rules.waveTeam)
	end
	for i = 1, #Team.all do
		local data = map[i]
		if data == nil then
			-- Nobody ever asked for it, so there is nothing to clear and nothing to count.
			continue
		end
		table.insert(datas, data)

		data.presentFlag = data.buildings.size > 0
		data.unitCount = 0
		if data.units.size > 0 then
			data.units:clear()
		end
		if data.players.size > 0 then
			data.players:clear()
		end
		if data.cores.size > 0 then
			data.lastCore = data.cores:first()
		end
		if data.unitTree ~= nil and data.unitTree.totalObjects > 0 then
			data.unitTree:clear()
		end
		if trees then
			data.treeWaits, data.looks = false, nil
		end

		if data.typeCounts ~= nil then
			for k = 1, #data.typeCounts do
				data.typeCounts[k] = 0
			end
		end

		-- clear old unit records
		if data.unitsByType ~= nil then
			for _, units in data.unitsByType do
				if units and units.size > 0 then
					units:clear()
				end
			end
		end
	end

	local waveTeam = state.rules.waveTeam
	-- one whose box isn't its hitSize around it
	local plain, strange = QuadTree.sized.hitbox, false
	if late then
		Squares.begin(self.number)
		vars().world:getQuadBounds(edges)
	elseif trees then
		Squares.drop()
	end

	-- TODO this is slow and dumb
	for _, unit in groups().unit do
		local type_ = unit.type
		if type_ == nil then
			continue
		end
		local data = map[unit.team.id + 1]
		if data == nil then
			-- the first sign of its team
			data = teams:get(unit.team)
			table.insert(datas, data)
			table.sort(datas, byId)
		end
		local mine = data.units
		local size = mine.size
		if size < mine.capacity then
			mine.items[size + 1], mine.size = unit, size + 1
		else
			mine:add(unit)
		end
		if late then
			if unit.hitbox ~= plain or unit.id == nil or type(unit.hitSize) ~= "number" then
				strange = true
			else
				Squares.note(unit, data.team.id)
			end
			noteUnit(data, unit)
		end
		data.presentFlag = true

		-- One without a status is none.
		if unit.team == waveTeam and mayBeBoss(unit) and unit:isBoss() then
			self.bosses:add(unit)
		end

		local id = type_.id + 1
		local unitsByType = data.unitsByType
		if unitsByType == nil or #unitsByType < id then
			unitsByType = table.create(vars().content:getBy(ContentType.unit).size, false)
			data.unitsByType = unitsByType
		end

		local units = unitsByType[id]
		if not units then
			units = Seq.new()
			unitsByType[id] = units
		end
		size = units.size
		if size < units.capacity then
			units.items[size + 1], units.size = unit, size + 1
		else
			units:add(unit)
		end

		-- data.updateCount(type, 1)
		local counts = data.typeCounts
		if counts ~= nil and counts[id] ~= nil then
			data.unitCount += 1
			counts[id] += 1
		else
			data:updateCount(type_, 1)
		end
		local payloads = unit.payloads
		if payloads ~= nil and payloads.size ~= 0 then
			self:countPayloads(unit)
		end
	end

	if trees and not late then
		-- data:tree():insert(unit) for each, where upstream counts it
		for _, data in datas do
			if data.units.size > 0 then
				QuadTree.sized.insertAll(data:tree(), data.units)
			end
		end
	end

	if strange then
		Squares.forget()
		for _, data in datas do
			if data.treeWaits then
				data:tree()
			end
		end
	end

	for _, player in groups().player do
		player.team:data().players:add(player)
	end

	-- update presence of each team.
	local rules = state.rules
	local waves = if rules.waves then waveTeam else nil
	for _, data in datas do
		-- One with units or buildings is present, so of what isActive asks two are left.
		if data.presentFlag or data.team == waves or data.cores.size > 0 then
			self.present:add(data)
		end
	end
	-- They lead to all buildings of a world that may be left now.
	table.clear(datas)
end

-- How many units the teams have by their own numbers, which one that comes or goes changes too.
local function numbers(self: Teams): number
	local sum = 0
	for i = 1, self.present.size do
		sum += self.present.items[i].unitCount
	end
	return sum
end

-- Those of a client in a server's game. The trees are of where the units are now, or were when one was first asked since.
local function countLate(self: Teams, at: number)
	local units, who = groups().unit.array, 0
	local items = units.items
	for i = 1, units.size do
		local unit = items[i]
		who += unit.id * (unit.team.id + 1)
	end
	if
		self.countedAt == nil
		or math.abs(at - self.countedAt) >= Teams.COUNT
		or who ~= self.countedWho
		or numbers(self) ~= self.countedNumbers
	then
		count(self, false)
		self.countedAt, self.countedWho, self.countedNumbers = at, who, numbers(self)
	end
	for i = 1, self.present.size do
		local data = self.present.items[i]
		putAside(data)
		data.treeWaits, data.looks = true, 0
	end
end

function Teams.updateTeamStats(self: Teams)
	if vars().net:client() then
		countLate(self, vars().state.tick)
	else
		self.countedAt = nil
		count(self, true)
	end
end

function Teams.updateEnemies(self: Teams)
	if vars().state.rules.waves and not self.active:contains(self:get(vars().state.rules.waveTeam)) then
		self.active:add(self:get(vars().state.rules.waveTeam))
	end

	for _, data in self.active do
		local enemies = {}

		for _, other in self.active do
			if data.team ~= other.team then
				table.insert(enemies, other.team)
			end
		end

		data.coreEnemies = enemies
	end
end

TeamData = {}
TeamData.__index = TeamData
Teams.TeamData = TeamData

function TeamData.new(team: any): any
	return setmetatable({
		team = team,

		-- Handles building ""bases"".
		buildAi = nil,
		-- Handles RTS unit control.
		rtsAi = nil,

		presentFlag = false,
		clusteredCounts = IntIntMap.new(),
		lastClusterUpdateTimer = -100,

		-- Enemies with cores or spawn points.
		coreEnemies = {},
		-- Planned blocks for drones. This is usually only blocks that have been broken.
		plans = Plans.new(16),

		-- List of live cores of this team.
		cores = Seq.new(),
		-- Last known live core of this team.
		lastCore = nil,
		-- Quadtree for all buildings of this team. Null if not active.
		buildingTree = nil,
		-- Turrets by range. Null if not active.
		turretTree = nil,
		-- Quadtree for units of this team. Do not access directly.
		unitTree = nil,
		-- Whether the tree is still to be filled with `units`, and the one that will be. On a server where they were as they were counted.
		treeWaits = false,
		-- On a client in a server's game, how often it was looked through in place of that since. Nil elsewhere.
		looks = nil,
		spareTree = nil,
		xs = nil,
		ys = nil,
		sizes = nil,
		-- Current unit cap. Do not modify externally.
		unitCap = 0,
		-- Total unit count.
		unitCount = 0,
		-- Counts for each type of unit. Do not access directly.
		typeCounts = nil,
		-- Cached buildings by type.
		buildingTypes = ObjectMap.new(),
		-- Units of this team. Updated each frame.
		units = Seq.new(false),
		-- Same as units, but players.
		players = Seq.new(false),
		-- All buildings. Updated on team change / building addition or removal. Includes even buildings that do not
		-- update().
		buildings = Seq.new(false),
		-- Units of this team by type. Updated each frame.
		unitsByType = nil,
	}, TeamData)
end

function TeamData.getBuildings(self: TeamData, block: any): any
	local found = self.buildingTypes:get(block)
	if found == nil then
		found = Seq.new(false)
		self.buildingTypes:put(block, found)
	end
	return found
end

function TeamData.getCount(self: TeamData, block: any): number
	local res = self.buildingTypes:get(block)
	return if res == nil then 0 else res.size
end

-- Destroys this team's presence on the map, killing part of its buildings and converting everything to 'derelict'.
function TeamData.destroyToDerelict(self: TeamData)
	-- grab all buildings from quadtree.
	local builds = Seq.new()
	if self.buildingTree ~= nil then
		self.buildingTree:getObjects(builds)
	end

	-- no remaining blocks, cease building if applicable
	self.plans:clear()

	-- convert all team tiles to neutral, randomly killing them
	for _, b in builds do
		if b.block.privileged then
			continue
		end

		if isCore(b) then
			b:kill()
		else
			self:scheduleDerelict(b)
		end
	end

	self:finishScheduleDerelict()

	-- kill all units randomly
	self.units:each(function(u: any)
		Time.run(Mathf.random(0, 60 * 5), function()
			-- ensure unit hasn't switched teams for whatever reason
			if u.team == self.team then
				u:kill()
			end
		end)
	end)
end

-- Make all buildings within this range derelict/explode.
function TeamData.timeDestroy(self: TeamData, x: number, y: number, range: number)
	local builds = Seq.new()
	if self.buildingTree ~= nil then
		self.buildingTree:intersect(f32(x - range), f32(y - range), f32(range * 2), f32(range * 2), builds)
	end

	-- whether a core is near enough to at to keep it
	local function kept(at: any): boolean
		return self.cores:containsBoolf(function(c: any): boolean
			return c:within(at, range)
		end)
	end

	for _, build in builds do
		if not build.block.privileged and build:within(x, y, range) and not kept(build) then
			self:scheduleDerelict(build)
		end
	end
	self:finishScheduleDerelict()

	-- do block replacements in a radius
	local Vars = vars()
	local sector = Vars.state:getSector()
	if sector ~= nil then
		local replacements = sector.planet.sectorCaptureReplacements
		local any = false
		for _, entry in replacements do
			if Vars.indexer:isBlockPresent(entry.key) then
				any = true
			end
		end
		if any then
			local world = Vars.world
			local toTile = (require :: any)("../core/World").toTile
			Geometry.circle(
				toTile(x),
				toTile(y),
				world:width(),
				world:height(),
				Mathf.round(f32(range / tilesize)),
				function(tx: number, ty: number)
					local t = world:rawTile(tx, ty)
					local result = replacements:get(t:floor())
					if result ~= nil and not kept(t) then
						t:setFloor(result:asFloor())
					end
				end
			)
		end
	end
end

function TeamData.scheduleDerelict(self: TeamData, build: any)
	if Teams.FALLS > 0 then
		-- One that already waits to fall is as good as derelict.
		local falling = vars().state.teams.falling
		if falling[build] then
			return
		end
		falling[build] = self.team
		table.insert(fallen, build)
	else
		-- queue block to be handled later, avoid packet spam
		derelictBuffer:add(build:pos())
	end

	if unitPayload().instanceOf(build:getPayload()) then
		call().destroyPayload(build)
	end

	if Mathf.chance(0.2) then
		Time.run(Mathf.random(0, 60 * 6), function()
			local teams = vars().state.teams
			if teams.falling[build] then
				-- with FALLS: not before it is derelict, as all that explode are upstream
				teams.dying[build] = true
			else
				build:kill()
			end
		end)
	end
	-- don't bother checking previous for performance reasons
	build:addPlan(false, true)
end

function TeamData.finishScheduleDerelict(_self: TeamData)
	if #fallen > 0 then
		vars().state.teams:queueFall(fallen)
		fallen = {}
		return
	end
	derelictBuffer:chunked(1000, function(values: { number })
		call().setTeams(values, Team.derelict)
	end)
	derelictBuffer:clear()
end

-- this is just an alias for consistency
function TeamData.getUnits(self: TeamData, unitType: any): any?
	return self:unitCache(unitType)
end

function TeamData.unitCache(self: TeamData, unitType: any): any?
	local byType = self.unitsByType
	if byType == nil or #byType <= unitType.id or not byType[unitType.id + 1] then
		return nil
	end
	return byType[unitType.id + 1]
end

function TeamData.updateCount(self: TeamData, unitType: any, amount: number)
	if unitType == nil then
		return
	end
	self.unitCount = math.max(amount + self.unitCount, 0)
	if self.typeCounts == nil or #self.typeCounts <= unitType.id then
		local size = vars().content:getBy(ContentType.unit).size
		local grown: { number } = table.create(size, 0)
		if self.typeCounts ~= nil then
			for i = 1, math.min(#self.typeCounts, size) do
				grown[i] = (self.typeCounts :: { number })[i]
			end
		end
		self.typeCounts = grown
	end
	local counts = self.typeCounts :: { number }
	counts[unitType.id + 1] = math.max(amount + counts[unitType.id + 1], 0)
end

-- A unit stands where it was noted, and what is noted is where it was.
local function swap(self: TeamData)
	local items, xs, ys, sizes = self.units.items, self.xs, self.ys, self.sizes
	for i = 1, self.units.size do
		local unit = items[i]
		unit.x, xs[i] = xs[i], unit.x
		unit.y, ys[i] = ys[i], unit.y
		unit.hitSize, sizes[i] = sizes[i], unit.hitSize
	end
end

-- Puts the units into the tree one after another, while all stand where they were noted: a node that splits looks at those it has again.
local function insertNoted(self: TeamData, tree: any)
	tree:clear()
	swap(self)
	QuadTree.sized.insertAll(tree, self.units)
	swap(self)
end

-- Hands out what tree():intersect gives for the rectangle with these edges, in no order: from the list of units, for which no tree has to be
-- filled. False if only the tree can tell. Then some were handed out already.
-- A unit is in a node that its box fitted in when it was noted. If that box overlaps the rectangle, so does the node, and the unit is found if
-- its box overlaps it now. If only the one of now does, the tree may miss the unit, as Java's does. It has nobody who was beyond the edges.
function TeamData.listed(self: TeamData, x: number, y: number, right: number, top: number, out: any): boolean
	local units = self.units
	if units.size > Teams.LISTED then
		return false
	end
	local items, xs, ys, sizes = units.items, self.xs, self.ys, self.sizes
	local isCons = type(out) == "function"
	for i = 1, units.size do
		local unit = items[i]
		local size = unit.hitSize
		local half = f32(size / 2)
		local left = f32(unit.x - half)
		if left < right and f32(left + size) > x then
			local bottom = f32(unit.y - half)
			if bottom < top and f32(bottom + size) > y then
				size = sizes[i]
				half = f32(size / 2)
				left, bottom = f32(xs[i] - half), f32(ys[i] - half)
				if
					not (left < right and f32(left + size) > x and bottom < top and f32(bottom + size) > y)
					or not edges:overlaps(left, bottom, size, size)
				then
					return false
				elseif isCons then
					out(unit)
				else
					out:add(unit)
				end
			end
		end
	end
	return true
end

-- tree():intersect(x, y, width, height, cons) for a client in a server's game, in no order: from the list of units, as long as few ask. False if
-- the tree has to tell. Whom a turret there aims at shows no more than what the server decided.
function TeamData.look(self: TeamData, x: number, y: number, width: number, height: number, cons: (any) -> ()): boolean
	local looks = self.looks
	if looks == nil or not self.treeWaits or looks >= Teams.LOOKS then
		return false
	end
	self.looks = looks + 1
	local units = self.units
	local items, right, top = units.items, x + width, y + height
	for i = 1, units.size do
		local unit = items[i]
		local at, half = unit.x, unit.hitSize / 2
		if at - half < right and at + half > x then
			at = unit.y
			if at - half < top and at + half > y then
				cons(unit)
			end
		end
	end
	return true
end

function TeamData.tree(self: TeamData): any
	if self.unitTree == nil then
		local tree = self.spareTree or QuadTree.new(vars().world:getQuadBounds(Rect.new()))
		self.unitTree = tree
		self.spareTree = nil
		if not self.treeWaits then
			tree:clear()
			-- Whoever asks may put units into it.
			Squares.forget()
		else
			self.treeWaits = false
			if self.xs ~= nil then
				insertNoted(self, tree)
			else
				tree:fill(self.units)
			end
		end
	end
	return self.unitTree
end

function TeamData.countType(self: TeamData, unitType: any): number
	local counts = self.typeCounts
	if counts == nil or #counts <= unitType.id then
		return 0
	end
	return counts[unitType.id + 1]
end

function TeamData.active(self: TeamData): boolean
	return isActive(self, vars().state.rules)
end

function TeamData.hasCore(self: TeamData): boolean
	return self.cores.size > 0
end

-- @return whether this team has any cores (standard team), or any hearts (neoplasm).
function TeamData.isAlive(self: TeamData): boolean
	return self:hasCore()
end

function TeamData.noCores(self: TeamData): boolean
	return self.cores.size == 0
end

function TeamData.core(self: TeamData): any?
	return if self.cores.size == 0 then nil else self.cores:get(0)
end

-- @return whether this team is controlled by the AI and builds bases.
function TeamData.hasAI(self: TeamData): boolean
	local rules = self.team:rules()
	return rules.rtsAi or rules.buildAi
end

-- @return approximate number of clustered ground units at a specific position
function TeamData.getClustered(self: TeamData, x: number, y: number): number
	-- update based on ticks passed (no increment)
	if Time.time > f32(self.lastClusterUpdateTimer + 10) then
		self.lastClusterUpdateTimer = Time.time
		self.clusteredCounts:clear()
		for _, u in self.units do
			-- clusters are for artillery, which can't hit flying units
			if not u:isFlying() then
				self.clusteredCounts:increment(TeamData.clusterKey(u.x, u.y))
			end
		end
	end
	return self.clusteredCounts:get(TeamData.clusterKey(x, y))
end

function TeamData.clusterKey(x: number, y: number): number
	return bit32.bor(
		bit32.lshift(bit32.band(Num.toInt(Mathf.floor(x / clusterChunkSize)), 0xFFF), 12),
		bit32.band(Num.toInt(Mathf.floor(y / clusterChunkSize)), 0xFFF)
	)
end

function TeamData.toString(self: TeamData): string
	return "TeamData{cores=" .. tostring(self.cores) .. ", team=" .. tostring(self.team) .. "}"
end

-- Called from the server only.
function Teams.destroyPayload(build: any)
	if build ~= nil and unitPayload().instanceOf(build:getPayload()) then
		local unit = build:takePayload()
		if unitPayload().instanceOf(unit) then
			unit:dump()
			local out = unit.unit
			-- A server's clients were told that it came out, so they are told that it died as well: Java leaves it standing there. unitDeath
			-- is the same killed() here.
			if vars().net:server() and out:isAdded() then
				call().unitDeath(out.id)
			else
				out:killed()
			end
		end
	end
end

-- Represents a block made by this team that was destroyed somewhere on the map. This does not include deconstructed
-- blocks.
local BlockPlan = {}
BlockPlan.__index = BlockPlan
Teams.BlockPlan = BlockPlan

export type BlockPlan = typeof(setmetatable(
	{} :: {
		x: number,
		y: number,
		rotation: number,
		block: any,
		config: any,
		removed: boolean,
	},
	BlockPlan
))

function BlockPlan.new(x: number, y: number, rotation: number, block: any, config: any): BlockPlan
	return setmetatable(
		{
			x = Num.int16(x),
			y = Num.int16(y),
			rotation = Num.int16(rotation),
			block = block,
			config = config,
			removed = false,
		} :: any,
		BlockPlan
	)
end

function BlockPlan.toString(self: BlockPlan): string
	return "BlockPlan{"
		.. "x="
		.. self.x
		.. ", y="
		.. self.y
		.. ", rotation="
		.. self.rotation
		.. ", block="
		.. tostring(self.block)
		.. ", config="
		.. tostring(self.config)
		.. "}"
end

function Teams.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Teams then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Teams
