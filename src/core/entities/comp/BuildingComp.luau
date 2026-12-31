--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BuildingComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: the renames listed below; repeatProximity, writeAllTo, writers and gather are added; addPlan asks Plans.has first.

-- A building's data and behavior (docs/ENTITY_COMPONENTS.md): the mixin every Building assembles. It holds the comp's
-- fields as a fields table of defaults and its methods as functions taking the entity first. A method calls the
-- entity's own (entity:acceptItem(...)), never BuildingComp's, so a block's building overrides what it needs to.
--
-- @Import fields (x, y, health, maxHealth, team, dead) hold no storage here; they read Posc's, Teamc's and Healthc's.
-- Per-instance mutables: proximity is a fresh Seq.new(true, 6) per entity (Java's new Seq per instance); an entity's
-- constructor assigns it. suppressColor shares Pal.sapBullet, as Java's initializer shares the object (nothing
-- mutates it in place). visibleFlags is a long: two unsigned 32-bit halves, visibleFlagsHi and visibleFlagsLo.
--
-- The translation:
-- - A getter that only returns its field (timeScale()) is a read of the field.
-- - damage's overloads: damage(float) and Healthc's damage(float, boolean) are damage; damage(Team, float) is
--   damageTeam and damage(Bullet, Team, float) is damageBullet.
-- - sense(LAccess) is sense and sense(Content) is senseContent (Senseable). control and setProp with a double are
--   control and setProp, with an Object controlObject and setPropObject, and setProp(UnlockableContent, double) is
--   setPropContent.
-- - relativeTo takes a Tile, a Building or coordinates, and nearby a rotation or an offset, told apart as they run.
--   Overloads that differ in arity are optional arguments (addPlan, dumpLiquid, dump, changeTeam and the rest).
-- - calculateHeat's float[4] is a Luau array: Java's sideHeat[i] is sideHeat[i + 1].
-- - x instanceof HeatBlock is the class's marker (build[HeatBlock]). Ranged and ControlBlock are told by their own
--   methods, range and isControlled.
-- - tmpTiles is an ordered set: Java iterates an ObjectSet hashed by identity, whose order is arbitrary and differs
--   from run to run. The port keeps the order the edges are walked in, so a world replays the same.
-- - configured looks a value's handler up by its Java class: configurationKey says which key stands for which.
--
-- Vars.indexer and Vars.pathfinder are nil in a game without Vars.initWorld(). What only tells them of a change is skipped
-- there (each rebuilds itself from the world when it loads).
local Align = require("../../arc/util/Align")
local Bits = require("../../arc/struct/Bits")
local BlockFlag = require("../../world/meta/BlockFlag")
local BlockRenderer = require("../../graphics/BlockRenderer")
local BlockStatus = require("../../world/meta/BlockStatus")
local ByteArrayOutputStream = require("../../java/ByteArrayOutputStream")
local Category = require("../../type/Category")
local Consume: any = require("../../world/consumers/Consume")
local ConsumeItems: any = require("../../world/consumers/ConsumeItems")
local ConsumeLiquid: any = require("../../world/consumers/ConsumeLiquid")
local ConsumePower: any = require("../../world/consumers/ConsumePower")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Displayable = require("../../ui/Displayable")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Fill = require("../../arc/graphics/g2d/Fill")
local Geometry = require("../../arc/math/geom/Geometry")
local Graphics = require("../../arc/Graphics")
local HeatBlock = require("../../world/blocks/heat/HeatBlock")
local Icon = require("../../gen/Icon")
local Idle = require("../Idle")
local Image = require("../../arc/scene/ui/Image")
local Integer = require("../../java/Integer")
local Interval = require("../../arc/util/Interval")
local ItemModule = require("../../world/modules/ItemModule")
local LAccess = require("../../logic/LAccess")
local Layer = require("../../graphics/Layer")
local Lines = require("../../arc/graphics/g2d/Lines")
local LiquidModule = require("../../world/modules/LiquidModule")
local Lod = require("../../graphics/Lod")
local Long = require("../../java/Long")
local Marks = require("../Marks")
local Mathf = require("../../arc/math/Mathf")
local Neighbors = require("../Neighbors")
local Num = require("../../java/Num")
local OrderedSet = require("../../arc/struct/OrderedSet")
local Pal = require("../../graphics/Pal")
local Point2 = require("../../arc/math/geom/Point2")
local PowerGraph = require("../../world/blocks/power/PowerGraph")
local PowerModule = require("../../world/modules/PowerModule")
local Rect = require("../../arc/math/geom/Rect")
local Scaling = require("../../arc/util/Scaling")
local Senseable = require("../../logic/Senseable")
local Seq = require("../../arc/struct/Seq")
local Sounds = require("../../gen/Sounds")
local StatUnit = require("../../world/meta/StatUnit")
local Strings = require("../../arc/util/Strings")
local Team = require("../../game/Team")
local TeamComp = require("./TeamComp")
local Time = require("../../arc/util/Time")

-- Num.f32, here so that the compiler puts it in place of each call: buildings make tens of thousands a tick.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local SystemCursor = Graphics.Cursor.SystemCursor

local BuildingComp = {}

export type Fields = {
	-- transient Tile tile, untyped: Tile and Building hold each other.
	tile: any,
	-- The block, set by create.
	block: any,
	cdump: number,
	rotation: number,
	lastAccessed: string?,
	visualLiquid: number,
	visibleFlagsHi: number,
	visibleFlagsLo: number,
	wasVisible: boolean,
	enabled: boolean,
	-- transient @Nullable Building lastDisabler: a Building, untyped while entities assemble.
	lastDisabler: any?,
	-- @Nullable modules, made by create.
	power: any?,
	items: any?,
	liquids: any?,
	efficiency: number,
	optionalEfficiency: number,
	potentialEfficiency: number,
	shouldConsumePower: boolean,
	healSuppressionTime: number,
	lastHealTime: number,
	suppressColor: any,
	lastDamageTime: number,
	timeScale: number,
	timeScaleDuration: number,
	dumpAccum: number,
	sleeping: boolean,
	sleepTime: number,
	initialized: boolean,
	wasDamaged: boolean,
	indexerBuildIndex: number,
	indexerBuildTypeIndex: number,
	-- What is kept of its neighbors, for dump and dumpLiquid, or false (Near).
	near: any,
}

BuildingComp.fields = {
	tile = nil,
	block = nil,
	cdump = 0,
	rotation = 0,
	lastAccessed = nil,
	visualLiquid = 0,
	visibleFlagsHi = 0,
	visibleFlagsLo = 0,
	wasVisible = false,
	enabled = true,
	lastDisabler = nil,
	power = nil,
	items = nil,
	liquids = nil,
	efficiency = 0,
	optionalEfficiency = 0,
	potentialEfficiency = 0,
	shouldConsumePower = false,
	healSuppressionTime = -1,
	lastHealTime = -1200,
	suppressColor = Pal.sapBullet,
	lastDamageTime = -300,
	timeScale = 1,
	timeScaleDuration = 0,
	-- Not in upstream: its Flow while it only passes its liquid on (LiquidFlow.luau), or false.
	pours = false,
	dumpAccum = 0,
	sleeping = false,
	sleepTime = 0,
	initialized = false,
	wasDamaged = false,
	indexerBuildIndex = 0,
	indexerBuildTypeIndex = 0,
	near = false,
} :: Fields

-- The buildings a proximity change touches, in the order the edges reach them (the header says why it is ordered).
local tmpTiles = OrderedSet.new()

local tempBuilds = Seq.new()
local teamChangeEvent = EventType.BuildTeamChangeEvent.new()
local bulletDamageEvent = EventType.BuildDamageEvent.new()

local TIME_TO_SLEEP = 60 * 1
BuildingComp.timeToSleep = TIME_TO_SLEEP
BuildingComp.recentDamageTime = 60 * 5
BuildingComp.sleepingEntities = 0

-- For a global of Vars that the host hasn't made.
local function missing(what: string): never
	error(`BuildingComp: {what} isn't set`, 3)
end

-- Vars, on first use: requiring it at load would run before the game state exists.
local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../../Vars")
	end
	return varsModule
end

local function rules(): any
	return vars().state.rules
end

local function world(): any
	local found = vars().world
	if found == nil then
		return missing("Vars.world")
	end
	return found
end

local function fogControl(): any
	local found = vars().fogControl
	if found == nil then
		return missing("Vars.fogControl")
	end
	return found
end

-- Modules that need Building, or load the content, required on first use.
local Call_: any, Edges_: any, Fx_: any
local function Call(): any
	Call_ = Call_ or (require :: any)("../../gen/Call")
	return Call_
end
local function Edges(): any
	Edges_ = Edges_ or (require :: any)("../../world/Edges")
	return Edges_
end
local function Fx(): any
	Fx_ = Fx_ or (require :: any)("../../content/Fx")
	return Fx_
end
local Damage_: any, Effect_: any, Puddles_: any, Rules_: any, UI_: any
local function Rules(): any
	Rules_ = Rules_ or (require :: any)("../../game/Rules")
	return Rules_
end
local function UI(): any
	UI_ = UI_ or (require :: any)("../../core/UI")
	return UI_
end
local function Damage(): any
	Damage_ = Damage_ or (require :: any)("../Damage")
	return Damage_
end
local function Effect(): any
	Effect_ = Effect_ or (require :: any)("../Effect")
	return Effect_
end
local function Puddles(): any
	Puddles_ = Puddles_ or (require :: any)("../Puddles")
	return Puddles_
end
local function blockClass(path: string): any
	return (require :: any)(path)
end

local function isBuilding(x: any): boolean
	return blockClass("../Building").instanceOf(x)
end

-- Its neighbors are others than before, or aren't what they were: forgets what is kept of them.
local function proximityChanged(entity: any)
	if entity.near then
		entity.near = false
	end
end
BuildingComp.proximityChanged = proximityChanged

-- Whether any building kept something since the last forgetKept.
local anyKept = false
-- What itemsTaken said, by block.
local taken: { [any]: { boolean } | false } = setmetatable({}, { __mode = "k" }) :: any

-- The blocks are others than before (DataPatcher, once for all that it changed), and what buildings keep of their neighbors goes by
-- what those take. Groups.build has only the buildings that update, and gates, which keep something too, don't.
function BuildingComp.forgetKept()
	local indexer = vars().indexer
	if indexer ~= nil then
		indexer.squares:expire()
	end
	table.clear(taken)
	if not anyKept then
		return
	end
	anyKept = false
	for _, team in Team.all do
		local data = vars().state.teams:getOrNull(team)
		if data ~= nil then
			for _, build in data.buildings.items do
				build:proximityChanged()
			end
		end
	end
end

-- Sets up all the necessary variables, but does not add this entity anywhere.
function BuildingComp.create(entity: any, block: any, team: Team.Team): any
	entity.block = block
	entity.team = team

	entity.health = block.health
	entity.maxHealth = block.health
	-- One that doesn't update has none (Building.construct).
	if block.update or entity.timerField ~= nil then
		entity.timerField = Interval.new(block.timers)
	end

	if block.hasItems then
		entity.items = ItemModule.new()
	end
	if block.hasLiquids then
		entity.liquids = LiquidModule.new()
	end
	if block.hasPower then
		entity.power = PowerModule.new()
		entity.power.graph:add(entity)
	end

	entity.initialized = true

	return entity
end

-- Sets this tile entity data to this and adds it if necessary.
function BuildingComp.init(entity: any, tile: any, team: Team.Team, shouldAdd: boolean, rotation: number): any
	if not entity.initialized then
		entity:create(tile:block(), team)
	else
		if entity.block.hasPower then
			entity.power.init = false
			--reinit power graph
			PowerGraph.new():add(entity)
		end
	end
	entity.proximity:clear()
	proximityChanged(entity)
	entity.rotation = rotation
	entity.tile = tile

	entity:set(tile:drawx(), tile:drawy())

	if shouldAdd then
		entity:add()

		local Vars = vars()
		if entity.block.ambientSound ~= Sounds.none and not Vars.headless and Vars.control ~= nil then
			Vars.control.sound:addAmbientSource(entity)
		end
	end

	entity:checkAllowUpdate()
	entity:created()

	return entity
end

function BuildingComp.add(entity: any)
	if entity.power ~= nil then
		entity.power.graph:checkAdd()
	end
end

function BuildingComp.tileX(entity: any): number
	return entity.tile.x
end

function BuildingComp.tileY(entity: any): number
	return entity.tile.y
end

--region io

-- What writeBase writes at once: its first nine bytes, and its last two.
local headBytes, lastBytes = buffer.create(9), buffer.create(2)
local room = ByteArrayOutputStream.room
-- writeFloat has one NaN.
local NAN_BYTES = bit32.byteswap(0x7fc00000)

function BuildingComp.writeBase(entity: any, write: any)
	local writeVisibility = rules().fog and (entity.visibleFlagsHi ~= 0 or entity.visibleFlagsLo ~= 0)

	local head, health = headBytes, entity.health
	-- as writeFloat, which has one NaN
	buffer.writef32(head, 0, health)
	local bits = if health == health then buffer.readu32(head, 0) else 0x7fc00000
	buffer.writeu32(head, 0, bit32.byteswap(bits))
	buffer.writeu8(head, 4, Integer.bor(entity.rotation, 0x80))
	buffer.writeu8(head, 5, entity.team.id)
	buffer.writeu8(head, 6, if writeVisibility then 4 else 3) -- version
	buffer.writeu8(head, 7, if entity.enabled then 1 else 0)
	-- write presence of items/power/liquids/cons, so removing/adding them does not corrupt future saves.
	buffer.writeu8(head, 8, entity:moduleBitmask())
	write:b(head, 0, 9)
	if entity.items ~= nil then
		entity.items:write(write)
	end
	if entity.power ~= nil then
		entity.power:write(write)
	end
	if entity.liquids ~= nil then
		entity.liquids:write(write)
	end

	-- write timescale if relevant
	if entity.timeScale ~= 1 then
		write:f(entity.timeScale)
		write:f(entity.timeScaleDuration)
	end

	if entity.lastDisabler ~= nil and entity.lastDisabler:isValid() then
		write:i(entity.lastDisabler:pos())
	end

	-- efficiency is written as two bytes to save space
	local last = lastBytes
	buffer.writeu8(last, 0, Num.toInt(f32(Mathf.clamp(entity.efficiency) * 255)))
	buffer.writeu8(last, 1, Num.toInt(f32(Mathf.clamp(entity.optionalEfficiency) * 255)))
	write:b(last, 0, 2)

	-- only write visibility when necessary, saving 8 bytes - implies new version
	if writeVisibility then
		write:l(entity.visibleFlagsHi, entity.visibleFlagsLo)
	end
