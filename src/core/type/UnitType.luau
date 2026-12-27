--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/UnitType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: overloads and methods named for fields are renamed, as its notes say, and a client's insect may be asked for its legs first (asksLegs).
--
-- A unit type: dagger, flare, scepter: what its units are made from, and what they ask of it (docs/ENTITY_COMPONENTS.md:
-- a type holds data and doesn't implement components).
--
-- The translation:
--   - targetFlags' Java arrays end in null, which a Luau array drops: n is the array's length, as table.pack's is, so
--     {null} is { n = 1 }. An array without n has no null in it.
--   - The constructor comes from EntityMapping by the type's name (constructorOf), as upstream's does.
--   - aiController and controller make the AI types, which need the units: each is required on first use. The ones
--     UnitTypes.java gives a type are set in content/UnitTypes.
--   - init() runs over real weapons and abilities. A dumped one arrives as a plain table, so init first gives each
--     its ported class (asClass).
--   - spawn's overloads are one method, told apart by its arguments.
--   - getRequirements(prevReturn, timeReturn) returns what upstream puts in the two arrays: the requirements, then
--     the previous unit and the time.
--   - targetable, killable and hittable share their names with fields, so they take is (CLAUDE.md, rule 3),
--     as do the drawBody, drawCell, drawItems and drawSoftShadow methods: drawUnitBody, drawUnitCell, drawUnitItems and
--     drawUnitSoftShadow, whose (Unit), (Unit, alpha) and (x, y, rotation, alpha) are told apart by the first argument.
--   - buildRange reads Vars, which doesn't have
--     it yet: it stays nil, which the dump fills.
--   - update, updatePayload, killed and landed are empty, as upstream's are. dummy, the one unit that overrides
--     drawBody, is built as a UnitType (ContentData's note), and content/UnitTypes gives it its own.
local Align = require("../arc/util/Align")
local Angles = require("../arc/math/Angles")
local Bar = require("../ui/Bar")
local Color = require("../arc/graphics/Color")
local ContentData = require("../content/ContentData")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Drawf = require("../graphics/Drawf")
local DrawPart = require("../entities/part/DrawPart")
local EntityProcess = require("../entities/EntityProcess")
local Env = require("../world/meta/Env")
local Fill = require("../arc/graphics/g2d/Fill")
local Fonts = require("../ui/Fonts")
local Fx = require("../content/Fx")
local Iconc = require("../gen/Iconc")
local Image = require("../arc/scene/ui/Image")
local Items = require("../content/Items")
local ItemSeq = require("./ItemSeq")
local ItemStack = require("./ItemStack")
local LAccess = require("../logic/LAccess")
local Layer = require("../graphics/Layer")
local Lines = require("../arc/graphics/g2d/Lines")
local Long = require("../java/Long")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local lazy = require("../java/lazy")
local ObjectSet = require("../arc/struct/ObjectSet")
local Pal = require("../graphics/Pal")
local Scaling = require("../arc/util/Scaling")
local Scl = require("../arc/scene/ui/layout/Scl")
local Senseable = require("../logic/Senseable")
local Seq = require("../arc/struct/Seq")
local Sounds = require("../gen/Sounds")
local Stat = require("../world/meta/Stat")
local StatUnit = require("../world/meta/StatUnit")
local StatValues = require("../world/meta/StatValues")
local Strings = require("../arc/util/Strings")
local Structs = require("../arc/util/Structs")
local Team = require("../game/Team")
local TextureAtlas = require("../arc/graphics/g2d/TextureAtlas")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Trail = require("../graphics/Trail")
local UI = require("../core/UI")
local UnlockableContent = require("../ctype/UnlockableContent")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local World = require("../core/World")

local f32 = Num.f32
local is = EntityProcess.is

-- Java's static legOffset, which draw and the legs share.
local legOffset = Vec2.new()

-- White mixed in by nothing, packed.
local WHITE_UNMIXED = Color.toFloatBits(1, 1, 1, 0)

-- How fast a walking mech sways from side to side, and to the front.
local SCL_SIDE, SCL_FRONT = f32(2 / Mathf.PI), f32(1 / Mathf.PI)

-- draw's thresholds, rounded to floats as Java's constants are.
local F_001, F_002 = f32(0.01), f32(0.02)

local NO_COMPONENTS: { [string]: boolean } = table.freeze({})
-- Vars.itemSize
local itemSize = 5
-- Vars.tilePayload
local tilePayload = 8 * 8

local tmpStances = Seq.new()

local UnitType = setmetatable({}, UnlockableContent)
UnitType.__index = UnitType

export type UnitType = any

-- How far a unit's shadow is from it, for each unit of elevation.
UnitType.shadowTX = -12
UnitType.shadowTY = -13

-- Whether x's class is cls or extends it (Java's instanceof).
local function isOf(x: any, cls: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == cls then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

local function isA(x: any, className: string): boolean
	return isOf(x, ContentData.module(className))
end

-- The AI types need the units, so each is required on first use.
local AI: { [string]: () -> any } = {
	CommandAI = function()
		return (require :: any)("../ai/types/CommandAI")
	end,
	FlyingAI = function()
		return (require :: any)("../ai/types/FlyingAI")
	end,
	GroundAI = function()
		return (require :: any)("../ai/types/GroundAI")
	end,
}

local aiModules: { [string]: any } = {}
local function ai(name: string): any
	local module = aiModules[name]
	if module == nil then
		module = AI[name]()
		aiModules[name] = module
	end
	return module
end

-- mindustry.world.blocks.environment.Floor, required on first use.
local function Floor(): any
	return (require :: any)("../world/blocks/environment/Floor")
end

-- mindustry.content.Blocks and mindustry.ai.types.LogicAI, required on first use.
local Blocks = lazy(function(): any
	return (require :: any)("../content/Blocks")
end)

local function LogicAI(): any
	return (require :: any)("../ai/types/LogicAI")
end

local entityMappingModule: any = nil
-- mindustry.gen.EntityMapping, required on first use: the unit classes it loads use this module.
local function entityMapping(): any
	if entityMappingModule == nil then
		entityMappingModule = (require :: any)("../gen/EntityMapping")
	end
	return entityMappingModule
end

-- The constructor EntityMapping has for a unit type's name, or else the one of the class named fallback.
function UnitType.constructorOf(name: string?, fallback: string): () -> any
	local mapping = entityMapping()
	local constructor = if name ~= nil then mapping.map(name) else nil
	return if constructor ~= nil then constructor else mapping.map(fallback)
end

-- The first block of a class for which matches holds.
local function findBlock(className: string, matches: (any) -> boolean): any
	local cls = ContentData.module(className)
	return Vars.content:blocks():find(function(block: any): boolean
		return isOf(block, cls) and matches(block)
	end)
end

function UnitType.construct(self: UnitType, name: string)
	UnlockableContent.construct(self, name)
	-- Environmental flags that are *all* required for this unit to function. 0 = any environment
	self.envRequired = 0
	-- The environment flags that this unit can function in. If the env matches any of these, it will be enabled.
	self.envEnabled = Env.terrestrial
	-- The environment flags that this unit *cannot* function in. If the env matches any of these, it will explode
	-- or be disabled.
	self.envDisabled = Env.scorching

	-- movement speed (world units/t)
	self.speed = f32(1.1)
	-- multiplier for speed when boosting
	self.boostMultiplier = 1
	-- how affected this unit is by terrain
	self.floorMultiplier = 1
	-- body rotation speed in degrees/t
	self.rotateSpeed = 5
	-- mech base rotation speed in degrees/t
	self.baseRotateSpeed = 5
	-- movement drag as fraction
	self.drag = f32(0.3)
	-- acceleration as fraction of speed
	self.accel = f32(0.5)
	-- size of one side of the hitbox square
	self.hitSize = 6
	-- shake on unit death
	self.deathShake = -1
	-- shake on each step for leg/mech units
	self.stepShake = -1
	-- ripple / dust size for legged units
	self.rippleScale = 1
	-- boosting rise speed as fraction
	self.riseSpeed = f32(0.08)
	-- boosting descent speed as fraction
	self.descentSpeed = f32(0.08)
	-- how fast this unit falls upon death
	self.fallSpeed = f32(0.018)
	-- how many ticks it takes this missile to accelerate to full speed
	self.missileAccelTime = 0
	-- raw health amount
	self.health = 200
	-- incoming damage is reduced by this amount
	self.armor = 0
	-- minimum range of any weapon; used for approaching targets. can be overridden by setting a value > 0.
	self.range = -1
	-- maximum range of any weapon
	self.maxRange = -1
	-- range at which this unit can mine ores
	self.mineRange = 70
	-- range at which this unit can build
	self.buildRange = (Vars :: any).buildingRange
	-- radius for circleTarget, if true
	self.circleTargetRadius = 80
	-- multiplier for damage this (flying) unit deals when crashing on enemy things
	self.crashDamageMultiplier = 1
	-- multiplier for health that this flying unit has for its wreck, based on its max health.
	self.wreckHealthMultiplier = f32(0.25)
	-- a VERY ROUGH estimate of unit DPS; initialized in init()
	self.dpsEstimate = -1
	-- graphics clipping size; <0 to calculate automatically
	self.clipSize = -1
	-- multiplier for how slowly this unit drowns - higher numbers, slower drowning.
	self.drownTimeMultiplier = 1
	-- fractional movement speed penalty for this unit when it is moving in the opposite direction that it is facing
	self.strafePenalty = f32(0.5)
	-- multiplier for cost of research in tech tree
	self.researchCostMultiplier = 50
	-- multiplier for knockback this unit receives
	self.knockbackMultiplier = 1

	-- for ground units, the layer upon which this unit is drawn
	self.groundLayer = Layer.groundUnit
	-- For units that fly, the layer upon which this unit is drawn. If no value is set, defaults to
	-- Layer.flyingUnitLow or Layer.flyingUnit depending on lowAltitude
	self.flyingLayer = -1
	-- Payload capacity of this unit in world units^2
	self.payloadCapacity = 8
	-- building speed multiplier; <0 to disable.
	self.buildSpeed = -1
	-- Minimum distance from this unit that weapons can target. Prevents units from firing "inside" the unit.
	self.aimDst = -1
	-- Visual offset of the build beam from the front.
	self.buildBeamOffset = f32(3.8)
	-- Visual offset of the mining beam from the front. Defaults to half the hitsize.
	self.mineBeamOffset = -math.huge
	-- WIP: Units of low priority will always be ignored in favor of those with higher priority, regardless of
	-- distance.
	self.targetPriority = 0
	-- Elevation of shadow drawn under this (ground) unit. Visual only.
	self.shadowElevation = -1
	-- Scale for length of shadow drawn under this unit. Does nothing if this unit has no shadow.
	self.shadowElevationScl = 1
	-- backwards engine offset from center of unit
	self.engineOffset = 5
	-- main engine radius
	self.engineSize = f32(2.5)
	-- layer of all engines (<0 for default)
	self.engineLayer = -1
	-- visual backwards offset of items on unit
	self.itemOffsetY = 3
	-- radius of light emitted, <0 for default
	self.lightRadius = -1
	-- light color opacity
	self.lightOpacity = f32(0.6)
	-- scale of soft shadow - its size is calculated based off of region size
	self.softShadowScl = 1
	-- fog view radius in tiles. <0 for automatic radius.
	self.fogRadius = -1

	-- horizontal offset of wave trail in naval units
	self.waveTrailX = 4
	-- vertical offset of wave trail in naval units
	self.waveTrailY = -3
	-- width of all trails (including naval ones)
	self.trailScl = 1

	-- if true, this unit counts as an enemy in the wave counter (usually false for support-only units)
	self.isEnemy = true
	-- if true, the unit is always at elevation 1
	self.flying = false
	-- whether this flying unit should wobble around
	self.wobble = true
	-- whether this unit tries to attack air units
	self.targetAir = true
	-- whether this unit tries to attack ground units
	self.targetGround = true
	-- if true, this unit will attempt to face its target when shooting/aiming at it
	self.faceTarget = true
	-- AI flag: if true, this flying unit circles around its target like a bomber
	self.circleTarget = false
	-- AI flag: if true, this unit will drop bombs under itself even when it is not next to its 'real' target. used
	-- for carpet bombers
	self.autoDropBombs = false
	-- For the mobile version only: If false, this unit will not auto-target buildings to attach when a player
	-- controls it.
	self.targetBuildingsMobile = true
	-- if true, this unit can boost into the air if a player/processors controls it
	self.canBoost = false
	-- if true, this unit will always boost when using builder AI
	self.boostWhenBuilding = true
	-- if true, this unit will always boost when using miner AI
	self.boostWhenMining = true
	-- if false, logic processors cannot control this unit
	self.logicControllable = true
	-- if false, players cannot control this unit
	self.playerControllable = true
	-- If true, the unit can be selected with the global selection hotkey (shift+g).
	self.controlSelectGlobal = true
	-- if false, this unit cannot be moved into payloads
	self.allowedInPayloads = true
	-- if false, this unit cannot be hit by bullets or explosions
	self.hittable = true
	-- if false, this unit does not take damage and cannot be kill() / destroy()-ed.
	self.killable = true
	-- if false, this unit is not targeted by anything.
	self.targetable = true
	-- if true, this unit can be hit/targeted when it has payloads (assuming hittable/targetable is false)
	self.vulnerableWithPayloads = false
	-- if true, this payload unit can pick up units
	self.pickupUnits = true
	-- if false, this unit does not physically collide with others.
	self.physics = true
	-- if true, this ground unit will drown in deep liquids.
	self.canDrown = true
	-- if false, this unit ignores the unit cap and can be spawned infinitely
	self.useUnitCap = true
	-- if true, this core unit will "dock" to other units, making it re-appear when "undocking".
	self.coreUnitDock = false
	-- if false, no falling "corpse" is created when this unit dies.
	self.createWreck = true
	-- if false, no scorch marks are created when this unit dies
	self.createScorch = true
	-- if true, this unit will be drawn under effects/bullets; this is a visual change only.
	self.lowAltitude = false
	-- if true, this unit will look at whatever it is building
	self.rotateToBuilding = true
	-- if true and this is a legged unit, this unit can walk over blocks.
	self.allowLegStep = false
	-- for legged units, setting this to false forces it to be on the ground physics layer.
	self.legPhysicsLayer = true
	-- if true, this unit will not be affected by the floor under it.
	self.hovering = false
	-- if true, this unit can move in any direction regardless of rotation. if false, this unit can only move in the
	-- direction it is facing.
	self.omniMovement = true
	-- if true, the unit faces its moving direction before actually moving.
	self.rotateMoveFirst = false
	-- if true, this unit flashes when being healed
	self.healFlash = true
	-- whether the unit can heal blocks. Initialized in init()
	self.canHeal = false
	-- if true, all weapons will attack the same target.
	self.singleTarget = false
	-- if true, this unit will be able to have multiple targets, even if it only has one mirrored weapon.
	self.forceMultiTarget = false
	-- if false, this unit has no weapons that can attack.
	self.canAttack = true
	-- if true, this unit won't show up in the database or various other UIs.
	self.hidden = false
	-- if true, this unit is for internal use only and does not have a sprite generated.
	self.internal = false
	-- For certain units, generating sprites is still necessary, despite being internal.
	self.internalGenerateSprites = false
	-- If false, this unit is not pushed away from map edges.
	self.bounded = true
	-- if true, this unit is detected as naval - do NOT assign this manually! Initialized in init()
	self.naval = false
	-- if false, RTS AI controlled units do not automatically attack things while moving.
	self.autoFindTarget = true
	-- If false, 'under' blocks like conveyors are not targeted.
	self.targetUnderBlocks = true
	-- if true, this unit will always shoot while moving regardless of slowdown
	self.alwaysShootWhenMoving = false

	-- whether this unit has a hover tooltip
	self.hoverable = true
	-- if true, this modded unit always has a -outline region generated for its base. Normally, outlines are ignored
	-- if there are no top = false weapons.
	self.alwaysCreateOutline = false
	-- for vanilla content only - if false, skips the full icon generation step.
	self.generateFullIcon = true
	-- if true, this unit has a square shadow.
	self.squareShape = false
	-- if true, this unit will draw its building beam towards blocks.
	self.drawBuildBeam = true
	-- if true, this unit will draw its mining beam towards blocks
	self.drawMineBeam = true
	-- if false, the team indicator/cell is not drawn.
	self.drawCell = true
	-- if false, carried items are not drawn.
	self.drawItems = true
	-- if false, the unit shield (usually seen in waves) is not drawn.
	self.drawShields = true
	-- if false, the unit body is not drawn.
	self.drawBody = true
	-- if false, the soft shadow is not drawn.
	self.drawSoftShadow = true
	-- if false, the unit is not drawn on the minimap.
	self.drawMinimap = true

	-- The default AI controller to assign on creation.
	self.aiController = function(): any
		return if not self.flying then ai("GroundAI").new() else ai("FlyingAI").new()
	end
	-- Function that chooses AI controller based on unit entity.
	self.controller = function(u: any): any
		return if not self.playerControllable or (u.team:isAI() and not u.team:rules().rtsAi)
			then self.aiController()
			else ai("CommandAI").new()
	end
	-- Creates a new instance of this unit class.
	self.constructor = UnitType.constructorOf(self.name, "UnitEntity")

	-- list of "abilities", which are various behaviors that update each frame
	self.abilities = Seq.new()
	-- All weapons that this unit will shoot with.
	self.weapons = Seq.new()
	-- None of the status effects in this set can be applied to this unit.
	self.immunities = ObjectSet.new()

	-- color that this unit flashes when getting healed (if healFlash is true)
	self.healColor = Pal.heal
	-- Color of light that this unit produces when lighting is enabled in the map.
	self.lightColor = Pal.powerLight
	-- override for unit shield colour.
	self.shieldColor = nil
	-- sound played when this unit explodes (*not* when it is shot down)
	self.deathSound = Sounds.unset
	-- volume of death sound
	self.deathSoundVolume = 1
	-- sound played when the unit wreck is shot down
	self.wreckSound = Sounds.unset
	-- volume of wreck falling sound
	self.wreckSoundVolume = 1
	-- sound played on loop when this unit is around.
	self.loopSound = Sounds.none
	-- volume of loop sound
	self.loopSoundVolume = f32(0.5)
	-- sound played when this mech/insect unit does a step
	self.stepSound = Sounds.mechStepSmall
	-- volume of step sound
	self.stepSoundVolume = f32(0.5)
	-- base pitch of step sound
	self.stepSoundPitch = 1
	self.stepSoundPitchRange = f32(0.1)
	-- sound looped when tank moves
	self.tankMoveSound = Sounds.tankMove
	-- sound looped when the unit moves; volume depends on velocity
	self.moveSound = Sounds.none
	-- volume of movement sound
	self.moveSoundVolume = 1
	-- pitch of movement sound based on velocity
	self.moveSoundPitchMin = 1
	self.moveSoundPitchMax = 1
	-- volume of tank move sfx
	self.tankMoveVolume = f32(0.5)
	-- effect that this unit emits when falling
	self.fallEffect = Fx.fallSmoke
	-- effect created at engine when unit falls.
	self.fallEngineEffect = Fx.fallSmoke
	-- effect created when this unit dies
	self.deathExplosionEffect = Fx.dynamicExplosion
	-- optional effect created when this tank moves
	self.treadEffect = nil
	-- extra (usually animated) visual parts
	self.parts = Seq.new()
	-- list of engines, or "thrusters"
	self.engines = Seq.new()
	-- if false, the thruster is always displayed at its normal size regardless of elevation
	self.useEngineElevation = true
	-- override for all engine colors
	self.engineColor = nil
	-- color for inner portions of engines
	self.engineColorInner = Color.white
	-- length of engine trail (if flying) or wave trail (if naval)
	self.trailLength = 0
	-- override for engine trail color
	self.trailColor = nil

	-- Cost type ID for flow field/enemy AI pathfinding.
	self.flowfieldPathType = -1
	-- Function used for calculating cost of moving with ControlPathfinder. Does not affect "normal" flow field
	-- pathfinding.
	self.pathCost = nil
	-- ID for path cost, to be used in the control path finder. This is the value that actually matters; do not
	-- assign manually. Set in init().
	self.pathCostId = 0
	-- A sample of the unit that this type creates. Do not modify!
	self.sample = nil

	-- Flags to target based on priority. Null indicates that the closest target should be found. The closest enemy
	-- core is used as a fallback.
	self.targetFlags = { n = 1 }

	-- A value of false is used to hide command changing UI in unit factories.
	self.allowChangeCommands = true
	-- Commands available to this unit through RTS controls. An empty array means commands will be assigned based on
	-- unit capabilities in init().
	self.commands = Seq.new()
	-- Command to assign to this unit upon creation. Null indicates the first command in the array.
	self.defaultCommand = nil
	-- Stances this unit can have. An empty array means stances will be assigned based on unit capabilities in init().
	self.stances = Seq.new()

	-- color for outline generated around sprites
	self.outlineColor = Pal.darkerMetal
	-- thickness for sprite outline
	self.outlineRadius = 3
	-- if false, no sprite outlines are generated
	self.outlines = true

	-- amount of items this unit can carry; <0 to determine based on hitSize.
	self.itemCapacity = -1
	-- @deprecated only kept for compatibility with some turrets that query this field! Remove this from your code
	-- immediately!
	self.ammoCapacity = 1

	-- max hardness of ore that this unit can mine (<0 to disable)
	self.mineTier = -1
	-- mining speed in weird arbitrary units
	self.mineSpeed = 1
	-- whether this unit can mine ores from floors/walls, respectively
	self.mineWalls = false
	self.mineFloor = true
	-- if true, harder materials will take longer to mine
	self.mineHardnessScaling = true
	-- continuous sound emitted when mining.
	self.mineSound = Sounds.loopMineBeam
	-- volume of mining sound.
	self.mineSoundVolume = f32(0.6)
	-- Target items to mine. Used in MinerAI
	self.mineItems = Seq.with(Items.copper, Items.lead, Items.titanium, Items.thorium)

	--LEG UNITS

	-- number of legs this unit has (must have the correct type to function!)
	self.legCount = 4
	-- size of groups in which legs move. for example, insects (6 legs) usually move legs in groups of 3.
	self.legGroupSize = 2

	-- total length of a leg (both segments)
	self.legLength = 10
	-- how fast individual legs move towards their destination (non-linear)
	self.legSpeed = f32(0.1)
	-- scale for how far in front (relative to unit velocity) legs try to place themselves; if legs lag behind a
	-- unit, increase this number
	self.legForwardScl = 1
	-- leg offset from the center of the unit
	self.legBaseOffset = 0
	-- scaling for space between leg movements
	self.legMoveSpace = 1
	-- for legs without "joints", this is how much the second leg sprite is moved "back" by, so it covers the joint
	-- region (it's hard to explain without an image)
	self.legExtension = 0
	-- Higher values of this field make groups of legs move less in-sync with each other.
	self.legPairOffset = 0
	-- scaling for how far away legs *try* to be from the body (not their actual length); e.g. if set to 0.5, legs
	-- will appear somewhat folded
	self.legLengthScl = 1
	-- if legStraightness > 0, this is the scale for how far away legs are from the body horizontally
	self.legStraightLength = 1
	-- maximum length of an individual leg as fraction of real length
	self.legMaxLength = f32(1.75)
	-- minimum length of an individual leg as fraction of real length
	self.legMinLength = 0
	-- splash damage dealt when a leg touches the ground
	self.legSplashDamage = 0
	-- splash damage radius of legs
	self.legSplashRange = 5
	-- how straight the leg base/origin is (0 = circular, 1 = line)
	self.baseLegStraightness = 0
	-- how straight the leg outward angles are (0 = circular, 1 = horizontal line)
	self.legStraightness = 0

	-- If true, the base (further away) leg region is drawn under instead of over.
	self.legBaseUnder = false
	-- If true, legs are locked to the base of the unit instead of being on an implicit rotating "mount".
	self.lockLegBase = false
	-- If true, legs always try to move around even when the unit is not moving (leads to more natural behavior)
	self.legContinuousMove = false
	-- TODO neither of these appear to do much
	self.flipBackLegs = true
	self.flipLegSide = false
	-- Whether to emit a splashing noise in water.
	self.emitWalkSound = true
	-- Whether to emit a splashing effect in water (fasle implies emitWalkSound false).
	self.emitWalkEffect = true

	--MECH UNITS

	-- screen shake amount for when this mech lands after boosting
	self.mechLandShake = 0
	-- parameters for mech swaying animation
	self.mechSideSway = f32(0.54)
	self.mechFrontSway = f32(0.1)
	self.mechStride = -1
	-- whether particles are created when this mech takes a step
	self.mechStepParticles = false
	-- color that legs change to when moving, to simulate depth
	self.mechLegColor = Pal.darkMetal

	--TANK UNITS

	-- list of treads as rectangles in IMAGE COORDINATES, relative to the center. these are mirrored.
	self.treadRects = {}
	-- number of frames of movement in a tread
	self.treadFrames = 18
	-- how much of a top part of a tread sprite is "cut off" relative to the pattern; this is corrected for
	self.treadPullOffset = 0
	-- if true, 'fragile' blocks will instantly be crushed in a 1x1 area around the tank
	self.crushFragile = false

	--SEGMENTED / CRAWL UNITS (this is WIP content!)

	-- number of independent segments
	self.segments = 0
	-- TODO wave support - for multi-unit segmented units, this is the number of independent units that are spawned
	self.segmentUnits = 1
	-- unit spawned in segments; if null, the same unit is used
	self.segmentUnit = nil
	-- unit spawned at the end; if null, the segment unit is used
	self.segmentEndUnit = nil
	-- true - parent segments are on higher layers; false - parent segments are on lower layers than head
	self.segmentLayerOrder = true
	-- magnitude of sine offset between segments
	self.segmentMag = 2
	-- scale of sine offset between segments
	self.segmentScl = 4
	-- index multiplier of sine offset between segments
	self.segmentPhase = 5
	-- how fast each segment moves towards the next one
	self.segmentRotSpeed = 1
	-- maximum difference between segment angles
	self.segmentMaxRot = 30
	-- spacing between separate unit segments (only used for multi-unit worms)
	self.segmentSpacing = -1
	-- rotation between segments is clamped to this range
	self.segmentRotationRange = 80
	-- speed multiplier this unit will have when crawlSlowdownFrac is met.
	self.crawlSlowdown = f32(0.5)
	-- damage dealt to blocks under this tank/crawler every frame.
	self.crushDamage = 0
	-- the fraction of solids under this block necessary for it to reach crawlSlowdown.
	self.crawlSlowdownFrac = f32(0.55)

	--MISSILE UNITS

	-- lifetime of this missile.
	self.lifetime = 300
	-- ticks that must pass before this missile starts homing.
	self.homingDelay = 10

	--REGIONS

	--(undocumented, you shouldn't need to use these, and if you do just check how they're drawn and copy that)
	self.baseRegion = nil
	self.legRegion = nil
	self.region = nil
	self.previewRegion = nil
	self.shadowRegion = nil
	self.cellRegion = nil
	self.itemCircleRegion = nil
	self.softShadowRegion = nil
	self.jointRegion = nil
	self.footRegion = nil
	self.legBaseRegion = nil
	self.baseJointRegion = nil
	self.outlineRegion = nil
	self.treadRegion = nil
	self.mineLaserRegion = nil
	self.mineLaserEndRegion = nil
	self.wreckRegions = nil
	self.segmentRegions = nil
	self.segmentCellRegions = nil
	self.segmentOutlineRegions = nil
	self.treadRegions = nil

	--INTERNAL REQUIREMENTS

	self.buildTime = -1
	self.totalRequirements = nil
	self.cachedRequirements = nil
	self.firstRequirements = nil

	-- The constructor's body.
	self.selectionSize = 30
end

function UnitType.new(name: string): UnitType
	local self = setmetatable({}, UnitType)
	UnitType.construct(self, name)
	return self
end

function UnitType.postInit(self: UnitType)
	if self.databaseTag == nil or self.databaseTag == "" then
		if self.flying then
			self.databaseTag = "unit-air"
		elseif self.naval then
			self.databaseTag = "unit-naval"
		else
			self.databaseTag = "unit-ground"
		end
	end

	UnlockableContent.postInit(self)
end

function UnitType.createController(self: UnitType, unit: any): any
	return self.controller(unit)
end

function UnitType.create(self: UnitType, team: any): any
	local unit = self.constructor()
	unit.team = team
	unit:setType(self)
	local controller = unit.controller
	if self.defaultCommand ~= nil and ai("CommandAI").instanceOf(controller) then
		controller.commandField = self.defaultCommand
	end
	for _, ability in unit.abilities do
		ability:created(unit)
	end
	unit.elevation = if self.flying then 1 else 0
	unit:heal()
	if is(unit, "TimedKillComp") then
		unit.lifetime = self.lifetime
	end
	return unit
end

local function spawnAt(self: UnitType, team: any, x: number, y: number, rotation: number, cons: ((any) -> ())?): any
	local offsetX, offsetY = 0, 0
	if self.segmentUnits > 1 and is(self.sample, "SegmentComp") then
		Tmp.v1:trns(rotation, f32(f32(self.segmentSpacing * self.segmentUnits) / 2))
		offsetX = Tmp.v1.x
		offsetY = Tmp.v1.y
	end

	local out = self:create(team)
	out.rotation = rotation
	out:set(f32(x + offsetX), f32(y + offsetY))
	out:add()
	if cons ~= nil then
		cons(out)
	end

	if self.segmentUnits > 1 and is(out, "SegmentComp") then
		local last = out
		local segType = if self.segmentUnit == nil then self else self.segmentUnit
		for i = 0, self.segmentUnits - 1 do
			local type = if i == self.segmentUnits - 1 and self.segmentEndUnit ~= nil
				then self.segmentEndUnit
				else segType

			local next = type:create(team)
			Tmp.v1:trns(rotation, f32(self.segmentSpacing * (i + 1)))
			next:set(f32(f32(x - Tmp.v1.x) + offsetX), f32(f32(y - Tmp.v1.y) + offsetY))
			next.rotation = rotation
			next:add()
			last:addChild(next)

			if cons ~= nil then
				cons(next)
			end
			last = next
		end
	end
	return out
end

-- spawn(team, x, y, rotation, cons), spawn(team, x, y, rotation), spawn(team, x, y), spawn(x, y), spawn(team, pos),
-- spawn(pos) and spawn(pos, team): one method told apart by its arguments.
-- @param cons Callback that gets called with every unit that is spawned. This is used for multi-unit segmented
-- units.
function UnitType.spawn(self: UnitType, a: any, b: any?, y: number?, rotation: number?, cons: ((any) -> ())?): any
	if type(a) == "number" then
		return spawnAt(self, Vars.state.rules.defaultTeam, a, b :: any, 0, nil)
	elseif y ~= nil then
		return spawnAt(self, a, b :: any, y, rotation or 0, cons)
	end
	local team, pos = a, b :: any
	if getmetatable(a) ~= Team then
		pos, team = a, if b == nil then Vars.state.rules.defaultTeam else b
	end
	return spawnAt(self, team, pos:getX(), pos:getY(), 0, nil)
end

function UnitType.hasWeapons(self: UnitType): boolean
	return self.weapons.size > 0
end

function UnitType.isTargetable(self: UnitType, unit: any, _targeter: any): boolean
	return self.targetable or (self.vulnerableWithPayloads and is(unit, "PayloadComp") and unit:hasPayload())
end

function UnitType.isKillable(self: UnitType, _unit: any): boolean
	return self.killable
end

function UnitType.isHittable(self: UnitType, unit: any): boolean
	return self.hittable or (self.vulnerableWithPayloads and is(unit, "PayloadComp") and unit:hasPayload())
end

-- Adds all available unit stances based on the unit's current state. This can change based on the command of the
-- unit.
function UnitType.getUnitStances(self: UnitType, unit: any, out: any)
	local controller = unit.controller
	if not ai("CommandAI").instanceOf(controller) then
		return
	end

	local UnitCommand = ContentData.module("mindustry.ai.UnitCommand")
	local current = controller:currentCommand()

	-- return mining stances based on present items
	if current == UnitCommand.mineCommand then
		out:add(ContentData.module("mindustry.ai.UnitStance").mineAuto)
		local indexer = Vars.indexer
		for _, item in indexer:getAllPresentOres() do
			if
				unit:canMine(item)
				and ((self.mineFloor and indexer:hasOre(item)) or (self.mineWalls and indexer:hasWallOre(item)))
			then
				local itemStance = (require :: any)("../ai/ItemUnitStance").getByItem(item)
				if itemStance ~= nil then
					out:add(itemStance)
				end
			end
		end
	else
		for _, stance in self.stances do
			if stance:isCompatible(current) then
				out:add(stance)
			end
		end
	end

	-- there might be duplicates, but that shouldn't cause issues
	out:addAll(current.extraStances)
end

function UnitType.allowStance(self: UnitType, unit: any, stance: any): boolean
	if stance == ContentData.module("mindustry.ai.UnitStance").stop then
		return true
	end
	tmpStances:clear()
	self:getUnitStances(unit, tmpStances)
	return tmpStances:contains(stance)
end

function UnitType.allowCommand(self: UnitType, _unit: any, command: any): boolean
	return self.commands:contains(command)
end

function UnitType.update(_self: UnitType, _unit: any) end

function UnitType.updatePayload(_self: UnitType, _unit: any, _unitHolder: any, _buildingHolder: any) end

function UnitType.killed(_self: UnitType, _unit: any) end

-- shieldColor(unit): get, as its field keeps the name.
function UnitType.getShieldColor(self: UnitType, unit: any): any
	return if self.shieldColor == nil then unit.team.color else self.shieldColor
end

function UnitType.landed(_self: UnitType, _unit: any) end

function UnitType.display(self: UnitType, unit: any, table_: any)
	table_
		:tableCons(function(t: any)
			t:left()
			t:add(Image.new(self.uiIcon)):size(Vars.iconMed):scaling(Scaling.fit)
			t:labelWrapString(
				if unit:isPlayer()
					then unit:getPlayer():coloredName() .. "\n[lightgray]" .. self.localizedName
					else self.localizedName
			)
				:left()
				:width(190)
				:padLeft(5)
		end)
		:growX()
		:left()
	table_:row()

	table_
		:tableCons(function(bars: any)
			bars:defaults():growX():height(20):pad(4)

			-- TODO overlay shields
			bars:add(Bar.new("stat.health", Pal.health, function(): number
				return unit:healthf()
			end):blink(Color.white))
			bars:row()

			for _, ability in unit.abilities do
				ability:displayBars(unit, bars)
			end

			if self.payloadCapacity > 0 and is(unit, "PayloadComp") then
				bars:add(Bar.new("stat.payloadcapacity", Pal.items, function(): number
					return f32(unit:payloadUsed() / self.payloadCapacity)
				end))
				bars:row()

				local count = -1
				bars:table()
					:update(function(t: any)
						if count ~= unit:payloadUsed() then
							unit:contentInfo(t, 8 * 2, 270)
							count = unit:payloadUsed()
						end
					end)
					:growX()
					:left()
					:height(0)
					:pad(0)
			end
		end)
		:growX()

	local logic = unit.controller
	if LogicAI().instanceOf(logic) then
		table_:row()
		table_
			:add(Blocks().microProcessor:emoji() .. " " .. Core.bundle:get("units.processorcontrol"))
			:growX()
			:wrap()
			:left()
		if
			logic.controller ~= nil and (Core.settings:getBool("mouseposition") or Core.settings:getBool("position"))
		then
			table_:row()
			table_:add(`[lightgray]({logic.controller:tileX()}, {logic.controller:tileY()})`):growX():wrap():left()
		end
		table_:row()
		table_
			:label(function(): string
				return `{utf8.char(Iconc.settings)} {Long.toDecimal(Long.fromDouble(unit.flag))}`
			end)
			:color(Color.lightGray)
			:growX()
			:wrap()
			:left()
		if Vars.net:active() and logic.controller ~= nil and logic.controller.lastAccessed ~= nil then
			table_:row()
			table_:add(Core.bundle:format("lastaccessed", { logic.controller.lastAccessed })):width(260):wrap():left()
		end
	elseif Vars.net:active() and unit.lastCommanded ~= nil then
		table_:row()
		table_:add(Core.bundle:format("lastcommanded", { unit.lastCommanded })):width(260):wrap():left()
	end

	table_:row()
end

-- @return whether this block supports a specific environment.
function UnitType.supportsEnv(self: UnitType, env: number): boolean
	return bit32.band(self.envEnabled, env) ~= 0
		and bit32.band(self.envDisabled, env) == 0
		and (self.envRequired == 0 or bit32.band(self.envRequired, env) == self.envRequired)
end

function UnitType.isBanned(self: UnitType): boolean
	return Vars.state.rules:isBannedUnitType(self)
end

function UnitType.getDependencies(self: UnitType, cons: (any) -> ())
	-- units require reconstructors being researched
	local Reconstructor = ContentData.module("mindustry.world.blocks.units.Reconstructor")
	for _, block in Vars.content:blocks() do
		if isOf(block, Reconstructor) then
			for _, recipe in block.upgrades do
				-- result of reconstruction is this, so it must be a dependency
				if recipe[2] == self then
					cons(block)
				end
			end
		end
	end

	for _, stack in self:researchRequirements() do
		cons(stack.item)
	end
end

function UnitType.isHidden(self: UnitType): boolean
	return self.hidden
end

function UnitType.setStats(self: UnitType)
	self.stats:add(Stat.health, self.health)
	self.stats:add(Stat.armor, self.armor)
	self.stats:add(Stat.speed, f32(f32(self.speed * 60) / Vars.tilesize), StatUnit.tilesSecond)
	self.stats:add(Stat.size, StatValues.squared(f32(self.hitSize / Vars.tilesize), StatUnit.blocks))
	self.stats:add(Stat.itemCapacity, self.itemCapacity)
	-- Java picks add(Stat, String, Object...) here, so the unit is a format argument the text never uses.
	self.stats:add(Stat.range, Strings.autoFixed(f32(self.maxRange / Vars.tilesize), 1), { StatUnit.blocks })

	if self.crushDamage > 0 then
		self.stats:add(Stat.crushDamage, f32(f32(self.crushDamage * 60) * 5), StatUnit.perSecond)
	end

	if self.legSplashDamage > 0 and self.legSplashRange > 0 then
		-- The splash text is formatted through the bundle inside this value's display, as Junction's is.
		self.stats:add(Stat.legSplashDamage, function(table_: any)
			local text = Core.bundle:format("bullet.splashdamage", {
				Strings.autoFixed(self.legSplashDamage, 2),
				Strings.autoFixed(f32(self.legSplashRange / Vars.tilesize), 2),
			})
			table_:add(string.gsub(text, "%[stat%]", "[white]") .. " " .. StatUnit.perLeg:localized())
		end)
	end

	self.stats:add(Stat.targetsAir, self.targetAir)
	self.stats:add(Stat.targetsGround, self.targetGround)

	if self.abilities:containsBoolf(function(a: any): boolean
		return a.display
	end) then
		self.stats:add(Stat.abilities, StatValues.abilities(self.abilities))
	end

	self.stats:add(Stat.flying, self.flying)

	if not self.flying then
		self.stats:add(Stat.canBoost, self.canBoost)
		if self.canBoost then
			self.stats:add(
				Stat.boostingSpeed,
				f32(f32(f32(self.boostMultiplier * self.speed) * 60) / Vars.tilesize),
				StatUnit.tilesSecond
			)
		end
	end

	if self.mineTier >= 1 then
		self.stats:addPercent(Stat.mineSpeed, self.mineSpeed)
		self.stats:add(
			Stat.mineTier,
			StatValues.drillables(self.mineSpeed, 1, 1, nil, function(b: any): boolean
				local isFloor = Floor().instanceOf(b)
				return b.itemDrop ~= nil
					and ((isFloor and ((b.wallOre and self.mineWalls) or (not b.wallOre and self.mineFloor))) or (not isFloor and self.mineWalls))
					and b.itemDrop.hardness <= self.mineTier
					and (not b.playerUnmineable or Core.settings:getBool("doubletapmine"))
			end)
		)
	end
	if self.buildSpeed > 0 then
		self.stats:addPercent(Stat.buildSpeed, self.buildSpeed)
	end
	if is(self.sample, "PayloadComp") then
		self.stats:add(
			Stat.payloadCapacity,
			StatValues.squared(Mathf.sqrt(f32(self.payloadCapacity / (Vars.tilesize * Vars.tilesize))), StatUnit.blocks)
		)
	end

	local reqs = self:getFirstRequirements()

	if reqs ~= nil then
		self.stats:add(Stat.buildCost, StatValues.items(reqs))
	end

	if self.weapons:any() then
		self.stats:add(Stat.weapons, StatValues.weapons(self, self.weapons))
	end

	if self.immunities.size > 0 then
		self.stats:add(Stat.immunities, StatValues.statusEffects(self.immunities:toSeq():sort()))
	end
end

function UnitType.checkEntityMapping(self: UnitType, example: any)
	if self.constructor == nil then
		error("IllegalArgumentException: " .. Strings.format(
			[[
No constructor set up for unit '@': Assign `constructor = [your unit constructor]`. Vanilla defaults are:
  "flying": UnitEntity::create
  "mech": MechUnit::create
  "legs": LegsUnit::create
  "naval": UnitWaterMove::create
  "payload": PayloadUnit::create
  "missile": TimedKillUnit::create
  "tank": TankUnit::create
  "hover": ElevationMoveUnit::create
  "tether": BuildingTetherPayloadUnit::create
  "crawl": CrawlUnit::create
]],
			{ self.name }
		), 2)
	end

	-- Often modders improperly only sets `constructor = ...` without mapping. Try to mitigate that.
	-- In most cases, if the constructor is a Vanilla class, things should work just fine.
	local EntityMapping = entityMapping()
	if EntityMapping.map(self.name) == nil then
		EntityMapping.nameMap:put(self.name, self.constructor)
	end

	-- Sanity checks; this is an EXTREMELY COMMON pitfalls Java modders fall into.
	local classId = example:classId()
	local mapped = EntityMapping.mapInt(classId)
	if
		-- Check if `classId()` even points to a valid constructor...
		mapped == nil
		-- ...or if the class doesn't register itself and uses the ID of its base class.
		or classId ~= mapped():classId()
	then
		local type = example.className
		error("IllegalArgumentException: " .. Strings.format(
			[[
Invalid class ID for `@` detected (found: @). Potential fixes:
- Register with `EntityMapping.register("some-unique-name", @::new)` to get an ID, and store it somewhere.
- Override `@#classId()` to return that ID.
]],
			{ type, classId, type, type }
		), 2)
	end
end

local pathfinderModule: any, controlPathfinderModule: any = nil, nil

function UnitType.initPathType(self: UnitType)
	if pathfinderModule == nil then
		pathfinderModule = (require :: any)("../ai/Pathfinder")
	end
	local Pathfinder = pathfinderModule
	if self.flowfieldPathType == -1 then
		self.flowfieldPathType = if self.naval
			then Pathfinder.costNaval
			elseif self.allowLegStep then Pathfinder.costLegs
			elseif self.flying then Pathfinder.costNone
			elseif self.hovering then Pathfinder.costHover
			else Pathfinder.costGround
	end

	if controlPathfinderModule == nil then
		controlPathfinderModule = (require :: any)("../ai/ControlPathfinder")
	end
	local ControlPathfinder = controlPathfinderModule
	if self.pathCost == nil then
		self.pathCost = if self.naval
			then ControlPathfinder.costNaval
			elseif self.allowLegStep then ControlPathfinder.costLegs
			elseif self.hovering then ControlPathfinder.costHover
			else ControlPathfinder.costGround
	end

	self.pathCostId = ControlPathfinder.costTypes:indexOf(self.pathCost)
	if self.pathCostId == -1 then
		self.pathCostId = 0
	end
end

-- ContentData holds a dumped weapon as a plain table with its Java class in "$class" (an anonymous one's
-- superclass in "$extends"): init gives it its ported class, fields and all, and does the
-- same for its shoot pattern, so the rest of init reads real weapons as upstream's does. A weapon (or a pattern)
-- whose class isn't ported stays the plain table, and a method call on it fails rather than diverging. A weapon a
-- caller made by hand is already its class and passes through.
local function asClass(object: any, base: any): any
	if type(object) ~= "table" or type(object["$class"]) ~= "string" then
		return object
	end
	local mt = getmetatable(object)
	while mt ~= nil do
		if mt == base then
			return object
		end
		mt = getmetatable(mt)
	end
	local class = ContentData.module(object["$class"])
	if class == nil and object["$anon"] and object["$overrides"] ~= nil and #object["$overrides"] == 0 then
		class = ContentData.module(object["$extends"])
	end
	if class == nil or type(class.new) ~= "function" then
		return object
	end
	-- No construct: the dump holds every field, and a constructor can register content of its own
	-- (BuildWeapon's makes a BulletType), which upstream's dump already carries as an entry.
	local out = setmetatable({}, class)
	for key, value in object do
		if string.sub(key, 1, 1) ~= "$" then
			out[key] = value
		end
	end
	return out
end

-- Gives each of a type's dumped weapons (and its shoot pattern) its ported class, in place. Idempotent: a real
-- weapon passes through asClass untouched. estimateDps runs it too, since a bullet's spawnUnit estimate can
-- reach a type whose own init hasn't run yet.
-- Gives each of a type's dumped abilities its ported class, in place, as convertWeapons does for weapons. A
-- lambda the dump can only mark ("$lambda": SuppressionFieldAbility's particleInterp) takes a fresh
-- instance's, since an ability's constructor only sets fields.
local function convertAbilities(self: UnitType)
	local Ability = ContentData.module("mindustry.entities.abilities.Ability")
	for i = 1, self.abilities.size do
		local ability = asClass(self.abilities.items[i], Ability)
		local class = getmetatable(ability)
		if class ~= nil then
			local fresh: any = nil
			for key, value in ability do
				if type(value) == "table" and value["$lambda"] ~= nil then
					if fresh == nil then
						fresh = class.new()
					end
					ability[key] = fresh[key]
				end
			end
		end
		self.abilities.items[i] = ability
	end
end

local function convertWeapons(self: UnitType)
	local Weapon = ContentData.module("mindustry.type.Weapon")
	local ShootPattern = ContentData.module("mindustry.entities.pattern.ShootPattern")
	-- Replace each dumped weapon in place, in order (Seq's iterator hands out values, not slots).
	for i = 1, self.weapons.size do
		local weapon = asClass(self.weapons.items[i], Weapon)
		weapon.shoot = asClass(weapon.shoot, ShootPattern)
		if type(weapon.mountType) == "table" and weapon.newMount ~= nil then
			-- a lambda, which the dump can only mark: every weapon's is its class's
			weapon.mountType = weapon.newMount
		end
		-- A decode leaves the empty parts of a weapon inside a type plain.
		if type(weapon.parts) == "table" and not Seq.instanceOf(weapon.parts) then
			weapon.parts = Seq.new():addAll(weapon.parts)
		end
		self.weapons.items[i] = weapon
	end
end

function UnitType.init(self: UnitType)
	UnlockableContent.init(self)

	-- Upstream's weapons and abilities are born instances: here each gets its class first (asClass). Everything else is
	-- upstream's, line by line.
	convertWeapons(self)
	for i = 1, self.engines.size do
		-- A dumped engine is a plain table, whose class is given here.
		local engine = self.engines.items[i]
		if getmetatable(engine) == nil then
			self.engines.items[i] = UnitType.UnitEngine.copy(engine)
		end
	end
	convertAbilities(self)

	local example: any = self.constructor()

	self:checkEntityMapping(example)

	self.allowLegStep = is(example, "LegsComp") or is(example, "CrawlComp")

	-- water preset
	if is(example, "WaterMoveComp") or is(example, "WaterCrawlComp") then
		self.naval = true
		self.canDrown = false
		self.emitWalkSound = false
		self.omniMovement = false
		self.immunities:add((require :: any)("../content/StatusEffects").wet)
		if self.shadowElevation < 0 then
			self.shadowElevation = f32(0.11)
		end
	end

	self:initPathType()

	if self.flying then
		self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	end

	if self.deathSound == Sounds.unset then
		self.deathSound = if self.hitSize < 12
			then Sounds.unitExplode1
			elseif self.hitSize < 22 then Sounds.unitExplode2
			else Sounds.unitExplode3
	end

	if self.wreckSound == Sounds.unset then
		self.wreckSound = if self.hitSize >= 22 then Sounds.wreckFallBig else Sounds.wreckFall
	end

	if self.lightRadius == -1 then
		self.lightRadius = Num.max(60, f32(self.hitSize * f32(2.3)))
	end

	if self.flyingLayer < 0 then
		self.flyingLayer = if self.lowAltitude then Layer.flyingUnitLow else Layer.flyingUnit
	end
	self.clipSize = Num.max(self.clipSize, f32(self.lightRadius * f32(1.1)))
	self.singleTarget = self.singleTarget or (self.weapons.size <= 1 and not self.forceMultiTarget)

	if self.itemCapacity < 0 then
		self.itemCapacity = math.max(Mathf.roundInt(Num.toInt(f32(self.hitSize * 4)), 10), 10)
	end

	-- assume slight range margin
	local margin = 4

	-- set up default range (Float.MAX_VALUE below, as upstream seeds it)
	if self.range < 0 then
		self.range = 3.4028234663852886e38
		for _, weapon in self.weapons do
			if weapon.useAttackRange then
				self.range = Num.min(self.range, f32(weapon:range() - margin))
				self.maxRange = Num.max(self.maxRange, f32(weapon:range() - margin))
			end
		end
	end

	if self.maxRange < 0 then
		self.maxRange = Num.max(0, self.range)

		for _, weapon in self.weapons do
			if weapon.useAttackRange then
				self.maxRange = Num.max(self.maxRange, f32(weapon:range() - margin))
			end
		end
	end

	if self.fogRadius < 0 then
		self.fogRadius = f32(Num.max(f32(58 * 3), f32(self.hitSize * 2)) / 8)
	end

	if not self.weapons:containsBoolf(function(w: any): boolean
		return w.useAttackRange
	end) then
		if self.range < 0 or self.range == 3.4028234663852886e38 then
			self.range = self.mineRange
		end
		if self.maxRange < 0 or self.maxRange == 3.4028234663852886e38 then
			self.maxRange = self.mineRange
		end
	end

	if self.mechStride < 0 then
		self.mechStride = f32(4 + f32(f32(self.hitSize - 8) / f32(2.1)))
	end

	if self.segmentSpacing < 0 then
		self.segmentSpacing = self.hitSize
	end

	if self.aimDst < 0 then
		self.aimDst = if self.weapons:containsBoolf(function(w: any): boolean
				return not w.rotate
			end)
			then f32(self.hitSize * 2)
			else f32(self.hitSize / 2)
	end

	if self.stepShake < 0 then
		self.stepShake = Mathf.round(f32(f32(self.hitSize - 11) / 9))
		self.mechStepParticles = self.hitSize > 15
	end

	if self.engineSize > 0 then
		self.engines:add(UnitType.UnitEngine.new(0, -self.engineOffset, self.engineSize, -90))
	end

	if self.treadEffect == nil then
		local Effect = ContentData.module("mindustry.entities.Effect")
		local tread = Effect.new(50, function(e: any)
			Draw.color(Tmp.c1:set(e.color):mul(1.5))
			Fx.rand:setSeed(e.id)
			for _ = 1, 3 do
				Fx.v:trns(e.rotation + Fx.rand:range(40), Fx.rand:random(6 * e:finpow()))
				local x = e.x + Fx.v.x + Fx.rand:range(4)
				local y = e.y + Fx.v.y + Fx.rand:range(4)
				local size = Num.min(e:fout(), e:fin() * e.lifetime / 8) * self.hitSize / 28 * 3
				Fill.circle(x, y, size * Fx.rand:random(0.8, 1.1) + 0.3)
			end
		end):setLayer(Layer.debris)
		self.treadEffect = tread
	end

	if self.mineBeamOffset == -math.huge then
		self.mineBeamOffset = f32(self.hitSize / 2)
	end

	for _, ab in self.abilities do
		ab:init(self)
	end

	-- add mirrored weapon variants
	local mapped = Seq.new()
	for _, w in self.weapons do
		if w.recoilTime < 0 then
			w.recoilTime = w.reload
		end
		mapped:add(w)

		-- mirrors are copies with X values negated
		if w.mirror then
			local copy = w:copy()
			copy:flip()
			mapped:add(copy)

			-- since there are now two weapons, the reload and recoil time must be doubled
			w.recoilTime = f32(w.recoilTime * 2)
			copy.recoilTime = f32(copy.recoilTime * 2)
			w.reload = f32(w.reload * 2)
			copy.reload = f32(copy.reload * 2)

			w.otherSide = mapped.size - 1
			copy.otherSide = mapped.size - 2
		end
	end
	self.weapons = mapped

	for _, w in self.weapons do
		w:init()
	end

	self.canHeal = self.weapons:containsBoolf(function(w: any): boolean
		return w.bullet:heals()
	end)

	self.canAttack = self.weapons:containsBoolf(function(w: any): boolean
		return not w.noAttack
	end)

	-- assign default commands.
	if self.commands.size == 0 then
		local UnitCommand = ContentData.module("mindustry.ai.UnitCommand")

		self.commands:add(UnitCommand.moveCommand)

		if self.allowedInPayloads then
			self.commands:add(UnitCommand.enterPayloadCommand)
		end

		if self.canBoost then
			if self.buildSpeed > 0 then
				self.commands:addAll({ UnitCommand.rebuildCommand, UnitCommand.assistCommand })
			end
			if self.mineTier > 0 then
				self.commands:add(UnitCommand.mineCommand)
			end
		end

		-- healing, mining and building is only supported for flying units; pathfinding to ambiguously
		-- reachable locations is hard.
		if self.flying then
			if self.canHeal then
				self.commands:add(UnitCommand.repairCommand)
			end

			if self.buildSpeed > 0 then
				self.commands:addAll({ UnitCommand.rebuildCommand, UnitCommand.assistCommand })
			end

			if self.mineTier > 0 then
				self.commands:add(UnitCommand.mineCommand)
			end
			if is(example, "PayloadComp") then
				self.commands:addAll({
					UnitCommand.loadUnitsCommand,
					UnitCommand.loadBlocksCommand,
					UnitCommand.unloadPayloadCommand,
					UnitCommand.loopPayloadCommand,
				})
			end
		end
	end

	if self.defaultCommand == nil and self.commands.size > 0 then
		self.defaultCommand = self.commands:first()
	end

	if self.stances.size == 0 then
		local UnitStance = ContentData.module("mindustry.ai.UnitStance")
		if self.canAttack then
			self.stances:addAll({
				UnitStance.stop,
				UnitStance.holdFire,
				UnitStance.pursueTarget,
				UnitStance.patrol,
			})
			if not self.flying then
				self.stances:add(UnitStance.ram)
			end
			if self.canBoost then
				self.stances:add(UnitStance.boost)
			end
		else
			self.stances:addAll({ UnitStance.stop, UnitStance.patrol })
		end
	end

	self:estimateDps()

	-- only do this after everything else was initialized
	self.sample = self.constructor()
end

function UnitType.estimateDps(self: UnitType): number
	convertWeapons(self)
	-- calculate estimated DPS for one target based on weapons
	if self.dpsEstimate < 0 then
		self.dpsEstimate = self.weapons:sumf(function(w: any)
			return w:dps()
		end)

		-- suicide enemy
		if self.weapons:containsBoolf(function(w: any)
			return w.bullet.killShooter
		end) then
			-- scale down DPS to be insignificant
			self.dpsEstimate = f32(self.dpsEstimate / 15)
		end
	end

	return self.dpsEstimate
end

function UnitType.load(self: UnitType)
	UnlockableContent.load(self)

	local atlas = Core.atlas
	local name = self.name
	for i = 0, self.parts.size - 1 do
		-- The content dump's parts come as plain tables, whose classes are given here.
		local part = DrawPart.adopt(self.parts:get(i))
		self.parts:set(i, part)
		part:load(name)
	end
	for i = 0, self.weapons.size - 1 do
		self.weapons:get(i):load()
	end
	self.region = atlas:find(name)
	self.previewRegion = atlas:find(name .. "-preview", name)
	self.legRegion = atlas:find(name .. "-leg")
	self.jointRegion = atlas:find(name .. "-joint")
	self.baseJointRegion = atlas:find(name .. "-joint-base")
	self.footRegion = atlas:find(name .. "-foot")
	self.treadRegion = atlas:find(name .. "-treads")
	self.itemCircleRegion = atlas:find("ring-item")

	if self.treadRegion:found() then
		self.treadRegions = {}
		for r = 0, #self.treadRects - 1 do
			local frames = {}
			for i = 0, self.treadFrames - 1 do
				frames[i + 1] = atlas:find(`{name}-treads{r}-{i}`)
			end
			self.treadRegions[r + 1] = frames
		end
	end
	self.legBaseRegion = atlas:find(name .. "-leg-base", name .. "-leg")
	self.baseRegion = atlas:find(name .. "-base")
	self.cellRegion = atlas:find(name .. "-cell", atlas:find("power-cell"))

	self.mineLaserRegion = atlas:find("minelaser")
	self.mineLaserEndRegion = atlas:find("minelaser-end")
	-- when linear filtering is on, it's acceptable to use the relatively low-res 'particle' region
	self.softShadowRegion = if self.squareShape
		then atlas:find("square-shadow")
		elseif self.hitSize <= 10 or Core.settings == nil or Core.settings:getBool("linear", true) then atlas:find(
			"particle"
		)
		else atlas:find("circle-shadow")

	self.outlineRegion = atlas:find(name .. "-outline")
	self.shadowRegion = self.fullIcon

	self.wreckRegions = {}
	for i = 0, 2 do
		self.wreckRegions[i + 1] = atlas:find(name .. "-wreck" .. i)
	end

	self.segmentRegions = {}
	self.segmentOutlineRegions = {}
	self.segmentCellRegions = {}
	for i = 0, self.segments - 1 do
		self.segmentRegions[i + 1] = atlas:find(name .. "-segment" .. i)
		self.segmentOutlineRegions[i + 1] = atlas:find(name .. "-segment-outline" .. i)
		self.segmentCellRegions[i + 1] = atlas:find(name .. "-segment-cell" .. i)
	end

	self.clipSize = Num.max(self.region.width * 2, self.clipSize)
end

function UnitType.getRegionsToOutline(self: UnitType, out: any)
	for i = 0, self.weapons.size - 1 do
		local parts = self.weapons:get(i).parts
		for k = 0, parts.size - 1 do
			parts:get(k):getOutlines(out)
		end
	end
	for i = 0, self.parts.size - 1 do
		self.parts:get(i):getOutlines(out)
	end
end

function UnitType.needsBodyOutline(self: UnitType): boolean
	return self.alwaysCreateOutline
end

function UnitType.createIcons(self: UnitType, packer: any)
	local MultiPacker: any = (require :: any)("../graphics/MultiPacker")
	local Pixmap: any = (require :: any)("../arc/graphics/Pixmap")
	local Pixmaps: any = (require :: any)("../arc/graphics/Pixmaps")
	local main = MultiPacker.PageType.main

	UnlockableContent.createIcons(self, packer)

	if self.constructor == nil then
		error(
			`IllegalArgumentException: No constructor set up for unit '{self.name}', add this argument to your units `
				.. "field: `constructor = UnitEntity::create`",
			0
		)
	end

	self.sample = self.constructor()

	local toOutline = Seq.new()
	self:getRegionsToOutline(toOutline)

	for _, region in toOutline do
		if TextureAtlas.AtlasRegion.instanceOf(region) and not Core.atlas:has(region.name .. "-outline") then
			local outlined = Pixmaps.outline(packer:get(region), self.outlineColor, self.outlineRadius)

			Drawf.checkBleed(outlined)

			packer:add(main, region.name .. "-outline", outlined)
			outlined:dispose()
		end
	end

	if self.outlines then
		local outlineSeq = Seq.with(
			self.region,
			self.jointRegion,
			self.footRegion,
			self.baseJointRegion,
			self.legRegion,
			self.treadRegion
		)
		if Core.atlas:has(self.name .. "-leg-base") then
			outlineSeq:add(self.legBaseRegion)
		end

		-- note that mods with these regions already outlined will have *two* outlines made, which is... undesirable
		for _, outlineTarget in outlineSeq do
			if not outlineTarget:found() then
				continue
			end

			self:makeOutline(
				main,
				packer,
				outlineTarget,
				self.alwaysCreateOutline and self.region == outlineTarget,
				self.outlineColor,
				self.outlineRadius
			)
		end

		if is(self.sample, "CrawlComp") then
			for i = 0, self.segments - 1 do
				self:makeOutline(
					packer,
					self.segmentRegions[i + 1],
					`{self.name}-segment-outline{i}`,
					self.outlineColor,
					self.outlineRadius
				)
			end
		end

		local function isUnder(p: any): boolean
			return p.under == true
		end
		local mod = self.minfo.mod
		for _, weapon in self.weapons do
			if
				weapon.name ~= ""
				and (mod == nil or string.sub(weapon.name, 1, #mod.name) == mod.name)
				and (weapon.top or not packer:isOutlined(weapon.name) or weapon.parts:containsBoolf(isUnder))
			then
				self:makeOutline(
					main,
					packer,
					weapon.region,
					not weapon.top or weapon.parts:containsBoolf(isUnder),
					self.outlineColor,
					self.outlineRadius
				)
			end
		end
	end

	if is(self.sample, "TankComp") then
		local pix = packer:get(self.treadRegion)

		for r, treadRect in self.treadRects do
			-- slice is always 1 pixel wide
			local slice = pix:crop(
				Num.toInt(f32(treadRect.x + pix.width / 2)),
				Num.toInt(f32(treadRect.y + pix.height / 2)),
				1,
				Num.toInt(treadRect.height)
			)
			for i = 0, self.treadFrames - 1 do
				local frame = Pixmap.new(slice.width, slice.height)
				for y = 0, slice.height - 1 do
					local idx = y + i
					if idx >= slice.height then
						idx -= slice.height
						idx += self.treadPullOffset
						idx = Mathf.modInt(idx, slice.height)
					end

					frame:setRaw(0, y, slice:getRaw(0, idx))
				end

				packer:add(main, `{self.name}-treads{r - 1}-{i}`, frame)
				frame:dispose()
			end
			slice:dispose()
		end
	end
end

function UnitType.afterPatch(self: UnitType)
	UnlockableContent.afterPatch(self)
	self.totalRequirements = nil
	self.cachedRequirements = nil
	self.firstRequirements = nil

	-- this will technically reset any assigned values, but in vanilla, they're not reassigned anyway
	self.flowfieldPathType = -1
	self.pathCost = nil
	self.pathCostId = -1
	self:initPathType()
end

function UnitType.beforeParse(self: UnitType)
	self.totalRequirements = nil
	self.cachedRequirements = nil
	self.firstRequirements = nil
end

-- @return the time required to build this unit, as a value that takes into account reconstructors
function UnitType.getBuildTime(self: UnitType): number
	self:getTotalRequirements()
	return self.buildTime
end

-- @return all items needed to build this unit, including reconstructor steps.
function UnitType.getTotalRequirements(self: UnitType): { any }
	if self.totalRequirements == nil then
		local result, prev = self:getRequirements()

		-- prevents stack overflow if requirements are circular and result != null
		self.totalRequirements = {}

		if result ~= nil then
			local total = ItemSeq.new()

			-- a dumped stack is a plain table, which ItemSeq's add(ItemStack[]) doesn't know
			for _, stack in result do
				total:add(stack.item, stack.amount)
			end
			if prev ~= nil then
				for _, stack in prev:getTotalRequirements() do
					total:add(stack.item, stack.amount)
				end
			end
			self.totalRequirements = total:toArray()
		end

		for _, stack in self.totalRequirements do
			self.buildTime = f32(self.buildTime + f32(stack.item.cost * stack.amount))
		end
	end
	return self.totalRequirements
end

-- @return item requirements based on reconstructors or factories found; then what upstream returns in its two arrays,
-- if there is one: the previous unit, and the time.
function UnitType.getRequirements(self: UnitType): ({ any }?, any?, number?)
	-- find reconstructor
	local upgrade: any = nil
	local rec = findBlock("mindustry.world.blocks.units.Reconstructor", function(re: any): boolean
		upgrade = re.upgrades:find(function(u: any): boolean
			return u[2] == self
		end)
		return upgrade ~= nil
	end)

	local ci = if rec ~= nil
		then rec:findConsumer(function(c: any): boolean
			return isA(c, "mindustry.world.consumers.ConsumeItems")
		end)
		else nil
	if ci ~= nil then
		return ci.items, upgrade[1], rec.constructTime
	end

	-- find a factory
	local plan: any = nil
	local function hasPlan(block: any): boolean
		plan = block.plans:find(function(p: any): boolean
			return p.unit == self
		end)
		return plan ~= nil
	end
	if findBlock("mindustry.world.blocks.units.UnitFactory", hasPlan) ~= nil then
		return plan.requirements, nil, plan.time
	end

	-- find an assembler
	if findBlock("mindustry.world.blocks.units.UnitAssembler", hasPlan) ~= nil then
		local reqs = ItemSeq.new()
		for _, bstack in plan.requirements do
			local item = bstack.item
			if UnitType.instanceOf(item) then
				for _, stack in item:getTotalRequirements() do
					reqs:add(stack.item, stack.amount * bstack.amount)
				end
			elseif isA(item, "mindustry.world.Block") then
				for _, stack in item.requirements do
					reqs:add(stack.item, stack.amount * bstack.amount)
				end
			end
		end
		return reqs:toArray(), nil, plan.time
	end
	return nil, nil, nil
end

function UnitType.getFirstRequirements(self: UnitType): { any }?
	if self.firstRequirements == nil then
		self.firstRequirements = (self:getRequirements())
	end
	return self.firstRequirements
end

function UnitType.researchRequirements(self: UnitType): { any }
	if self.cachedRequirements ~= nil then
		return self.cachedRequirements
	end

	local stacks = self:getRequirements()

	if stacks ~= nil then
		local out: { any } = table.create(#stacks)
		for i, stack in stacks do
			out[i] =
				ItemStack.new(stack.item, UI.roundAmount(Num.toInt(f32(stack.amount * self.researchCostMultiplier))))
		end

		-- remove zero-requirements for automatic unlocks
		out = Structs.filter(ItemStack, out, function(stack: any)
			return stack.amount > 0
		end)

		self.cachedRequirements = out

		return out
	end

	return UnlockableContent.researchRequirements(self)
end

-- Java divides by tilesize as a float, so each float quotient rounds.
function UnitType.sense(self: UnitType, sensor: any): number
	if sensor == LAccess.health or sensor == LAccess.maxHealth then
		return self.health
	elseif sensor == LAccess.armor then
		return self.armor
	elseif sensor == LAccess.range then
		return World.conv(self.maxRange)
	elseif sensor == LAccess.size then
		return Num.f32(self.hitSize / Vars.tilesize)
	elseif sensor == LAccess.flying then
		return if self.flying then 1 else 0
	elseif sensor == LAccess.itemCapacity then
		return self.itemCapacity
	elseif sensor == LAccess.speed then
		return Num.f32(Num.f32(self.speed * 60) / Vars.tilesize)
	elseif sensor == LAccess.payloadCapacity then
		return if is(self.sample, "PayloadComp") then f32(self.payloadCapacity / tilePayload) else 0
	elseif sensor == LAccess.id then
		return self:getLogicId()
	end
	return 0 / 0
end

function UnitType.senseObject(self: UnitType, sensor: any): any
	if sensor == LAccess.name then
		return self.name
	end
	return Senseable.noSensed
end

UnitType.senseContent = Senseable.senseContent

function UnitType.getContentType(_self: UnitType): any
	return ContentType.unit
end

-- Sets up engines, mirroring the contents of the specified array.
function UnitType.setEnginesMirror(self: UnitType, array: { any })
	for _, base in array do
		self.engines:add(base)

		local engine = base:copy()
		engine.x *= -1
		engine.rotation = f32(180 - engine.rotation)
		if engine.rotation < 0 then
			engine.rotation = f32(engine.rotation + 360)
		end
		self.engines:add(engine)
	end
end

-- Two steps of draw, apart from it for src/view/Pictures.luau, which has what a unit drew last again. The layer of its body,
-- if it isn't a segment or a payload:
function UnitType.bodyLayer(self: UnitType, unit: any): number
	if unit.elevation > 0.5 or (self.flying and unit.dead) then
		-- dead flying units are assumed to be falling, and to prevent weird clipping issue with the dark "fog", they
		-- always draw above it
		return self.flyingLayer
	end
	return f32(self.groundLayer + Mathf.clamp(f32(self.hitSize / 4000), 0, F_001))
end

-- And how far a mech's body is from its place as it walks.
function UnitType.sway(self: UnitType, mech: any, out: any): any
	-- side
	local side = f32(Mathf.sin(mech:walkExtend(true), SCL_SIDE, 1) * self.mechSideSway)
	out:trns(mech.baseRotation, 0, Mathf.lerp(side, 0, mech.elevation))

	-- front
	local front = f32(Mathf.sin(mech:walkExtend(true), SCL_FRONT, 1) * self.mechFrontSway)
	return out:add(Tmp.v1:trns(f32(mech.baseRotation + 90), 0, Mathf.lerp(front, 0, mech.elevation)))
end

function UnitType.draw(self: UnitType, unit: any)
	local scl = Draw.xscl
	if unit:inFogTo(Vars.player.team) then
		return
	end

	local isPayload = not unit:isAdded()

	if self.buildSpeed > 0 and not isPayload then
		unit:drawBuilding()
	end

	if unit:mining() and not isPayload then
		self:drawMining(unit)
	end

	-- What is(unit, name) reads, once.
	local components: { [string]: boolean } = if type(unit.components) == "table"
		then unit.components
		else NO_COMPONENTS
	local mech = if components.MechComp then unit else nil
	local z
	if isPayload then
		z = Draw.z()
	elseif components.SegmentComp and not (unit.elevation > 0.5 or (self.flying and unit.dead)) then
		local order = self.segmentLayerOrder
		z = f32(self.groundLayer + f32(f32(unit.segmentIndex / 4000) * (if order then 1 else -1)))
		z = f32(z + (if not order then F_001 else 0))
	else
		z = self:bodyLayer(unit)
	end

	if not isPayload and (unit:isFlying() or self.shadowElevation > 0) then
		Draw.z(Num.min(Layer.darkness, f32(z - 1)))
		self:drawShadow(unit)
	end

	Draw.z(f32(z - F_002))

	if mech ~= nil then
		self:drawMech(mech)

		self:sway(mech, legOffset)
		unit:trns(legOffset.x, legOffset.y)
	end

	if components.TankComp then
		self:drawTank(unit)
	end

	if components.LegsComp and not isPayload then
		self:drawLegs(unit)
	end

	Draw.z(Num.min(f32(z - F_001), Layer.bullet - 1))

	if components.PayloadComp then
		self:drawPayload(unit)
	end

	if self.drawSoftShadow then
		self:drawUnitSoftShadow(unit)
	end

	Draw.z(z)

	if components.CrawlComp then
		if isPayload then
			unit.segmentRot = unit.rotation
		end
		self:drawCrawl(unit)
	end

	if self.drawBody then
		self:drawOutline(unit)
	end
	self:drawWeaponOutlines(unit)
	if self.engineLayer > 0 then
		Draw.z(self.engineLayer)
	end
	if self.trailLength > 0 and not self.naval and (unit:isFlying() or not self.useEngineElevation) then
		self:drawTrail(unit)
	end
	if self.engines.size > 0 then
		self:drawEngines(unit)
	end
	Draw.z(z)
	if self.drawBody then
		self:drawUnitBody(unit)
	end
	if self.drawCell and not components.CrawlComp then
		self:drawUnitCell(unit)
	end
	Draw.scl(scl) --TODO this is a hack for neoplasm turrets
	self:drawWeapons(unit)
	if self.drawItems then
		self:drawUnitItems(unit)
	end
	if not isPayload then
		self:drawLight(unit)
	end

	if unit.shieldAlpha > 0 and self.drawShields then
		self:drawShield(unit)
	end

	--TODO how/where do I draw under?
	if self.parts.size > 0 then
		local params = DrawPart.params
		for i = 0, self.parts.size - 1 do
			local part = self.parts:get(i)

			local mount = unit.mounts[part.weaponIndex + 1]
			if mount ~= nil then
				params:set(
					mount.warmup,
					mount.reload / mount.weapon.reload,
					mount.smoothReload,
					mount.heat,
					mount.recoil,
					mount.charge,
					unit.x,
					unit.y,
					unit.rotation
				)
			else
				params:set(0, 0, 0, 0, 0, 0, unit.x, unit.y, unit.rotation)
			end

			-- Scaled, which of the units only a missile is
			if is(unit, "TimedKillComp") then
				params.life = unit:fin()
			end

			self:applyColor(unit)
			part:draw(params)
		end
	end

	if not isPayload then
		for _, a in unit.abilities do
			Draw.reset()
			a:draw(unit)
		end
	end

	if mech ~= nil then
		unit:trns(-legOffset.x, -legOffset.y)
	end

	Draw.reset()
end

-- Java's static Renderer.unitLaserOpacity, which the renderer reads from the settings: 1 until it has.
local function unitLaserOpacity(): number
	local renderer = Vars.renderer
	return if renderer ~= nil and renderer.unitLaserOpacity ~= nil then renderer.unitLaserOpacity else 1
end

function UnitType.drawMining(self: UnitType, unit: any)
	if self.drawMineBeam then
		local focusLen = f32(self.mineBeamOffset + Mathf.absin(Time.time, f32(1.1), 0.5))
		local px = f32(unit.x + Angles.trnsx(unit.rotation, focusLen))
		local py = f32(unit.y + Angles.trnsy(unit.rotation, focusLen))

		self:drawMiningBeam(unit, px, py)
	end
end

function UnitType.drawMiningBeam(self: UnitType, unit: any, px: number, py: number)
	if not unit:mining() then
		return
	end
	local swingScl, swingMag = 12, Vars.tilesize / 8
	local flashScl = f32(0.3)

	local mineTile = unit.mineTile
	local ex = f32(mineTile:worldx() + Mathf.sin(f32(Time.time + 48), swingScl, swingMag))
	local ey = f32(mineTile:worldy() + Mathf.sin(f32(Time.time + 48), swingScl + 2, swingMag))

	Draw.z(Layer.flyingUnit + f32(0.1))

	Draw.color(Color.lightGray, Color.white, f32(f32(1 - flashScl) + Mathf.absin(Time.time, 0.5, flashScl)))

	Draw.alpha(unitLaserOpacity())
	Drawf.laser(self.mineLaserRegion, self.mineLaserEndRegion, px, py, ex, ey, 0.75)

	if unit:isLocal() then
		Lines.stroke(1, Pal.accent)
		Lines.poly(mineTile:worldx(), mineTile:worldy(), 4, f32(Vars.tilesize / 2 * Mathf.sqrt2), Time.time)
	end

	Draw.color()
end

function UnitType.drawPayload(_self: UnitType, unit: any)
	if unit:hasPayload() then
		local prev = Draw.z()
		Draw.z(f32(prev - f32(0.02)))
		local pay = unit.payloads:first()
		pay:set(unit.x, unit.y, unit.rotation)
		pay:draw()
		Draw.z(prev)
	end
end

function UnitType.drawShield(_self: UnitType, unit: any)
	local alpha = unit.shieldAlpha
	local radius = f32(unit.hitSize * f32(1.3))
	Fill.light(
		unit.x,
		unit.y,
		Lines.circleVertices(radius),
		radius,
		Color.clear,
		Tmp.c2
			:set(unit.type:getShieldColor(unit))
			:lerp(Color.white, Mathf.clamp(f32(unit.hitTime / 2)))
			:aFloat(f32(f32(0.7) * alpha))
	)
end

function UnitType.drawShadow(self: UnitType, unit: any)
	local e = f32(
		f32(Mathf.clamp(unit.elevation, self.shadowElevation, 1) * self.shadowElevationScl) * f32(1 - unit.drownTime)
	)
	local x, y = f32(unit.x + f32(UnitType.shadowTX * e)), f32(unit.y + f32(UnitType.shadowTY * e))
	local floor = Vars.world:floorWorld(x, y)

	local dest = if floor.canShadow then 1 else 0
	-- yes, this updates state in draw()... which isn't a problem, because I don't want it to be obvious anyway
	unit.shadowAlpha = if unit.shadowAlpha < 0 then dest else Mathf.approachDelta(unit.shadowAlpha, dest, f32(0.11))
	Draw.color(Pal.shadow, f32(Pal.shadow.a * unit.shadowAlpha))

	Draw.rect(self.shadowRegion, x, y, f32(unit.rotation - 90))
	Draw.color()
end

function UnitType.drawUnitSoftShadow(self: UnitType, a: any, b: number?, rotation: number?, alpha: number?)
	if type(a) == "table" then
		return self:drawUnitSoftShadow(a.x, a.y, a.rotation, if b == nil then 1 else b)
	end
	local region = self.region
	Draw.color(0, 0, 0, f32(f32(0.4) * (alpha :: number)))
	local rad = f32(1.6)
	local size = f32(f32(math.max(region.width, region.height) * region:scl()) * self.softShadowScl)
	Draw.rect(
		self.softShadowRegion,
		a,
		b,
		f32(f32(size * rad) * Draw.xscl),
		f32(f32(size * rad) * Draw.yscl),
		f32((rotation :: number) - 90)
	)
	return Draw.color()
end

function UnitType.drawUnitItems(self: UnitType, unit: any)
	self:applyColor(unit)

	-- draw back items
	if unit:item() ~= nil and unit.itemTime > f32(0.01) then
		local sin = Mathf.absin(Time.time, 5, 1)
		local size = f32(f32(itemSize + sin) * unit.itemTime)
		local x = f32(unit.x + Angles.trnsx(f32(unit.rotation + 180), self.itemOffsetY))
		local y = f32(unit.y + Angles.trnsy(f32(unit.rotation + 180), self.itemOffsetY))

		Draw.mixcol(Pal.accent, f32(sin * f32(0.1)))
		Draw.rect(unit:item().fullIcon, x, y, size, size, unit.rotation)
		Draw.mixcol()

		size = f32(f32(f32(f32(3 + sin) * unit.itemTime) + 0.5) * 2)
		Draw.color(Pal.accent)
		Draw.rect(self.itemCircleRegion, x, y, size, size)

		if unit:isLocal() and not Vars.renderer.pixelate then
			Fonts.outline:draw(
				tostring(unit.stack.amount),
				f32(unit.x + Angles.trnsx(f32(unit.rotation + 180), self.itemOffsetY)),
				f32(f32(unit.y + Angles.trnsy(f32(unit.rotation + 180), self.itemOffsetY)) - 3),
				Pal.accent,
				f32(f32(f32(0.25) * unit.itemTime) / Scl.scl(1)),
				false,
				Align.center
			)
		end

		Draw.reset()
	end
end

function UnitType.drawTrail(self: UnitType, unit: any)
	if unit.trail == nil then
		unit.trail = Trail.new(self.trailLength)
	end
	local pulse = Mathf.absin(Time.time, 2, f32(self.engineSize / 4))
	local width = f32(self.engineSize + f32(pulse * (if self.useEngineElevation then unit.elevation else 1)))
	unit.trail:draw(if self.trailColor == nil then unit.team.color else self.trailColor, f32(width * self.trailScl))
end

function UnitType.drawEngines(self: UnitType, unit: any)
	if (if self.useEngineElevation then unit.elevation else 1) <= f32(0.0001) then
		return
	end

	for i = 0, self.engines.size - 1 do
		self.engines:get(i):draw(unit)
	end

	Draw.color()
end

function UnitType.drawWeapons(self: UnitType, unit: any)
	self:applyColor(unit)

	for _, mount in unit.mounts do
		mount.weapon:draw(unit, mount)
	end

	Draw.reset()
end

function UnitType.drawWeaponOutlines(self: UnitType, unit: any)
	self:applyColor(unit)
	self:applyOutlineColor(unit)

	for _, mount in unit.mounts do
		if not mount.weapon.top then
			-- apply layer offset, roll it back at the end
			local z = Draw.z()
			Draw.z(f32(z + mount.weapon.layerOffset))

			mount.weapon:drawOutline(unit, mount)

			Draw.z(z)
		end
	end

	Draw.reset()
end

function UnitType.drawOutline(self: UnitType, unit: any)
	Draw.reset()

	if Core.atlas:isFound(self.outlineRegion) then
		self:applyColor(unit)
		self:applyOutlineColor(unit)
		Draw.rect(self.outlineRegion, unit.x, unit.y, f32(unit.rotation - 90))
		Draw.reset()
	end
end

function UnitType.drawUnitBody(self: UnitType, unit: any)
	self:applyColor(unit)

	if is(unit, "UnderwaterMoveComp") then
		Draw.alpha(1)
		Draw.mixcol(Tmp.c1:set(unit:floorOn().mapColor):mul(f32(0.9)), 1)
	end

	Draw.rect(self.region, unit.x, unit.y, f32(unit.rotation - 90))

	Draw.reset()
end

function UnitType.drawUnitCell(self: UnitType, unit: any)
	self:applyColor(unit)

	Draw.color(self:cellColor(unit))
	Draw.rect(self.cellRegion, unit.x, unit.y, f32(unit.rotation - 90))
	Draw.reset()
end

function UnitType.cellColor(_self: UnitType, unit: any): any
	local f = Mathf.clamp(unit:healthf())
	if f == 1 then
		-- Unhurt: all of the team's color, which is what the lerp comes to.
		local c1, color = Tmp.c1, unit.team.color
		c1.r, c1.g, c1.b, c1.a = color.r, color.g, color.b, f32(1 + f32(color.a - 1))
		return c1
	end
	return Tmp.c1
		:set(Color.black)
		:lerp(unit.team.color, f32(f + Mathf.absin(Time.time, Num.max(f32(f * 5), 1), f32(1 - f))))
end

function UnitType.drawLight(self: UnitType, unit: any)
	if self.lightRadius > 0 and Vars.state.rules.unitLight then
		Drawf.light(unit.x, unit.y, self.lightRadius, self.lightColor, self.lightOpacity)
	end
end

function UnitType.drawTank(self: UnitType, unit: any)
	self:applyColor(unit)
	local rotation = f32(unit.rotation - 90)
	Draw.rect(self.treadRegion, unit.x, unit.y, rotation)

	if self.treadRegion:found() then
		local frame = Num.imod(Num.toInt(unit.treadTime), self.treadFrames)
		for i, treadRect in self.treadRects do
			local region = self.treadRegions[i][frame + 1]
			local xOffset = -f32(treadRect.x + f32(treadRect.width / 2))
			local yOffset = -f32(treadRect.y + f32(treadRect.height / 2))

			for _, side in Mathf.signs do
				Tmp.v1:set(f32(xOffset * side), yOffset):rotate(rotation)
				Draw.rect(
					region,
					f32(unit.x + f32(Tmp.v1.x / 4)),
					f32(unit.y + f32(Tmp.v1.y / 4)),
					f32(treadRect.width / 4),
					f32(f32(region.height * region.scale) / 4),
					rotation
				)
			end
		end
	end
end

function UnitType.drawLegs(self: UnitType, unit: any)
	-- A client's that nobody saw until now (src/view/Treads).
	if unit.asksLegs then
		unit.asksLegs(unit)
	end
	self:applyColor(unit)
	Tmp.c3:set(Draw.getMixColor())

	local legs = unit.legs
	local length = #legs
	local footRegion, legRegion, legBaseRegion = self.footRegion, self.legRegion, self.legBaseRegion

	local ssize = f32(f32(footRegion.width * footRegion:scl()) * 1.5)
	local rotation = unit.baseRotation
	local invDrown = f32(1 - unit.drownTime)

	if footRegion:found() then
		for _, leg in legs do
			Drawf.shadow(leg.base.x, leg.base.y, ssize, invDrown)
		end
	end

	-- legs are drawn front first
	for j = length - 1, 0, -1 do
		local i = if j % 2 == 0 then j // 2 else length - 1 - j // 2
		local leg = legs[i + 1]
		local flips = if i >= length / 2 then 1 else -1

		local position = unit:legOffset(legOffset, i):add(unit)

		Tmp.v1:set(leg.base):sub(leg.joint):inv():setLength(self.legExtension)

		if footRegion:found() and leg.moving and self.shadowElevation > 0 then
			local scl = f32(self.shadowElevation * invDrown)
			local elev = f32(Mathf.slope(f32(1 - leg.stage)) * scl)
			Draw.color(Pal.shadow)
			Draw.rect(
				footRegion,
				f32(leg.base.x + f32(UnitType.shadowTX * elev)),
				f32(leg.base.y + f32(UnitType.shadowTY * elev)),
				position:angleTo(leg.base)
			)
			Draw.color()
		end

		Draw.mixcol(Tmp.c3, Tmp.c3.a)

		if footRegion:found() then
			Draw.rect(footRegion, leg.base.x, leg.base.y, position:angleTo(leg.base))
		end

		local jointX, jointY = f32(leg.joint.x + Tmp.v1.x), f32(leg.joint.y + Tmp.v1.y)
		if self.legBaseUnder then
			Lines.stroke(f32(f32(legBaseRegion.height * legRegion:scl()) * flips))
			Lines.line(legBaseRegion, jointX, jointY, leg.base.x, leg.base.y, false)

			Lines.stroke(f32(f32(legRegion.height * legRegion:scl()) * flips))
			Lines.line(legRegion, position.x, position.y, leg.joint.x, leg.joint.y, false)
		else
			Lines.stroke(f32(f32(legRegion.height * legRegion:scl()) * flips))
			Lines.line(legRegion, position.x, position.y, leg.joint.x, leg.joint.y, false)

			Lines.stroke(f32(f32(legBaseRegion.height * legRegion:scl()) * flips))
			Lines.line(legBaseRegion, jointX, jointY, leg.base.x, leg.base.y, false)
		end

		if self.jointRegion:found() then
			Draw.rect(self.jointRegion, leg.joint.x, leg.joint.y)
		end
	end

	-- base joints are drawn after everything else
	if self.baseJointRegion:found() then
		for j = length - 1, 0, -1 do
			--TODO does the index / draw order really matter?
			local i = if j % 2 == 0 then j // 2 else length - 1 - j // 2
			local position = unit:legOffset(legOffset, i):add(unit)
			Draw.rect(self.baseJointRegion, position.x, position.y, rotation)
		end
	end

	if self.baseRegion:found() then
		Draw.rect(self.baseRegion, unit.x, unit.y, f32(rotation - 90))
	end

	Draw.reset()
end

function UnitType.drawCrawl(self: UnitType, crawl: any)
	local unit = crawl
	self:applyColor(unit)

	local segments, phase = self.segments, self.segmentPhase
	local crawlTime = crawl.crawlTime
	if is(crawl, "SegmentComp") and is(crawl.headSegment, "CrawlComp") then
		crawlTime = f32(crawl.headSegment.crawlTime + f32(f32(crawl.segmentIndex * phase) * segments))
	end

	for p = 0, 1 do
		local regions = if p == 0 then self.segmentOutlineRegions else self.segmentRegions

		for i = 0, segments - 1 do
			local trns = Mathf.sin(f32(crawlTime + f32(i * phase)), self.segmentScl, self.segmentMag)

			-- at segment 0, rotation = segmentRot, but at the last segment it is rotation
			local rot = Mathf.slerp(crawl.segmentRot, unit.rotation, f32(i / (segments - 1)))
			local tx, ty = Angles.trnsx(rot, trns), Angles.trnsy(rot, trns)

			--TODO merge outlines?
			Draw.rect(regions[i + 1], f32(unit.x + tx), f32(unit.y + ty), f32(rot - 90))

			-- Draws the cells
			if self.drawCell and p ~= 0 and self.segmentCellRegions[i + 1]:found() then
				Draw.color(self:cellColor(unit))
				Draw.rect(self.segmentCellRegions[i + 1], f32(unit.x + tx), f32(unit.y + ty), f32(rot - 90))
				Draw.reset()
			end
		end
	end
end

function UnitType.drawMech(self: UnitType, mech: any)
	local unit = mech

	Draw.reset()

	local e = unit.elevation

	local sin = Mathf.lerp(Mathf.sin(mech:walkExtend(true), SCL_SIDE, 1), 0, e)
	local extension = Mathf.lerp(mech:walkExtend(false), 0, e)
	local boostTrns = f32(e * 2)

	local floor = if unit:isFlying() then Blocks().air else unit:floorOn()

	if floor.isLiquid then
		Draw.color(Color.white, floor.mapColor, 0.5)
	end

	local legRegion = self.legRegion
	local hitTime, baseRotation = unit.hitTime, mech.baseRotation
	local legWidth, legHeight = f32(legRegion.width * legRegion:scl()), f32(legRegion.height * legRegion:scl())
	local legColor = Tmp.c1:set(self.mechLegColor):lerp(Color.white, Mathf.clamp(hitTime))
	-- Angles.trnsx and trnsy of the one angle.
	local radians = f32(baseRotation * Mathf.degreesToRadians)
	local cos, sine = Mathf.cos(radians), Mathf.sin(radians)
	for _, i in Mathf.signs do
		Draw.mixcol(legColor, Num.max(Num.max(0, f32(f32(i * extension) / self.mechStride)), hitTime))

		local along, across = f32(f32(extension * i) - boostTrns), f32(-boostTrns * i)
		Draw.rect(
			legRegion,
			f32(unit.x + f32(f32(along * cos) - f32(across * sine))),
			f32(unit.y + f32(f32(along * sine) + f32(across * cos))),
			f32(legWidth * i),
			f32(legHeight * f32(1 - f32(Num.max(f32(-sin * i), 0) * 0.5))),
			f32(f32(baseRotation - 90) + f32(35 * i * e))
		)
	end

	if hitTime <= 0 then
		Draw.mixcol(WHITE_UNMIXED)
	else
		Draw.mixcol(Color.white, hitTime)
	end

	if unit.lastDrownFloor ~= nil then
		Draw.color(Color.white, Tmp.c1:set(unit.lastDrownFloor.mapColor):mul(f32(0.83)), f32(unit.drownTime * f32(0.9)))
	else
		Draw.color()
	end

	Draw.rect(self.baseRegion, unit, f32(mech.baseRotation - 90))

	Draw.mixcol()
end

function UnitType.applyOutlineColor(_self: UnitType, unit: any)
	if unit.drownTime > 0 and unit.lastDrownFloor ~= nil then
		Draw.color(Color.white, Tmp.c1:set(unit.lastDrownFloor.mapColor):mul(f32(0.8)), f32(unit.drownTime * f32(0.9)))
	end
end

-- The heal flash healFlashColor mixed last: how far to which color, how much of it, and what that came to.
local flashBy, flashR, flashG, flashB, flashA, flashAlpha = -1, 0, 0, 0, 0, 0
local flash, flashPacked = Color.new(), 0

-- applyColor's Tmp.c1.set(Color.white).lerp(healColor, clamp(healTime - hitTime)), and its mixcol. Nearly every unit of
-- a frame comes to the same color, and one unit asks for its own once a layer, so the last one is kept.
local function healFlashColor(healColor: any, hitTime: number, healTime: number)
	local by = Mathf.clamp(f32(healTime - hitTime))
	local alpha = Num.max(hitTime, Mathf.clamp(healTime))
	local r, g, b, a = healColor.r, healColor.g, healColor.b, healColor.a
	local c1 = Tmp.c1
	if by ~= flashBy or alpha ~= flashAlpha or r ~= flashR or g ~= flashG or b ~= flashB or a ~= flashA then
		flash:set(Color.white):lerp(healColor, by)
		flashPacked = Color.toFloatBits(flash.r, flash.g, flash.b, Mathf.clamp(f32(alpha)))
		flashBy, flashAlpha, flashR, flashG, flashB, flashA = by, alpha, r, g, b, a
	end
	c1.r, c1.g, c1.b, c1.a = flash.r, flash.g, flash.b, flash.a
	Draw.mixcol(flashPacked)
end

function UnitType.applyColor(self: UnitType, unit: any)
	Draw.color()
	if self.healFlash then
		healFlashColor(self.healColor, unit.hitTime, unit.healTime)
	else
		Draw.mixcol(Tmp.c1, Num.max(unit.hitTime, 0))
	end

	if unit.drownTime > 0 and unit.lastDrownFloor ~= nil then
		Draw.mixcol(Tmp.c1:set(unit.lastDrownFloor.mapColor):mul(f32(0.83)), f32(unit.drownTime * f32(0.9)))
	end
	-- this is horribly scuffed.
	if Vars.renderer ~= nil and Vars.renderer.overlays ~= nil then
		Vars.renderer.overlays:checkApplySelection(unit)
	end
end

function UnitType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

local UnitEngine = {}
UnitEngine.__index = UnitEngine
UnitType.UnitEngine = UnitEngine

export type UnitEngine = typeof(setmetatable(
	{} :: {
		x: number,
		y: number,
		radius: number,
		rotation: number,
		color: any?,
	},
	UnitEngine
))

function UnitEngine.new(x: number?, y: number?, radius: number?, rotation: number?): UnitEngine
	return setmetatable(
		{
			x = if x ~= nil then x else 0,
			y = if y ~= nil then y else 0,
			radius = if radius ~= nil then radius else 0,
			rotation = if rotation ~= nil then rotation else 0,
			color = nil,
		} :: any,
		UnitEngine
	)
end

function UnitEngine.copy(self: UnitEngine): UnitEngine
	return setmetatable(
		{
			x = self.x,
			y = self.y,
			radius = self.radius,
			rotation = self.rotation,
			color = self.color,
		} :: any,
		UnitEngine
	)
end

function UnitEngine.draw(self: UnitEngine, unit: any)
	local type_ = unit.type
	local scale = if type_.useEngineElevation then unit.elevation else 1

	if scale <= f32(0.0001) then
		return
	end

	local rot = f32(unit.rotation - 90)
	local color: any = self.color
	if color == nil then
		color = if type_.engineColor == nil then unit.team.color else type_.engineColor
	end

	Tmp.v1:set(self.x, self.y):rotate(rot)
	local ex, ey = Tmp.v1.x, Tmp.v1.y
	local rad = f32(f32(self.radius + Mathf.absin(Time.time, 2, f32(self.radius / 4))) * scale)

	Draw.color(color)
	Fill.circle(f32(unit.x + ex), f32(unit.y + ey), rad)
	Draw.color(type_.engineColorInner)
	local angle = f32(rot + self.rotation)
	Fill.circle(
		f32(f32(unit.x + ex) - Angles.trnsx(angle, f32(rad / 4))),
		f32(f32(unit.y + ey) - Angles.trnsy(angle, f32(rad / 4))),
		f32(rad / 2)
	)
end

return UnitType
