--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/storage/CoreBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: partial: the data, init, postInit, canBreak, canReplace, canPlaceOn and the capacity bar slot; no building, spawn, drawing or stats.

-- A team's core: storage the whole base shares (linked StorageBlocks add their
-- capacity to its), the spawn point for its unitType, and the block a smaller core
-- upgrades into in place.
--
-- The translation:
--   - unitType reads UnitTypes.alpha at construction, upstream's field initializer:
--     a hand-made core from before a content build has none, as TargetDummy's has.
--     launchEffect is Fx.launch the same way. landZoomInterp is an Interp, a
--     function here (Interp's header); a content build's dumped Pow replaces it
--     with the dump's table, as BurstDrill's speedCurve is.
--   - nextItems, upstream's private static hand-off between beforePlaceBegan and
--     placeBegan, has no reader until placeBegan lands: the upgrade path errors.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: CoreBuild, upstream's inner class, comes with the buildings,
--     and with it the storage network, launch and landing. playerSpawn past its
--     guard (the player, the unit, the net) errors, and so do placeBegan and
--     beforePlaceBegan on a core being upgraded.
--   - Rendering: drawPlace, and the thruster regions, which stay nil. The sounds
--     and land music are nil, as every block's are. Stats: setStats, and Block's
--     setBars still errors there for a core's unitCapModifier: init is passed over
--     at that step in a content build, as any unported init is, with the light and
--     fog radii already set above it, so a content core's stats and the capacity
--     bar past that step aren't made until Stats land. UI: past that step the
--     capacity bar is stored under its name, its contents error, as every bar's do.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Interp = require("../../../arc/math/Interp")
local Num = require("../../../java/Num")
local StorageBlock = require("./StorageBlock")
local TargetPriority = require("../../../entities/TargetPriority")
local UnitTypes = require("../../../content/UnitTypes")
local Vars = require("../../../Vars")

local f32 = Num.f32

local CoreBlock = setmetatable({}, StorageBlock)
CoreBlock.__index = CoreBlock

export type CoreBlock = any

local function notPorted(what: string): never
	error(`CoreBlock: not yet ported ({what})`, 3)
end

CoreBlock.cloudScaling = f32(1700)
CoreBlock.cfinScl = f32(-2)
CoreBlock.cfinOffset = f32(0.3)
CoreBlock.calphaFinOffset = f32(0.25)
CoreBlock.cloudAlpha = f32(0.81)
CoreBlock.cloudAlphas = { 0, f32(0.5), 1, f32(0.1), 0, 0 }
CoreBlock.thrusterSizes = { 0, 0, 0, 0, f32(0.3), 1, 1, 1, 1, 1, 1, 1, 1, 0 }

function CoreBlock.construct(self: CoreBlock, name: string)
	StorageBlock.construct(self, name)
	self.thruster1 = nil -- top right
	self.thruster2 = nil -- bot left
	self.thrusterLength = f32(14 / 4)
	self.thrusterOffset = 0
	self.isFirstTier = false
	-- If false, players can't respawn at this core.
	self.allowSpawn = true
	-- If true, this core type requires a core zone to upgrade.
	self.requiresCoreZone = false
	self.incinerateNonBuildable = false

	self.unitType = UnitTypes.alpha
	self.landDuration = 160
	self.landMusic = nil -- Musics.land (music isn't ported)
	self.launchSoundVolume = 1
	self.landSoundVolume = 1
	self.launchSound = nil -- Sounds.coreLaunch (sounds aren't ported)
	self.landSound = nil -- Sounds.coreLand (sounds aren't ported)
	self.launchEffect = Fx.launch

	self.landZoomInterp = Interp.pow3
	self.landZoomFrom = f32(0.02)
	self.landZoomTo = 4

	self.captureInvicibility = 60 * 15

	self.solid = true
	self.update = true
	self.hasItems = true
	self.alwaysAllowDeposit = true
	self.priority = TargetPriority.core
	self.flags = EnumSet.of(BlockFlag.core)
	self.unitCapModifier = 10
	self.sync = false --core items are synced elsewhere
	self.drawDisabled = false
	self.canOverdrive = false
	self.commandable = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.drawCached = false
	self.drawDynamic = true
	self.allowedInPayloads = false

	--support everything
	self.replaceable = false
	self.destroySound = nil -- Sounds.explosionCore (sounds aren't ported)
	self.destroySoundVolume = f32(1.6)
end

function CoreBlock.new(name: string): CoreBlock
	local self = setmetatable({}, CoreBlock)
	CoreBlock.construct(self, name)
	return self
end

function CoreBlock.playerSpawn(tile: any, player: any)
	if player == nil or tile == nil or tile.build == nil or not CoreBlock.instanceOf(tile.build.block) then
		return
	end
	notPorted("units")
end

function CoreBlock.setStats(_self: CoreBlock)
	notPorted("Stats")
end

function CoreBlock.setBars(self: CoreBlock)
	Block.setBars(self)

	self:addBar("capacity", function(_entity: any): any
		return notPorted("UI")
	end)
end

function CoreBlock.init(self: CoreBlock)
	--assign to update clipSize internally
	self.lightRadius = f32(30 + 20 * self.size)
	self.fogRadius = math.max(self.fogRadius, Num.toInt(f32(f32(self.lightRadius / 8) * 3)) + 13)
	self.emitLight = true

	Block.init(self)
end

function CoreBlock.postInit(self: CoreBlock)
	Block.postInit(self)

	--sync shown planets with unit spawned
	self.unitType.shownPlanets:addAll(self.shownPlanets)
end

function CoreBlock.canBreak(_self: CoreBlock, tile: any): boolean
	--always keep at least 1 core to not lose the save
	return Vars.state:isEditor()
		or (
			Vars.state.rules.coreBuildAndConfig
			and CoreBlock.instanceOf(tile:block())
			and Vars.state.teams:cores(tile:team()).size > 1
		)
end

function CoreBlock.canReplace(self: CoreBlock, other: any): boolean
	--coreblocks can upgrade smaller cores
	return Block.canReplace(self, other) or (CoreBlock.instanceOf(other) and self.size >= other.size and other ~= self)
end

function CoreBlock.canPlaceOn(self: CoreBlock, tile: any, team: any, _rotation: number): boolean
	if tile == nil then
		return false
	end
	--in the editor or with gamerule, you can place them anywhere for convenience
	if Vars.state:isEditor() or Vars.state.rules.coreBuildAndConfig then
		return true
	end

	local core = team:core()

	--special floor upon which cores can be placed
	local linked = tile:getLinkedTilesAs(self, Block.tempTiles)
	if
		not linked:containsBoolf(function(o: any): boolean
			return not o:floor().allowCorePlacement or CoreBlock.instanceOf(o:block())
		end)
	then
		return true
	end

	--must have all requirements
	if
		core == nil
		or (
			not Vars.state.rules.infiniteResources
			and not core.items:has(self.requirements, Vars.state.rules.buildCostMultiplier)
		)
	then
		return false
	end

	return CoreBlock.instanceOf(tile:block())
		and self.size > tile:block().size
		and (
			not self.requiresCoreZone
			or linked:allMatch(function(o: any): boolean
				return o:floor().allowCorePlacement
			end)
		)
end

function CoreBlock.placeBegan(_self: CoreBlock, _tile: any, previous: any, _builder: any?)
	--finish placement immediately when a block is replaced.
	if CoreBlock.instanceOf(previous) then
		notPorted("World")
	end
end

function CoreBlock.beforePlaceBegan(_self: CoreBlock, tile: any, _previous: any)
	if tile.build ~= nil and CoreBlock.instanceOf(tile.build.block) then
		notPorted("buildings")
	end
end

function CoreBlock.drawPlace(_self: CoreBlock, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

-- Whether x is a CoreBlock: its class, or a superclass of its class, is CoreBlock.
function CoreBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == CoreBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return CoreBlock