end

function BuildingComp.readBase(entity: any, read: any)
	Idle.changed(entity)
	-- cap health by block health in case of nerfs
	entity.health = Num.min(read:f(), entity.block.health)
	local rot = read:b()
	entity.team = Team.get(read:b())

	entity.rotation = Integer.band(rot, 0x7F)
	local indexer = vars().indexer
	if indexer ~= nil and indexer.notifyHurt ~= nil then
		indexer:notifyHurt(entity)
	end

	local moduleBits = entity:moduleBitmask()
	local legacy = true
	local version = 0

	-- new version
	if Integer.band(rot, 0x80) ~= 0 then
		version = read:b() -- version of entity save
		if version >= 1 then
			local enabled = read:b() == 1
			if enabled ~= entity.enabled then
				entity.enabled = enabled
			end
		end

		-- get which modules should actually be read; this was added in version 2
		if version >= 2 then
			moduleBits = read:ub()
		end
		legacy = false
	end

	if Integer.band(moduleBits, 1) ~= 0 then
		local items = if entity.items == nil then ItemModule.new() else entity.items
		items:read(read, legacy)
	end
	if Integer.band(moduleBits, Integer.shl(1, 1)) ~= 0 then
		local power = if entity.power == nil then PowerModule.new() else entity.power
		power:read(read, legacy)
	end
	if Integer.band(moduleBits, Integer.shl(1, 2)) ~= 0 then
		local liquids = if entity.liquids == nil then LiquidModule.new() else entity.liquids
		liquids:read(read, legacy)
	end
	-- 1 << 3 is skipped (old consume module)
	if Integer.band(moduleBits, Integer.shl(1, 4)) ~= 0 then
		entity.timeScale = read:f()
		entity.timeScaleDuration = read:f()
	end
	if Integer.band(moduleBits, Integer.shl(1, 5)) ~= 0 then
		entity.lastDisabler = world():build(read:i())
	end

	-- unnecessary consume module read in version 2 and below
	if version <= 2 then
		read:bool()
	end

	-- version 3 has efficiency numbers instead of bools
	if version >= 3 then
		-- One that doesn't update has these from its class until they are others (Building.construct).
		local efficiency = f32(read:ub() / 255)
		local optional = f32(read:ub() / 255)
		if efficiency ~= entity.potentialEfficiency then
			entity.potentialEfficiency = efficiency
		end
		if efficiency ~= entity.efficiency then
			entity.efficiency = efficiency
		end
		if optional ~= entity.optionalEfficiency then
			entity.optionalEfficiency = optional
		end
	end

	-- version 4 has visibility flags
	if version == 4 then
		entity.visibleFlagsHi, entity.visibleFlagsLo = read:l()
	end
end

function BuildingComp.moduleBitmask(entity: any): number
	local bits = 0
	if entity.items ~= nil then
		bits = Integer.bor(bits, 1)
	end
	if entity.power ~= nil then
		bits = Integer.bor(bits, Integer.shl(1, 1))
	end
	if entity.liquids ~= nil then
		bits = Integer.bor(bits, Integer.shl(1, 2))
	end
	bits = Integer.bor(bits, Integer.shl(1, 3)) -- old consume module
	if entity.timeScale ~= 1 then
		bits = Integer.bor(bits, Integer.shl(1, 4))
	end
	if entity.lastDisabler ~= nil and entity.lastDisabler:isValid() then
		bits = Integer.bor(bits, Integer.shl(1, 5))
	end
	return bits
end

function BuildingComp.writeAll(entity: any, write: any)
	Idle.settled(entity)
	entity:writeBase(write)
	entity:write(write)
end

-- By class: writes one of its buildings as writeAllTo does, or returns false. For those whose fields are elsewhere (BeltFlow.luau).
BuildingComp.writers = {} :: { [any]: (entity: any, out: any) -> boolean }
local writers = BuildingComp.writers

-- The last health that was written, and its bytes: thousands of walls have the same. 0 may be -0.
local lastHealth, healthBytes = 0, 0

-- Not upstream's: writes a building's version and then writeAll, where `write` writes to a ByteArrayOutputStream: `out`. The same bytes, but
-- what every building has of writeBase goes straight into the stream's buffer. A map has tens of thousands of them, most of them walls.
function BuildingComp.writeAllTo(entity: any, write: any, out: any)
	if (entity.index__build or -1) >= 0 then
		Idle.settled(entity)
	end
	if rules().fog then
		write:b(entity:version())
		entity:writeAll(write)
		return
	end
	local writer = writers[getmetatable(entity) :: any]
	if writer ~= nil and writer(entity, out) then
		return
	end
	if entity.writeBase ~= BuildingComp.writeBase or entity.lastDisabler ~= nil then
		write:b(entity:version())
		entity:writeAll(write)
		return
	end
	local items, power, liquids, timeScale = entity.items, entity.power, entity.liquids, entity.timeScale
	local version = entity.version
	local at = room(out, 10)
	local buf, health = out.buf, entity.health
	if health ~= lastHealth or health == 0 then
		buffer.writef32(headBytes, 0, health)
		healthBytes = if health == health then bit32.byteswap(buffer.readu32(headBytes, 0)) else NAN_BYTES
		lastHealth = health
	end
	buffer.writeu8(buf, at, if version == BuildingComp.version then 0 else version(entity))
	buffer.writeu32(buf, at + 1, healthBytes)
	-- Its rotation with 0x80, its team, the version of this, and whether it is enabled.
	buffer.writeu32(
		buf,
		at + 5,
		entity.rotation % 128 + 128 + entity.team.id * 256 + (if entity.enabled then 16973824 else 196608)
	)
	-- moduleBitmask()
	buffer.writeu8(
		buf,
		at + 9,
		8
			+ (if items ~= nil then 1 else 0)
			+ (if power ~= nil then 2 else 0)
			+ (if liquids ~= nil then 4 else 0)
			+ (if timeScale ~= 1 then 16 else 0)
	)
	if items ~= nil then
		items:writeTo(out)
	end
	if power ~= nil then
		power:writeTo(out)
	end
	if liquids ~= nil then
		liquids:writeTo(out)
	end
	if timeScale ~= 1 then
		write:f(timeScale)
		write:f(entity.timeScaleDuration)
	end
	local efficiency, optional = entity.efficiency, entity.optionalEfficiency
	at = room(out, 2)
	-- 0 and 1 are what nearly all have.
	buffer.writeu16(
		out.buf,
		at,
		(if efficiency == 0 then 0 elseif efficiency == 1 then 255 else Num.toInt(f32(Mathf.clamp(efficiency) * 255)))
			+ (
				if optional == 0
					then 0
					elseif optional == 1 then 65280
					else Num.toInt(f32(Mathf.clamp(optional) * 255)) * 256
			)
	)
	if entity.write ~= BuildingComp.write then
		entity:write(write)
	end
end

function BuildingComp.readAll(entity: any, read: any, revision: number)
	entity:readBase(read)
	entity:read(read, revision)
end

-- writeSync is writeAll: with genio = false there is no generated sync body.
function BuildingComp.writeSync(entity: any, write: any)
	entity:writeAll(write)
end

-- readSync is readAll, likewise.
function BuildingComp.readSync(entity: any, read: any, revision: number)
	entity:readAll(read, revision)
end

-- @CallSuper: overriden by subclasses!
function BuildingComp.write(_entity: any, _write: any) end

-- @CallSuper: overriden by subclasses!
function BuildingComp.read(_entity: any, _read: any, _revision: number) end

--endregion
--region utility methods

function BuildingComp.isDiscovered(entity: any, viewer: any): boolean
	local tile = entity.tile
	if rules().limitMapArea and world():getDarkness(tile.x, tile.y) >= 3 then
		return false
	end

	if viewer == nil or not rules().staticFog or not rules().fog then
		return true
	end
	local fog = fogControl()
	if entity.block.size <= 2 then
		return fog:isDiscovered(viewer, tile.x, tile.y)
	else
		local s = entity.block.size // 2
		return fog:isDiscovered(viewer, tile.x, tile.y)
			or fog:isDiscovered(viewer, tile.x - s, tile.y - s)
			or fog:isDiscovered(viewer, tile.x - s, tile.y + s)
			or fog:isDiscovered(viewer, tile.x + s, tile.y + s)
			or fog:isDiscovered(viewer, tile.x + s, tile.y - s)
	end
end

-- What addPlan requires, kept: a base that falls comes there for each building, and under Lune each call of require reads the disk.
local BlockPlan: any, ConstructBlock: any = nil, nil

function BuildingComp.addPlan(entity: any, checkPrevious: boolean, ignoreConditions: boolean?)
	local block, team, tile = entity.block, entity.team, entity.tile
	if
		not ignoreConditions
		and (
			not block.rebuildable
			or (team == rules().defaultTeam and vars().state:isCampaign() and not block:isVisible())
		)
	then
		return
	end

	local overrideConfig: any = nil
	local toAdd = block

	ConstructBlock = ConstructBlock or blockClass("../../world/blocks/ConstructBlock")
	if ConstructBlock.instanceOf(block) then
		-- update block to reflect the fact that something was being constructed
		if entity.current ~= nil and entity.current:synthetic() and entity.wasConstructing then
			toAdd = entity.current
			overrideConfig = entity.lastConfig
		else
			-- otherwise this was a deconstruction that was interrupted, don't want to rebuild that
			return
		end
	end

	local data = team:data()

	if checkPrevious and data.plans:has(tile.x, tile.y) then
		-- remove existing blocks that have been placed here.
		-- painful O(n) iteration + copy
		for i = 0, data.plans.size - 1 do
			local b = data.plans:get(i)
			if b.x == tile.x and b.y == tile.y then
				data.plans:removeIndex(i)
				break
			end
		end
	end

	BlockPlan = BlockPlan or (require :: any)("../../game/Teams").BlockPlan
	local config = overrideConfig
	if config == nil then
		config = entity:config()
	end
	Idle.settled(entity)
	data.plans:addFirst(BlockPlan.new(tile.x, tile.y, Num.int16(entity.rotation), toAdd, config))
end

function BuildingComp.findClosestEdge(entity: any, to: any, solid: (any) -> boolean): any
	if to == nil then
		return nil
	end
	-- dst2 between them, written out: a crowd that attacks asks it in each update.
	local best: any = nil
	local mindst = math.huge
	local tiles, tile, tilesize = world(), entity.tile, vars().tilesize
	local x, y, atx, aty = tile.x, tile.y, to:getX(), to:getY()
	for _, point in Edges().getEdges(entity.block.size) do
		local other = tiles:tile(x + point.x, y + point.y)
		if other ~= nil then
			local offset = other.blockField.offset
			local away = vector.create(other.x * tilesize + offset - atx, other.y * tilesize + offset - aty, 0)
			local square = away * away
			local dst2 = vector.create(square.x + square.y, 0).x
			if dst2 < mindst and not solid(other) then
				best = other
				mindst = dst2
			end
		end
	end
	return best
end

-- Configure with the current, local player.
function BuildingComp.configure(entity: any, value: any)
	-- save last used config
	entity.block.lastConfig = value
	Call().tileConfig(vars().player, entity, value)
end

-- Configure from a server.
function BuildingComp.configureAny(entity: any, value: any)
	Call().tileConfig(nil, entity, value)
end

-- Deselect this tile from configuration.
function BuildingComp.deselect(entity: any)
	if not vars().headless then
		local config = vars().control.input.config
		if config:getSelected() == entity then
			config:hideConfig()
		end
	end
end

-- Called clientside when the client taps a block to config. Returns whether the configuration UI should be shown.
function BuildingComp.configTapped(_entity: any): boolean
	return true
end

function BuildingComp.calculateHeat(entity: any, sideHeat: { number }, cameFrom: any?): number
	for i = 1, #sideHeat do
		sideHeat[i] = 0
	end
	if cameFrom ~= nil then
		cameFrom:clear()
	end

	local HeatConductor = blockClass("../../world/blocks/heat/HeatConductor")
	local heat = 0
	local x, y, block = entity.x, entity.y, entity.block

	for _, build in entity.proximity do
		if build ~= nil and build.team == entity.team and build[HeatBlock] then
			local isConductor = HeatConductor.instanceOf(build.block)
			local split = isConductor and build.block.splitHeat
			-- non-routers must face us, routers must face away - next to a redirector, they're forced to face away due
			-- to cycles anyway
			if
				not build.block.rotate
				or (not split and (entity:relativeTo(build) + 2) % 4 == build.rotation)
				or (split and entity:relativeTo(build) ~= build.rotation)
			then --TODO hacky
				-- if there's a cycle, ignore its heat
				if not (isConductor and build.cameFrom:contains(entity.id)) then
					-- x/y coordinate difference across point of contact
					local diff = f32(Num.min(math.abs(f32(build.x - x)), math.abs(f32(build.y - y))) / vars().tilesize)
					-- number of points that this block had contact with
					local contactPoints = math.min(
						Num.toInt(f32(f32(f32(block.size / 2) + f32(build.block.size / 2)) - diff)),
						math.min(build.block.size, block.size)
					)

					-- heat is distributed across building size
					local add = f32(f32(build:heat() / build.block.size) * contactPoints)
					if split then
						-- heat routers split heat across 3 surfaces
						add = f32(add / 3)
					end

					local side = Mathf.modInt(entity:relativeTo(build), 4) + 1
					sideHeat[side] = f32(sideHeat[side] + add)
					heat = f32(heat + add)
				end

				-- register traversed cycles
				if cameFrom ~= nil then
					cameFrom:add(build.id)
					if isConductor then
						cameFrom:addAll(build.cameFrom)
					end
				end

				-- massive hack but I don't really care anymore
				if isConductor then
					build:updateHeat()
				end
			end
		end
	end
	return heat
end

-- Sets the time scale of the building to the given intensity, unless it's above that value
function BuildingComp.applyBoost(entity: any, intensity: number, duration: number)
	if not entity.block.canOverdrive then
		return
	end
	-- one that rests, rests on
	Idle.boosted(entity)
	if intensity > entity.timeScale then
		Idle.faster(entity, intensity)
	end
	-- do not refresh time scale when getting a lower intensity
	if intensity >= f32(entity.timeScale - f32(0.001)) then
		entity.timeScaleDuration = Num.max(entity.timeScaleDuration, duration)
	end
	entity.timeScale = Num.max(entity.timeScale, intensity)
	Idle.lasts(entity)
end

