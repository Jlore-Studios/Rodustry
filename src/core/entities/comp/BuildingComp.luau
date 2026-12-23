--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BuildingComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: fields, create/init, tileX/tileY/isValid, writeBase/readBase and the save IO around them, pos/delta/edelta and the power-graph wiring; the sim, UI, rendering, sync and net wait for M4 and M9.

-- A building's data (docs/ENTITY_COMPONENTS.md): the mixin every Building assembles. It holds the comp's fields as a
-- fields table of defaults and its data-path methods as functions taking the entity first:
-- create/init (tile attach), add/tileX/tileY/isValid (the merged winners over Entityc/Posc/Healthc, named in
-- Building.luau), moduleBitmask/version, and writeBase/readBase/writeAll/readAll/write/read/writeSync/readSync.
--
-- @Import fields (x, y, health, maxHealth, team, dead) hold no storage here; they read Posc's, Teamc's and Healthc's.
-- Per-instance mutables: proximity is a fresh Seq.new(true, 6) per entity (Java's new Seq per instance); an entity's
-- constructor assigns it. suppressColor shares Pal.sapBullet, as Java's initializer shares the object (nothing
-- mutates it in place). visibleFlags is a long: two unsigned 32-bit halves, visibleFlagsHi and visibleFlagsLo.
--
-- What still errors, and why:
-- - init()'s ambient-sound registration: Sounds and control.sound aren't ported (the headless gate waits for the
--   Vars.headless decision).
-- - allowUpdate()'s EditorTile branch and the map-limit rect: Tile and Rules' limit fields aren't ported. With
--   default rules (no map limit, the only rules saves can build yet) the answer never reaches them.
-- - readBase()'s lastDisabler branch: World isn't ported. The items, liquids and power branches read into the
--   entity's module, or a throwaway one when it has none, as upstream's do.
-- - getPowerConnections()'s and powerGraphRemoved()'s link walks read Vars.world, which isn't ported: with links
--   to walk they error, and without any they never reach it, as upstream's don't.
-- - Team.get in readBase is the content filter saves use: a saved team id resolves through the ported Team.
--
-- Everything else in the comp (update and the whole sim, damage/kill/heal, dumping, configuration, drawing,
-- sense/control, the payloads but for getPayloads' nil, heat, consumption) waits for M4's world and saves (step 4, rest) and M9's sim and
-- sync, and is not here at all.
local Integer = require("../../java/Integer")
local Interval = require("../../arc/util/Interval")
local ItemModule = require("../../world/modules/ItemModule")
local LiquidModule = require("../../world/modules/LiquidModule")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local PowerGraph = require("../../world/blocks/power/PowerGraph")
local PowerModule = require("../../world/modules/PowerModule")
local Seq = require("../../arc/struct/Seq")
local Team = require("../../game/Team")
local Time = require("../../arc/util/Time")

-- Java's static final Seq<Building> tempBuilds: updatePowerGraph's scratch list.
local tempBuilds = Seq.new()

local BuildingComp = {}

export type Fields = {
	-- transient Tile tile: Tile isn't ported, so this is untyped until M4's world.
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
	dumpAccum = 0,
	sleeping = false,
	sleepTime = 0,
	initialized = false,
	wasDamaged = false,
	indexerBuildIndex = 0,
	indexerBuildTypeIndex = 0,
} :: Fields

local function notPorted(what: string): never
	error(`BuildingComp: not yet ported ({what})`, 3)
end

-- Vars, on first use: the fog and env rules below.
local function rules(): any
	return (require :: any)("../../Vars").state.rules
end

-- Sets up all the necessary variables, but does not add this entity anywhere.
function BuildingComp.create(entity: any, block: any, team: Team.Team): any
	entity.block = block
	entity.team = team

	entity.health = block.health
	entity.maxHealth = block.health
	entity.timerField = Interval.new(block.timers)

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
		BuildingComp.create(entity, tile:block(), team)
	else
		if entity.block.hasPower then
			entity.power.init = false
			--reinit power graph
			PowerGraph.new():add(entity)
		end
	end
	entity.proximity:clear()
	entity.rotation = rotation
	entity.tile = tile

	-- set(tile.drawx(), tile.drawy())
	entity.x = tile:drawx()
	entity.y = tile:drawy()

	if shouldAdd then
		entity:add()

		-- block.ambientSound is nil for Sounds.none; the headless gate waits for the Vars.headless decision.
		if entity.block.ambientSound ~= nil then
			notPorted("Sounds")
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

-- Merged tileX: BuildingComp wins over Posc (@Replace). tile.build's tile, not the position.
function BuildingComp.tileX(entity: any): number
	return entity.tile.x
end

-- Merged tileY: BuildingComp wins over Posc (@Replace).
function BuildingComp.tileY(entity: any): number
	return entity.tile.y
end

-- Merged isValid: BuildingComp wins over Healthc (@Replace). dead() is the generated getter for Healthc's field.
function BuildingComp.isValid(entity: any): boolean
	return entity.tile.build == entity and not entity.dead
end

-- Called after the block is placed in the world. May be called multiple times; per-block subclasses override it.
function BuildingComp.created(_entity: any) end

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

function BuildingComp.writeBase(entity: any, write: any)
	local writeVisibility = rules().fog and (entity.visibleFlagsHi ~= 0 or entity.visibleFlagsLo ~= 0)

	write:f(entity.health)
	write:b(Integer.bor(entity.rotation, 0x80))
	write:b(entity.team.id)
	write:b(if writeVisibility then 4 else 3) -- version
	write:b(if entity.enabled then 1 else 0)
	write:b(BuildingComp.moduleBitmask(entity))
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
	write:b(Num.toInt(Num.f32(Mathf.clamp(entity.efficiency) * 255)))
	write:b(Num.toInt(Num.f32(Mathf.clamp(entity.optionalEfficiency) * 255)))

	-- only write visibility when necessary, saving 8 bytes - implies new version
	if writeVisibility then
		write:l(entity.visibleFlagsHi, entity.visibleFlagsLo)
	end
end

function BuildingComp.readBase(entity: any, read: any)
	-- cap health by block health in case of nerfs
	entity.health = Num.min(read:f(), entity.block.health)
	local rot = read:b()
	entity.team = Team.get(read:b())

	entity.rotation = Integer.band(rot, 0x7F)

	local moduleBits = BuildingComp.moduleBitmask(entity)
	local legacy = true
	local version = 0

	-- new version
	if Integer.band(rot, 0x80) ~= 0 then
		version = read:b() -- version of entity save
		if version >= 1 then
			entity.enabled = read:b() == 1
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
		notPorted("World")
	end

	-- unnecessary consume module read in version 2 and below
	if version <= 2 then
		read:bool()
	end

	-- version 3 has efficiency numbers instead of bools
	if version >= 3 then
		entity.efficiency = Num.f32(read:ub() / 255)
		entity.potentialEfficiency = entity.efficiency
		entity.optionalEfficiency = Num.f32(read:ub() / 255)
	end

	-- version 4 has visibility flags
	if version == 4 then
		entity.visibleFlagsHi, entity.visibleFlagsLo = read:l()
	end
end

function BuildingComp.writeAll(entity: any, write: any)
	entity:writeBase(write)
	entity:write(write)
end

function BuildingComp.readAll(entity: any, read: any, revision: number)
	entity:readBase(read)
	entity:read(read, revision)
end

-- writeSync is writeAll: with genio = false there is no generated sync body. Interpolation waits for M9.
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

-- Returns the version of this Building IO code.
function BuildingComp.version(_entity: any): number
	return 0
end

function BuildingComp.allowUpdate(entity: any): boolean
	if entity.team == Team.derelict then
		return false
	end
	if not entity.block:supportsEnv(rules().env) then
		return false
	end
	if entity.block.privileged then
		return true
	end
	-- limitMapArea and the map rect aren't ported: only the default (no map limit) answers without the Tile.
	if rules().limitMapArea then
		return notPorted("Rules.limitMapArea")
	end
	return true
end

function BuildingComp.checkAllowUpdate(entity: any)
	if not entity:allowUpdate() then
		entity.enabled = false
	end
end

function BuildingComp.pos(entity: any): number
	return entity.tile:pos()
end

function BuildingComp.getPowerProduction(_entity: any): number
	return 0
end

-- Scaled delta.
function BuildingComp.delta(entity: any): number
	return Num.f32(Time.delta * entity.timeScale)
end

-- Efficiency * delta.
function BuildingComp.edelta(entity: any): number
	return Num.f32(entity.efficiency * BuildingComp.delta(entity))
end

-- The payload counts this building holds, which the payload consumers read: none here, the blocks that hold
-- payloads (UnitAssembler, PayloadAmmoTurret) override it.
function BuildingComp.getPayloads(_entity: any): any?
	return nil
end

-- Called shortly before this building is removed.
function BuildingComp.onProximityRemoved(entity: any)
	if entity.power ~= nil then
		BuildingComp.powerGraphRemoved(entity)
	end
end

-- Called after this building is created in the world. May be called multiple times, or when adjacent buildings change.
function BuildingComp.onProximityAdded(entity: any)
	if entity.power ~= nil then
		BuildingComp.updatePowerGraph(entity)
	end
end

function BuildingComp.updatePowerGraph(entity: any)
	for _, other in BuildingComp.getPowerConnections(entity, tempBuilds) do
		if other.power ~= nil then
			other.power.graph:addGraph(entity.power.graph)
		end
	end
end

function BuildingComp.powerGraphRemoved(entity: any)
	if entity.power == nil then
		return
	end

	entity.power.graph:remove(entity)
	if entity.power.links.size > 0 then
		notPorted("World")
	end
	entity.power.links:clear()
end

function BuildingComp.conductsTo(entity: any, _other: any): boolean
	return not entity.block.insulated
end

function BuildingComp.getPowerConnections(entity: any, out: any): any
	out:clear()
	if entity.power == nil then
		return out
	end

	for _, other in entity.proximity do
		if
			other ~= nil
			and other.power ~= nil
			and other.team == entity.team
			and not (entity.block.consumesPower and other.block.consumesPower and not entity.block.outputsPower and not other.block.outputsPower and not entity.block.conductivePower and not other.block.conductivePower)
			and entity:conductsTo(other)
			and other:conductsTo(entity)
			and not entity.power.links:contains(other:pos())
		then
			out:add(other)
		end
	end

	if entity.power.links.size > 0 then
		notPorted("World")
	end
	return out
end

return BuildingComp
