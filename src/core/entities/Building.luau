--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BuildingComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: the generated Building, put together by hand from its components.

-- A building: the @EntityDef-bearing comp is BuildingComp (isFinal, genio = false, serialize = false), so this module
-- replaces the generated Building class. It assembles its comp mixins explicitly, in dependency order:
-- EntityComp, PosComp, TeamComp, HealthComp, TimerComp, BuildingComp (the Fields type lists them).
-- Generated *c interfaces are build artifacts with no tracker entries; the entity module is recorded under
-- BuildingComp's entry (docs/ENTITY_COMPONENTS.md).
--
-- serialize() is false and the save id (6) lives in data/upstream/entity-io.json. writeAll and readAll are what a save
-- calls, and writeSync and readSync delegate to them, as the generated ones do. A block's own building class extends this
-- one, next to its block, and Block makes it ("A block's building class" in docs/ENTITY_COMPONENTS.md).
local EntityComp = require("./comp/EntityComp")
local EntityGroup = require("./EntityGroup")
local Groups = require("../gen/Groups")
local PosComp = require("./comp/PosComp")
local TeamComp = require("./comp/TeamComp")
local HealthComp = require("./comp/HealthComp")
local TimerComp = require("./comp/TimerComp")
local BuildingComp = require("./comp/BuildingComp")
local Idle = require("./Idle")
local Interval = require("../arc/util/Interval")
local Marks = require("./Marks")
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

-- What most buildings never change: what a client sees, damage and healing, and sleep. These stay on the class until one
-- writes its own, so that a building's table is smaller, for many half as large. A tick spends more time fetching thousands
-- of them from memory than on what it does with them. A field that every tick reads or writes belongs in construct.
Building.visualLiquid = BuildingComp.fields.visualLiquid
Building.visibleFlagsHi = BuildingComp.fields.visibleFlagsHi
Building.visibleFlagsLo = BuildingComp.fields.visibleFlagsLo
Building.wasVisible = BuildingComp.fields.wasVisible
Building.healSuppressionTime = BuildingComp.fields.healSuppressionTime
Building.lastHealTime = BuildingComp.fields.lastHealTime
Building.suppressColor = BuildingComp.fields.suppressColor
Building.lastDamageTime = BuildingComp.fields.lastDamageTime
Building.sleeping = BuildingComp.fields.sleeping
Building.sleepTime = BuildingComp.fields.sleepTime
Building.dumpAccum = BuildingComp.fields.dumpAccum
Building.near = BuildingComp.fields.near
Building.keepsDump = BuildingComp.keepsDump
Building.itemsTaken = BuildingComp.itemsTaken
Building.wasDamaged = BuildingComp.fields.wasDamaged
Building.lastDisabler = BuildingComp.fields.lastDisabler
Building.lastAccessed = BuildingComp.fields.lastAccessed
Building.hitTime = HealthComp.fields.hitTime
Building.dead = HealthComp.fields.dead
-- And what one that never updates doesn't change either, as a wall: a base has as many of those as of all others.
Building.added = EntityComp.fields.added
Building.index__build = -1
Building.cdump = BuildingComp.fields.cdump
Building.rotation = BuildingComp.fields.rotation
Building.enabled = BuildingComp.fields.enabled
Building.efficiency = BuildingComp.fields.efficiency
Building.optionalEfficiency = BuildingComp.fields.optionalEfficiency
Building.potentialEfficiency = BuildingComp.fields.potentialEfficiency
Building.shouldConsumePower = BuildingComp.fields.shouldConsumePower
Building.timeScale = BuildingComp.fields.timeScale
Building.timeScaleDuration = BuildingComp.fields.timeScaleDuration