-- Sets the time scale of the building to the given intensity, unless it's below that value
function BuildingComp.applySlowdown(entity: any, intensity: number, duration: number)
	Idle.wake(entity)
	-- do not refresh time scale when getting a higher intensity
	if intensity <= f32(entity.timeScale + f32(0.001)) then
		entity.timeScaleDuration = Num.max(entity.timeScaleDuration, duration)
	end
	entity.timeScale = Num.min(entity.timeScale, intensity)
end

function BuildingComp.applyHealSuppression(entity: any, amount: number, suppressColor: any?)
	Idle.changed(entity)
	entity.healSuppressionTime = Num.max(entity.healSuppressionTime, f32(Time.time + amount))
	entity.suppressColor = if suppressColor == nil then Pal.sapBullet else suppressColor
end

function BuildingComp.isHealSuppressed(entity: any): boolean
	return entity.block.suppressable and Time.time <= entity.healSuppressionTime
end

function BuildingComp.recentlyHealed(entity: any)
	entity.lastHealTime = Time.time
end

function BuildingComp.wasRecentlyHealed(entity: any, duration: number): boolean
	return f32(entity.lastHealTime + duration) >= Time.time
end

function BuildingComp.wasRecentlyDamaged(entity: any): boolean
	return f32(entity.lastDamageTime + BuildingComp.recentDamageTime) >= Time.time
end

function BuildingComp.eachEdge(entity: any, cons: (any) -> ())
	for _, edge in entity.block:getEdges() do
		local other = world():tile(entity.tile.x + edge.x, entity.tile.y + edge.y)
		if other ~= nil then
			cons(other)
		end
	end
end

-- nearby(dx, dy): the building at an offset. nearby(rotation): the one next to the tile in a direction.
function BuildingComp.nearby(entity: any, a: number, b: number?): any
	local tile = entity.tile
	if b ~= nil then
		return world():build(tile.x + a, tile.y + b)
	end
	if a == 0 then
		return world():build(tile.x + 1, tile.y)
	elseif a == 1 then
		return world():build(tile.x, tile.y + 1)
	elseif a == 2 then
		return world():build(tile.x - 1, tile.y)
	elseif a == 3 then
		return world():build(tile.x, tile.y - 1)
	end
	return nil
end

-- relativeTo(cx, cy) and relativeTo(tile): from this building's tile. relativeTo(build): from its center.
function BuildingComp.relativeTo(entity: any, a: any, b: number?): number
	if b ~= nil then
		return entity.tile:absoluteRelativeTo(a, b)
	end
	if a.floorField ~= nil then
		return entity:relativeTo(a.x, a.y)
	end
	local x, y = entity.x, entity.y
	if math.abs(f32(x - a.x)) > math.abs(f32(y - a.y)) then
		if x <= f32(a.x - 1) then
			return 0
		end
		if x >= f32(a.x + 1) then
			return 2
		end
	else
		if y <= f32(a.y - 1) then
			return 1
		end
		if y >= f32(a.y + 1) then
			return 3
		end
	end
	return -1
end

function BuildingComp.relativeToEdge(entity: any, other: any): number
	return entity:relativeTo(Edges().getFacingEdge(other, entity.tile))
end

local function side(entity: any, turn: number): any
	local trns = entity.block.size // 2 + 1
	local d = Geometry.d4(entity.rotation + turn)
	return entity:nearby(d.x * trns, d.y * trns)
end

-- Multiblock front.
function BuildingComp.front(entity: any): any
	return side(entity, 0)
end

-- Multiblock back.
function BuildingComp.back(entity: any): any
	return side(entity, 2)
end

-- Multiblock left.
function BuildingComp.left(entity: any): any
	return side(entity, 1)
end

-- Multiblock right.
function BuildingComp.right(entity: any): any
	return side(entity, 3)
end

-- Any class that overrides this method and changes the value must call Vars.fogControl.forceUpdate(team).
function BuildingComp.fogRadius(entity: any): number
	return entity.block.fogRadius
end

function BuildingComp.pos(entity: any): number
	return entity.tile:pos()
end

function BuildingComp.rotdeg(entity: any): number
	return entity.rotation * 90
end

-- The preferred rotation of the main texture region to be drawn.
function BuildingComp.drawrot(entity: any): number
	return if entity.block.rotate and entity.block.rotateDraw then entity.rotation * 90 else 0
end

function BuildingComp.floor(entity: any): any
	return entity.tile:floor()
end

function BuildingComp.interactable(entity: any, team: any): boolean
	return vars().state.teams:canInteract(team, entity.team)
end

-- The building's 'warmup', a smooth value from 0 to 1. Usually used for crafters and things that need to spin up
-- before reaching full efficiency. Many blocks will just return 0.
function BuildingComp.warmup(_entity: any): number
	return 0
end

-- Total time this block has been producing something; non-crafter blocks usually return Time.time.
function BuildingComp.totalProgress(_entity: any): number
	return Time.time
end

function BuildingComp.progress(_entity: any): number
	return 0
end

-- Whether this block is allowed to update based on team/environment.
function BuildingComp.allowUpdate(entity: any): boolean
	local r, block, tile = rules(), entity.block, entity.tile
	return entity.team ~= Team.derelict
		and block:supportsEnv(r.env)
		-- check if outside map limit (privileged blocks are exempt)
		and (
			tile:isEditorTile()
			or block.privileged
			or not r.limitMapArea
			or not r.disableOutsideArea
			or Rect.contains(r.limitX, r.limitY, r.limitWidth, r.limitHeight, tile.x, tile.y)
		)
end

function BuildingComp.inMapArea(entity: any): boolean
	local r = rules()
	local ts = vars().tilesize
	return not r.limitMapArea
		or Rect.contains(r.limitX * ts, r.limitY * ts, r.limitWidth * ts, r.limitHeight * ts, entity.x, entity.y)
end

function BuildingComp.status(entity: any): any
	if not entity.enabled then
		return BlockStatus.logicDisable
	end

	if not entity:shouldConsume() then
		return BlockStatus.noOutput
	end

	if entity.efficiency <= 0 or not entity:productionValid() then
		return BlockStatus.noInput
	end

	return if (vars().state.tick / 30) % 1 < entity.efficiency then BlockStatus.active else BlockStatus.noInput
end

-- Call when nothing is happening to the entity. This increments the internal sleep timer.
function BuildingComp.sleep(entity: any)
	entity.sleepTime = f32(entity.sleepTime + Time.delta)
	if not entity.sleeping and entity.sleepTime >= TIME_TO_SLEEP then
		entity:remove()
		entity.sleeping = true
		BuildingComp.sleepingEntities += 1
	end
end

-- Call when this entity is updating. This wakes it up.
function BuildingComp.noSleep(entity: any)
	-- a building that never slept has no sleepTime of its own (Building.luau)
	if entity.sleepTime ~= 0 then
		entity.sleepTime = 0
	end
	if entity.sleeping then
		entity:add()
		entity.sleeping = false
		BuildingComp.sleepingEntities -= 1
	end
end

-- Returns the version of this Building IO code.
function BuildingComp.version(_entity: any): number
	return 0
end

--endregion
--region handler methods

-- Whether the player can select (but not actually control) this building.
function BuildingComp.canControlSelect(_entity: any, _player: any): boolean
	return false
end

-- Called when a player control-selects this building - not called for ControlBlock subclasses.
function BuildingComp.onControlSelect(_entity: any, _player: any) end

-- Called when this building receives a position command. Requires a commandable block.
function BuildingComp.onCommand(_entity: any, _target: any) end

-- The position that this block points to for commands, or nil.
function BuildingComp.getCommandPosition(_entity: any): any
	return nil
end

-- Removes the unit from the world, gives it a new id and hands grabber its UnitPayload.
function BuildingComp.handleUnitPayload(_entity: any, unit: any, grabber: (any) -> ())
	Fx().spawn:at(unit)

	if unit:isPlayer() then
		unit:getPlayer():clearUnit()
	end

	unit:remove()

	--needs new ID as it is now a payload
	local function renew()
		unit.id = (require :: any)("../EntityGroup").nextId()
	end
	if vars().net:client() then
		renew()
	elseif Core.app ~= nil then
		--server-side, this needs to be delayed until next frame because otherwise the packets sent out right after this event would have the wrong unit ID, leading to ghosts
		Core.app:post(renew)
	else
		Time.run(0, renew)
	end

	grabber((require :: any)("../../world/blocks/payloads/UnitPayload").new(unit))
	Fx().unitDrop:at(unit)
end

function BuildingComp.canWithdraw(_entity: any): boolean
	return true
end

function BuildingComp.canUnload(entity: any): boolean
	return entity.block.unloadable
end

function BuildingComp.canResupply(entity: any): boolean
	return entity.block.allowResupply
end

function BuildingComp.payloadCheck(entity: any, conveyorRotation: number): boolean
	return entity.block.rotate and (entity.rotation + 2) % 4 == conveyorRotation
end

-- Called when an unloader takes an item.
function BuildingComp.itemTaken(_entity: any, _item: any) end

function BuildingComp.allowDeposit(entity: any): boolean
	return entity.block.alwaysAllowDeposit or not rules().onlyDepositCore
end

-- Called when this block is dropped as a payload.
function BuildingComp.dropped(_entity: any) end

-- This is for logic blocks.
function BuildingComp.handleString(_entity: any, _value: any) end

function BuildingComp.created(_entity: any) end

-- Whether this block is currently "active" and should be consuming requirements.
function BuildingComp.shouldConsume(entity: any): boolean
	return entity.enabled
end

function BuildingComp.productionValid(_entity: any): boolean
	return true
end

-- Whether this building is currently "burning" a trigger consumer (an item) - if true, valid() on those will return
-- true.
function BuildingComp.consumeTriggerValid(_entity: any): boolean
	return false
end

function BuildingComp.getPowerProduction(_entity: any): number
	return 0
end

-- Returns the amount of items this block can accept.
function BuildingComp.acceptStack(entity: any, item: any, amount: number, source: any): number
	if entity:acceptItem(entity, item) and entity.block.hasItems and (source == nil or source.team == entity.team) then
		return math.min(entity:getMaximumAccepted(item) - entity.items:get(item), amount)
	else
		return 0
	end
end

function BuildingComp.getMaximumAccepted(entity: any, _item: any): number
	return entity.block.itemCapacity
end

-- Remove a stack from this inventory, and return the amount removed.
function BuildingComp.removeStack(entity: any, item: any, amount: number): number
	if entity.items == nil then
		return 0
	end
	amount = math.min(amount, entity.items:get(item))
	entity:noSleep()
	entity.items:remove(item, amount)
	return amount
end

-- Handle a stack input.
function BuildingComp.handleStack(entity: any, item: any, amount: number, _source: any)
	entity:noSleep()
	entity.items:add(item, amount)
end

-- Returns offset for stack placement.
function BuildingComp.getStackOffset(_entity: any, _item: any, _trns: any) end

function BuildingComp.acceptPayload(_entity: any, _source: any, _payload: any): boolean
	return false
end

function BuildingComp.handlePayload(_entity: any, _source: any, _payload: any) end

-- Tries moving a payload forwards. Returns whether the payload was moved successfully.
function BuildingComp.movePayload(entity: any, todump: any): boolean
	local trns = entity.block.size // 2 + 1
	local d = Geometry.d4(entity.rotation)
	local next = entity.tile:nearby(d.x * trns, d.y * trns)

	if
		next ~= nil
		and next.build ~= nil
		and next.build.team == entity.team
		and next.build:acceptPayload(entity, todump)
	then
		next.build:handlePayload(entity, todump)
		return true
	end

	return false
end

-- Tries dumping a payload to any adjacent block. Returns whether the payload was moved successfully.
function BuildingComp.dumpPayload(entity: any, todump: any): boolean
	local proximity = entity.proximity
	if proximity.size == 0 then
		return false
	end

	local dump = entity.cdump

	local i = 0
	while i < proximity.size do
		local other = proximity:get((i + dump) % proximity.size)

		if other:acceptPayload(entity, todump) then
			other:handlePayload(entity, todump)
			entity:incrementDump(proximity.size)
			return true
		end

		entity:incrementDump(proximity.size)
		i += 1
	end

	return false
end

function BuildingComp.canBeReplaced(entity: any, other: any): boolean
	return other:canReplace(entity.block)
end

function BuildingComp.handleItem(entity: any, _source: any, item: any)
	entity.items:add(item, 1)
end

function BuildingComp.acceptItem(entity: any, _source: any, item: any): boolean
	return entity.block:consumesItem(item) and entity.items:get(item) < entity:getMaximumAccepted(item)
end

function BuildingComp.acceptLiquid(entity: any, _source: any, liquid: any): boolean
	return entity.block.hasLiquids and entity.block:consumesLiquid(liquid)
end
Idle.acceptingLiquid(BuildingComp.acceptLiquid)

function BuildingComp.handleLiquid(entity: any, _source: any, liquid: any, amount: number)
	entity.liquids:add(liquid, amount)
end

-- What a building keeps of its neighbors, in its field `near`, until one comes or goes: most of them can never take what it has.
-- proximityChanged forgets it, and so does a patch (forgetKept). What else decides is asked for each time: how much
-- both hold, and acceptItem and acceptLiquid where a class has its own.
--
-- By a liquid's slot, those that dumpLiquid may give it, by "takers", those that dump may give any item, and by a name of its own what
-- a class keeps besides (OverflowGate, Unloader). Each list is one
-- array, since every table more that an update reads has to come from memory: the size of proximity, and then for each of them
-- its place in proximity, from 0 and ascending, the building, and
--   of drains: its liquids, or false if getLiquidDestination says where they go; its capacity; and whether it takes all of
--   this liquid without being asked, as Building's acceptLiquid does for a block that consumes it;
--   of takers: what itemsWanted says of it.
--
-- By "power" it is the neighbors alone that power goes to (conductorsOf).
type Near = { [any]: { any } }
local DRAIN, TAKER = 5, 4
BuildingComp.DRAIN, BuildingComp.TAKER = DRAIN, TAKER

-- For a class with an acceptItem of its own that takes no more than some items, however much it holds: which, by the item's slot, or false
-- for any (ItemTurret, UnitFactory, ItemBridge). It goes by the block alone, and is asked once for each: a base that is new asks for
-- thousands of buildings in one tick.
BuildingComp.itemsTaken = false

