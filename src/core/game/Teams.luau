--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Teams.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the registry, the plans, and the team data
-- that needs no Building, unit or AI internals.

-- Per-team game state: which teams are active, their cores and buildings, and their block plans.
--
-- Partial (port/status.json). What the port has: the Teams registry (get, getOrNull, cores, playerCores, isActive,
-- canInteract, getActive, updateActive, updateEnemies, registerCore, unregisterCore, eachEnemyCore and
-- closestCore), the TeamData fields and the methods that only read them and the rules (getBuildings, getCount,
-- unitCache, getUnits, countType, active, hasCore, isAlive, noCores, core and toString), the cluster key, and
-- BlockPlan. Everything through the Building and unit entities (closestEnemyCore, registerCore and
-- unregisterCore's callers pass Buildings; anyEnemyCoresWithinBuildRadius, anyEnemyCoresWithin, updateTeamStats,
-- count, getClustered, destroyToDerelict, timeDestroy and the derelict scheduling, destroyPayload, the unit and
-- rts/build-AI fields), the Groups system (updateTeamStats, loadGenerator's world paths), Vars.world (tree),
-- Time-driven flow fields and the clustered-unit counting with them, net Call, CampaignRules and the sector
-- stays "not yet ported".
--
-- Where the port differs from Java:
-- - Java's TeamData[] map is a Luau array from 1: map[team.id + 1] is Java's map[team.id].
-- - updateCount and the unit-typed paths wait for UnitType; a UnitType is not a table the port can read yet.
-- - The static Teams.BlockPlan and Teams.TeamData are subtables, as Java's static classes are.
local Geometry = require("../arc/math/geom/Geometry")
local IntIntMap = require("../arc/struct/IntIntMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local Num = require("../java/Num")
local Queue = require("../arc/struct/Queue")
local Seq = require("../arc/struct/Seq")
local Team = require("./Team")

local Teams = {}
Teams.__index = Teams

local TeamData = {}
TeamData.__index = TeamData
Teams.TeamData = TeamData

local BlockPlan = {}
BlockPlan.__index = BlockPlan
Teams.BlockPlan = BlockPlan

export type Teams = typeof(setmetatable({} :: Fields, Teams))
export type TeamData = typeof(setmetatable({} :: TeamDataFields, TeamData))
export type BlockPlan = typeof(setmetatable({} :: BlockPlanFields, BlockPlan))

type TeamDataFields = {
	team: any,
	-- Handles building ""bases"".
	buildAi: any,
	-- Handles RTS unit control.
	rtsAi: any,
	presentFlag: boolean,
	clusteredCounts: any,
	lastClusterUpdateTimer: number,
	-- Enemies with cores or spawn points.
	coreEnemies: { any },
	-- Planned blocks for drones. This is usually only blocks that have been broken.
	plans: any,
	-- List of live cores of this team.
	cores: any,
	-- Last known live core of this team.
	lastCore: any,
	-- Quadtree for all buildings of this team. Null if not active.
	buildingTree: any,
	-- Turrets by range. Null if not active.
	turretTree: any,
	-- Quadtree for units of this team. Do not access directly.
	unitTree: any,
	-- Current unit cap. Do not modify externally.
	unitCap: number,
	-- Total unit count.
	unitCount: number,
	-- Counts for each type of unit. Do not access directly.
	typeCounts: { number }?,
	-- Cached buildings by type.
	buildingTypes: any,
	-- Units of this team. Updated each frame.
	units: any,
	-- Same as units, but players.
	players: any,
	-- All buildings. Updated on team change or building addition or removal. Includes even buildings that do not
	-- update().
	buildings: any,
	-- Units of this team by type. Updated each frame.
	unitsByType: { any }?,
}

type BlockPlanFields = {
	x: number,
	y: number,
	rotation: number,
	block: any,
	config: any,
	removed: boolean,
}

type Fields = {
	-- Maps team IDs to team data, by id + 1.
	map: { any },
	-- Active teams.
	active: any,
	-- Teams with block or unit presence.
	present: any,
	-- Current boss units.
	bosses: any,
}

local function notPorted(what: string): never
	error(`Teams: not yet ported ({what})`, 2)
end

-- Vars, on first use: requiring it at load would run before the game state exists.
local function state(): any
	return (require :: any)("../Vars").state
end

function TeamData.new(team: any): TeamData
	return setmetatable(
		{
			team = team,
			buildAi = nil,
			rtsAi = nil,
			presentFlag = false,
			clusteredCounts = IntIntMap.new(),
			lastClusterUpdateTimer = -100,
			coreEnemies = {},
			plans = Queue.new(16),
			cores = Seq.new(),
			lastCore = nil,
			buildingTree = nil,
			turretTree = nil,
			unitTree = nil,
			unitCap = 0,
			unitCount = 0,
			typeCounts = nil,
			buildingTypes = ObjectMap.new(),
			units = Seq.new(false),
			players = Seq.new(false),
			buildings = Seq.new(false),
			unitsByType = nil,
		} :: TeamDataFields,
		TeamData
	)
end

function TeamData.getBuildings(self: TeamData, block: any): any
	return self.buildingTypes:getProv(block, function()
		return Seq.new(false)
	end)
end

function TeamData.getCount(self: TeamData, block: any): number
	local res = self.buildingTypes:get(block)
	return res == nil and 0 or res.size
end

-- Destroys this team's presence on the map, killing part of its buildings and converting everything to
-- 'derelict'.
function TeamData.destroyToDerelict(_self: TeamData)
	return notPorted("Building")
end

-- Make all buildings within this range derelict/explode.
function TeamData.timeDestroy(_self: TeamData, _x: number, _y: number, _range: number)
	return notPorted("Building")
end

-- This is just an alias for consistency.
function TeamData.getUnits(self: TeamData, type: any): any
	return self:unitCache(type)
end

function TeamData.unitCache(self: TeamData, type: any): any
	if self.unitsByType == nil or #self.unitsByType <= type.id then
		return nil
	end
	return self.unitsByType[type.id + 1]
end

function TeamData.updateCount(_self: TeamData, _type: any, _amount: number)
	return notPorted("UnitType")
end

function TeamData.tree(_self: TeamData): any
	return notPorted("Vars.world")
end

function TeamData.countType(self: TeamData, type: any): number
	if self.typeCounts == nil or type.id + 1 > #self.typeCounts then
		return 0
	end
	return self.typeCounts[type.id + 1]
end

function TeamData.active(self: TeamData): boolean
	local rules = state().rules
	return (self.team == rules.waveTeam and rules.waves)
		or self.cores.size > 0
		or self.buildings.size > 0
		or (self.team == Team.neoplastic and self.units.size > 0)
end

function TeamData.hasCore(self: TeamData): boolean
	return self.cores.size > 0
end

-- Whether this team has any cores (standard team), or any hearts (neoplasm).
function TeamData.isAlive(self: TeamData): boolean
	return self:hasCore()
end

function TeamData.noCores(self: TeamData): boolean
	return self.cores.size == 0
end

function TeamData.core(self: TeamData): any
	if self.cores.size == 0 then
		return nil
	end
	return self.cores:get(0)
end

-- Whether this team is controlled by the AI and builds bases.
function TeamData.hasAI(self: TeamData): boolean
	return self.team:rules().rtsAi or self.team:rules().buildAi
end

-- Approximate number of clustered ground units at a specific position.
function TeamData.getClustered(_self: TeamData, _x: number, _y: number): number
	return notPorted("Unit")
end

function TeamData.toString(self: TeamData): string
	return "TeamData{cores=" .. tostring(self.cores) .. ", team=" .. tostring(self.team) .. "}"
end

TeamData.__tostring = TeamData.toString

function BlockPlan.new(x: number, y: number, rotation: number, block: any, config: any): BlockPlan
	return setmetatable(
		{
			x = Num.int16(x),
			y = Num.int16(y),
			rotation = Num.int16(rotation),
			block = block,
			config = config,
			removed = false,
		} :: BlockPlanFields,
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

BlockPlan.__tostring = BlockPlan.toString

function Teams.new(): Teams
	local self = setmetatable(
		{
			map = table.create(256),
			active = Seq.new(),
			present = Seq.new(),
			bosses = Seq.new(),
		} :: Fields,
		Teams
	)
	self.active:add(self:get(Team.crux))
	return self
end

function Teams.closestEnemyCore(_self: any, _x: number, _y: number, _team: any): any
	return notPorted("Building")
end

function Teams.closestCore(self: Teams, x: number, y: number, team: any): any
	return Geometry.findClosest(x, y, self:get(team).cores)
end

function Teams.anyEnemyCoresWithinBuildRadius(_self: any, _team: any, _x: number, _y: number): boolean
	return notPorted("Building")
end

function Teams.anyEnemyCoresWithin(_self: any, _team: any, _x: number, _y: number, _radius: number): boolean
	return notPorted("Building")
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
function Teams.get(self: Teams, team: any): TeamData
	local data = self.map[team.id + 1]
	if data ~= nil then
		return data
	end
	data = TeamData.new(team)
	self.map[team.id + 1] = data
	return data
end

function Teams.getOrNull(self: Teams, team: any): TeamData?
	return self.map[team.id + 1]
end

function Teams.playerCores(self: Teams): any
	return self:get(state().rules.defaultTeam).cores
end

-- Do not modify!
function Teams.cores(self: Teams, team: any): any
	return self:get(team).cores
end

-- Returns whether a team is active, e.g. whether it has any cores remaining.
function Teams.isActive(self: Teams, team: any): boolean
	-- The enemy wave team is always active.
	return self:get(team):active()
end

function Teams.canInteract(_self: any, team: any, other: any): boolean
	return team == other or other == Team.derelict
end

-- Do not modify.
function Teams.getActive(self: Teams): any
	self.active:removeAll(function(t: any): boolean
		return not t:active()
	end)
	return self.active
end

function Teams.updateActive(self: Teams, team: any)
	local data = self:get(team)
	-- Register in active list if needed.
	if data:active() and not self.active:contains(data) then
		self.active:add(data)
		self:updateEnemies()
	end
end

function Teams.registerCore(self: Teams, core: any)
	local data = self:get(core.team)
	-- Add core if not present.
	if not data.cores:contains(core) then
		data.cores:add(core)
	end

	-- Register in active list if needed.
	if data:active() and not self.active:contains(data) then
		self.active:add(data)
		self:updateEnemies()
	end
end

function Teams.unregisterCore(self: Teams, entity: any)
	local data = self:get(entity.team)
	data.cores:remove(entity)
	-- Unregister in active list.
	if not data:active() then
		self.active:remove(data)
		self:updateEnemies()
	end
end

function Teams.updateTeamStats(_self: any)
	return notPorted("Groups")
end

function Teams.updateEnemies(self: Teams)
	if state().rules.waves and not self.active:contains(self:get(state().rules.waveTeam)) then
		self.active:add(self:get(state().rules.waveTeam))
	end

	for _, data in self.active do
		local enemies = Seq.new()

		for _, other in self.active do
			if data.team ~= other.team then
				enemies:add(other.team)
			end
		end

		data.coreEnemies = enemies:toArray()
	end
end

function Teams.destroyPayload(_build: any)
	return notPorted("Building")
end

return Teams