-- Sets this instance's fields to their initializers. A block's building class calls its superclass's construct first,
-- then sets its own. block is the block it is made for, Java's outer instance; create sets the field.
function Building.construct(self: any, block: any?)
	self.id = EntityGroup.nextId()
	self.x = PosComp.fields.x
	self.y = PosComp.fields.y
	self.team = TeamComp.fields.team
	self.health = HealthComp.fields.health
	self.maxHealth = HealthComp.fields.maxHealth
	self.tile = BuildingComp.fields.tile
	self.block = BuildingComp.fields.block
	self.initialized = BuildingComp.fields.initialized
	self.indexerBuildIndex = BuildingComp.fields.indexerBuildIndex
	self.indexerBuildTypeIndex = BuildingComp.fields.indexerBuildTypeIndex
	self.proximity = Seq.new(true, 6)
	if block ~= nil and not block.update then
		-- With sixteen fields or fewer it takes half the room. Its timers come with the first that is asked (TimerComp.timer).
		return
	end
	self.added = EntityComp.fields.added
	self.index__build = -1
	self.cdump = BuildingComp.fields.cdump
	self.rotation = BuildingComp.fields.rotation
	self.enabled = BuildingComp.fields.enabled
	self.power = BuildingComp.fields.power
	self.items = BuildingComp.fields.items
	self.liquids = BuildingComp.fields.liquids
	self.efficiency = BuildingComp.fields.efficiency
	self.optionalEfficiency = BuildingComp.fields.optionalEfficiency
	self.potentialEfficiency = BuildingComp.fields.potentialEfficiency
	self.shouldConsumePower = BuildingComp.fields.shouldConsumePower
	self.timeScale = BuildingComp.fields.timeScale
	self.timeScaleDuration = BuildingComp.fields.timeScaleDuration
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