-- What is kept of which items a building takes, for takesItem. First by the item's slot what it may take at all, or false if anything, or
-- nil if it takes nothing, ever. Second how much it holds at most if that is all that acceptItem goes by, true if getMaximumAccepted
-- says how much, or false if acceptItem has to be asked.
function BuildingComp.itemsWanted(other: any): (any, any)
	local plain = other.acceptItem == BuildingComp.acceptItem
	if not plain and not other.itemsTaken then
		return false, false
	end
	local block = other.block
	local filter = block.itemFilter
	if not plain then
		filter = taken[block]
		if filter == nil then
			filter = other:itemsTaken()
			taken[block] = filter
		end
	end
	if not filter then
		return false, false
	elseif table.find(filter, true) == nil then
		return nil, false
	elseif not plain then
		return filter, false
	end
	return filter, if other.getMaximumAccepted == BuildingComp.getMaximumAccepted then block.itemCapacity else true
end

-- other:acceptItem(entity, item), by what itemsWanted said of it.
local function takesItem(entity: any, other: any, filter: any, most: any, item: any, slot: number): boolean
	if filter and not filter[slot] then
		return false
	elseif not most then
		return other:acceptItem(entity, item)
	end
	return other.items.items[slot] < (if most == true then other:getMaximumAccepted(item) else most)
end
BuildingComp.takesItem = takesItem

-- Marks a class whose canDump and canDumpLiquid go by neither what is given nor anything that changes without
-- proximityChanged (ItemBridge). They are asked once, for what is kept.
BuildingComp.keepsDump = false

local function keepNear(entity: any, key: any, list: { any }): { any }
	local near: Near = entity.near
	if not near then
		near = {}
		entity.near = near
		anyKept = true
	end
	near[key] = list
	return list
end
BuildingComp.keepNear = keepNear

local function drainsOf(entity: any, liquid: any): { any }
	local proximity, keeps = entity.proximity, entity.keepsDump
	local drains: { any } = { proximity.size }
	for i = 1, proximity.size do
		local other = proximity.items[i]
		local block, module = other.block, other.liquids
		local plain = other.acceptLiquid == BuildingComp.acceptLiquid
		if other.getLiquidDestination ~= BuildingComp.getLiquidDestination then
			module = false
		elseif
			module == nil
			or not block.hasLiquids
			or (plain and not block:consumesLiquid(liquid))
			or (keeps and not entity:canDumpLiquid(other, liquid))
		then
			continue
		end
		table.insert(drains, i - 1)
		table.insert(drains, other)
		table.insert(drains, module)
		table.insert(drains, block.liquidCapacity)
		table.insert(drains, plain)
	end
	return keepNear(entity, liquid.id + 1, drains)
end
BuildingComp.drainsOf = drainsOf

local function takersOf(entity: any): { any }
	local proximity, keeps = entity.proximity, entity.keepsDump
	local takers: { any } = { proximity.size }
	for i = 1, proximity.size do
		local other = proximity.items[i]
		local filter, most = BuildingComp.itemsWanted(other)
		if filter == nil then
			continue
		end
		if keeps and not entity:canDump(other, nil) then
			continue
		end
		table.insert(takers, i - 1)
		table.insert(takers, other)
		table.insert(takers, filter)
		table.insert(takers, most)
	end
	return keepNear(entity, "takers", takers)
end
BuildingComp.takersOf = takersOf

--TODO entire liquid system is awful
-- scaling is 2 when left out. outputDir is the output liquid direction relative to rotation, or -1 to use any
-- direction.
-- Not in upstream: returns whether any went anywhere, which it will again (idleFor).
function BuildingComp.dumpLiquid(entity: any, liquid: any, scaling: number?, outputDir: number?): boolean
	local liquids, slot = entity.liquids, liquid.id + 1
	local held = liquids.liquids[slot]
	if held <= f32(0.0001) then
		return false
	end

	local Vars = varsModule or vars()
	local r = Vars.state.rules
	if r.sector ~= nil and not liquid.unlocked and entity.team == r.defaultTeam and not Vars.net:client() then
		liquid:unlock()
	end

	local near = entity.near
	local drains: { any } = near and near[slot] or drainsOf(entity, liquid)
	local size, count = drains[1], #drains
	if size == 0 then
		return false
	end
	-- Upstream moves cdump on by one for each neighbor (incrementDump), which brings it back to where it was.
	local first = entity.cdump
	if first >= size then
		first %= size
		entity.cdump = first
	end
	if count == 1 then
		return false
	end
	-- They are asked from there on, all the way round.
	local at = 2
	while drains[at] < first do
		at += DRAIN
		if at > count then
			at = 2
			break
		end
	end

	local flows = false
	local capacity = entity.block.liquidCapacity
	local fract = f32(held / capacity)
	for _ = 2, count, DRAIN do
		local other, module, most, takes = drains[at + 1], drains[at + 2], drains[at + 3], drains[at + 4]
		at += DRAIN
		if at > count then
			at = 2
		end
		if module and fract <= f32(module.liquids[slot] / most) then
			-- what most of them come to
			continue
		end
		if outputDir ~= nil and outputDir ~= -1 and (outputDir + entity.rotation) % 4 ~= entity:relativeTo(other) then
			continue
		end
		local leads = not module
		if leads then
			other = other:getLiquidDestination(entity, liquid)
			module = if other ~= nil then other.liquids else nil
			if module == nil or not other.block.hasLiquids then
				continue
			end
			most, takes = other.block.liquidCapacity, false
		end

		local there = module.liquids[slot]
		local ofract = f32(there / most)
		if ofract < fract then
			local canDump = entity.canDumpLiquid
			if
				canDump ~= BuildingComp.canDumpLiquid
				and (leads or not entity.keepsDump)
				and not canDump(entity, other, liquid)
			then
				continue
			end
			-- transferLiquid
			local flow = f32(most - there)
			local amount = f32(f32(f32(fract - ofract) * capacity) / (scaling or 2))
			if amount < flow then
				flow = amount
			end
			if takes or other:acceptLiquid(entity, liquid) then
				if other.handleLiquid == BuildingComp.handleLiquid then
					module:add(liquid, flow)
				else
					other:handleLiquid(entity, liquid, flow)
				end
				liquids:remove(liquid, flow)
				fract = f32(liquids.liquids[slot] / capacity)
				flows = true
			end
		end
	end
	return flows
end

function BuildingComp.canDumpLiquid(_entity: any, _to: any, _liquid: any): boolean
	return true
end

function BuildingComp.transferLiquid(entity: any, next: any, amount: number, liquid: any)
	local flow = Num.min(f32(next.block.liquidCapacity - next.liquids:get(liquid)), amount)

	if next:acceptLiquid(entity, liquid) then
		next:handleLiquid(entity, liquid, flow)
		entity.liquids:remove(liquid, flow)
	end
end

function BuildingComp.moveLiquidForward(entity: any, leaks: boolean, liquid: any): number
	local next = entity.tile:nearby(entity.rotation)

	if next == nil then
		return 0
	end

	if next.build ~= nil then
		return entity:moveLiquid(next.build, liquid)
	elseif leaks and not next:block().solid and not next:block().hasLiquids then
		local leakAmount = f32(entity.liquids:get(liquid) / 1.5)
		Puddles().deposit(next, entity.tile, liquid, leakAmount, true, true)
		entity.liquids:remove(liquid, leakAmount)
	end
	return 0
end

function BuildingComp.moveLiquid(entity: any, next: any, liquid: any): number
	if next == nil then
		return 0
	end

	next = next:getLiquidDestination(entity, liquid)

	local block, liquids = entity.block, entity.liquids
	if next.team == entity.team and next.block.hasLiquids and liquids:get(liquid) > 0 then
		local ofract = f32(next.liquids:get(liquid) / next.block.liquidCapacity)
		local fract = f32(f32(liquids:get(liquid) / block.liquidCapacity) * block.liquidPressure)
		local flow = Num.min(f32(Mathf.clamp(f32(fract - ofract)) * block.liquidCapacity), liquids:get(liquid))
		flow = Num.min(flow, f32(next.block.liquidCapacity - next.liquids:get(liquid)))

		if flow > 0 and ofract <= fract and next:acceptLiquid(entity, liquid) then
			next:handleLiquid(entity, liquid, flow)
			liquids:remove(liquid, flow)
			return flow
			-- handle reactions between different liquid types
		elseif
			not next.block:consumesLiquid(liquid)
			and f32(next.liquids:currentAmount() / next.block.liquidCapacity) > f32(0.1)
			and fract > f32(0.1)
		then
			--TODO !IMPORTANT! uses current(), which is 1) wrong for multi-liquid blocks and 2) causes unwanted reactions,
			-- e.g. hydrogen + slag in pump
			--TODO these are incorrect effect positions
			local fx, fy = f32(f32(entity.x + next.x) / 2), f32(f32(entity.y + next.y) / 2)

			local other = next.liquids:current()
			if other.blockReactive and liquid.blockReactive then
				--TODO liquid reaction handler for extensibility
				if
					(other.flammability > f32(0.3) and liquid.temperature > f32(0.7))
					or (liquid.flammability > f32(0.3) and other.temperature > f32(0.7))
				then
					entity:damageContinuous(1)
					next:damageContinuous(1)
					if Mathf.chanceDelta(0.1) then
						Fx().fire:at(fx, fy)
					end
				elseif
					(liquid.temperature > f32(0.7) and other.temperature < f32(0.55))
					or (other.temperature > f32(0.7) and liquid.temperature < f32(0.55))
				then
					liquids:remove(liquid, Num.min(liquids:get(liquid), f32(f32(0.7) * Time.delta)))
					if Mathf.chanceDelta(f32(0.2)) then
						Fx().steam:at(fx, fy)
					end
				end
			end
		end
	end
	return 0
end

function BuildingComp.getLiquidDestination(entity: any, _from: any, _liquid: any): any
	return entity
end

function BuildingComp.getPayload(_entity: any): any
	return nil
end

-- Tries to take the payload. Returns nil if no payload is present.
function BuildingComp.takePayload(_entity: any): any
	return nil
end

function BuildingComp.getPayloads(_entity: any): any?
	return nil
end

-- Hands the item to the next neighbor that takes it, moving the dump on as it looks. Returns whether one did.
local function give(entity: any, item: any): boolean
	local size = entity.proximity.size
	if size == 0 then
		return false
	end
	local near = entity.near
	local takers: { any } = near and near.takers or takersOf(entity)
	-- Upstream moves cdump on by one for each neighbor it asks (incrementDump). As dump() does, this asks only those that could take something.
	local first, count = entity.cdump % size, #takers
	local slot, canDump = item.id + 1, entity.canDump
	local asks = canDump ~= BuildingComp.canDump and not entity.keepsDump
	local at = 2
	while at <= count and takers[at] < first do
		at += TAKER
	end
	for _ = 2, count, TAKER do
		if at > count then
			at = 2
		end
		local other = takers[at + 1]
		if
			takesItem(entity, other, takers[at + 2], takers[at + 3], item, slot)
			and (not asks or canDump(entity, other, item))
		then
			entity.cdump = (takers[at] + 1) % size
			other:handleItem(entity, item)
			return true
		end
		at += TAKER
	end
	entity.cdump = first
	return false
end

-- Tries to put this item into a nearby container, if there are no available containers, it gets added to the block's
-- inventory.
function BuildingComp.offload(entity: any, item: any)
	entity:produced(item, 1)
	if not give(entity, item) then
		entity:handleItem(entity, item)
	end
end

-- Tries to put this item into a nearby container. Returns success. Unlike offload(), this method does not change the
-- block inventory.
function BuildingComp.put(entity: any, item: any): boolean
	return give(entity, item)
end

function BuildingComp.produced(entity: any, item: any, amount: number?)
	local r = rules()
	if r.sector ~= nil and entity.team == r.defaultTeam then
		r.sector.info:handleProduction(item, if amount == nil then 1 else amount)

		if not vars().net:client() then
			item:unlock()
		end
	end
end

-- Dumps any item with an accumulator. May dump multiple times per frame. Use with care.
-- Not in upstream: the second result is whether it ended because nobody takes anything (waitsForTakers).
function BuildingComp.dumpAccumulate(entity: any, item: any?): (boolean, boolean)
	local res, refused = false, false
	local accum = f32(entity.dumpAccum + f32(Time.delta * entity.timeScale))
	if accum >= 1 then
		-- Once nobody takes anything, nobody does until something changes: the rest of the dumps would ask in vain.
		repeat
			if not refused then
				entity.dumpAccum = accum
				refused = not entity:dump(item)
				res = res or not refused
			end
			accum = f32(accum - 1)
		until accum < 1
	end
	entity.dumpAccum = accum
	return res, refused
end

-- For idleFor, right after a dump that nobody took anything of: what dumpBlocked says, without asking them all again. Whoever could
-- take something has the building woken when that may change. False if one can't be waited for.
function BuildingComp.waitsForTakers(entity: any): boolean
	if entity.items.totalField == 0 then
		return true
	end
	local near = entity.near
	local takers: { any } = near and near.takers or takersOf(entity)
	for at = 2, #takers, TAKER do
		if not Idle.watchAccept(takers[at + 1], entity, entity) then
			return false
		end
	end
	return true
end

-- The slots of the items that a dump has to give, while it asks around, and where in the list of takers those are that refused. Numbers
-- only: what a local of a module holds stays when its world is gone, and a building leads to its whole base.
local holding: { number } = {}
local waiting: { number } = {}

-- For idleFor: whether dump() finds nobody to take an item, and won't until something changes that it now watches. Or
-- dump(only), if there is one. It goes by what is kept of the neighbors, and has nobody watched before all have refused.
function BuildingComp.dumpBlocked(entity: any, only: any?): boolean
	local items = entity.items
	if items.totalField == 0 or (only ~= nil and items.items[only.id + 1] == 0) then
		return true
	end
	local size = entity.proximity.size
	if size > 0 and entity.cdump >= size then
		-- A neighbor went. The next dump brings the turn back among those that are left, whoever takes something or not.
		return false
	end
	local near = entity.near
	local takers: { any } = near and near.takers or takersOf(entity)
	if #takers == 1 then
		return true
	end
	local held = 0
	if only ~= nil then
		held = 1
		holding[1] = only.id + 1
	else
		for slot, amount in items.items do
			if amount > 0 then
				held += 1
				holding[held] = slot
			end
		end
	end
	local all = (varsModule or vars()).content:items().items
	local canDump = entity.canDump
	local asks = canDump ~= BuildingComp.canDump and not entity.keepsDump
	local count = 0
	for at = 2, #takers, TAKER do
		local other, filter, most = takers[at + 1], takers[at + 2], takers[at + 3]
		local refused = false
		for j = 1, held do
			local slot = holding[j]
			local item = all[slot]
			-- one that can never take it isn't waited for
			if (not filter or filter[slot]) and (not asks or canDump(entity, other, item)) then
				if takesItem(entity, other, filter, most, item, slot) then
					return false
				end
				refused = true
			end
		end
		if refused then
			count += 1
			waiting[count] = at + 1
		end
	end
	for i = 1, count do
		if not Idle.watchAccept(takers[waiting[i]], entity, entity) then
			return false
		end
	end
	return true
