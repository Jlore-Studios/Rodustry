--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/Block.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the renames and the dump's conversions listed below; a block that a server has nowhere isn't visible (Rules.nowhere).

-- The base of every block: a floor, a wall, a conveyor, a turret. A block is content; what is placed in the world is
-- a Tile holding it, and a Building for a block that has one.
--
-- The translation:
-- - The constructor is construct(self, name) (Content's header): UnlockableContent's, then every field in Java's
--   order, then the body. Java's initBuilding() looks for the Building class nested in this block's class by
--   reflection: here subclass is the block's class (its metatable; the port's classes are never anonymous) and
--   buildType makes the first building class that class or a superclass names as buildClass, erroring for one that
--   isn't ported (docs/ENTITY_COMPONENTS.md, "A block's building class").
-- - Methods that share a name with a field take get (CLAUDE.md): variantRegions() is getVariantRegions. The
--   requirements(...) methods, which set the requirements field, are setRequirements(cat, stacks) and
--   setRequirements(cat, visible, stacks), told apart by their arguments, and requirements(cat, stacks, unlocked) is
--   setRequirementsBool.
-- - Overloads by arity are optional arguments: rotatedOutput(x, y, destination?), placeBegan(tile, previous,
--   builder?), changePlacementPath(points, rotation, diagonalOn?), consumeItem(item, amount?), consumeCoolant(amount,
--   allowLiquid?, allowGas?). addLiquidBar(Func) is addLiquidBarFunc. sense(Content) is senseContent.
-- - Java's ItemStack[], boolean[] and Consume[] fields are Luau arrays; a Class key (configurations) is the class's
--   module, void.class, the key a null config is handled under, is Block.VOID, Boolean.class is Block.BOOLEAN,
--   int[].class is Block.INT_ARRAY, Integer.class is Block.INTEGER, and Point2[].class is Block.POINT2_ARRAY.
-- - ForceProjector has a breakSound of its own, its shield's, which hides this class's. There this class's is under the
--   dump's name for it, BREAK_SOUND, and getBreakSound finds either.
-- - ContentData decodes a map from the dump as a plain table of its pairs ({ ["$map"] = ... }), not into the map the
--   constructor made; init first puts each of Block's maps (barMap, configurations, researchCostMultipliers) back in
--   its class with those pairs.
--
-- - init first puts each dumped consumer back in its class (convertConsumers, as UnitType's init does its weapons). One
--   that names no class of consumer errors.
--
-- The TextureRegion fields are nil until load, which a headless game never calls.
local Align = require("../arc/util/Align")
local Bar = require("../ui/Bar")
local BlockFlag = require("./meta/BlockFlag")
local BlockGroup = require("./meta/BlockGroup")
local BlockRenderer = require("../graphics/BlockRenderer")
local BuildingCacheLayer = require("../graphics/BuildingCacheLayer")
local BuildVisibility = require("./meta/BuildVisibility")
local CacheLayer = require("../graphics/CacheLayer")
local Category = require("../type/Category")
local Color = require("../arc/graphics/Color")
local Consume = require("./consumers/Consume")
local ConsumeCoolant = require("./consumers/ConsumeCoolant")
local ConsumeItems = require("./consumers/ConsumeItems")
local ConsumeLiquid = require("./consumers/ConsumeLiquid")
local ConsumeLiquidBase = require("./consumers/ConsumeLiquidBase")
local ConsumeLiquids = require("./consumers/ConsumeLiquids")
local ConsumePower = require("./consumers/ConsumePower")
local ConsumePowerCondition = require("./consumers/ConsumePowerCondition")
local ConsumePowerDynamic = require("./consumers/ConsumePowerDynamic")
local ContentRegions = require("../gen/ContentRegions")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local DrawBlock = require("./draw/DrawBlock")
local Drawf = require("../graphics/Drawf")
local EnumSet = require("../arc/struct/EnumSet")
local Env = require("./meta/Env")
local Fonts = require("../ui/Fonts")
local Fx = require("../content/Fx")
local Geometry = require("../arc/math/geom/Geometry")
local GlyphLayout = require("../arc/graphics/g2d/GlyphLayout")
local Item = require("../type/Item")
local ItemStack = require("../type/ItemStack")
local LAccess = require("../logic/LAccess")
local Log = require("../arc/util/Log")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local MultiPacker = require("../graphics/MultiPacker")
local Num = require("../java/Num")
local ObjectFloatMap = require("../arc/struct/ObjectFloatMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local OrderedMap = require("../arc/struct/OrderedMap")
local Pal = require("../graphics/Pal")
local Pixmap = require("../arc/graphics/Pixmap")
local Pixmaps = require("../arc/graphics/Pixmaps")
local Pools = require("../arc/util/pooling/Pools")
local Rules = require("../game/Rules")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Senseable = require("../logic/Senseable")
local Sort = require("../arc/struct/Sort")
local Stat = require("./meta/Stat")
local StatUnit = require("./meta/StatUnit")
local StatValues = require("./meta/StatValues")
local Structs = require("../arc/util/Structs")
local TargetPriority = require("../entities/TargetPriority")
local Team = require("../game/Team")
local TextureAtlas = require("../arc/graphics/g2d/TextureAtlas")
local Time = require("../arc/util/Time")
local UI = require("../core/UI")
local UnlockableContent = require("../ctype/UnlockableContent")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")
local Attributes = require("./blocks/Attributes")
local RandomSound = require("../arc/audio/RandomSound")
local Renderer = require("../core/Renderer")
local Sounds = require("../gen/Sounds")

local f32 = Num.f32
local idiv = Num.idiv
-- A liquid bar names its liquid once there is more than this of it.
local LIQUID_SHOWN = f32(0.001)

local Block = setmetatable({}, UnlockableContent)
Block.__index = Block

export type Block = any

local function notPorted(what: string): never
	error(`Block: not yet ported ({what})`, 3)
end

local function world(): any
	local found: any = Vars.world
	if found == nil then
		error("Block: Vars.world isn't set", 3)
	end
	return found
end

local function tilesize(): number
	return Vars.tilesize
end

-- Whether x's class is cls or extends it (Java's instanceof).
local function isA(x: any, cls: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local mt = getmetatable(x)
	while mt ~= nil do
		if rawequal(mt, cls) then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Whether a class (a module) is cls or extends it (Java's cls.isAssignableFrom(class)).
local function isSubclass(class: any, cls: any): boolean
	while type(class) == "table" do
		if rawequal(class, cls) then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

-- A map ContentData decoded as a plain table of pairs, put back in its class (the header says why).
local function adoptMap(value: any, class: any): any
	if type(value) == "table" and getmetatable(value) == nil and value["$map"] ~= nil then
		local map = class.new()
		for _, pair in value["$map"] do
			map:put(pair[1], pair[2])
		end
		return map
	end
	return value
end

local contentDataModule: any = nil

-- One dumped consumer back in its class, in place: ContentData holds it as a plain table with its Java class
-- in "$class" (an anonymous one's superclass in "$extends"). In place keeps the one object ($same) the dump
-- shares between consPower and the builder. A consumer whose class isn't ported stays the plain table.
local function asConsumer(object: any): any
	if type(object) ~= "table" or type(object["$class"]) ~= "string" or Consume.instanceOf(object) then
		return object
	end
	if contentDataModule == nil then
		contentDataModule = (require :: any)("../content/ContentData")
	end
	local ContentData = contentDataModule
	local class = ContentData.module(object["$class"])
	if class == nil and object["$anon"] and object["$overrides"] ~= nil and #object["$overrides"] == 0 then
		class = ContentData.module(object["$extends"])
	end
	if class == nil or type(class.new) ~= "function" then
		return object
	end
	object["$class"] = nil
	object["$anon"] = nil
	object["$extends"] = nil
	object["$overrides"] = nil
	setmetatable(object, class)
	-- A dumped filter consumer's filter is the dump's marker for its constructor's lambda, where the
	-- class's filter is always that lambda (ConsumeCoolant's header): reinstall it over this instance,
	-- as UnitType's ability conversion hands a marked lambda a fresh value.
	if
		type(object.filter) == "table"
		and object.filter["$lambda"] ~= nil
		and type(class.installFilter) == "function"
	then
		class.installFilter(object)
	end
	-- So is its multiplier, for one that keeps Consume's own.
	if type(object.multiplier) == "table" and object.multiplier["$lambda"] == "mindustry.world.consumers.Consume" then
		object.multiplier = Consume.one
	end
	return object
end

-- Java's void.class: the key configClear's handler is stored under.
Block.VOID = table.freeze({})
-- Java's Boolean.class: the key a boolean config's handler is stored under (Door's open, a switch's enabled).
Block.BOOLEAN = table.freeze({})
-- Java's int[].class: the key an int-array config's handler is stored under (TargetDummy's dummy settings).
Block.INT_ARRAY = table.freeze({})
-- Java's Integer.class: the key an int config's handler is stored under (a power node's link, a light's color).
Block.INTEGER = table.freeze({})
-- Java's Point2[].class: the key a point-array config's handler is stored under (a power node's links).
Block.POINT2_ARRAY = table.freeze({})
-- Java's String.class: the key a text config's handler is stored under (a message, a processor's tag).
Block.STRING = table.freeze({})
-- Java's byte[].class: the key a byte-array config's handler is stored under (a canvas's pixels, a processor's code).
Block.BYTE_ARRAY = table.freeze({})
-- Java's Character.class: the key a character config's handler is stored under (a processor's icon tag).
Block.CHARACTER = table.freeze({})

Block.tempTiles = Seq.new()
Block.tempBuilds = Seq.new()

Block.BREAK_SOUND = "breakSound@mindustry.world.Block"

function Block.construct(self: Block, name: string)
	UnlockableContent.construct(self, name)
	-- If true, buildings have an ItemModule.
	self.hasItems = false
	-- If true, buildings have a LiquidModule.
	self.hasLiquids = false
	-- If true, buildings have a PowerModule.
	self.hasPower = false
	-- Flag for determining whether this block outputs liquid somewhere; used for connections.
	self.outputsLiquid = false
	-- Used by certain power blocks (nodes) to flag as non-consuming of power. True by default, even if this block has
	-- no power.
	self.consumesPower = true
	-- If true, this block is a generator that can produce power.
	self.outputsPower = false
	-- If false, power nodes cannot connect to this block.
	self.connectedPower = true
	-- If true, this block can conduct power like a cable.
	self.conductivePower = false
	-- If true, this block can output payloads; affects blending.
	self.outputsPayload = false
	-- If true, this block can input payloads. Affects unit payload enter and pathfinding behaviors.
	self.acceptsUnitPayloads = false
	-- If true, payloads will attempt to move into this block.
	self.acceptsPayload = false
	-- Visual flag use for blending of certain transportation blocks.
	self.acceptsItems = false
	-- If true, this block won't be affected by the onlyDepositCore rule.
	self.alwaysAllowDeposit = false
	-- If false, this block cannot be placed in payloads.
	self.allowedInPayloads = true
	-- Cooldown, in seconds, applied to player item depositing when any item is deposited to this block. Overrides the
	-- itemDepositCooldown if non-negative.
	self.depositCooldown = -1
	-- If true, all item capacities of this block are separate instead of pooled as one number.
	self.separateItemCapacity = false
	-- maximum items this block can carry (usually, this is per-type of item)
	self.itemCapacity = 10
	-- maximum total liquids this block can carry if hasLiquids = true. Default value is 10, scales with max liquid
	-- consumption in ConsumeLiquid
	self.liquidCapacity = -1
	-- higher numbers increase liquid output speed; TODO remove and replace with better liquids system
	self.liquidPressure = 1
	-- If true, this block outputs to its facing direction, when applicable.
	-- Used for blending calculations.
	self.outputFacing = true
	-- if true, this block does not accept input from the sides (used for armored conveyors)
	self.noSideBlend = false
	-- whether to display flow rate
	self.displayFlow = true
	-- whether this block is visible in the editor
	self.inEditor = true
	-- if true, buildEditorConfig will be called for configuring this block in the editor.
	self.editorConfigurable = false
	-- the last configuration value applied to this block.
	self.lastConfig = nil
	-- whether to save the last config and apply it to newly placed blocks
	self.saveConfig = false
	-- whether to allow copying the config through middle click
	self.copyConfig = true
	-- if true, double-tapping this configurable block clears configuration.
	self.clearOnDoubleTap = false
	-- whether this block has a tile entity that updates
	self.update = false
	-- whether this block has health and can be destroyed. note that setting this to false does nothing if update =
	-- true!
	self.destructible = false
	-- whether unloaders work on this block
	self.unloadable = true
	-- if true, this block acts a duct and will connect to armored ducts from the side.
	self.isDuct = false
	-- whether units can resupply by taking items from this block
	self.allowResupply = false
	-- whether this is solid
	self.solid = false
	-- whether this block CAN be solid.
	self.solidifes = false
	-- if true, this counts as a non-solid block to this team.
	self.teamPassable = false
	-- if true, this block cannot be hit by bullets unless explicitly targeted.
	self.underBullets = false
	-- whether this is rotatable
	self.rotate = false
	-- if rotate is true and this is false, the region won't rotate when drawing
	self.rotateDraw = true
	-- if rotate is true and this is false, the region won't rotate when drawing in the editor
	self.rotateDrawEditor = true
	-- visual rotation offset used in broken plan rendering
	self.visualRotationOffset = 0
	-- if rotate = false and this is true, rotation will be locked at 0 when placing (default); advanced use only
	self.lockRotation = true
	-- if true, this block won't face the line drag direction
	self.ignoreLineRotation = false
	-- if true, schematic flips with this block are inverted.
	self.invertFlip = false
	-- number of different variant regions to use
	self.variants = 0
	-- whether to draw a rotation arrow - this does not apply to lines of blocks
	self.drawArrow = true
	-- whether to draw the team corner by default
	self.drawTeamOverlay = true
	-- for static blocks only: if true, tile data() is saved in world data.
	self.saveData = false
	-- whether you can break this with rightclick
	self.breakable = false
	-- if true, this block will be broken by certain units stepping/moving over it
	self.unitMoveBreakable = false
	-- whether to add this block to brokenblocks
	self.rebuildable = true
	-- if true, this logic-related block can only be used with privileged processors (or is one itself)
	self.privileged = false
	-- whether this block can only be placed on water
	self.requiresWater = false
	-- whether this block can be placed on any liquids, anywhere
	self.placeableLiquid = false
	-- whether this block can be placed directly by the player via PlacementFragment
	self.placeablePlayer = true
	-- whether this floor can be placed on.
	self.placeableOn = true
	-- whether this block has insulating properties.
	self.insulated = false
	-- whether the sprite is a full square.
	self.squareSprite = true
	-- whether this block absorbs laser attacks.
	self.absorbLasers = false
	-- if false, the status is never drawn
	self.enableDrawStatus = true
	-- whether to draw disabled status
	self.drawDisabled = true
	-- whether to automatically reset enabled status after a logic block has not interacted for a while.
	self.autoResetEnabled = true
	-- if true, the block stops updating when disabled
	self.noUpdateDisabled = false
	-- if true, this block updates when it's a payload in a unit.
	self.updateInUnits = true
	-- if true, this block updates in payloads in units regardless of the experimental game rule
	self.alwaysUpdateInUnits = false
	-- @deprecated use allowedInPayloads instead
	self.canPickup = true
	-- if false, only incinerable liquids are dropped when deconstructing; otherwise, all liquids are dropped.
	self.deconstructDropAllLiquid = false
	-- Whether to use this block's color in the minimap. Only used for overlays.
	self.useColor = true
	-- item that drops from this block, used for drills
	self.itemDrop = nil
	-- if true, this block cannot be mined by players. useful for annoying things like sand.
	self.playerUnmineable = false
	-- Affinities for floors.
	self.attributes = Attributes.new()
	-- Health per square tile that this block occupies; essentially, this is multiplied by size * size. Overridden if
	-- health is > 0. If <0, the default is 40.
	self.scaledHealth = -1
	-- building health; -1 to use scaledHealth
	self.health = -1
	-- damage absorption, similar to unit armor
	self.armor = 0
	-- base block explosiveness
	self.baseExplosiveness = 0
	-- scaling of explosiveness based on items/liquids
	self.explosivenessScale = 1
	-- scaling of explosion flammability based on items/liquids
	self.flammabilityScale = 1
	-- base value for screen shake upon destruction
	self.baseShake = 3
	-- bullet that this block spawns when destroyed
	self.destroyBullet = nil
	-- if true, destroyBullet is spawned on the block's team instead of Derelict team
	self.destroyBulletSameTeam = false
	-- liquid used for lighting
	self.lightLiquid = nil
	-- whether cracks are drawn when this block is damaged
	self.drawCracks = true
	-- whether rubble is created when this block is destroyed
	self.createRubble = true
	-- whether this block can be placed on edges of liquids.
	self.floating = false
	-- multiblock size
	self.size = 1
	-- multiblock offset
	self.offset = 0
	-- offset for iteration (internal use only)
	self.sizeOffset = 0
	-- Clipping size of this block. Should be as large as the block will draw.
	self.clipSize = -1
	-- Clipping size for lights only.
	self.lightClipSize = 0
	-- When placeRangeCheck is enabled, this is the range checked for enemy blocks.
	self.placeOverlapRange = 50
	-- Multiplier of damage dealt to this block by tanks. Does not apply to crawlers.
	self.crushDamageMultiplier = 1
	-- If true, this block is instantly destroyed by tanks with crushFragile set to true.
	self.crushFragile = false
	-- Max of timers used.
	self.timers = 0
	-- Cache layer. Only used for 'cached' rendering of blocks (not buildings).
	self.cacheLayer = CacheLayer.normal
	-- If true, draw() will be called on the building.
	self.drawDynamic = true
	-- If enabled, drawCached() will be called on the building.
	self.drawCached = false
	self.buildingCacheLayer = BuildingCacheLayer.normal
	-- Special flag; if false, floor will be drawn under this block even if it is cached.
	self.fillsTile = true
	-- If true, this block can be covered by darkness / fog even if synthetic.
	self.forceDark = false
	-- whether this block can be replaced in all cases
	self.alwaysReplace = false
	-- if false, this block can never be replaced.
	self.replaceable = true
	-- The block group. Unless canReplace is overridden, blocks in the same group can replace each other.
	self.group = BlockGroup.none
	-- List of block flags. Used for AI indexing.
	self.flags = EnumSet.of()
	-- Targeting priority of this block, as seen by enemies.
	self.priority = TargetPriority.base
	-- How much this block affects the unit cap by.
	-- The block flags must contain unitModifier in order for this to work.
	self.unitCapModifier = 0
	-- Whether the block can be tapped and selected to configure.
	self.configurable = false
	-- Sound played when this block is configured.
	self.configureSound = Sounds.click
	-- If true, this block does not have pointConfig with a transform called on map resize.
	self.ignoreResizeConfig = false
	-- If true, this building can be selected like a unit when commanding.
	self.commandable = false
	-- If true, the building inventory can be shown with the config.
	self.allowConfigInventory = true
	-- If true, the building inventory will be placed diagonally on the top right.
	self.diagonalConfigInventory = false
	-- Defines how large selection menus, such as that of sorters, should be.
	self.selectionRows = 5
	self.selectionColumns = 4
	-- If true, this block can be configured by logic.
	self.logicConfigurable = false
	-- If true, configuration is delayed when playing the landing block buildup animation. This may be removed in the
	-- future!
	self.delayLandingConfig = false
	-- Whether this block consumes touchDown events when tapped.
	self.consumesTap = false
	-- Whether to draw the glow of the liquid for this block, if it has one.
	self.drawLiquidLight = true
	-- Environmental flags that are *all* required for this block to function. 0 = any environment
	self.envRequired = 0
	-- The environment flags that this block can function in. If the env matches any of these, it will be enabled.
	self.envEnabled = Env.terrestrial
	-- The environment flags that this block *cannot* function in. If the env matches any of these, it will be
	-- *disabled*.
	self.envDisabled = 0
	-- Whether to periodically sync this block across the network.
	self.sync = false
	-- Whether this block uses conveyor-type placement mode.
	self.conveyorPlacement = false
	-- If false, diagonal placement (ctrl) for this block is not allowed.
	self.allowDiagonal = true
	-- Whether to swap the diagonal placement modes.
	self.swapDiagonalPlacement = false
	-- Whether to allow rectangular placement, as opposed to a line.
	self.allowRectanglePlacement = false
	-- Build queue priority in schematics.
	self.schematicPriority = 0
	-- The color of this block when displayed on the minimap or map preview.
	-- Do not set manually! This is overridden when loading for most blocks.
	self.mapColor = Color.new(0, 0, 0, 1)
	-- Whether this block has a minimap color.
	self.hasColor = false
	-- Whether units target this block.
	self.targetable = true
	-- If true, this block attacks and is considered a turret in the indexer. Building must implement Ranged.
	self.attacks = false
	-- If true, this block is mending-related and can be suppressed with special units/missiles.
	self.suppressable = false
	-- Whether the overdrive core has any effect on this block.
	self.canOverdrive = true
	-- Outlined icon color.
	self.outlineColor = Color.valueOf("404049")
	-- Whether any icon region has an outline added.
	self.outlineIcon = false
	-- Outline icon radius.
	self.outlineRadius = 4
	-- Which of the icon regions gets the outline added. Uses last icon if <= 0.
	self.outlinedIcon = -1
	-- Whether this block has a shadow under it.
	self.hasShadow = true
	-- If true, a custom shadow (name-shadow) is drawn under this block.
	self.customShadow = false
	-- Should the sound made when this block is built change in pitch.
	self.placePitchChange = true
	-- Should the sound made when this block is deconstructed change in pitch.
	self.breakPitchChange = true
	-- Sound made when this block is built.
	self.placeSound = Sounds.unset
	-- Sound made when this block is deconstructed.
	self.breakSound = Sounds.unset
	-- Sounds made when this block is destroyed.
	self.destroySound = Sounds.unset
	-- Volume of destruction sound.
	self.destroySoundVolume = 1
	-- Range of destroy sound.
	self.destroyPitchMin = 1
	self.destroyPitchMax = 1
	-- How reflective this block is.
	self.albedo = 0
	-- Environmental passive light color.
	self.lightColor = Color.white:cpy()
	-- If true, drawLight() will be called for this block.
	self.emitLight = false
	-- If true, this block obstructs light emitted by other blocks.
	self.obstructsLight = true
	-- Radius of the light emitted by this block.
	self.lightRadius = 60

	-- How much fog this block uncovers, in tiles. Cannot be dynamic. <= 0 to disable.
	self.fogRadius = -1

	-- The sound that this block makes while idle. Uses one sound loop for all blocks.
	self.ambientSound = Sounds.none
	-- Idle sound base volume.
	self.ambientSoundVolume = f32(0.05)

	-- Cost of constructing this block.
	self.requirements = {}
	-- Category in place menu.
	self.category = Category.distribution
	-- Time to build this block in ticks. If this value is <0, it is calculated dynamically.
	self.buildTime = -1
	-- Whether this block is visible and can currently be built.
	self.buildVisibility = BuildVisibility.hidden
	-- Multiplier for speed of building this block.
	self.buildCostMultiplier = 1
	-- Build completion at which deconstruction finishes.
	self.deconstructThreshold = 0
	-- If true, this block deconstructs immediately. Instant deconstruction implies no resource refund.
	self.instantDeconstruct = false
	-- If true, this block constructs immediately. This implies no resource requirement, and ignores configs - do not
	-- use, this is for performance only!
	self.instantBuild = false
	-- If true, this block can be placed even in "dark" areas. Only used for editor static walls.
	self.ignoreBuildDarkness = false
	-- Effect for placing the block. Passes size as rotation.
	self.placeEffect = Fx.placeBlock
	-- Effect for breaking the block. Passes size as rotation.
	self.breakEffect = Fx.breakBlock
	-- Effect for destroying the block.
	self.destroyEffect = Fx.dynamicExplosion
	-- Multiplier for cost of research in tech tree.
	self.researchCostMultiplier = 1
	-- Cost multipliers per-item.
	self.researchCostMultipliers = ObjectFloatMap.new()
	-- Override for research cost. Uses multipliers above and building requirements if not set.
	self.researchCost = nil
	-- If set, all blocks will be forced to be this team.
	self.forceTeam = nil
	-- Whether this block has instant transfer.
	self.instantTransfer = false
	-- Maximum number of instantTransfer consecutive blocks.
	self.maxConsecutive = 2
	-- Whether you can rotate this block after it is placed.
	self.quickRotate = true
	-- If true, this derelict block can be repair by clicking it.
	self.allowDerelictRepair = true
	-- Main subclass. Non-anonymous.
	self.subclass = nil
	-- Scroll position for certain blocks.
	self.selectScroll = 0
	-- Building that is created for this block. Initialized in init() via reflection. Set manually if modded.
	self.buildType = nil
	-- Configuration handlers by type.
	self.configurations = ObjectMap.new()
	-- Consumption filters.
	self.itemFilter = {}
	self.liquidFilter = {}
	-- Array of consumers used by this block. Only populated after init().
	self.consumers = {}
	self.optionalConsumers = {}
	self.nonOptionalConsumers = {}
	self.updateConsumers = {}
	-- Set to true if this block has any consumers in its array.
	self.hasConsumers = false
	-- The single power consumer, if applicable.
	self.consPower = nil

	-- Map of bars by name.
	self.barMap = OrderedMap.new()
	-- List for building up consumption before init().
	self.consumeBuilder = Seq.new()

	self.generatedIcons = nil

	-- Regions indexes from icons() that are rotated. If either of these is not -1, other regions won't be rotated in
	-- ConstructBlocks.
	self.regionRotated1 = -1
	self.regionRotated2 = -1
	self.region = nil
	self.customShadowRegion = nil
	self.teamRegion = nil
	self.teamRegions = nil
	self.variantRegions = nil
	self.variantShadowRegions = nil

	-- Dump timer ID.
	self.timerDump = self.timers
	self.timers += 1
	-- How often to try dumping items in ticks, e.g. 5 = 12 times/sec
	self.dumpTime = 5

	-- The constructor's body.
	self:initBuilding()
	self.selectionSize = 28
end

function Block.new(name: string): Block
	local self = setmetatable({}, Block)
	Block.construct(self, name)
	return self
end

-- The region of a tile's block, one of its variants by the tile's place.
local function variant(tile: any, regions: { any }): any
	return regions[Mathf.randomSeedInt(tile:pos(), 0, math.max(0, #regions - 1)) + 1]
end

function Block.drawBase(self: Block, tile: any)
	-- delegates to building unless it is null
	if tile.build ~= nil then
		tile.build:draw()
	else
		Draw.rect(
			if self.variants == 0 then self.region else variant(tile, self.variantRegions),
			tile:drawx(),
			tile:drawy()
		)
	end
end

function Block.drawBaseCached(self: Block, tile: any)
	-- delegates to building unless it is null
	if tile.build ~= nil then
		tile.build:drawCached()
	else
		Draw.rect(
			if self.variants == 0 then self.region else variant(tile, self.variantRegions),
			tile:drawx(),
			tile:drawy()
		)
	end
end

function Block.drawShadow(self: Block, tile: any)
	Draw.color(0, 0, 0, BlockRenderer.shadowColor.a)
	Draw.rect(
		if self.variants == 0 then self.customShadowRegion else variant(tile, self.variantShadowRegions),
		tile:drawx(),
		tile:drawy()
	)
	Draw.color()
end

function Block.percentSolid(self: Block, x: number, y: number): number
	local tile = world():tile(x, y)
	if tile == nil then
		return 0
	end
	local sum = tile:getLinkedTilesAs(self, Block.tempTiles):sumf(function(other: any): number
		return if not other:floor().isLiquid then 1 else 0
	end)
	return f32(f32(sum / self.size) / self.size)
end

function Block.drawEnvironmentLight(self: Block, tile: any)
	Drawf.light(tile:worldx(), tile:worldy(), self.lightRadius, self.lightColor, self.lightColor.a)
end

-- Drawn when you are placing a block.
function Block.drawPlace(self: Block, x: number, y: number, rotation: number, _valid: boolean)
	self:drawPotentialLinks(x, y)
	self:drawOverlay(x * tilesize() + self.offset, y * tilesize() + self.offset, rotation)
end

-- Draws a region to overlay a specific side of this block. This method makes sure it is placed at the edge of the
-- side.
function Block.drawSideRegion(self: Block, region: any, x: number, y: number, rotation: number)
	local p = Geometry.d4(Mathf.modInt(rotation, 4))
	local s = self.size * tilesize() / 2

	Draw.rect(
		region,
		x + p.x * (s - region.width / 2 * region:scl()),
		y + p.y * (s - region.width / 2 * region:scl()),
		rotation * 90
	)
end

function Block.drawPotentialLinks(self: Block, x: number, y: number)
	if (self.consumesPower or self.outputsPower) and self.hasPower and self.connectedPower then
		local tile = world():tile(x, y)
		if tile ~= nil then
			-- On first use: the nodes are blocks.
			local PowerNode = (require :: any)("./blocks/power/PowerNode")
			local BeamNode = (require :: any)("./blocks/power/BeamNode")
			local px, py = f32(x * tilesize() + self.offset), f32(y * tilesize() + self.offset)

			PowerNode.getNodeLinks(tile, self, Vars.player.team, function(other: any)
				local node = other.block
				Draw.color(node.laserColor1, f32(Renderer.laserOpacity * 0.5))
				node:drawLaser(px, py, other.x, other.y, self.size, other.block.size)

				Drawf.square(other.x, other.y, other.block.size * tilesize() / 2 + 2, Pal.place)
			end)

			BeamNode.getNodeLinks(tile, self, Vars.player.team, function(other: any)
				local node = other.block
				Draw.color(node.laserColor1, f32(Renderer.laserOpacity * 0.5))
				node:drawLaser(other.x, other.y, px, py, self.size, other.block.size)

				Drawf.square(other.x, other.y, other.block.size * tilesize() / 2 + 2, Pal.place)
			end)
		end
	end
end

-- drawPlaceText(text, x, y, valid) and drawPlaceText(text, x, y, color, drawLine).
-- Returns the text's width.
function Block.drawPlaceText(self: Block, text: string, x: number, y: number, a: any, drawLine: boolean?): number
	local color = a
	if type(a) == "boolean" then
		color, drawLine = if a then Pal.accent else Pal.remove, true
	end
	if (Vars :: any).renderer.pixelate then
		return 0
	end

	local font = Fonts.outline
	local layout = Pools.obtain(GlyphLayout, GlyphLayout.new :: any)
	local ints = font:usesIntegerPositions()
	font:setUseIntegerPositions(false)
	font:getData():setScale(f32(0.25 / Scl.scl(1)))
	layout:setText(font, text)

	local width = layout.width

	font:setColor(color)
	local dx = f32(x * tilesize() + self.offset)
	local dy = f32(f32(f32(y * tilesize() + self.offset) + self.size * tilesize() / 2) + 3)
	font:draw(text, dx, f32(f32(dy + layout.height) + 1), Align.center)
	dy = f32(dy - 1)
	if drawLine then
		local left = f32(f32(dx - f32(width / 2)) - 2)
		local right = f32(f32(dx + f32(width / 2)) + 1.5)
		Lines.stroke(2, Color.darkGray)
		Lines.line(left, dy, right, dy)
		Lines.stroke(1, color)
		Lines.line(left, dy, right, dy)
	end

	font:setUseIntegerPositions(ints)
	font:setColor(Color.white)
	font:getData():setScale(1)
	Draw.reset()
	Pools.free(layout)

	return width
end

-- Drawn when placing and when hovering over.
function Block.drawOverlay(_self: Block, _x: number, _y: number, _rotation: number) end

function Block.displayShadow(self: Block, _tile: any): boolean
	return self.hasShadow
end

function Block.sumAttribute(self: Block, attr: any, x: number, y: number): number
	if attr == nil then
		return 0
	end
	local tile = world():tile(x, y)
	if tile == nil then
		return 0
	end
	return tile:getLinkedTilesAs(self, Block.tempTiles):sumf(function(other: any): number
		return if not self.floating
				and not self.placeableLiquid
				and other:floor():isDeep()
			then 0
			else other:floor().attributes:get(attr)
	end)
end

function Block.getDisplayIcon(self: Block, tile: any): any
	return if tile.build == nil then self.uiIcon else tile.build:getDisplayIcon()
end

function Block.getDisplayName(self: Block, tile: any): string
	return if tile.build == nil then self.localizedName else tile.build:getDisplayName()
end

-- A custom minimap color for this or 0 to use default colors.
function Block.minimapColor(_self: Block, _tile: any): number
	return 0
end

function Block.getColor(self: Block, tile: any): any
	local mc = self:minimapColor(tile)
	if mc == 0 then
		return self.mapColor
	end
	return Tmp.c3:setInt(mc)
end

function Block.outputsItems(self: Block): boolean
	return self.hasItems
end

-- Whether this block can be placed on the specified tile.
function Block.canPlaceOn(_self: Block, _tile: any, _team: any, _rotation: number): boolean
	return true
end

-- Whether this block can be broken on the specified tile.
function Block.canBreak(_self: Block, _tile: any): boolean
	return true
end

-- rotatedOutput(x, y), and rotatedOutput(fromX, fromY, destination), which Java has call the first.
function Block.rotatedOutput(self: Block, _x: number, _y: number, _destination: any?): boolean
	return self.rotate
end

function Block.synthetic(self: Block): boolean
	return self.update or self.destructible
end

function Block.checkForceDark(self: Block, _tile: any): boolean
	return self.forceDark
end

-- If true, the 'map edge' darkness will be applied to this block.
function Block.isDarkened(self: Block, tile: any): boolean
	return self.solid and ((not self:synthetic() and self.fillsTile) or self:checkForceDark(tile))
end

function Block.setStats(self: Block)
	UnlockableContent.setStats(self)

	self.stats.useCategories = true

	self.stats:add(Stat.size, "@x@", { self.size, self.size })

	if self:synthetic() then
		self.stats:add(Stat.health, self.health, StatUnit.none)
		if self.armor > 0 then
			self.stats:add(Stat.armor, self.armor, StatUnit.none)
		end
	end

	if self:canBeBuilt() and #self.requirements > 0 then
		self.stats:add(Stat.buildTime, f32(self.buildTime / 60), StatUnit.seconds)
		self.stats:add(Stat.buildCost, StatValues.items(false, self.requirements))
	end

	if self.instantTransfer then
		-- StatUnit.instant.localized() needs Core.bundle, which errors there.
		self.stats:add(Stat.itemsMoved, StatUnit.instant:localized())
		self.stats:add(Stat.maxConsecutive, self.maxConsecutive, StatUnit.none)
	end

	for _, c in self.consumers do
		c:display(self.stats)
	end

	-- Note: Power stats are added by the consumers.
	if self.hasLiquids then
		self.stats:add(Stat.liquidCapacity, self.liquidCapacity, StatUnit.liquidUnits)
	end
	if self.hasItems then
		if self.itemCapacity > 0 then
			self.stats:add(Stat.itemCapacity, self.itemCapacity, StatUnit.items)
		elseif self.instantTransfer or self.itemCapacity == 0 then
			self.stats:add(
				Stat.itemCapacity,
				Core.bundle:format("none", {}) .. ". " .. Core.bundle:format("unabletoclog", {})
			)
		end
	end
end

function Block.addBar(self: Block, name: string, sup: (any) -> any)
	self.barMap:put(name, sup)
end

function Block.removeBar(self: Block, name: string)
	self.barMap:remove(name)
end

function Block.listBars(self: Block): any
	return self.barMap:values()
end

function Block.addLiquidBar(self: Block, liq: any)
	self:addBar("liquid-" .. liq.name, function(entity: any): any
		return if not liq:unlockedNow()
			then nil
			else Bar.new(function(): string
				return liq.localizedName
			end, function(): any
				return liq:getBarColor()
			end, function(): number
				return f32(entity.liquids:get(liq) / self.liquidCapacity)
			end)
	end)
end

-- Adds a liquid bar that dynamically displays a liquid type.
function Block.addLiquidBarFunc(self: Block, current: (any) -> any)
	self:addBar("liquid", function(entity: any): any
		return Bar.new(function(): string
			return if current(entity) == nil or entity.liquids:get(current(entity)) <= LIQUID_SHOWN
				then Core.bundle:get("bar.liquid")
				else current(entity).localizedName
		end, function(): any
			return if current(entity) == nil then Color.clear else current(entity):getBarColor()
		end, function(): number
			return if current(entity) == nil then 0 else f32(entity.liquids:get(current(entity)) / self.liquidCapacity)
		end)
	end)
end

function Block.setBars(self: Block)
	self:addBar("health", function(entity: any): any
		return Bar.new("stat.health", Pal.health, function(): number
			return entity:healthf()
		end):blink(Color.white)
	end)

	if self.consPower ~= nil then
		local buffered = self.consPower.buffered
		local capacity = self.consPower.capacity

		self:addBar("power", function(entity: any): any
			return Bar.new(function(): string
				if not buffered then
					return Core.bundle:get("bar.power")
				end
				local amount = f32(entity.power.status * capacity)
				return Core.bundle:format("bar.poweramount", {
					if amount ~= amount then "<ERROR>" else UI.formatAmount(Num.toInt(amount)),
				})
			end, function(): any
				return Pal.powerBar
			end, function(): number
				local graph = entity.power.graph
				return if Mathf.zero(self.consPower:requestedPower(entity))
						and f32(graph:getPowerProduced() + graph:getBatteryStored()) > 0
					then 1
					else entity.power.status
			end)
		end)
	end

	if self.hasItems and self.configurable then
		self:addBar("items", function(entity: any): any
			return Bar.new(function(): string
				return Core.bundle:format("bar.items", { entity.items:total() })
			end, function(): any
				return Pal.items
			end, function(): number
				return f32(f32(entity.items:total()) / self.itemCapacity)
			end)
		end)
	end

	if self.unitCapModifier ~= 0 then
		self.stats:add(Stat.maxUnits, (if self.unitCapModifier < 0 then "-" else "+") .. math.abs(self.unitCapModifier))
	end

	-- liquids added last
	if self.hasLiquids then
		-- TODO liquids need to be handled VERY carefully. there are several potential possibilities:
		-- 1. no consumption or output (conduit/tank)
		--  - display current(), 1 bar
		-- 2. static set of inputs and outputs
		--  - create bars for each input/output, straightforward
		-- 3. TODO dynamic input/output combo???
		--  - confusion

		local added = false

		-- TODO handle in consumer
		-- add bars for *specific* consumed liquids
		for _, consl in self.consumers do
			if ConsumeLiquid.instanceOf(consl) then
				added = true
				self:addLiquidBar(consl.liquid)
			elseif ConsumeLiquids.instanceOf(consl) then
				added = true
				for _, stack in consl.liquids do
					self:addLiquidBar(stack.liquid)
				end
			elseif not Consume.instanceOf(consl) then
				-- A dumped consumer that init hasn't put in its class.
				notPorted("consumers")
			end
		end

		-- nothing was added, so it's safe to add a dynamic liquid bar (probably?)
		if not added and self.liquidCapacity > 0 then
			self:addLiquidBarFunc(function(build: any): any
				return build.liquids:current()
			end)
		end
	end
end

function Block.afterPatch(self: Block)
	-- The consumers are applied below: one that is in no class fails first.
	if self.consumeBuilder.size > 0 and not self:convertConsumers() then
		return notPorted("consumers")
	end
	self.consumePlan = nil
	self.drawer = DrawBlock.adopt(self.drawer)
	UnlockableContent.afterPatch(self)
	self.barMap:clear()
	self:setBars()
	self.offset = f32(Num.imod(self.size + 1, 2) * tilesize() / 2)
	self.sizeOffset = -idiv(self.size - 1, 2)

	self.itemFilter = table.create(Vars.content:items().size, false)
	self.liquidFilter = table.create(Vars.content:liquids().size, false)

	if self.consumeBuilder.size ~= 0 then
		for _, consume in self.consumeBuilder do
			consume:apply(self)
		end
	end
end

local function filtered(filter: { boolean }, id: number): boolean
	local value = filter[id + 1]
	if value == nil then
		error(`ArrayIndexOutOfBoundsException: Index {id} out of bounds for length {#filter}`, 3)
	end
	return value
end

function Block.consumesItem(self: Block, item: any): boolean
	return filtered(self.itemFilter, item.id)
end

function Block.consumesLiquid(self: Block, liq: any): boolean
	return filtered(self.liquidFilter, liq.id)
end

function Block.canReplace(self: Block, other: Block): boolean
	if other.alwaysReplace then
		return true
	end
	if other.privileged then
		return false
	end
	return other.replaceable
		and (other ~= self or (self.rotate and self.quickRotate))
		and ((self.group ~= BlockGroup.none and other.group == self.group) or other == self)
		and (
			self.size == other.size
			or (
				self.size >= other.size
				and ((self.subclass ~= nil and self.subclass == other.subclass) or self.group.anyReplace)
			)
		)
end

-- A possible replacement for this block when placed in a line by the player.
function Block.getReplacement(self: Block, _req: any, _plans: any): Block
	return self
end

-- Mutates the given list of points used during line placement.
function Block.changePlacementPath(_self: Block, _points: any, _rotation: number, _diagonalOn: boolean?) end

-- Mutates the given list of plans used during line placement.
function Block.handlePlacementLine(_self: Block, _plans: any) end

function Block.configSenseable(self: Block): boolean
	local Liquid = (require :: any)("../type/Liquid")
	local UnitType = (require :: any)("../type/UnitType")
	return self.configurations:containsKey(Item)
		or self.configurations:containsKey(Liquid)
		or self.configurations:containsKey(UnlockableContent)
		or self.configurations:containsKey(Block)
		or self.configurations:containsKey(UnitType)
end

function Block.nextConfig(self: Block): any
	if self.saveConfig and self.lastConfig ~= nil then
		return self.lastConfig
	end
	return nil
end

-- Called when a new build plan is created in the player's queue. Blocks can maintain a reference to this plan and add
-- configs to it later.
function Block.onNewPlan(_self: Block, _plan: any) end

-- drawPlan(plan, list, valid) and drawPlan(plan, list, valid, alpha).
function Block.drawPlan(self: Block, plan: any, list: any, valid: boolean, alpha: number?)
	Draw.reset()
	Draw.mixcol(
		if not valid then Pal.breakInvalid else Color.white,
		f32((if not valid then f32(0.4) else f32(0.24)) + Mathf.absin(Time.globalTime, 6, f32(0.28)))
	)
	Draw.alpha(if alpha == nil then 1 else alpha)
	local prevScale = Draw.sclField
	Draw.sclField = f32(Draw.sclField * plan.animScale)
	self:drawPlanRegion(plan, list)
	Draw.sclField = prevScale
	Draw.reset()
end

function Block.drawOtherPlayerPlan(self: Block, plan: any, list: any, alpha: number)
	Draw.mixcol(Color.white, Mathf.absin(Time.globalTime, 6, f32(0.15)))
	Draw.alpha(alpha)
	local prevScale = Draw.sclField
	Draw.sclField = f32(Draw.sclField * plan.animScale)
	self:drawPlanRegion(plan, list)
	Draw.sclField = prevScale
	Draw.reset()
end

function Block.drawPlanRegion(self: Block, plan: any, list: any)
	self:drawDefaultPlanRegion(plan, list)
end

-- this is a different method so subclasses can call it even after overriding the base
function Block.drawDefaultPlanRegion(self: Block, plan: any, list: any)
	local reg = self:getPlanRegion(plan, list)
	local a = Draw.getColorAlpha()
	Draw.rect(reg, plan:drawx(), plan:drawy(), if not self.rotate or not self.rotateDraw then 0 else plan.rotation * 90)

	local player = Vars.player
	if plan.worldContext and player ~= nil and self.teamRegion ~= nil and self.teamRegion:found() then
		local region = self.teamRegions[player.team.id + 1]
		if region == self.teamRegion then
			Draw.color(player.team.color, a)
		end
		Draw.rect(region, plan:drawx(), plan:drawy())
		Draw.color(1, 1, 1, a)
	end

	self:drawPlanConfig(plan, list)
end

-- findPlan(list, x, y, predicate) and findPlan(list, x, y, size, predicate): the input handler's plans. Any other list
-- has none.
function Block.findPlan(list: any, x: number, y: number, a: any, b: any?): any
	-- On first use: InputHandler is the input's, which needs the blocks.
	local QueryEachable = (require :: any)("../input/InputHandler").QueryEachable
	if QueryEachable.instanceOf(list) then
		return if b == nil then list:find(x, y, 1, a) else list:find(x, y, a, b)
	end
	return nil
end

function Block.getPlanRegion(self: Block, _plan: any, _list: any): any
	return self.fullIcon
end

function Block.drawPlanConfig(_self: Block, _plan: any, _list: any) end

-- drawPlanConfigCenter(plan, content, region) and drawPlanConfigCenter(plan, content, region, cross).
function Block.drawPlanConfigCenter(_self: Block, plan: any, content: any, region: string, cross: boolean?)
	if content == nil then
		if cross then
			Draw.rect("cross", plan:drawx(), plan:drawy())
		end
		return
	end
	local Liquid = (require :: any)("../type/Liquid")
	local color = if isA(content, Item) or isA(content, Liquid) then content.color else nil
	if color == nil then
		return
	end

	Draw.color(color, Draw.getColorAlpha())
	Draw.rect(region, plan:drawx(), plan:drawy())
	Draw.color()
end

function Block.drawPlanConfigTop(_self: Block, _plan: any, _list: any) end

function Block.planConfigClipSize(self: Block): number
	return self.clipSize
end

-- Transforms the internal position of this config using the specified function, and return the result.
function Block.pointConfig(_self: Block, config: any, _transformer: (any) -> ()): any
	return config
end

-- Configure when a null value is passed.
function Block.configClear(self: Block, cons: (any) -> ())
	self.configurations:put(Block.VOID, function(tile: any, _value: any)
		cons(tile)
	end)
end

-- Listen for a config by class type.
function Block.config(self: Block, type: any, config: (any, any) -> ())
	self.configurations:put(type, config)
end

function Block.isAccessible(self: Block): boolean
	return self.hasItems and self.itemCapacity > 0
end

-- Sets out to the index-th side outside of this block, using the given rotation.
function Block.nearbySide(self: Block, x: number, y: number, rotation: number, index: number, out: any)
	local cornerX, cornerY, s = x - idiv(self.size - 1, 2), y - idiv(self.size - 1, 2), self.size
	if rotation == 0 then
		out:set(cornerX + s, cornerY + index)
	elseif rotation == 1 then
		out:set(cornerX + index, cornerY + s)
	elseif rotation == 2 then
		out:set(cornerX - 1, cornerY + index)
	elseif rotation == 3 then
		out:set(cornerX + index, cornerY - 1)
	end
end

function Block.getEdges(self: Block): any
	return (require :: any)("./Edges").getEdges(self.size)
end

function Block.getInsideEdges(self: Block): any
	return (require :: any)("./Edges").getInsideEdges(self.size)
end

-- Iterate through ever grid position taken up by this block.
function Block.iterateTaken(self: Block, x: number, y: number, placer: (number, number) -> ())
	if self:isMultiblock() then
		local offsetx = idiv(-(self.size - 1), 2)
		local offsety = idiv(-(self.size - 1), 2)

		for dx = 0, self.size - 1 do
			for dy = 0, self.size - 1 do
				placer(dx + offsetx + x, dy + offsety + y)
			end
		end
	else
		placer(x, y)
	end
end

-- Special icons to outline and save with an -outline variant. Vanilla only.
function Block.makeIconRegions(_self: Block): { any }
	return {}
end

function Block.icons(self: Block): { any }
	-- use team region in vanilla team blocks
	local r = if self.variants > 0 then Core.atlas:find(self.name .. "1") else self.region
	return if self.teamRegion:found() and self.minfo.mod == nil
		then { r, self.teamRegions[Team.sharded.id + 1] }
		else { r }
end

function Block.getRegionsToOutline(_self: Block, _out: any) end

function Block.getGeneratedIcons(self: Block): { any }
	if self.generatedIcons == nil then
		self.generatedIcons = self:icons()
	end
	return self.generatedIcons
end

function Block.resetGeneratedIcons(self: Block)
	self.generatedIcons = nil
end

-- Java's variantRegions(), renamed since the variantRegions field shares its name.
function Block.getVariantRegions(self: Block): { any }
	if self.variantRegions == nil then
		self.variantRegions = { self.fullIcon }
	end
	return self.variantRegions
end

function Block.hasBuilding(self: Block): boolean
	return self.destructible or self.update
end

function Block.newBuilding(self: Block): any
	return self.buildType()
end

function Block.updateClipRadius(self: Block, radiusInWorldUnits: number)
	self.clipSize = Num.max(self.clipSize, f32(self.size * tilesize() + f32(radiusInWorldUnits * 2)))
end

function Block.bounds(self: Block, x: number, y: number, rect: any): any
	return rect:setSize(self.size * tilesize())
		:setCenter(f32(x * tilesize() + self.offset), f32(y * tilesize() + self.offset))
end

function Block.isMultiblock(self: Block): boolean
	return self.size > 1
end

function Block.isVisible(self: Block): boolean
	local rules = Vars.state.rules :: any
	if self:isHidden() or Rules.nowhere[self.name] then
		return false
	end
	if rules.editor then
		return true
	end
	return not rules.hideBannedBlocks or not self:isBanned()
end

function Block.isPlaceable(self: Block): boolean
	local rules = Vars.state.rules :: any
	return self:isVisible() and (not self:isBanned() or rules.editor) and self:supportsEnv(rules.env)
end

function Block.isBanned(self: Block): boolean
	return Rules.isBanned(Vars.state.rules, self)
end

function Block.isOverPlacementLimit(self: Block, team: any): boolean
	if not Vars.state.rules.editor and not team:isAI() then
		local limit = Vars.state.rules.blockLimits:get(self, 0)
		return limit > 0 and team:data():getBuildings(self).size >= limit
	end
	return false
end

-- Whether this block supports a specific environment.
function Block.supportsEnv(self: Block, env: number): boolean
	return bit32.band(self.envEnabled, env) ~= 0
		and bit32.band(self.envDisabled, env) == 0
		and (self.envRequired == 0 or bit32.band(self.envRequired, env) == bit32.band(self.envRequired))
end

-- Called to set up configuration UI in the editor. editorConfigurable must be true. Config value should be assigned
-- to lastConfig.
function Block.buildEditorConfig(_self: Block, _table: any) end

-- Called when the block is picked (middle click). Clientside only!
function Block.onPicked(_self: Block, _tile: any) end

-- The config value returned when this block is picked on a certain tile. This is only called for non-buildings.
function Block.getConfig(_self: Block, _tile: any): any
	return nil
end

-- Called when this block is set on the specified tile.
function Block.blockChanged(_self: Block, _tile: any) end

-- Called when building of this block begins. (placeBegan(tile, previous, builder) calls placeBegan(tile, previous)
-- in Java.)
function Block.placeBegan(_self: Block, _tile: any, _previous: Block, _builder: any?) end

-- Called when building of this block ends.
function Block.placeEnded(_self: Block, _tile: any, _builder: any, _rotation: number, _config: any) end

-- Called right before building of this block begins.
function Block.beforePlaceBegan(_self: Block, _tile: any, _previous: Block) end

-- Called when pick blocked in the editor.
function Block.editorPicked(_self: Block, _tile: any) end

-- Floor and OverlayFloor, which are blocks themselves, on first use.
local floorModule: any, overlayFloorModule: any = nil, nil
local function floorClass(): any
	floorModule = floorModule or (require :: any)("./blocks/environment/Floor")
	return floorModule
end
local function overlayFloorClass(): any
	overlayFloorModule = overlayFloorModule or (require :: any)("./blocks/environment/OverlayFloor")
	return overlayFloorModule
end

function Block.isFloor(self: Block): boolean
	return isA(self, floorClass())
end

function Block.isOverlay(self: Block): boolean
	return isA(self, overlayFloorClass())
end

function Block.asFloor(self: Block): any
	if not self:isFloor() then
		error(`ClassCastException: {self.name} is not a Floor`, 2)
	end
	return self
end

function Block.isAir(self: Block): boolean
	return self.id == 0
end

function Block.canBeBuilt(self: Block): boolean
	return self.buildVisibility ~= BuildVisibility.hidden and self.buildVisibility ~= BuildVisibility.debugOnly
end

function Block.environmentBuildable(self: Block): boolean
	return self:isOnPlanet(Vars.state:getPlanet())
end

function Block.isStatic(self: Block): boolean
	return self.cacheLayer == CacheLayer.walls
end

function Block.findConsumer(self: Block, filter: (any) -> boolean): any
	if #self.consumers == 0 then
		return self.consumeBuilder:find(filter)
	end
	return Structs.find(self.consumers, filter)
end

function Block.hasConsumer(self: Block, cons: any): boolean
	return self.consumeBuilder:contains(cons)
end

function Block.removeConsumer(self: Block, cons: any)
	if #self.consumers > 0 then
		error(
			"IllegalStateException: You can only remove consumers before init(). After init(), all consumers have "
				.. "already been initialized.",
			2
		)
	end
	self.consumeBuilder:remove(cons)
end

local function isConsumePower(c: any): boolean
	return ConsumePower.instanceOf(c)
end

function Block.removeConsumers(self: Block, b: (any) -> boolean)
	self.consumeBuilder:removeAll(b)
	-- the power was removed, unassign it
	if not self.consumeBuilder:containsBoolf(isConsumePower) then
		self.consPower = nil
	end
end

function Block.consumeLiquid(self: Block, liquid: any, amount: number): any
	return self:consume(ConsumeLiquid.new(liquid, amount))
end

function Block.consumeLiquids(self: Block, stacks: { any }): any
	return self:consume(ConsumeLiquids.new(stacks))
end

-- Creates a consumer which directly uses power without buffering it. powerPerTick is the amount of power which is
-- required each tick for 100% efficiency.
function Block.consumePower(self: Block, powerPerTick: number): any
	return self:consume(ConsumePower.new(powerPerTick, 0, false))
end

-- Creates a consumer which only consumes power when the condition is met.
function Block.consumePowerCond(self: Block, usage: number, cons: (any) -> boolean): any
	return self:consume(ConsumePowerCondition.new(usage, cons))
end

-- Creates a consumer that consumes a dynamic amount of power: consumePowerDynamic(usage) and
-- consumePowerDynamic(displayed, usage).
function Block.consumePowerDynamic(self: Block, a: any, b: any?): any
	return self:consume(ConsumePowerDynamic.new(a, b))
end

-- Creates a consumer which stores power. powerCapacity is the maximum capacity in power units.
function Block.consumePowerBuffered(self: Block, powerCapacity: number): any
	return self:consume(ConsumePower.new(0, powerCapacity, true))
end

-- consumeItem(item) and consumeItem(item, amount).
function Block.consumeItem(self: Block, item: any, amount: number?): any
	return self:consume(ConsumeItems.new({ ItemStack.new(item, if amount ~= nil then amount else 1) }))
end

function Block.consumeItems(self: Block, items: { any }): any
	return self:consume(ConsumeItems.new(items))
end

-- consumeCoolant(amount) and consumeCoolant(amount, allowLiquid, allowGas).
function Block.consumeCoolant(self: Block, amount: number, allowLiquid: boolean?, allowGas: boolean?): any
	return self:consume(
		if allowLiquid == nil and allowGas == nil
			then ConsumeCoolant.new(amount)
			else ConsumeCoolant.new(amount, allowLiquid, allowGas)
	)
end

function Block.consume(self: Block, consume: any): any
	if ConsumePower.instanceOf(consume) then
		--there can only be one power consumer
		self.consumeBuilder:removeAll(isConsumePower)
		self.consPower = consume
	end
	self.consumeBuilder:add(consume)
	return consume
end

-- setupRequirements(cat, stacks) and setupRequirements(cat, visible, stacks).
function Block.setupRequirements(self: Block, cat: any, a: any, b: any?)
	self:setRequirements(cat, a, b)
end

-- Java's requirements(cat, stacks, unlocked).
function Block.setRequirementsBool(self: Block, cat: any, stacks: { any }, unlocked: boolean)
	self:setRequirements(cat, BuildVisibility.shown, stacks)
	self.alwaysUnlocked = unlocked
end

-- Sets up requirements. Use only this method to set up requirements. Java's requirements(cat, stacks), shown, and
-- requirements(cat, visible, stacks).
function Block.setRequirements(self: Block, cat: any, a: any, b: any?)
	local visible, stacks = a, b
	if b == nil then
		visible, stacks = BuildVisibility.shown, a
	end
	self.category = cat
	self.requirements = stacks
	self.buildVisibility = visible

	Sort.instance():sort(
		self.requirements,
		Structs.comparingInt(function(i: any): number
			return i.item.id
		end)
	)
end

-- The first building class declared by a block's class or a superclass of it (docs/ENTITY_COMPONENTS.md): Java's
-- reflection over getDeclaredClasses. Building when there is none. A class whose building isn't ported errors.
local function findBuildClass(subclass: any): any
	local current = subclass
	while type(current) == "table" do
		local declared = rawget(current, "buildClass")
		if declared ~= nil then
			return declared
		end
		local missing = (require :: any)("./BuildClasses").of(current)
		if missing ~= nil then
			return notPorted(missing)
		end
		current = getmetatable(current)
	end
	return (require :: any)("../entities/Building")
end

-- Java's initBuilding(): the block's class, and the supplier of its buildings. The building class is found on first
-- use, since a block can be made while the modules that declare it still load. A block's own buildClass field comes
-- first, as an anonymous subclass's building would in Java.
function Block.initBuilding(self: Block)
	-- attempt to find the first declared class and use it as the entity type
	self.subclass = getmetatable(self)

	if self.buildType == nil then
		local class: any = nil
		self.buildType = function(): any
			if class == nil then
				class = rawget(self :: any, "buildClass") or findBuildClass(self.subclass)
			end
			local build = setmetatable({}, class)
			class.construct(build, self)
			return build
		end
	end
end

function Block.researchRequirements(self: Block): { any }
	if self.researchCost ~= nil then
		return self.researchCost
	end
	if self.researchCostMultiplier <= 0 then
		return ItemStack.empty
	end
	-- a mod asks before init, which is what makes it a map
	self.researchCostMultipliers = adoptMap(self.researchCostMultipliers, ObjectFloatMap)
	local multiplier = self.researchCostMultiplier
	local out = table.create(#self.requirements)
	for i, stack in self.requirements do
		local scaled = f32(
			f32(f32(Mathf.pow(stack.amount, f32(1.11)) * 20) * multiplier)
				* self.researchCostMultipliers:get(stack.item, 1)
		)
		local quantity = Mathf.roundIntStep(f32(f32(60 * multiplier) + scaled), 10)

		out[i] = ItemStack.new(stack.item, UI.roundAmount(quantity))
	end

	return out
end

function Block.getDependencies(self: Block, cons: (any) -> ())
	-- just requires items
	for _, stack in self.requirements do
		cons(stack.item)
	end

	-- also requires inputs
	for _, c in self.consumeBuilder do
		if not c.optional and ConsumeItems.instanceOf(c) then
			for _, stack in c.items do
				cons(stack.item)
			end
		end
		-- TODO: requiring liquid dependencies is usually a bad idea, because there is no reason to pump/produce something until you actually need it.
	end
end

function Block.getContentType(_self: Block): any
	return ContentType.block
end

function Block.logicVisible(self: Block): boolean
	return self.buildVisibility ~= BuildVisibility.hidden
end

function Block.postInit(self: Block)
	-- usually, an empty set of planets is a configuration error. auto-assign based on requirements
	if #self.requirements > 0 and self.shownPlanets:isEmpty() then
		for _, planet in Vars.content:planets() do
			if planet:isLandable() then
				if
					not Structs.containsBoolf(self.requirements, function(s: any): boolean
						return not s.item:isOnPlanet(planet)
					end)
				then
					self.shownPlanets:add(planet)
				end
			end
		end
	end

	if self.databaseTag == nil or self.databaseTag == "" then
		self.databaseTag = self.category.name
	end
	UnlockableContent.postInit(self)
end

-- Called after all blocks are created.
-- Gives each dumped consumer its ported class, in place, and says whether they all have one: port-only, as
-- UnitType's weapon conversion is. A hand-made consumer is already its class and passes through. init runs
-- it, and so does an init override that reads consumers before Block's init (BaseTurret's coolant lookup).
function Block.convertConsumers(self: Block): boolean
	local all = true
	for i = 1, self.consumeBuilder.size do
		local consumer = asConsumer(self.consumeBuilder.items[i])
		self.consumeBuilder.items[i] = consumer
		if not Consume.instanceOf(consumer) then
			all = false
		end
	end
	if self.consPower ~= nil then
		self.consPower = asConsumer(self.consPower)
	end
	return all
end

-- What Java's block.breakSound reads of a Block (the header).
function Block.getBreakSound(self: Block): any
	return self[Block.BREAK_SOUND] or self.breakSound
end

function Block.init(self: Block)
	self.barMap = adoptMap(self.barMap, OrderedMap)
	self.configurations = adoptMap(self.configurations, ObjectMap)
	self.researchCostMultipliers = adoptMap(self.researchCostMultipliers, ObjectFloatMap)
	-- A subclass's dumped drawer back in its class (DrawBlock's header); Block itself has none.
	self.drawer = DrawBlock.adopt(self.drawer)

	-- The consumers' liquid capacity and their apply are below: one that is in no class fails first.
	if self.consumeBuilder.size > 0 and not self:convertConsumers() then
		return notPorted("consumers")
	end

	UnlockableContent.init(self)

	if self.destroySound == Sounds.unset then
		self.destroySound = if self.size >= 3
			then Sounds.blockExplode3
			elseif self.size >= 2 then RandomSound.new({ Sounds.blockExplode2, Sounds.blockExplode2Alt })
			else RandomSound.new({ Sounds.blockExplode1, Sounds.blockExplode1Alt })
	end

	if self.placeSound == Sounds.unset then
		self.placeSound = if self.size >= 3
			then Sounds.blockPlace3
			elseif self.size >= 2 then Sounds.blockPlace2
			else Sounds.blockPlace1
	end

	local breakSound = if self[Block.BREAK_SOUND] ~= nil then Block.BREAK_SOUND else "breakSound"
	if self[breakSound] == Sounds.unset then
		self[breakSound] = if self.size >= 3
			then Sounds.blockBreak3
			elseif self.size >= 2 then Sounds.blockBreak2
			else Sounds.blockBreak1
	end

	-- disable standard shadow
	if self.customShadow then
		self.hasShadow = false
	end

	if self.underBullets then
		self.priority = TargetPriority.under
	end

	if self.fogRadius > 0 then
		self.flags = self.flags:with(BlockFlag.hasFogRadius)
	end

	if self.sync then
		self.flags = self.flags:with(BlockFlag.synced)
	end

	-- initialize default health based on size
	if self.health == -1 then
		local round = false
		if self.scaledHealth < 0 then
			self.scaledHealth = 40

			local scaling = 1
			for _, stack in self.requirements do
				scaling = f32(scaling + stack.item.healthScaling)
			end

			self.scaledHealth = f32(self.scaledHealth * scaling)
			round = true
		end

		local health = f32(Num.int32(self.size * self.size) * self.scaledHealth)
		self.health = if round then Mathf.roundIntStep(health, 5) else Num.toInt(health)
	end

	self.clipSize = Num.max(self.clipSize, self.size * tilesize())

	self.lightClipSize = Num.max(self.lightClipSize, self.clipSize)

	if self.hasLiquids and self.drawLiquidLight then
		self.emitLight = true
		self.lightClipSize = Num.max(self.lightClipSize, f32(f32(self.size * 30) * 2))
	end

	-- some blocks don't have hasLiquids, but have liquid consumers/liquid capacity
	if self.liquidCapacity < 0 then
		local consumeAmount = 1
		for _, cons in self.consumeBuilder do
			if ConsumeLiquidBase.instanceOf(cons) then
				consumeAmount = Num.max(consumeAmount, f32(cons.amount * 60))
			elseif ConsumeLiquids.instanceOf(cons) then
				for _, stack in cons.liquids do
					consumeAmount = Num.max(consumeAmount, f32(stack.amount * 60))
				end
			end
		end
		self.liquidCapacity = Mathf.round(f32(10 * consumeAmount))
	end

	if self.emitLight then
		self.lightClipSize = Num.max(self.lightClipSize, f32(self.lightRadius * 2))
	end

	if self.group == BlockGroup.transportation or self.category == Category.distribution then
		self.acceptsItems = true
	end

	self.offset = f32(Num.imod(self.size + 1, 2) * tilesize() / 2)
	self.sizeOffset = -idiv(self.size - 1, 2)

	if #self.requirements > 0 and self.buildTime < 0 then
		self.buildTime = 0
		for _, stack in self.requirements do
			self.buildTime = f32(self.buildTime + f32(stack.amount * stack.item.cost))
		end
	end

	if self.buildTime < 0 then
		self.buildTime = 20
	end

	self.buildTime = f32(self.buildTime * self.buildCostMultiplier)

	self.consumers = self.consumeBuilder:toArray()
	self.optionalConsumers = self.consumeBuilder
		:select(function(consume: any): boolean
			return consume.optional and not consume:ignore()
		end)
		:toArray()
	self.nonOptionalConsumers = self.consumeBuilder
		:select(function(consume: any): boolean
			return not consume.optional and not consume:ignore()
		end)
		:toArray()
	self.updateConsumers = self.consumeBuilder
		:select(function(consume: any): boolean
			return consume.update and not consume:ignore()
		end)
		:toArray()
	self.hasConsumers = #self.consumers > 0
	self.consumePlan = nil
	self.itemFilter = table.create(Vars.content:items().size, false)
	self.liquidFilter = table.create(Vars.content:liquids().size, false)

	for _, cons in self.consumers do
		cons:apply(self)
	end

	self:setBars()

	-- TODO check for double power consumption

	if not self.logicConfigurable then
		self.configurations:each(function(key: any, _val: any)
			if isSubclass(key, UnlockableContent) then
				self.logicConfigurable = true
			end
		end)
	end

	if not self.outputsPower and self.consPower ~= nil and self.consPower.buffered then
		Log.warn("Consumer using buffered power: @. Disabling buffered power.", { self.name })
		self.consPower.buffered = false
	end

	if self.buildVisibility == BuildVisibility.sandboxOnly then
		self.hideDetails = false
	end
end

function Block.reinitializeConsumers(self: Block)
	self.consumers = self.consumeBuilder:toArray()
	self.consPower = Structs.find(self.consumers, isConsumePower)
	self.optionalConsumers = self.consumeBuilder
		:select(function(consume: any): boolean
			return consume.optional and not consume:ignore()
		end)
		:toArray()
	self.nonOptionalConsumers = self.consumeBuilder
		:select(function(consume: any): boolean
			return not consume.optional and not consume:ignore()
		end)
		:toArray()
	self.updateConsumers = self.consumeBuilder
		:select(function(consume: any): boolean
			return consume.update and not consume:ignore()
		end)
		:toArray()
	self.hasConsumers = #self.consumers > 0
	self.consumePlan = nil
	self.itemFilter = table.create(Vars.content:items().size, false)
	self.liquidFilter = table.create(Vars.content:liquids().size, false)
	if self.outputsPower then
		self.hasPower = true
	end

	for _, cons in self.consumers do
		cons:apply(self)
	end
end

-- Arrays.copyOf: the first length values, padded with false.
local function copyOf(filter: { boolean }, length: number): { boolean }
	local out = table.create(length, false)
	table.move(filter, 1, math.min(#filter, length), 1, out)
	return out
end

function Block.checkContentArrayCapacity(self: Block, items: number, liquids: number)
	if #self.liquidFilter ~= liquids then
		self.liquidFilter = copyOf(self.liquidFilter, liquids)
	end
	if #self.itemFilter ~= items then
		self.itemFilter = copyOf(self.itemFilter, items)
	end
end

-- The teamRegions of the last block that has no region for teams, which most blocks have not: 256 times the same one.
local noTeams: { any }? = nil

local function teamRegionsOf(self: Block): { any }
	local region = self.teamRegion
	if not region:found() then
		if noTeams == nil or noTeams[1] ~= region then
			noTeams = table.freeze(table.create(#Team.all, region))
		end
		return noTeams :: { any }
	end
	local regions = table.create(#Team.all)
	for _, team in Team.all do
		regions[team.id + 1] = if team.hasPalette
			then Core.atlas:find(`{self.name}-team-{team.name}`, region)
			else region
	end
	return regions
end

function Block.load(self: Block)
	UnlockableContent.load(self)

	self.region = Core.atlas:find(self.name)

	ContentRegions.loadRegions(self)

	-- load specific team regions
	self.teamRegions = teamRegionsOf(self)

	if self.variants ~= 0 then
		self.variantRegions = table.create(self.variants)

		for i = 1, self.variants do
			self.variantRegions[i] = Core.atlas:find(self.name .. i)
		end
		self.region = self.variantRegions[1]

		if self.customShadow then
			self.variantShadowRegions = table.create(self.variants)
			for i = 1, self.variants do
				self.variantShadowRegions[i] = Core.atlas:find(`{self.name}-shadow{i}`)
			end
		end
	end
end

function Block.isHidden(self: Block): boolean
	return not self.buildVisibility:visible() and not Vars.state.rules.revealedBlocks:contains(self)
end

-- Which of a team's palette a color of a team region stands for.
local TEAM_COLORS = {
	[Num.int32(0xffffffff)] = 1,
	[Num.int32(0xdcc6c6ff)] = 2,
	[Num.int32(0xdbc5c5ff)] = 2,
	[Num.int32(0x9d7f7fff)] = 3,
	[Num.int32(0x9e8080ff)] = 3,
}

function Block.createIcons(self: Block, packer: any)
	UnlockableContent.createIcons(self, packer)

	local main = MultiPacker.PageType.main

	if not self:synthetic() then
		local image = packer:get(self.fullIcon)
		self.mapColor:setInt(image:get(image.width // 2, image.height // 2))
	end

	local toDispose: { any } = {}

	-- generate paletted team regions
	if self.teamRegion ~= nil and self.teamRegion:found() then
		for _, team in Team.all do
			-- if there's an override, don't generate anything
			local teamName = `{self.name}-team-{team.name}`
			if team.hasPalette and not Core.atlas:has(teamName) then
				local base = packer:get(self.teamRegion)
				local out = Pixmap.new(base.width, base.height)

				for x = 0, base.width - 1 do
					for y = 0, base.height - 1 do
						local color = base:get(x, y)
						local index = TEAM_COLORS[color]
						out:setRaw(x, y, if index == nil then color else team.palettei[index])
					end
				end

				Drawf.checkBleed(out)

				packer:add(main, teamName, out)
				table.insert(toDispose, out)
			end
		end

		self.teamRegions = teamRegionsOf(self)
	end

	local last: any = nil

	local gen = self:icons()

	if self.outlineIcon then
		local atlasRegion = gen[if self.outlinedIcon >= 0 then math.min(self.outlinedIcon, #gen - 1) + 1 else #gen]
		if atlasRegion:found() then
			local out = Pixmaps.outline(packer:get(atlasRegion), self.outlineColor, self.outlineRadius)
			last = out
			Drawf.checkBleed(out)
			packer:add(main, atlasRegion.name, out)
			table.insert(toDispose, out)
		end
	end

	local toOutline = Seq.new()
	self:getRegionsToOutline(toOutline)

	for _, region in toOutline do
		if TextureAtlas.AtlasRegion.instanceOf(region) and region:found() then
			local outlined = Pixmaps.outline(packer:get(region), self.outlineColor, self.outlineRadius)

			Drawf.checkBleed(outlined)

			packer:add(main, region.name .. "-outline", outlined)
			table.insert(toDispose, outlined)
		end
	end

	if #gen > 0 and gen[1] ~= nil and gen[1]:found() then
		local fullName = `block-{self.name}-full`
		if #gen > 1 then
			local base = packer:get(gen[1]):crop()
			for i = 2, #gen do
				if i == #gen and last ~= nil then
					base:draw(last, 0, 0, true)
				else
					base:draw(packer:get(gen[i]), true)
				end
			end
			packer:add(main, fullName, base)

			table.insert(toDispose, base)
		else
			packer:add(main, fullName, packer:get(gen[1]))
		end
	end

	for _, pixmap in toDispose do
		pixmap:dispose()
	end
end

function Block.planRotation(self: Block, rot: number): number
	return if not self.rotate and self.lockRotation then 0 else rot
end

function Block.flipRotation(self: Block, req: any, x: boolean)
	if (x == (Num.imod(req.rotation, 2) == 0)) ~= self.invertFlip then
		req.rotation = self:planRotation(Mathf.modInt(req.rotation + 2, 4))
	end
end

-- Fills the specified array with the list of configuration options this block has. Only used for plans.
function Block.getPlanConfigs(self: Block, options: any)
	if self.configurations:containsKey((require :: any)("../type/Item")) then
		options:addSeq(Vars.content:items())
	end
	if self.configurations:containsKey((require :: any)("../type/Liquid")) then
		options:addSeq(Vars.content:liquids())
	end
end

function Block.sense(self: Block, sensor: any): number
	if sensor == LAccess.color then
		return self.mapColor:toDoubleBits()
	elseif sensor == LAccess.health or sensor == LAccess.maxHealth then
		return self.health
	elseif sensor == LAccess.armor then
		return self.armor
	elseif sensor == LAccess.solid then
		return if self.solid then 1 else 0
	elseif sensor == LAccess.size then
		return self.size
	elseif sensor == LAccess.itemCapacity then
		return self.itemCapacity
	elseif sensor == LAccess.liquidCapacity then
		return self.liquidCapacity
	elseif sensor == LAccess.powerCapacity then
		return if self.consPower ~= nil and self.consPower.buffered then self.consPower.capacity else 0
	elseif sensor == LAccess.id then
		return self:getLogicId()
	end
	return 0 / 0
end

-- Java's sense(Content): how much of an item the block costs.
function Block.senseContent(self: Block, content: any): number
	if Item.instanceOf(content) then
		if Vars.state.rules.infiniteResources then
			return 0
		end

		for _, r in self.requirements do
			if r.item == content then
				-- Math.round of a float
				return math.floor(Num.f32(r.amount * Vars.state.rules.buildCostMultiplier) + 0.5)
			end
		end
		return 0
	end
	return 0 / 0
end

function Block.senseObject(self: Block, sensor: any): any
	if sensor == LAccess.name then
		return self.name
	end
	return Senseable.noSensed
end

-- Whether x is a Block: its class, or a superclass of its class, is Block.
function Block.instanceOf(x: any): boolean
	return isA(x, Block)
end

return Block