-- The methods, as upstream's generated Building class has them (docs/ENTITY_COMPONENTS.md). Where several comps
-- implement one, BuildingComp's wins: tileX, tileY and pos over PosComp's; isValid, kill, killed and update over
-- HealthComp's; inFogTo over TeamComp's. read and write are @CallSuper hooks whose every body is empty.
-- EntityComp
Building.isAdded = EntityComp.isAdded
Building.isLocal = EntityComp.isLocal
Building.isRemote = EntityComp.isRemote
Building.beforeWrite = EntityComp.beforeWrite
Building.afterRead = EntityComp.afterRead
Building.afterReadAll = EntityComp.afterReadAll
-- PosComp
Building.set = PosComp.set
Building.trns = PosComp.trns
Building.floorOn = PosComp.floorOn
Building.blockOn = PosComp.blockOn
Building.buildOn = PosComp.buildOn
Building.tileOn = PosComp.tileOn
Building.onSolid = PosComp.onSolid
Building.getX = PosComp.getX
Building.hasPlace = true
Building.getY = PosComp.getY
Building.angleTo = PosComp.angleTo
Building.dst = PosComp.dst
Building.dst2 = PosComp.dst2
Building.within = PosComp.within
-- TeamComp
Building.cheating = TeamComp.cheating
Building.core = TeamComp.core
Building.closestCore = TeamComp.closestCore
Building.closestEnemyCore = TeamComp.closestEnemyCore
-- HealthComp
Building.healthf = HealthComp.healthf
Building.damaged = HealthComp.damaged
Building.damagePierce = HealthComp.damagePierce
Building.damageArmorMult = HealthComp.damageArmorMult
Building.damageContinuous = HealthComp.damageContinuous
Building.damageContinuousPierce = HealthComp.damageContinuousPierce
Building.damageContinuousArmorMult = HealthComp.damageContinuousArmorMult
Building.clampHealth = HealthComp.clampHealth
Building.healFract = HealthComp.healFract
-- TimerComp
Building.timer = TimerComp.timer
-- BuildingComp
Building.create = BuildingComp.create
Building.init = BuildingComp.init
Building.tileX = BuildingComp.tileX
Building.tileY = BuildingComp.tileY
Building.writeBase = BuildingComp.writeBase
Building.readBase = BuildingComp.readBase
Building.moduleBitmask = BuildingComp.moduleBitmask
Building.writeAll = BuildingComp.writeAll
Building.readAll = BuildingComp.readAll
Building.writeSync = BuildingComp.writeSync
Building.readSync = BuildingComp.readSync
Building.write = BuildingComp.write
Building.read = BuildingComp.read
Building.isDiscovered = BuildingComp.isDiscovered
Building.addPlan = BuildingComp.addPlan
Building.findClosestEdge = BuildingComp.findClosestEdge
Building.configure = BuildingComp.configure
Building.configureAny = BuildingComp.configureAny
Building.deselect = BuildingComp.deselect
Building.configTapped = BuildingComp.configTapped
Building.calculateHeat = BuildingComp.calculateHeat
Building.applyBoost = BuildingComp.applyBoost
Building.applySlowdown = BuildingComp.applySlowdown
Building.applyHealSuppression = BuildingComp.applyHealSuppression
Building.isHealSuppressed = BuildingComp.isHealSuppressed
Building.recentlyHealed = BuildingComp.recentlyHealed
Building.wasRecentlyHealed = BuildingComp.wasRecentlyHealed
Building.wasRecentlyDamaged = BuildingComp.wasRecentlyDamaged
Building.eachEdge = BuildingComp.eachEdge
Building.nearby = BuildingComp.nearby
Building.relativeTo = BuildingComp.relativeTo
Building.relativeToEdge = BuildingComp.relativeToEdge
Building.front = BuildingComp.front
Building.back = BuildingComp.back
Building.left = BuildingComp.left
Building.right = BuildingComp.right
Building.fogRadius = BuildingComp.fogRadius
Building.pos = BuildingComp.pos
Building.rotdeg = BuildingComp.rotdeg
Building.recache = BuildingComp.recache
Building.drawrot = BuildingComp.drawrot
Building.floor = BuildingComp.floor
Building.interactable = BuildingComp.interactable
Building.warmup = BuildingComp.warmup
Building.totalProgress = BuildingComp.totalProgress
Building.progress = BuildingComp.progress
Building.allowUpdate = BuildingComp.allowUpdate
Building.inMapArea = BuildingComp.inMapArea
Building.status = BuildingComp.status
Building.sleep = BuildingComp.sleep
Building.noSleep = BuildingComp.noSleep
Building.version = BuildingComp.version
Building.canControlSelect = BuildingComp.canControlSelect
Building.onControlSelect = BuildingComp.onControlSelect
Building.onCommand = BuildingComp.onCommand
Building.getCommandPosition = BuildingComp.getCommandPosition
Building.handleUnitPayload = BuildingComp.handleUnitPayload
Building.canWithdraw = BuildingComp.canWithdraw
Building.canUnload = BuildingComp.canUnload
Building.canResupply = BuildingComp.canResupply
Building.payloadCheck = BuildingComp.payloadCheck
Building.itemTaken = BuildingComp.itemTaken
Building.allowDeposit = BuildingComp.allowDeposit
Building.dropped = BuildingComp.dropped
Building.handleString = BuildingComp.handleString
Building.created = BuildingComp.created
Building.shouldConsume = BuildingComp.shouldConsume
Building.productionValid = BuildingComp.productionValid
Building.consumeTriggerValid = BuildingComp.consumeTriggerValid
Building.getPowerProduction = BuildingComp.getPowerProduction
Building.acceptStack = BuildingComp.acceptStack
Building.getMaximumAccepted = BuildingComp.getMaximumAccepted
Building.removeStack = BuildingComp.removeStack
Building.handleStack = BuildingComp.handleStack
Building.getStackOffset = BuildingComp.getStackOffset
Building.acceptPayload = BuildingComp.acceptPayload
Building.handlePayload = BuildingComp.handlePayload
Building.movePayload = BuildingComp.movePayload
Building.dumpPayload = BuildingComp.dumpPayload
Building.canBeReplaced = BuildingComp.canBeReplaced
Building.handleItem = BuildingComp.handleItem
Building.acceptItem = BuildingComp.acceptItem
Building.acceptLiquid = BuildingComp.acceptLiquid
Building.handleLiquid = BuildingComp.handleLiquid
Building.dumpLiquid = BuildingComp.dumpLiquid
Building.proximityChanged = BuildingComp.proximityChanged
Building.canDumpLiquid = BuildingComp.canDumpLiquid
Building.transferLiquid = BuildingComp.transferLiquid
Building.moveLiquidForward = BuildingComp.moveLiquidForward
Building.moveLiquid = BuildingComp.moveLiquid
Building.getLiquidDestination = BuildingComp.getLiquidDestination
Building.getPayload = BuildingComp.getPayload
Building.takePayload = BuildingComp.takePayload
Building.getPayloads = BuildingComp.getPayloads
Building.offload = BuildingComp.offload
Building.put = BuildingComp.put
Building.produced = BuildingComp.produced
Building.dumpAccumulate = BuildingComp.dumpAccumulate
Building.waitsForTakers = BuildingComp.waitsForTakers
Building.dumpBlocked = BuildingComp.dumpBlocked
Building.dump = BuildingComp.dump
Building.incrementDump = BuildingComp.incrementDump
Building.canDump = BuildingComp.canDump
Building.moveForward = BuildingComp.moveForward
Building.onProximityRemoved = BuildingComp.onProximityRemoved
Building.onProximityAdded = BuildingComp.onProximityAdded
Building.onProximityUpdate = BuildingComp.onProximityUpdate
Building.updatePowerGraph = BuildingComp.updatePowerGraph
Building.powerGraphRemoved = BuildingComp.powerGraphRemoved
Building.conductsTo = BuildingComp.conductsTo
Building.getPowerConnections = BuildingComp.getPowerConnections
Building.getProgressIncrease = BuildingComp.getProgressIncrease
Building.getDisplayEfficiency = BuildingComp.getDisplayEfficiency
Building.shouldAmbientSound = BuildingComp.shouldAmbientSound
Building.checkSuppression = BuildingComp.checkSuppression
Building.playerPlaced = BuildingComp.playerPlaced
Building.placed = BuildingComp.placed
Building.onRepaired = BuildingComp.onRepaired
Building.isCommandable = BuildingComp.isCommandable
Building.isPayload = BuildingComp.isPayload
Building.overwrote = BuildingComp.overwrote
Building.onRemoved = BuildingComp.onRemoved
Building.unitOn = BuildingComp.unitOn
Building.unitOnAny = BuildingComp.unitOnAny
Building.unitRemoved = BuildingComp.unitRemoved
Building.puddleOn = BuildingComp.puddleOn
Building.configured = BuildingComp.configured
Building.updateLastAccess = BuildingComp.updateLastAccess
Building.tapped = BuildingComp.tapped
Building.afterDestroyed = BuildingComp.afterDestroyed
Building.explosionItemCap = BuildingComp.explosionItemCap
Building.splashLiquid = BuildingComp.splashLiquid
Building.onDeconstructed = BuildingComp.onDeconstructed
Building.onDestroyed = BuildingComp.onDestroyed
Building.playDestroySound = BuildingComp.playDestroySound
Building.getDisplayName = BuildingComp.getDisplayName
Building.getDisplayIcon = BuildingComp.getDisplayIcon
Building.flowItems = BuildingComp.flowItems
Building.displayable = BuildingComp.displayable
Building.displayBars = BuildingComp.displayBars
Building.buildConfiguration = BuildingComp.buildConfiguration
Building.onConfigureBuildTapped = BuildingComp.onConfigureBuildTapped
Building.onConfigureTapped = BuildingComp.onConfigureTapped
Building.onConfigureClosed = BuildingComp.onConfigureClosed
Building.shouldShowConfigure = BuildingComp.shouldShowConfigure
Building.shouldHideConfigure = BuildingComp.shouldHideConfigure
Building.checkSolid = BuildingComp.checkSolid
Building.handleDamage = BuildingComp.handleDamage
Building.absorbLasers = BuildingComp.absorbLasers
Building.isInsulated = BuildingComp.isInsulated
Building.collide = BuildingComp.collide
Building.collision = BuildingComp.collision
Building.damageTeam = BuildingComp.damageTeam
Building.damageBullet = BuildingComp.damageBullet
Building.changeTeam = BuildingComp.changeTeam
Building.canPickup = BuildingComp.canPickup
Building.pickedUp = BuildingComp.pickedUp
Building.afterPickedUp = BuildingComp.afterPickedUp
Building.removeFromProximity = BuildingComp.removeFromProximity
Building.updateProximity = BuildingComp.updateProximity
Building.repeatProximity = BuildingComp.repeatProximity
Building.onNearbyBuildAdded = BuildingComp.onNearbyBuildAdded
Building.consume = BuildingComp.consume
Building.canConsume = BuildingComp.canConsume
Building.delta = BuildingComp.delta
Building.edelta = BuildingComp.edelta
Building.updateEfficiencyMultiplier = BuildingComp.updateEfficiencyMultiplier
Building.efficiencyScale = BuildingComp.efficiencyScale
Building.updateConsumption = BuildingComp.updateConsumption
Building.updatePayload = BuildingComp.updatePayload
Building.updateTile = BuildingComp.updateTile
Building.ambientVolume = BuildingComp.ambientVolume
Building.config = BuildingComp.config
Building.isValid = BuildingComp.isValid
Building.hitSize = BuildingComp.hitSize
Building.kill = BuildingComp.kill
Building.healthChanged = BuildingComp.healthChanged
Building.sense = BuildingComp.sense
Building.senseObject = BuildingComp.senseObject
Building.senseContent = BuildingComp.senseContent
Building.control = BuildingComp.control
Building.controlObject = BuildingComp.controlObject
Building.setProp = BuildingComp.setProp
Building.setPropObject = BuildingComp.setPropObject
Building.setPropContent = BuildingComp.setPropContent
Building.inFogTo = BuildingComp.inFogTo
Building.killed = BuildingComp.killed
Building.checkAllowUpdate = BuildingComp.checkAllowUpdate
Building.update = BuildingComp.update
Building.getAmbientVolume = BuildingComp.getAmbientVolume
Building.getAmbientSound = BuildingComp.getAmbientSound
Building.hitbox = BuildingComp.hitbox
Building.drawStatus = BuildingComp.drawStatus
Building.drawCracks = BuildingComp.drawCracks
Building.drawSelect = BuildingComp.drawSelect
Building.drawItemSelection = BuildingComp.drawItemSelection
Building.draw = BuildingComp.draw
Building.drawCached = BuildingComp.drawCached
Building.payloadDraw = BuildingComp.payloadDraw
Building.drawTeamTop = BuildingComp.drawTeamTop
Building.drawLight = BuildingComp.drawLight
Building.drawLiquidLight = BuildingComp.drawLiquidLight
Building.drawTeam = BuildingComp.drawTeam
Building.drawConfigure = BuildingComp.drawConfigure
Building.drawDisabled = BuildingComp.drawDisabled
Building.updateTableAlign = BuildingComp.updateTableAlign
Building.getCursor = BuildingComp.getCursor
Idle.accepting(Building, Idle.byItems)
Building.updateFogVisibility = BuildingComp.updateFogVisibility
Building.display = BuildingComp.display
Building.displayConsumption = BuildingComp.displayConsumption