end

-- Try dumping a specific item near the building, or, with nil, any item.
function BuildingComp.dump(entity: any, todump: any?): boolean
	local items, size = entity.items, entity.proximity.size
	if
		not entity.block.hasItems
		or items.totalField == 0
		or size == 0
		or (todump ~= nil and items.items[todump.id + 1] <= 0)
	then
		return false
	end
	-- Upstream moves cdump on by one for each neighbor it asked (incrementDump): once around brings it back to where it was.
	local first = entity.cdump
	if first >= size then
		first %= size
		entity.cdump = first
	end

	local near = entity.near
	local takers: { any } = near and near.takers or takersOf(entity)
	local count = #takers
	if count == 1 then
		return false
	end

	local held = 0
	if todump ~= nil then
		held = 1
		holding[1] = todump.id + 1
	else
		for slot, amount in items.items do
			if amount > 0 then
				held += 1
				holding[held] = slot
			end
		end
	end
	local all = (varsModule or vars()).content:items().items
	local canDump = entity.canDump
	local asks = canDump ~= BuildingComp.canDump and not entity.keepsDump

	local at = 2
	while takers[at] < first do
		at += TAKER
		if at > count then
			at = 2
			break
		end
	end
	for _ = 2, count, TAKER do
		local place, other, filter, most = takers[at], takers[at + 1], takers[at + 2], takers[at + 3]
		at += TAKER
		if at > count then
			at = 2
		end
		for j = 1, held do
			local slot = holding[j]
			local item = all[slot]
			if takesItem(entity, other, filter, most, item, slot) and (not asks or canDump(entity, other, item)) then
				entity.cdump = place
				other:handleItem(entity, item)
				items:remove(item, 1)
				entity:incrementDump(entity.proximity.size)
				return true
			end
		end
	end

	return false
end

function BuildingComp.incrementDump(entity: any, prox: number)
	-- this is possible if transferring an item changed a block
	if prox ~= 0 then
		entity.cdump = (entity.cdump + 1) % prox
	end
end

-- Used for dumping items.
function BuildingComp.canDump(_entity: any, _to: any, _item: any): boolean
	return true
end

-- Try offloading an item to a nearby container in its facing direction. Returns true if success.
function BuildingComp.moveForward(entity: any, item: any): boolean
	local other = entity:front()
	if other ~= nil and other.team == entity.team and other:acceptItem(entity, item) then
		other:handleItem(entity, item)
		return true
	end
	return false
end

-- Called shortly before this building is removed.
function BuildingComp.onProximityRemoved(entity: any)
	if entity.power ~= nil then
		entity:powerGraphRemoved()
	end
end

-- Called after this building is created in the world. May be called multiple times, or when adjacent buildings change.
--TODO ??? this is just onProximityUpdate ?
function BuildingComp.onProximityAdded(entity: any)
	if entity.power ~= nil then
		entity:updatePowerGraph()
	end
end

-- Called when anything adjacent to this building is placed/removed, including itself.
function BuildingComp.onProximityUpdate(entity: any)
	Idle.changed(entity)
	entity:noSleep()
end

Neighbors.own(BuildingComp.onProximityUpdate)
-- Each graph it leads to is its own since the first time.
Neighbors.again(BuildingComp.onProximityAdded)

function BuildingComp.updatePowerGraph(entity: any)
	for _, other in entity:getPowerConnections(tempBuilds) do
		if other.power ~= nil then
			other.power.graph:addGraph(entity.power.graph)
		end
	end
end

function BuildingComp.powerGraphRemoved(entity: any)
	local power = entity.power
	if power == nil then
		return
	end

	power.graph:remove(entity)
	for i = 0, power.links.size - 1 do
		local other = world():tile(power.links:get(i))
		if other ~= nil and other.build ~= nil and other.build.power ~= nil then
			other.build.power.links:removeValue(entity:pos())
		end
	end
	power.links:clear()
end

function BuildingComp.conductsTo(entity: any, _other: any): boolean
	return not entity.block.insulated
end

-- Whether power goes from a building to this neighbor, whatever their teams and lasers are.
local function conducts(entity: any, block: any, other: any): boolean
	return other ~= nil
		and other.power ~= nil
		and not (block.consumesPower and other.block.consumesPower and not block.outputsPower and not other.block.outputsPower and not block.conductivePower and not other.block.conductivePower)
		and entity:conductsTo(other)
		and other:conductsTo(entity)
end

-- The neighbors that power goes to, as `near` has them for who walks a graph: all in proximity's order.
local function conductorsOf(entity: any): { any }
	local block, list = entity.block, {}
	local plain = entity.conductsTo == BuildingComp.conductsTo
	for _, other in entity.proximity do
		if conducts(entity, block, other) then
			table.insert(list, other)
		end
		-- a class with an answer of its own may have another one next time
		plain = plain and other.conductsTo == BuildingComp.conductsTo
	end
	return if plain then keepNear(entity, "power", list) else list
end

-- except: a graph whose own neighbors are left out, for who walks a graph (PowerGraph.remove). Not upstream's: a building that is
-- lost has the whole graph walked again, and of thousands nearly every neighbor is in it already.
function BuildingComp.getPowerConnections(entity: any, out: any, except: any?): any
	out:clear()
	local power, block = entity.power, entity.block
	if power == nil then
		return out
	end

	if except ~= nil then
		local near, team, links = entity.near, entity.team, power.links
		for _, other in near and near.power or conductorsOf(entity) do
			if
				other.power.graph ~= except
				and other.team == team
				and (links.size == 0 or not links:contains(other:pos()))
			then
				out:add(other)
			end
		end
	else
		for _, other in entity.proximity do
			if
				conducts(entity, block, other)
				and other.team == entity.team
				and not power.links:contains(other:pos())
			then
				out:add(other)
			end
		end
	end

	for i = 0, power.links.size - 1 do
		local link = world():tile(power.links:get(i))
		if link ~= nil and link.build ~= nil and link.build.power ~= nil and link.build.team == entity.team then
			out:add(link.build)
		end
	end
	return out
end

function BuildingComp.getProgressIncrease(entity: any, baseTime: number): number
	return f32(f32(1 / baseTime) * entity:edelta())
end

function BuildingComp.getDisplayEfficiency(entity: any): number
	return f32(entity:getProgressIncrease(1) / entity:edelta())
end

-- Whether this block should play its idle sound.
function BuildingComp.shouldAmbientSound(entity: any): boolean
	return entity:shouldConsume()
end

-- Whether a building has regen/healing suppressed; if so, spawns particles on it.
function BuildingComp.checkSuppression(entity: any): boolean
	if entity:isHealSuppressed() then
		if Mathf.chanceDelta(0.03) then
			local range = f32(f32(entity.block.size * vars().tilesize / 2) - 1)
			Fx().regenSuppressParticle:at(
				f32(entity.x + Mathf.range(range)),
				f32(entity.y + Mathf.range(range)),
				entity.suppressColor
			)
		end

		return true
	end

	return false
end

-- Called after the block is placed by this client.
function BuildingComp.playerPlaced(_entity: any, _config: any) end

-- Called after the block is placed by anyone.
function BuildingComp.placed(entity: any)
	if vars().net:client() then
		return
	end

	local block = entity.block
	if (block.consumesPower or block.outputsPower) and block.hasPower and block.connectedPower then
		blockClass("../../world/blocks/power/PowerNode").getNodeLinks(
			entity.tile,
			block,
			entity.team,
			function(other: any)
				if not other.power.links:contains(entity:pos()) then
					other:configureAny(entity:pos())
				end
			end
		)
	end
end

-- Called when this block is derelict repaired.
function BuildingComp.onRepaired(entity: any)
	entity:placed()
	if entity.block.flags:contains(BlockFlag.hasFogRadius) then
		fogControl():forceUpdate(entity.team, entity)
	end
end

function BuildingComp.isCommandable(entity: any): boolean
	return entity.block.commandable
end

-- Whether this building is in a payload.
function BuildingComp.isPayload(entity: any): boolean
	local empty = vars().emptyTile
	return empty ~= nil and entity.tile == empty
end

-- Called when a block is placed over some other blocks. This seq will always have at least one item. Should load some
-- previous state, if necessary.
function BuildingComp.overwrote(_entity: any, _previous: any) end

function BuildingComp.onRemoved(_entity: any) end

-- Called every frame a unit is on this. Hovering/flying/steppy units do not apply.
function BuildingComp.unitOn(_entity: any, _unit: any) end

-- Called every frame a unit is on this. Applies to any unit.
function BuildingComp.unitOnAny(_entity: any, _unit: any) end

-- Called when a unit that spawned at this tile is removed.
function BuildingComp.unitRemoved(_entity: any, _unit: any) end

-- Called when a puddle is on this building. Only called at an interval (40 ticks).
function BuildingComp.puddleOn(_entity: any, _puddle: any) end

-- The key a config value's handler is stored under in Block.configurations: what value.getClass() is in Java.
-- Content is keyed by its class here as upstream makes it (Item, Block, Liquid, UnitType). A plain value is keyed by
-- its Luau type: a number is an int, a buffer a byte[]. An array is an int[] or a Point2[] by its tag (JavaArray) or
-- its first element, and one that is empty and untagged is whichever of the two the block takes.
local function configurationKey(block: any, value: any): any
	local Block = blockClass("../../world/Block")
	if value == nil then
		return Block.VOID
	elseif type(value) == "boolean" then
		return Block.BOOLEAN
	elseif type(value) == "number" then
		return Block.INTEGER
	elseif type(value) == "string" then
		return Block.STRING
	elseif type(value) == "buffer" then
		return Block.BYTE_ARRAY
	end

	local class: any = getmetatable(value)
	local kind = if type(class) == "table" then rawget(class, "javaKind") else nil
	if class == nil or kind ~= nil then
		if kind == nil then
			local first = value[1]
			if first == nil then
				return if block.configurations:containsKey(Block.POINT2_ARRAY)
					then Block.POINT2_ARRAY
					else Block.INT_ARRAY
			end
			kind = if type(first) == "number" then "int" elseif getmetatable(first) == Point2 then "Point2" else nil
		end
		return if kind == "int" then Block.INT_ARRAY elseif kind == "Point2" then Block.POINT2_ARRAY else nil
	end

	for _, content in { "../../type/Item", "../../world/Block", "../../type/Liquid", "../../type/UnitType" } do
		local found = blockClass(content)
		if found.instanceOf(value) then
			return found
		end
	end
	return class
end

-- Called when arbitrary configuration is applied to a tile.
function BuildingComp.configured(entity: any, builder: any?, value: any)
	Idle.changed(entity)
	local block = entity.block
	local key = configurationKey(block, value)

	if builder ~= nil and builder:isPlayer() then
		entity:updateLastAccess(builder:getPlayer())
	end

	if key ~= nil and block.configurations:containsKey(key) then
		block.configurations:get(key)(entity, value)
	elseif isBuilding(value) then
		-- copy config of another building
		local conf = value:config()
		if conf ~= nil and not isBuilding(conf) then
			entity:configured(builder, conf)
		end
	end
end

function BuildingComp.updateLastAccess(entity: any, player: any)
	entity.lastAccessed = player:coloredName()
end

-- Called when the block is tapped by the local player.
function BuildingComp.tapped(_entity: any) end

-- Called *after* the tile has been removed.
function BuildingComp.afterDestroyed(entity: any)
	local block = entity.block
	if block.destroyBullet ~= nil then
		-- I really do not like that the bullet will not destroy derelict, but I can't do anything about it without using
		-- a random team, which may or may not cause issues with servers and js
		block.destroyBullet:create(
			entity,
			if block.destroyBulletSameTeam then entity.team else Team.derelict,
			entity.x,
			entity.y,
			Mathf.randomSeed(entity.id, 360)
		)
	end
end

-- The cap for item amount calculations, used when this block explodes.
function BuildingComp.explosionItemCap(entity: any): number
	return entity.block.itemCapacity
end

-- Drops up to 30 puddles of the liquid around the building, one every half tick.
function BuildingComp.splashLiquid(entity: any, liquid: any, amount: number)
	local splash = Mathf.clamp(f32(amount / 4), 0, 10)
	local reach = Num.idiv(entity.block.size * vars().tilesize, 2)

	local i = 0
	while i < Mathf.clamp(f32(amount / 5), 0, 30) do
		Time.run(f32(i / 2), function()
			local wx = f32(entity.x + Mathf.rangeInt(reach))
			local other = world():tileWorld(wx, f32(entity.y + Mathf.rangeInt(reach)))
			if other ~= nil then
				Puddles().deposit(other, liquid, splash)
			end
		end)
		i += 1
	end
end

-- Called when a block begins (not finishes!) deconstruction. The building is still present at this point.
function BuildingComp.onDeconstructed(entity: any, _builder: any?)
	local liquids = entity.liquids
	-- deposit non-incinerable liquid on ground
	if
		liquids ~= nil
		and liquids:currentAmount() > 0
		and (not liquids:current().incinerable or entity.block.deconstructDropAllLiquid)
	then
		local perCell = f32(f32(liquids:currentAmount() / (entity.block.size * entity.block.size)) * 2)
		entity.tile:getLinkedTiles(function(other: any)
			Puddles().deposit(other, liquids:current(), perCell)
		end)
	end
end

