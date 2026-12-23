--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BuildingComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: tile attach, the save IO and the content filters saves use; the sim, UI, rendering, sync and net wait for M4 and M9.

-- A building: the @EntityDef-bearing comp is BuildingComp (isFinal, genio = false, serialize = false), so this module
-- replaces the generated Building class. It assembles its comp mixins explicitly, in dependency order:
-- EntityComp, PosComp, TeamComp, HealthComp, TimerComp, BuildingComp (the Fields type lists them).
-- Generated *c interfaces are build artifacts with no tracker entries; the entity module is recorded under
-- BuildingComp's entry (docs/ENTITY_COMPONENTS.md).
--
-- serialize() is false and the save id (6) lives in data/upstream/entity-io.json. Sleep, groups, pooling, the update
-- loop, sync interpolation and net are M9. A block's own building class extends this one, next to its block, and Block makes it
-- ("A block's building class" in docs/ENTITY_COMPONENTS.md).
-- What this slice assembles: tile attach (create/init), add/remove, the save IO (writeBase/readBase/writeAll/readAll
-- with writeSync/readSync delegating, write/read empty as upstream's @CallSuper pair), moduleBitmask/version,
-- allowUpdate/checkAllowUpdate, pos/delta/edelta/getPowerProduction/getPayloads, the power-graph wiring (conductsTo,
-- getPowerConnections, updatePowerGraph, powerGraphRemoved, onProximityAdded/Removed), cheating, and Team.get
-- resolving saved team ids (the content filter saves use).
local EntityComp = require("./comp/EntityComp")
local EntityGroup = require("./EntityGroup")
local Groups = require("../gen/Groups")
local PosComp = require("./comp/PosComp")
local TeamComp = require("./comp/TeamComp")
local HealthComp = require("./comp/HealthComp")
local TimerComp = require("./comp/TimerComp")
local BuildingComp = require("./comp/BuildingComp")
local Interval = require("../arc/util/Interval")
local Seq = require("../arc/struct/Seq")

local Building = {}
Building.__index = Building

-- The components an instance has, as EntityProcess gives a class it assembles: what Java's instanceof Teamc asks.
Building.components = table.freeze({
	EntityComp = true,
	PosComp = true,
	TeamComp = true,
	HealthComp = true,
	TimerComp = true,
	BuildingComp = true,
})

export type Fields =
	EntityComp.Fields
	& PosComp.Fields
	& TeamComp.Fields
	& HealthComp.Fields
	& TimerComp.Fields
	& BuildingComp.Fields
	& {
		-- Fresh per instance (Java's field initializers run per instance): proximity is Seq.new(true, 6) and timerField
		-- is Interval.new(6), assigned by construct().
		proximity: Seq.Seq,
		-- Its place in Groups.build.
		index__build: number,
		timerField: Interval.Interval,
	}

export type Building = typeof(setmetatable({} :: Fields, Building))

-- Sets this instance's fields to their initializers. A block's building class calls its superclass's construct first,
-- then sets its own. block is the block it is made for, Java's outer instance; create sets the field.
function Building.construct(self: any, _block: any?)
	self.added = EntityComp.fields.added
	self.id = EntityGroup.nextId()
	self.index__build = -1
	self.x = PosComp.fields.x
	self.y = PosComp.fields.y
	self.team = TeamComp.fields.team
	self.health = HealthComp.fields.health
	self.hitTime = HealthComp.fields.hitTime
	self.maxHealth = HealthComp.fields.maxHealth
	self.dead = HealthComp.fields.dead
	self.tile = BuildingComp.fields.tile
	self.block = BuildingComp.fields.block
	self.cdump = BuildingComp.fields.cdump
	self.rotation = BuildingComp.fields.rotation
	self.lastAccessed = BuildingComp.fields.lastAccessed
	self.visualLiquid = BuildingComp.fields.visualLiquid
	self.visibleFlagsHi = BuildingComp.fields.visibleFlagsHi
	self.visibleFlagsLo = BuildingComp.fields.visibleFlagsLo
	self.wasVisible = BuildingComp.fields.wasVisible
	self.enabled = BuildingComp.fields.enabled
	self.lastDisabler = BuildingComp.fields.lastDisabler
	self.power = BuildingComp.fields.power
	self.items = BuildingComp.fields.items
	self.liquids = BuildingComp.fields.liquids
	self.efficiency = BuildingComp.fields.efficiency
	self.optionalEfficiency = BuildingComp.fields.optionalEfficiency
	self.potentialEfficiency = BuildingComp.fields.potentialEfficiency
	self.shouldConsumePower = BuildingComp.fields.shouldConsumePower
	self.healSuppressionTime = BuildingComp.fields.healSuppressionTime
	self.lastHealTime = BuildingComp.fields.lastHealTime
	self.suppressColor = BuildingComp.fields.suppressColor
	self.lastDamageTime = BuildingComp.fields.lastDamageTime
	self.timeScale = BuildingComp.fields.timeScale
	self.timeScaleDuration = BuildingComp.fields.timeScaleDuration
	self.dumpAccum = BuildingComp.fields.dumpAccum
	self.sleeping = BuildingComp.fields.sleeping
	self.sleepTime = BuildingComp.fields.sleepTime
	self.initialized = BuildingComp.fields.initialized
	self.wasDamaged = BuildingComp.fields.wasDamaged
	self.indexerBuildIndex = BuildingComp.fields.indexerBuildIndex
	self.indexerBuildTypeIndex = BuildingComp.fields.indexerBuildTypeIndex
	self.proximity = Seq.new(true, 6)
	self.timerField = Interval.new(6)
end

function Building.new(): Building
	local self = setmetatable({}, Building) :: any
	Building.construct(self)
	return self
end

-- Whether x is an instance of a building class (Java's x instanceof ConveyorBuild), or of Building without one.
function Building.instanceOf(x: any, class: any?): boolean
	if type(x) ~= "table" then
		return false
	end
	local wanted = if class == nil then Building else class
	local mt = getmetatable(x)
	while type(mt) == "table" do
		if rawequal(mt, wanted) then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Single-source methods: the one implementation, assigned.
Building.create = BuildingComp.create
Building.init = BuildingComp.init
Building.created = BuildingComp.created
Building.isAdded = EntityComp.isAdded
Building.moduleBitmask = BuildingComp.moduleBitmask
Building.version = BuildingComp.version
Building.allowUpdate = BuildingComp.allowUpdate
Building.checkAllowUpdate = BuildingComp.checkAllowUpdate
Building.writeBase = BuildingComp.writeBase
Building.readBase = BuildingComp.readBase
Building.writeAll = BuildingComp.writeAll
Building.readAll = BuildingComp.readAll
Building.writeSync = BuildingComp.writeSync
Building.readSync = BuildingComp.readSync
Building.cheating = TeamComp.cheating
Building.pos = BuildingComp.pos
Building.getPowerProduction = BuildingComp.getPowerProduction
Building.delta = BuildingComp.delta
Building.edelta = BuildingComp.edelta
Building.getPayloads = BuildingComp.getPayloads
Building.conductsTo = BuildingComp.conductsTo
Building.getPowerConnections = BuildingComp.getPowerConnections
Building.updatePowerGraph = BuildingComp.updatePowerGraph
Building.powerGraphRemoved = BuildingComp.powerGraphRemoved
Building.onProximityAdded = BuildingComp.onProximityAdded
Building.onProximityRemoved = BuildingComp.onProximityRemoved

-- Merged add: several void implementations, no @Replace, so all run, in @MethodPriority order then comp-name order:
-- BuildingComp.add (the power-graph bit) runs, then EntityComp.add (added = true). The generated add and remove also
-- keep its place in Groups.build, its only group (excludeGroups "all").
function Building.add(entity: Building)
	if entity.added then
		return
	end
	entity.index__build = Groups.build:addIndex(entity)
	BuildingComp.add(entity)
	EntityComp.add(entity)
end

function Building.remove(entity: Building)
	if not entity.added then
		return
	end
	Groups.build:removeIndex(entity, entity.index__build)
	entity.index__build = -1
	EntityComp.remove(entity)
end

-- Merged update: several void implementations, no @Replace. EntityComp.update (empty) runs, then HealthComp.update
-- (hitTime decay); the update loop that calls it is M9.
function Building.update(entity: Building)
	EntityComp.update(entity)
	HealthComp.update(entity)
end

-- Merged tileX: several implementations with @Replace, so exactly one wins: the highest @MethodPriority first (none),
-- then @Replace, then the most dependencies. BuildingComp wins over PosComp.
Building.tileX = BuildingComp.tileX

-- Merged tileY: BuildingComp wins over PosComp, as tileX does.
Building.tileY = BuildingComp.tileY

-- Merged isValid: BuildingComp wins over HealthComp (@Replace). dead() is the generated getter for Healthc's field.
Building.isValid = BuildingComp.isValid

-- Merged read: several void implementations, no @Replace. EntityComp.read (@MethodPriority(1): afterRead) runs, then
-- BuildingComp.read; every body is empty (@CallSuper, overriden by subclasses), so the merge stays empty.
function Building.read(_entity: Building, _read: any, _revision: number) end

-- Merged write: EntityComp.write (empty) runs, then BuildingComp.write (empty, @CallSuper), as read does.
function Building.write(_entity: Building, _write: any) end

return Building