-- Merged add: BuildingComp's (the power graph), then EntityComp's (added = true). The generated add and remove also
-- keep its place in Groups.build, its only group (excludeGroups "all").
function Building.add(entity: any)
	if entity.added then
		return
	end
	if entity.timerField == nil then
		-- Its block didn't update as it was made.
		entity.timerField = Interval.new(entity.block.timers)
	end
	entity.index__build = Groups.build:addIndex(entity)
	BuildingComp.add(entity)
	EntityComp.add(entity)
end

function Building.remove(entity: any)
	-- before that: a wall is never added
	Marks.lost(entity)
	if not entity.added then
		return
	end
	Groups.build:removeIndex(entity, entity.index__build)
	entity.index__build = -1
	EntityComp.remove(entity)
end

-- Merged heal, both overloads: HealthComp's, then BuildingComp's (@MethodPriority(100)), which reports the change.
function Building.heal(entity: any, amount: number?)
	HealthComp.heal(entity, amount)
	BuildingComp.heal(entity, amount)
end

-- damage(float) is BuildingComp's (@Replace). damage(float, boolean) is HealthComp's, which calls the first.
function Building.damage(entity: any, amount: number, withEffect: boolean?)
	if withEffect == nil then
		BuildingComp.damage(entity, amount)
	else
		HealthComp.damage(entity, amount, withEffect)
	end
end

Building.toString = BuildingComp.toString
Building.__tostring = BuildingComp.toString

return Building