-- Called when the block is destroyed. The tile is still intact at this stage.
function BuildingComp.onDestroyed(entity: any)
	local block = entity.block
	local explosiveness = block.baseExplosiveness
	local flammability = 0
	local power = 0

	if block.hasItems then
		for _, item in vars().content:items() do
			local amount = math.min(entity.items:get(item), entity:explosionItemCap())
			explosiveness = f32(explosiveness + f32(item.explosiveness * amount))
			flammability = f32(flammability + f32(item.flammability * amount))
			power = f32(power + f32(f32(item.charge * Mathf.pow(amount, f32(1.1))) * 150))
		end
	end

	if block.hasLiquids then
		flammability = f32(flammability + entity.liquids:sum(function(liquid: any, amount: number): number
			return f32(f32(liquid.flammability * amount) / 2)
		end))
		explosiveness = f32(explosiveness + entity.liquids:sum(function(liquid: any, amount: number): number
			return f32(f32(liquid.explosiveness * amount) / 2)
		end))
	end

	if block.consPower ~= nil and block.consPower.buffered then
		power = f32(power + f32(entity.power.status * block.consPower.capacity))
	end

	if block.hasLiquids and rules().damageExplosions then
		entity.liquids:each(function(liquid: any, amount: number)
			entity:splashLiquid(liquid, amount)
		end)
	end

	-- cap explosiveness so fluid tanks/vaults don't instakill units
	Damage().dynamicExplosion(
		entity.x,
		entity.y,
		f32(flammability * block.flammabilityScale),
		f32(f32(explosiveness * 3.5) * block.explosivenessScale),
		power,
		f32(vars().tilesize * block.size / 2),
		rules().damageExplosions,
		block.destroyEffect,
		block.baseShake
	)

	if block.createRubble and not entity:floor().solid and not entity:floor().isLiquid then
		Effect().rubble(entity.x, entity.y, block.size)
	end

	if not vars().headless then
		entity:playDestroySound()

		local tile, pitchMin, pitchMax = entity.tile, block.destroyPitchMin, block.destroyPitchMax
		local volume = block.destroySoundVolume
		if explosiveness > 40 then
			local sound = if Mathf.chance(0.5) then Sounds.blockExplodeExplosive else Sounds.blockExplodeExplosiveAlt
			sound:at(tile, Mathf.random(pitchMin, pitchMax), volume)
		elseif flammability > 5 then
			Sounds.blockExplodeFlammable:at(tile, Mathf.random(pitchMin, pitchMax), volume)
		end

		if power > 30000 then
			Sounds.blockExplodeElectricBig:at(tile, Mathf.random(pitchMin, pitchMax), volume)
		elseif power > 2000 then
			Sounds.blockExplodeElectric:at(tile, Mathf.random(pitchMin, pitchMax), volume)
		end
	end
end

function BuildingComp.playDestroySound(entity: any)
	local block = entity.block
	block.destroySound:at(
		entity.tile,
		Mathf.random(block.destroyPitchMin, block.destroyPitchMax),
		block.destroySoundVolume
	)
end

function BuildingComp.getDisplayName(entity: any): string
	local block, team = entity.block, entity.team
	-- derelict team icon currently doesn't display
	if team == Team.derelict then
		return block.localizedName .. "\n" .. Core.bundle:get("block.derelict")
	end
	return block.localizedName .. (if team == vars().player.team or team.emoji == "" then "" else " " .. team.emoji)
end

function BuildingComp.getDisplayIcon(entity: any): any
	return entity.block.uiIcon
end

-- The item module to use for flow rate calculations.
function BuildingComp.flowItems(entity: any): any
	return entity.items
end

-- Displayable's default.
BuildingComp.displayable = Displayable.displayable

-- A row for each content a module's flow has shown so far, with its icon and its rate, which adds rows as more flow.
--
-- has, rate: the module's, for one content. icon: sets an icon's cell.
local function displayFlow(
	table: any,
	contents: () -> any,
	has: (any) -> boolean,
	rate: (any) -> number,
	icon: (any) -> any
)
	local ps = " " .. StatUnit.perSecond:localized()

	table:row()
	table:left()
	table
		:tableCons(function(l)
			local current = Bits.new()

			local function rebuild()
				l:clearChildren()
				l:left()
				for _, content in contents() do
					if has(content) then
						icon(l:image(content.uiIcon):scaling(Scaling.fit)):padRight(3)
						l:label(function(): string
							return if rate(content) < 0 then "..." else Strings.fixed(rate(content), 1) .. ps
						end):color(Color.lightGray)
						l:row()
					end
				end
			end

			rebuild()
			l:update(function()
				for _, content in contents() do
					if has(content) and not current:get(content.id) then
						current:set(content.id)
						rebuild()
					end
				end
			end)
		end)
		:left()
end

function BuildingComp.display(entity: any, table: any)
	local block = entity.block
	-- display the block stuff
	-- TODO duplicated code?
	table
		:tableCons(function(t)
			t:left()
			t:add(Image.new(block:getDisplayIcon(entity.tile))):scaling(Scaling.fit):size(8 * 4)
			t:labelWrapString(block:getDisplayName(entity.tile)):left():width(190):padLeft(5)
		end)
		:growX()
		:left()

	table:row()

	-- only display everything else if the team is the same
	if entity.team == vars().player.team then
		table
			:tableCons(function(bars)
				bars:defaults():growX():height(18):pad(4)

				entity:displayBars(bars)
			end)
			:growX()
		table:row()
		table
			:tableCons(function(t)
				entity:displayConsumption(t)
			end)
			:growX()

		local showsFlow = (block.category == Category.distribution or block.category == Category.liquid)
			and block.displayFlow

		if showsFlow then
			local flowItems = entity:flowItems()

			if flowItems ~= nil then
				displayFlow(table, function(): any
					return vars().content:items()
				end, function(item)
					return flowItems:hasFlowItem(item)
				end, function(item)
					return flowItems:getFlowRate(item)
				end, function(cell)
					return cell
				end)
			end

			if entity.liquids ~= nil then
				displayFlow(table, function(): any
					return vars().content:liquids()
				end, function(liquid)
					return entity.liquids:hasFlowLiquid(liquid)
				end, function(liquid)
					return entity.liquids:getFlowRate(liquid)
				end, function(cell)
					return cell:size(32)
				end)
			end
		end

		if vars().net:active() and entity.lastAccessed ~= nil then
			table:row()
			table:add(Core.bundle:format("lastaccessed", { entity.lastAccessed })):width(260):wrap():left()
		end

		table:marginBottom(-5)
	end
end

function BuildingComp.displayConsumption(entity: any, table: any)
	table:left()
	for _, cons in entity.block.consumers do
		if cons.optional and cons.booster then
			continue
		end
		cons:build(entity, table)
	end
end

function BuildingComp.displayBars(self: any, root: any)
	for _, bar in self.block:listBars() do
		local result = bar(self)
		if result == nil then
			continue
		end
		root:add(result):growX()
		root:row()
	end
end

function BuildingComp.buildConfiguration(_entity: any, _table: any) end

-- Called when another tile is tapped while this building is selected. Returns whether this block should be deselected.
function BuildingComp.onConfigureBuildTapped(entity: any, other: any): boolean
	if entity.block.clearOnDoubleTap then
		if entity == other then
			entity:deselect()
			entity:configure(nil)
			return false
		end
		return true
	end
	return entity ~= other
end

-- Called when a position is tapped while this building is selected. Returns whether the tap event is consumed - if
-- true, the player will not start shooting or interact with things under the cursor.
function BuildingComp.onConfigureTapped(_entity: any, _x: number, _y: number): boolean
	return false
end

-- Called when this block's config menu is closed.
function BuildingComp.onConfigureClosed(_entity: any) end

-- Returns whether this config menu should show when the specified player taps it.
function BuildingComp.shouldShowConfigure(_entity: any, _player: any): boolean
	return true
end

-- Whether this configuration should be hidden now. Called every frame the config is open.
function BuildingComp.shouldHideConfigure(_entity: any, _player: any): boolean
	return false
end

function BuildingComp.checkSolid(_entity: any): boolean
	return false
end

function BuildingComp.handleDamage(_entity: any, amount: number): number
	return amount
end

function BuildingComp.absorbLasers(entity: any): boolean
	return entity.block.absorbLasers
end

function BuildingComp.isInsulated(entity: any): boolean
	return entity.block.insulated
end

function BuildingComp.collide(_entity: any, _other: any): boolean
	return true
end

-- Handle a bullet collision. Returns whether the bullet should be removed.
function BuildingComp.collision(entity: any, other: any): boolean
	local wasDead = entity.health <= 0
	local t = other.type

	local damage = t:buildingDamage(other)
	if not t.pierceArmor then
		damage = blockClass("../Damage").applyArmor(
			damage,
			f32(f32(entity.block.armor * t.armorMultiplier) * t.blockArmorMultiplier)
		)
	end

	entity:damageBullet(other, other.team, damage)

	if entity.health <= 0 and not wasDead then
		Events.fire(EventType.BuildingBulletDestroyEvent.new(entity, other))
	end

	return true
end

-- Java's damage(Team, float): used to handle damage from splash damage for certain types of blocks.
function BuildingComp.damageTeam(entity: any, _source: any?, damage: number)
	entity:damage(damage)
end

-- Java's damage(Bullet, Team, float): handles splash damage with a bullet source.
function BuildingComp.damageBullet(entity: any, bullet: any, source: any, damage: number)
	entity:damageTeam(source, damage)
	Events.fire(bulletDamageEvent:set(entity, bullet))
end

-- Changes this building's team in a safe manner. updatePower is true when left out.
function BuildingComp.changeTeam(entity: any, next: any, updatePower: boolean?)
	if entity.team == next then
		return
	end
	if entity.block.forceTeam ~= nil then
		entity.team = entity.block.forceTeam
	end

	local last = entity.team

	if last == next then
		return
	end

	local was = entity:isValid()
	local indexer, pathfinder = vars().indexer, vars().pathfinder

	if was and indexer ~= nil then
		indexer:removeIndex(entity.tile)
	end

	Idle.changed(entity)
	Marks.lost(entity)
	entity.team = next
	-- those beside it that keep who is of their team aren't told otherwise: updateProximity finds only its new one's
	for _, other in entity.proximity.items do
		proximityChanged(other)
	end

	local power = entity.power
	if power ~= nil and updatePower ~= false then
		local oldGraph = power.graph
		for _, other in entity.proximity do
			if other ~= nil and other.team ~= entity.team and other.power ~= nil and other.power.graph == oldGraph then
				PowerGraph.new():reflow(other)
			end
		end
		local i = 0
		while i < power.links.size do
			local other = world():build(power.links:get(i))

			-- only reflow links that were connected to the old power graph; ones that have a new one were already
			-- covered.
			if other ~= nil and other.team ~= entity.team and other.power ~= nil and other.power.graph == oldGraph then
				power.links:removeIndex(i)
				other.power.links:removeValue(entity:pos())

				PowerGraph.new():reflow(other)
			else
				i += 1
			end
		end
		PowerGraph.new():reflow(entity)

		entity:updatePowerGraph()
	end

	if was then
		if indexer ~= nil then
			indexer:addIndex(entity.tile)
		end
		Events.fire(teamChangeEvent:set(last, entity))
		if pathfinder ~= nil then
			pathfinder:updateTile(entity.tile)
		end
		entity:updateProximity()
	end

	entity:checkAllowUpdate()
end

function BuildingComp.canPickup(entity: any): boolean
	return entity.block.allowedInPayloads
end

-- Called right before this building is picked up.
function BuildingComp.pickedUp(_entity: any) end

-- Called right after this building is picked up.
function BuildingComp.afterPickedUp(entity: any)
	Idle.changed(entity)
	local power, consPower = entity.power, entity.block.consPower
	if power ~= nil then
		--TODO can lead to ghost graphs?
		power.graph = PowerGraph.new()
		power.links:clear()
		if consPower ~= nil and not consPower.buffered then
			power:setStatus(0)
		end
	end
end

function BuildingComp.removeFromProximity(entity: any)
	Idle.changed(entity)
	entity:onProximityRemoved()
	tmpTiles:clear()

	local tile = entity.tile
	for _, point in Edges().getEdges(entity.block.size) do
		local other = world():build(tile.x + point.x, tile.y + point.y)
		-- remove this tile from all nearby tile's proximities
		if other ~= nil then
			tmpTiles:add(other)
		end
	end

	for _, other in tmpTiles.items do
		Idle.changed(other)
		other.proximity:remove(entity, true)
		proximityChanged(other)
		other:onProximityUpdate()
	end
	entity.proximity:clear()
	proximityChanged(entity)
end

-- While many buildings change at once (gather): those whose onProximityUpdate waits, in the order in which they were first told, and
-- whether one is among them.
local gathered: { any }? = nil
local isGathered: { [any]: boolean } = {}

-- onProximityUpdate, or a note of it.
local function tellProximity(entity: any)
	local update = entity.onProximityUpdate
	if gathered == nil or not Neighbors.isOwn(update) or update == BuildingComp.onProximityUpdate then
		entity:onProximityUpdate()
		return
	end
	-- What the game's order goes by is done now: one that slept is the group's next. (A beam drill's own doesn't do this, but none ever sleeps.)
	BuildingComp.onProximityUpdate(entity)
	if not isGathered[entity] then
		isGathered[entity] = true
		table.insert(gathered :: { any }, entity)
	end
end

-- Not upstream's: runs `change`, which changes many buildings in a row, as when a base falls (Tile.setTeams). A building hears of each neighbor that
-- changes, up to five times for one tile. If its onProximityUpdate is its own (Neighbors), only the last time counts, and it has that one
-- once all have changed.
function BuildingComp.gather(change: () -> ())
	if gathered ~= nil then
		change()
		return
	end
	local list: { any } = {}
	gathered = list
	local ok, problem = (pcall :: any)(change)
	gathered = nil
	table.clear(isGathered)
	if not ok then
		error(problem, 0)
	end
	for _, entity in list do
		-- one that has gone meanwhile has nothing around it
		if entity.tile ~= nil and entity.tile.build == entity then
			entity:onProximityUpdate()
		end
	end
end

-- What updateProximity does once it knows the neighbors.
local function proximityUpdated(entity: any)
	Idle.changed(entity)
	entity:onProximityAdded()
	tellProximity(entity)

	-- During a load each building gets to its own turn.
	local loads = Idle.isMaking()
	local proximity = entity.proximity
	local items, size = proximity.items, proximity.size
	for i = 1, size do
		local other = items[i]
		local update = other.onProximityUpdate
		if loads and Neighbors.isOwn(update) then
			continue
		end
		-- The update that most have does nothing for a building that is awake.
		if
			update == BuildingComp.onProximityUpdate
			and other.noSleep == BuildingComp.noSleep
			and not other.sleeping
			and other.sleepTime == 0
		then
			Idle.changed(other)
			continue
		end
		-- a list of its own, since what a neighbor does could change the building's
		for _, rest in table.move(items, i, size, 1, {}) do
			if not (loads and Neighbors.isOwn(rest.onProximityUpdate)) then
				Idle.changed(rest)
				tellProximity(rest)
			end
		end
		break
	end

	if not vars().headless and entity.block.drawCached then
		entity:recache()
	end
end

-- Upstream gathers the neighbors in a set, to prevent duplicates. A building has few: a look through the list is quicker.
function BuildingComp.updateProximity(entity: any)
	local proximity = entity.proximity
	proximity:clear()
	proximityChanged(entity)

	local tile, team = entity.tile, entity.team
	local tiles = world().tiles
	local last: any = nil
	for _, point in Edges().getEdges(entity.block.size) do
		local at = tiles:get(tile.x + point.x, tile.y + point.y)
		local other = if at == nil then nil else at.build

		if other == nil or other == last or other.team ~= team then
			if other ~= nil and other ~= last then
				-- a liquid junction gives to whoever stands behind it
				Idle.tell(other)
			end
			continue
		end
		last = other
		if table.find(proximity.items, other) == nil then
			other.proximity:addUnique(entity)
			proximityChanged(other)
			proximity:add(other)
		end
	end

	proximityUpdated(entity)
end

-- updateProximity again for a building whose neighbors are all as they were at the last one: they are the same, in the
-- same order. A world that is loaded does it for each further tile of a building, if one of `rest` still has to hear of it (Neighbors.rest).
function BuildingComp.repeatProximity(entity: any, rest: { any })
	if not Neighbors.isSettled(entity.onProximityAdded, entity) then
		entity:onProximityAdded()
	end
	for _, other in rest do
		if not Neighbors.isSettled(other.onProximityUpdate, other) then
			other:onProximityUpdate()
		end
	end
end

function BuildingComp.onNearbyBuildAdded(_entity: any, _other: any) end

function BuildingComp.consume(entity: any)
	for _, cons in entity.block.consumers do
		cons:trigger(entity)
	end
end

function BuildingComp.canConsume(entity: any): boolean
	return entity.potentialEfficiency > 0
end

-- Scaled delta.
function BuildingComp.delta(entity: any): number
	return f32(Time.delta * entity.timeScale)
end

-- Efficiency * delta.
function BuildingComp.edelta(entity: any): number
	return f32(entity.efficiency * entity:delta())
end

-- Called after efficiency is updated but before consumers are updated. Use to apply your own multiplier.
function BuildingComp.updateEfficiencyMultiplier(entity: any)
	local scale = entity:efficiencyScale()
	entity.efficiency = f32(entity.efficiency * scale)
	entity.optionalEfficiency = f32(entity.optionalEfficiency * scale)
end

-- Calculate your own efficiency multiplier. By default, this is applied in updateEfficiencyMultiplier.
function BuildingComp.efficiencyScale(_entity: any): number
	return 1
end

-- What updateConsumption goes by of a block's consumers, which the block keeps (Block.consumePlan) until they are others: init,
-- reinitializeConsumers and afterPatch forget it. One flat list: whether the class scales its efficiency; whether it has no consumers and
-- nothing of its own to say about that, so that nothing changes while it is enabled (update); where the optional consumers and those that are updated begin; and
-- for each consumer what it is, itself, and
--   LIQUID, a ConsumeLiquid: its liquid's slot, and the amount;
--   ITEMS, a ConsumeItems: the slot and the amount of each item, in turn;
--   POWER, a ConsumePower that isn't buffered. ASK is any other, or one with a multiplier.
local POWER, LIQUID, ITEMS, ASK = 1, 2, 3, 4
local CONSUMER = 4

local function planOf(block: any, class: any): { any }
	-- the base's multiplies by 1
	local scales = class.updateEfficiencyMultiplier ~= BuildingComp.updateEfficiencyMultiplier
		or class.efficiencyScale ~= BuildingComp.efficiencyScale
	local plain = not scales
		and not block.hasConsumers
		and class.updateConsumption == BuildingComp.updateConsumption
		and class.shouldConsume == BuildingComp.shouldConsume
		and class.productionValid == BuildingComp.productionValid
	local plan: { any } = { scales, plain, 0, 0 }
	local function put(cons: any)
		local kind, a: any, b: any = ASK, false, false
		if cons.efficiency == ConsumePower.efficiency then
			kind = POWER
		elseif cons.multiplier ~= Consume.one then
			kind = ASK
		elseif
			cons.efficiency == ConsumeLiquid.efficiency
			and cons.updateBuilding == ConsumeLiquid.updateBuilding
			and class.efficiencyScale == BuildingComp.efficiencyScale
		then
			kind, a, b = LIQUID, cons.liquid.id + 1, cons.amount
		elseif
			cons.efficiency == ConsumeItems.efficiency
			and class.consumeTriggerValid == BuildingComp.consumeTriggerValid
		then
			kind, a = ITEMS, {}
			for _, stack in cons.items do
				table.insert(a, stack.item.id + 1)
				table.insert(a, stack.amount)
			end
		end
		table.move({ kind, cons, a, b }, 1, CONSUMER, #plan + 1, plan)
	end
	for _, cons in block.nonOptionalConsumers do
		put(cons)
	end
	plan[3] = #plan + 1
	for _, cons in block.optionalConsumers do
		put(cons)
	end
	plan[4] = #plan + 1
	for _, cons in block.updateConsumers do
		-- most have nothing to do then
		if cons.updateBuilding ~= Consume.updateBuilding then
			put(cons)
		end
	end
	block.consumePlan = plan
	return plan
end

local LEAST_EDELTA = f32(0.00000001)

-- Every building runs this every tick, so it takes each method from the class: a building is a large table, and looking
-- there first for what it never holds costs more than the call. For the same reason upstream's steps go by locals here, and each
-- field is written once, but for a consumer that is asked: it may go by them.
function BuildingComp.updateConsumption(entity: any)
	local block = entity.block
	local class = getmetatable(entity)
	local plan: { any } = block.consumePlan or planOf(block, class)
	local scales = plan[1]
	local cheats = false
	if block.hasConsumers then
		local rule = (varsModule or vars()).state.rules.teams.values[entity.team.id + 1]
		-- cheating()
		if rule ~= nil and class.cheating == TeamComp.cheating then
			cheats = rule.cheat
		else
			cheats = class.cheating(entity)
		end
	end
	-- everything is valid when cheating
	if cheats or not block.hasConsumers then
		local potential = if entity.enabled and class.productionValid(entity) then 1 else 0
		entity.potentialEfficiency = potential
		local optional = if class.shouldConsume(entity) then potential else 0
		entity.optionalEfficiency = optional
		entity.efficiency = optional
		entity.shouldConsumePower = true
		if scales then
			class.updateEfficiencyMultiplier(entity)
		end
		return
	end

	-- disabled -> nothing works
	if not entity.enabled then
		entity.potentialEfficiency = 0
		entity.efficiency = 0
		entity.optionalEfficiency = 0
		entity.shouldConsumePower = false
		return
	end

	local update = class.shouldConsume(entity) and class.productionValid(entity)

	-- assume efficiency is 1 for the calculations below
	local minEfficiency, optionalEfficiency, shouldConsumePower = 1, 1, true
	local delta = 0

	-- first pass: get the minimum efficiency of any consumer, and the same for optionals
	local optionals, updates = plan[3], plan[4]
	for at = 5, updates - 1, CONSUMER do
		local kind, result = plan[at], 1
		if kind == POWER then
			result = entity.power.status
		elseif kind == LIQUID then
			-- edelta()
			delta = f32(Time.delta * entity.timeScale)
			result = if delta <= LEAST_EDELTA
				then 0
				else f32(entity.liquids.liquids[plan[at + 2]] / f32(plan[at + 3] * delta))
			-- there can be more liquid than necessary, so cap at 1
			if result > 1 then
				result = 1
			end
		elseif kind == ITEMS then
			local held, needs = entity.items.items, plan[at + 2]
			for i = 1, #needs, 2 do
				if held[needs[i]] < needs[i + 1] then
					result = 0
					break
				end
			end
		else
			entity.efficiency = 1
			entity.optionalEfficiency = optionalEfficiency
			entity.shouldConsumePower = shouldConsumePower
			result = plan[at + 1]:efficiency(entity)
		end

		if result ~= 1 then
			if at >= optionals then
				optionalEfficiency = Num.min(optionalEfficiency, result)
			else
				if result <= f32(0.0000001) and plan[at + 1] ~= block.consPower then
					shouldConsumePower = false
				end
				minEfficiency = Num.min(minEfficiency, result)
			end
		end
	end

	-- efficiency is now this minimum value
	if minEfficiency ~= 1 then
		optionalEfficiency = Num.min(optionalEfficiency, minEfficiency)
	end

	-- assign "potential"
	entity.potentialEfficiency = minEfficiency
	entity.shouldConsumePower = shouldConsumePower

	-- no updating means zero efficiency
	if not update then
		minEfficiency, optionalEfficiency = 0, 0
	end
	entity.efficiency = f32(minEfficiency)
	entity.optionalEfficiency = f32(optionalEfficiency)

	if scales then
		class.updateEfficiencyMultiplier(entity)
	end

	-- second pass: update every consumer based on efficiency
	if update and entity.efficiency > 0 then
		for at = updates, #plan, CONSUMER do
			local cons = plan[at + 1]
			if plan[at] == LIQUID then
				entity.liquids:remove(cons.liquid, f32(plan[at + 3] * f32(entity.efficiency * delta)))
			else
				cons:updateBuilding(entity)
			end
		end
	end
end

function BuildingComp.updatePayload(entity: any, _unitHolder: any?, _buildingHolder: any?)
	entity:update()
end

function BuildingComp.updateTile(_entity: any) end

-- Ambient sound volume scale.
function BuildingComp.ambientVolume(entity: any): number
	return entity.efficiency
end

--endregion
--region overrides

-- Tile configuration. Defaults to nil. Used for block rebuilding.
function BuildingComp.config(_entity: any): any
	return nil
end

function BuildingComp.isValid(entity: any): boolean
	return entity.tile.build == entity and not entity.dead
end

-- Runs after HealthComp's (Building.heal): @MethodPriority(100).
function BuildingComp.heal(entity: any, _amount: number?)
	entity:healthChanged()
end

function BuildingComp.hitSize(entity: any): number
	return entity.tile:block().size * vars().tilesize
end

function BuildingComp.kill(entity: any)
	Call().buildDestroyed(entity)
end

function BuildingComp.damage(entity: any, damage: number)
	if entity.dead then
		return
	end

	local dm = rules():blockHealth(entity.team)
	entity.lastDamageTime = Time.time

	if Mathf.zero(dm) then
		damage = f32(entity.health + 1)
	else
		damage = f32(damage / dm)
	end

	--TODO handle this better on the client.
	if not vars().net:client() then
		entity.health = f32(entity.health - entity:handleDamage(damage))
	end

	entity:healthChanged()

	if entity.health <= 0 then
		Call().buildDestroyed(entity)
	end
end

function BuildingComp.healthChanged(entity: any)
	-- server-side, health updates are batched.
	if vars().net:server() then
		vars().netServer:buildHealthUpdate(entity)
	end

	local indexer = vars().indexer
	if indexer ~= nil then
		indexer:notifyHealthChanged(entity)
	end
end

local function has(entity: any, method: string): boolean
	return type(entity[method]) == "function"
end

-- One reader per sensor, as Java's switch has one arm. A sensor without one is NaN.
local senseNumber: { [any]: (any) -> number } = {
	[LAccess.x] = function(entity)
		return blockClass("../../core/World").conv(entity.x)
	end,
	[LAccess.y] = function(entity)
		return blockClass("../../core/World").conv(entity.y)
	end,
	[LAccess.color] = function(entity)
		local color = entity.team.color
		return Color.toDoubleBits(color.r, color.g, color.b, 1)
	end,
	[LAccess.dead] = function(entity)
		return if not entity:isValid() then 1 else 0
	end,
	[LAccess.solid] = function(entity)
		return if entity.block.solid or entity:checkSolid() then 1 else 0
	end,
	[LAccess.team] = function(entity)
		return entity.team.id
	end,
	[LAccess.health] = function(entity)
		return entity.health
	end,
	[LAccess.maxHealth] = function(entity)
		return entity.maxHealth
	end,
	[LAccess.efficiency] = function(entity)
		return entity.efficiency
	end,
	[LAccess.timescale] = function(entity)
		return entity.timeScale
	end,
	[LAccess.range] = function(entity)
		return if has(entity, "range") then f32(entity:range() / vars().tilesize) else 0
	end,
	[LAccess.rotation] = function(entity)
		return entity.rotation
	end,
	[LAccess.totalItems] = function(entity)
		return if entity.items == nil then 0 else entity.items:total()
	end,
	-- totalLiquids is inherently bad design, but unfortunately it is useful for conduits/tanks
	[LAccess.totalLiquids] = function(entity)
		return if entity.liquids == nil then 0 else entity.liquids:currentAmount()
	end,
	[LAccess.totalPower] = function(entity)
		local consPower = entity.block.consPower
		if entity.power == nil or consPower == nil then
			return 0
		end
		return f32(entity.power.status * (if consPower.buffered then consPower.capacity else 1))
	end,
	[LAccess.itemCapacity] = function(entity)
		return if entity.block.hasItems then entity.block.itemCapacity else 0
	end,
	[LAccess.liquidCapacity] = function(entity)
		return if entity.block.hasLiquids then entity.block.liquidCapacity else 0
	end,
	[LAccess.powerCapacity] = function(entity)
		return if entity.block.consPower ~= nil then entity.block.consPower.capacity else 0
	end,
	[LAccess.powerNetIn] = function(entity)
		return if entity.power == nil then 0 else f32(entity.power.graph:getLastScaledPowerIn() * 60)
	end,
	[LAccess.powerNetOut] = function(entity)
		return if entity.power == nil then 0 else f32(entity.power.graph:getLastScaledPowerOut() * 60)
	end,
	[LAccess.powerNetStored] = function(entity)
		return if entity.power == nil then 0 else entity.power.graph:getLastPowerStored()
	end,
	[LAccess.powerNetCapacity] = function(entity)
		return if entity.power == nil then 0 else entity.power.graph:getLastCapacity()
	end,
	[LAccess.armor] = function(entity)
		return entity.block.armor
	end,
	[LAccess.enabled] = function(entity)
		return if entity.enabled then 1 else 0
	end,
	[LAccess.controlled] = function(entity)
		-- GlobalVars.ctrlPlayer
		return if has(entity, "isControlled") and entity:isControlled() then 2 else 0
	end,
	[LAccess.payloadCount] = function(entity)
		local payloads = entity:getPayloads()
		return (if payloads ~= nil then payloads:total() else 0) + (if entity:getPayload() ~= nil then 1 else 0)
	end,
	[LAccess.size] = function(entity)
		return entity.block.size
	end,
}
for _, sensor in { LAccess.cameraX, LAccess.cameraY, LAccess.cameraWidth, LAccess.cameraHeight } do
	senseNumber[sensor] = function(entity)
		return if has(entity, "isControlled") then entity:unit():sense(sensor) else 0
	end
end

function BuildingComp.sense(entity: any, sensor: any): number
	Idle.settled(entity)
	local read = senseNumber[sensor]
	return if read ~= nil then read(entity) else 0 / 0 -- gets converted to null in logic
end

function BuildingComp.senseObject(entity: any, sensor: any): any
	if sensor == LAccess.type then
		return entity.block
	elseif sensor == LAccess.firstItem then
		return if entity.items == nil then nil else entity.items:first()
	elseif sensor == LAccess.config then
		return if entity.block:configSenseable() then entity:config() else nil
	elseif sensor == LAccess.payloadType then
		local payload = entity:getPayload()
		if payload == nil then
			return nil
		end
		local class = getmetatable(payload)
		if class == blockClass("../../world/blocks/payloads/UnitPayload") then
			return payload.unit.type
		elseif class == blockClass("../../world/blocks/payloads/BuildPayload") then
			return payload:block()
		end
		return nil
	end
	return Senseable.noSensed
end

-- Java's sense(Content).
function BuildingComp.senseContent(entity: any, content: any): number
	if entity.items ~= nil and blockClass("../../type/Item").instanceOf(content) then
		return entity.items:get(content)
	end
	if entity.liquids ~= nil and blockClass("../../type/Liquid").instanceOf(content) then
		return entity.liquids:get(content)
	end
	local payloads = entity:getPayloads()
	if payloads ~= nil then
		if
			blockClass("../../type/UnitType").instanceOf(content)
			or blockClass("../../world/Block").instanceOf(content)
		then
			return payloads:get(content)
		end
	end
	return 0 / 0 -- invalid sense
end

function BuildingComp.control(entity: any, access: any, p1: number, _p2: number?, _p3: number?, _p4: number?)
	Idle.changed(entity)
	if access == LAccess.enabled then
		entity.enabled = not Mathf.zero(f32(p1))
	end
end

-- Java's control(LAccess, Object, double, double, double).
function BuildingComp.controlObject(entity: any, access: any, p1: any, _p2: number?, _p3: number?, _p4: number?)
	-- don't execute configure instructions that copy logic building configures; this can cause extreme lag
	if
		access == LAccess.config
		and entity.block.logicConfigurable
		and not (isBuilding(p1) and blockClass("../../world/blocks/logic/LogicBlock").instanceOf(p1.block))
	then
		-- change config only if it's new
		entity:configured(nil, p1)
	end
end

function BuildingComp.setProp(entity: any, prop: any, value: number)
	Idle.changed(entity)
	if prop == LAccess.health then
		entity.health = f32(math.max(math.min(value, entity.maxHealth), 0))
		if entity.health <= 0 then
			if not entity.dead then
				Call().buildDestroyed(entity)
			end
		else
			entity:healthChanged()
		end
	elseif prop == LAccess.team then
		local team = Team.get(Num.toInt(value))
		if entity.team ~= team then
			entity:changeTeam(team)
		end
	elseif prop == LAccess.totalPower then
		local consPower = entity.block.consPower
		if entity.power ~= nil and consPower ~= nil and consPower.buffered then
			entity.power:setStatus(Mathf.clamp(f32(value / consPower.capacity)))
		end
	end
end

-- Java's setProp(LAccess, Object).
function BuildingComp.setPropObject(entity: any, prop: any, value: any)
	if prop == LAccess.team and type(value) == "table" and getmetatable(value) == Team and entity.team ~= value then
		entity:changeTeam(value)
	end
end

-- Java's setProp(UnlockableContent, double).
function BuildingComp.setPropContent(entity: any, content: any, value: number)
	local items, liquids = entity.items, entity.liquids
	if items ~= nil and blockClass("../../type/Item").instanceOf(content) then
		local amount = Num.toInt(value)
		local held = items:get(content)
		if held ~= amount then
			if held < amount then
				entity:handleStack(content, entity:acceptStack(content, amount - held, nil), nil)
			elseif amount >= 0 then
				entity:removeStack(content, held - amount)
			end
		end
	elseif liquids ~= nil and blockClass("../../type/Liquid").instanceOf(content) then
		local amount = Mathf.clamp(f32(value), 0, entity.block.liquidCapacity)
		-- decreasing amount is always allowed
		if
			amount < liquids:get(content)
			or (
				entity:acceptLiquid(entity, content)
				and (
					liquids:current() == content
					or liquids:currentAmount() <= f32(0.1)
					or entity.block:consumesLiquid(content)
				)
			)
		then
			liquids:set(content, amount)
		end
	end
end

function BuildingComp.inFogTo(entity: any, viewer: any): boolean
	if entity.team == viewer or not rules().fog then
		return false
	end

	local size, of, tx, ty = entity.block.size, entity.block.sizeOffset, entity.tile.x, entity.tile.y

	if not entity:isDiscovered(viewer) then
		return true
	end

	for x = 0, size - 1 do
		for y = 0, size - 1 do
			if fogControl():isVisibleTile(viewer, tx + x + of, ty + y + of) then
				return false
			end
		end
	end

	return true
end

function BuildingComp.killed(entity: any)
	entity.dead = true
	Events.fire(EventType.BlockDestroyEvent.new(entity.tile))
	entity:onDestroyed()
	if not entity:isPayload() then
		entity.tile:remove()
	end
	entity:remove()
	entity:afterDestroyed()
end

function BuildingComp.checkAllowUpdate(entity: any)
	Idle.changed(entity)
	if not entity:allowUpdate() then
		entity.enabled = false
	end
end

-- @Final: a block's building overrides updateTile.
function BuildingComp.update(entity: any)
	--TODO refactor to separate loop?
	local left = f32(entity.timeScaleDuration - Time.delta)
	entity.timeScaleDuration = left
	if left <= 0 then
		entity.timeScale = 1
	end

	-- One without consumers that is as the last update left it stays so, and updateConsumption isn't asked: that is most of them.
	local block = entity.block
	local plan = block.consumePlan
	if
		not plan
		or not plan[2]
		or entity.efficiency ~= 1
		or not entity.enabled
		or entity.optionalEfficiency ~= 1
		or entity.potentialEfficiency ~= 1
		or not entity.shouldConsumePower
	then
		entity:updateConsumption()
	end

	if entity.enabled or not block.noUpdateDisabled then
		entity:updateTile()
	end
end

function BuildingComp.getAmbientVolume(entity: any): number
	return f32(entity.block.ambientSoundVolume * entity:ambientVolume())
end

function BuildingComp.getAmbientSound(entity: any): any
	return entity.block.ambientSound
end

function BuildingComp.hitbox(entity: any, out: any)
	local size = entity.block.size * vars().tilesize
	out:setCentered(entity.x, entity.y, size, size)
end

-- Tells the renderer to draw this building anew. Without a Vars.renderer it errors, unless the game is headless.
function BuildingComp.recache(entity: any)
	if not vars().headless then
		local renderer = vars().renderer
		if renderer == nil then
			missing("Vars.renderer")
		end
		renderer.blocks:recacheBuilding(entity.block.buildingCacheLayer, entity.tile)
	end
end

function BuildingComp.toString(entity: any): string
	return `Building#{entity.id}[{entity:tileX()},{entity:tileY()}]:{entity.block:toString()}`
end

--endregion

--region drawing: what a client calls. Block.load, which a headless game never calls, finds what it draws.

function BuildingComp.drawStatus(entity: any)
	local block = entity.block
	if block.enableDrawStatus and #block.consumers > 0 then
		local tilesize = vars().tilesize
		local multiplier = if block.size > 1 then 1 else 0.64
		local brcx = entity.x + (block.size * tilesize / 2) - (tilesize * multiplier / 2)
		local brcy = entity.y - (block.size * tilesize / 2) + (tilesize * multiplier / 2)

		Draw.z(Layer.power + 1)
		Draw.color(Pal.gray, Lod.alpha2)
		Fill.square(brcx, brcy, 2.5 * multiplier, 45)
		Draw.color(entity:status().color, Lod.alpha2)
		Fill.square(brcx, brcy, 1.5 * multiplier, 45)
		Draw.color()
	end
end

function BuildingComp.drawCracks(entity: any)
	local block = entity.block
	if not block.drawCracks or not entity:damaged() or block.size > BlockRenderer.maxCrackSize then
		return
	end
	local id = entity:pos()
	local hurt = f32(1 - entity:healthf())
	local crack = Mathf.clampInt(Num.toInt(f32(hurt * BlockRenderer.crackRegions)), 0, BlockRenderer.crackRegions - 1)
	local region = vars().renderer.blocks.cracks[block.size][crack + 1]
	Draw.colorl(f32(0.2), f32(f32(0.1) + f32(hurt * f32(0.6))))
	--TODO could be random, flipped, pseudorandom, etc
	Draw.rect(region, entity.x, entity.y, Num.imod(id, 4) * 90)
	Draw.color()
end

-- Draw the block overlay that is shown when a cursor is over the block.
function BuildingComp.drawSelect(entity: any)
	entity.block:drawOverlay(entity.x, entity.y, entity.rotation)
	if entity:status() == BlockStatus.inactiveUnitFactory then
		local left = Rules().unitActivationDelay(rules(), entity.team) - vars().state.tick
		entity.block:drawPlaceText(
			Core.bundle:format("rules.unitfactoryactivation.objective", { UI().formatTime(f32(Num.max(0, left))) }),
			entity.tile.x,
			entity.tile.y,
			false
		)
	end
end

function BuildingComp.drawItemSelection(entity: any, selection: any)
	if selection ~= nil then
		local half = entity.block.size * vars().tilesize / 2
		local dx, dy = entity.x - half, entity.y + half
		local h = vars().iconSmall / 4
		local s = h * selection.fullIcon:ratio()
		Draw.mixcol(Color.darkGray, 1)
		Draw.rect(selection.fullIcon, dx, dy - 1, s, h)
		Draw.reset()
		Draw.rect(selection.fullIcon, dx, dy, s, h)
	end
end

function BuildingComp.draw(entity: any)
	local block = entity.block
	if block.variants == 0 or block.variantRegions == nil then
		Draw.rect(block.region, entity.x, entity.y, entity:drawrot())
	else
		local regions = block.variantRegions
		Draw.rect(
			regions[Mathf.randomSeedInt(entity.tile:pos(), 0, math.max(0, #regions - 1)) + 1],
			entity.x,
			entity.y,
			entity:drawrot()
		)
	end

	entity:drawTeamTop()
end

-- Draws this building into the cache layer. By default, this just calls draw().
function BuildingComp.drawCached(entity: any)
	entity:draw()
end

function BuildingComp.payloadDraw(entity: any)
	local z = Draw.z()
	if entity.block.drawCached then
		Draw.z(entity.block.buildingCacheLayer.layer)
		entity:drawCached()
	end
	if entity.block.drawDynamic then
		Draw.z(z)
		entity:draw()
	end
end

function BuildingComp.drawTeamTop(entity: any)
	local block, team = entity.block, entity.team
	if block.teamRegion:found() then
		local region = block.teamRegions[team.id + 1]
		if region == block.teamRegion then
			Draw.color(team.color)
		end
		Draw.rect(region, entity.x, entity.y)
		Draw.color()
	end
end

function BuildingComp.drawLight(entity: any)
	local block = entity.block
	local liq = if block.hasLiquids and block.lightLiquid == nil then entity.liquids:current() else block.lightLiquid
	if block.hasLiquids and block.drawLiquidLight and liq.lightColor.a > f32(0.001) then
		--yes, I am updating in draw()... but this is purely visual anyway, better have it here than in update() where it
		--wastes time
		entity.visualLiquid =
			Mathf.lerpDelta(entity.visualLiquid, if entity.liquids:get(liq) >= f32(0.01) then 1 else 0, f32(0.06))
		entity:drawLiquidLight(liq, entity.visualLiquid)
	end
end

function BuildingComp.drawLiquidLight(entity: any, liquid: any, amount: number)
	if amount > f32(0.01) then
		local color = liquid.lightColor
		local fract = 1
		local opacity = color.a * fract
		if opacity > f32(0.001) then
			Drawf.light(entity.x, entity.y, entity.block.size * 30 * fract, color, f32(opacity * amount))
		end
	end
end

function BuildingComp.drawTeam(entity: any)
	local half = entity.block.size * vars().tilesize / 2
	Draw.color(entity.team.color)
	Draw.rect("block-border", entity.x - half + 4, entity.y - half + 4)
	Draw.color()
end

-- Draw this block's config overlay.
function BuildingComp.drawConfigure(entity: any)
	Draw.color(Pal.accent)
	Lines.stroke(1)
	Lines.square(entity.x, entity.y, entity.block.size * vars().tilesize / 2 + 1)
	Draw.reset()
end

function BuildingComp.drawDisabled(entity: any)
	Draw.color(Color.scarlet)
	Draw.alpha(f32(0.8))

	local size = 6
	Draw.rect(Icon.cancel:getRegion(), entity.x, entity.y, size, size)

	Draw.reset()
end

function BuildingComp.updateFogVisibility(entity: any)
	local team = vars().player.team
	if not entity.wasVisible and not entity:inFogTo(team) then
		local hi, lo = Long.shl(0, 1, team.id % 64) -- as Java shifts
		hi, lo = Long.bor(entity.visibleFlagsHi, entity.visibleFlagsLo, hi, lo)
		-- As BlockRenderer has it: 0 stays its class's.
		if hi ~= entity.visibleFlagsHi then
			entity.visibleFlagsHi = hi
		end
		if lo ~= entity.visibleFlagsLo then
			entity.visibleFlagsLo = lo
		end
		entity.wasVisible = true
		Idle.wake(entity)
		local renderer = vars().renderer
		renderer.blocks:updateShadow(entity)
		renderer.minimap:update(entity.tile)
		if entity.block.drawCached then
			entity:recache()
		end
	end
end

--endregion

-- Update table alignment after configuring.
function BuildingComp.updateTableAlign(entity: any, table_: any)
	local pos = Core.input:mouseScreen(entity.x, f32(f32(entity.y - f32(entity.block.size * vars().tilesize / 2)) - 1))
	table_:setPosition(f32(pos.x - Core.scene.marginLeft), f32(pos.y - Core.scene.marginBottom), Align.top)
end

-- The cursor to show over this building.
function BuildingComp.getCursor(entity: any): any
	return if entity.block.configurable and entity:interactable(vars().player.team)
		then SystemCursor.hand
		else SystemCursor.arrow
end

return BuildingComp
