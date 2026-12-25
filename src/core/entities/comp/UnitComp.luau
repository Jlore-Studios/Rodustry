--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/UnitComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads by their arguments, listed below.

-- What every unit is: how it moves, flies, drowns and dies, what controls it, and what logic reads and sets on it.
--
-- Names (docs/ENTITY_COMPONENTS.md):
--   - controller(UnitController) is setController, and controller() is the field. set(UnitType, UnitController) is
--     setUnitType: PosComp has a set too.
--   - sense(Content) is senseContent. setProp(LAccess, Object) is setPropObject, and setProp(UnlockableContent, double)
--     setPropContent.
--   - moveAt(vector) is moveAt(vector, nil), with the type's acceleration. MechComp's and TankComp's moveAt run with
--     either.
--   - heal(amount) does nothing for a heal() without one: only HealthComp has that.
--   - mounts and abilities are Java arrays, so Luau arrays.
--
-- UnitType's drawing makes the trail, so a game that draws nothing has none. What asks Vars.spawner, indexer, fogControl or
-- netClient errors in a game without them.
local Angles = require("../../arc/math/Angles")
local BlockFlag = require("../../world/meta/BlockFlag")
local BuilderComp = require("./BuilderComp")
local Building = require("../Building")
local Call = require("../../gen/Call")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local DrawComp = require("./DrawComp")
local Effect = require("../Effect")
local EmptyDataAbility = require("../abilities/EmptyDataAbility")
local EntityProcess = require("../EntityProcess")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local ExplosionShield = require("../../world/blocks/ExplosionShield")
local Fx = require("../../content/Fx")
local Geometry = require("../../arc/math/geom/Geometry")
local HealthComp = require("./HealthComp")
local HitboxComp = require("./HitboxComp")
local Idle = require("../Idle")
local Item = require("../../type/Item")
local ItemsComp = require("./ItemsComp")
local LAccess = require("../../logic/LAccess")
local Marks = require("../Marks")
local Mathf = require("../../arc/math/Mathf")
local MinerComp = require("./MinerComp")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local PhysicsComp = require("./PhysicsComp")
local PhysicsProcess = require("../../async/PhysicsProcess")
local RotComp = require("./RotComp")
local Rules = require("../../game/Rules")
local Senseable = require("../../logic/Senseable")
local ShieldComp = require("./ShieldComp")
local Sounds = require("../../gen/Sounds")
local Squares = require("../Squares")
local StatusComp = require("./StatusComp")
local StatusEffect = require("../../type/StatusEffect")
local SyncComp = require("./SyncComp")
local Team = require("../../game/Team")
local TeamComp = require("./TeamComp")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Vec2 = require("../../arc/math/geom/Vec2")
local WeaponsComp = require("./WeaponsComp")
local lazy = require("../../java/lazy")

local unitTypes = lazy(function(): any
	return (require :: any)("../../content/UnitTypes")
end)
local blocks = lazy(function(): any
	return (require :: any)("../../content/Blocks")
end)
local logicAI = lazy(function(): any
	return (require :: any)("../../ai/types/LogicAI")
end)
local commandAI = lazy(function(): any
	return (require :: any)("../../ai/types/CommandAI")
end)
local aiController = lazy(function(): any
	return (require :: any)("../units/AIController")
end)
local unitPayload = lazy(function(): any
	return (require :: any)("../../world/blocks/payloads/UnitPayload")
end)
local buildPayload = lazy(function(): any
	return (require :: any)("../../world/blocks/payloads/BuildPayload")
end)
local unitType = lazy(function(): any
	return (require :: any)("../../type/UnitType")
end)
local blockClass = lazy(function(): any
	return (require :: any)("../../world/Block")
end)

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local NAN = 0 / 0
local MAX_VALUE = 3.4028234663852886e38
-- GlobalVars.ctrlProcessor, ctrlPlayer and ctrlCommand
local ctrlProcessor, ctrlPlayer, ctrlCommand = 1, 2, 3
-- Vars.tilesize
local tilesize = 8

local warpDst = 8

local UnitComp = {}

export type Fields = {
	controller: any,
	abilities: { any },
	type: any,
	spawnedByCore: boolean,
	flag: number,
	trail: any,
	--TODO could be better represented as a unit
	dockedType: any,
	lastCommanded: string?,
	shadowAlpha: number,
	healTime: number,
	lastFogPos: number,
	-- Only used in suicide units
	hasTarget: boolean,
	resupplyTime: number,
	wasPlayer: boolean,
	wasHealed: boolean,
	elevation: number,
	wasFlying: boolean,
	drownTime: number,
	splashTimer: number,
	lastDrownFloor: any,
}

UnitComp.fields = {
	spawnedByCore = false,
	flag = 0,
	shadowAlpha = -1,
	healTime = 0,
	lastFogPos = 0,
	hasTarget = false,
	wasPlayer = false,
	wasHealed = false,
	elevation = 0,
	wasFlying = false,
	drownTime = 0,
	splashTimer = 0,
}

UnitComp.component = {
	name = "UnitComp",
	syncLocal = { elevation = true },
	base = true,
	depends = {
		HealthComp,
		PhysicsComp,
		HitboxComp,
		StatusComp,
		TeamComp,
		ItemsComp,
		RotComp,
		WeaponsComp,
		DrawComp,
		SyncComp,
		ShieldComp,
		MinerComp,
		BuilderComp,
	} :: { any },
	nulls = { "controller", "trail", "dockedType", "lastCommanded", "lastDrownFloor" },
	fresh = {
		{
			name = "abilities",
			make = function(): any
				return {}
			end,
		},
		{
			name = "type",
			make = function(): any
				return unitTypes().alpha
			end,
		},
		{
			name = "resupplyTime",
			make = function(): any
				return Mathf.random(10)
			end,
			primitive = true,
		},
	},
	replace = {
		isSyncHidden = true,
		inFogTo = true,
		clipSize = true,
		canShoot = true,
		collides = true,
		kill = true,
		toString = true,
	},
	empty = { unloaded = true },
}

-- For a global of Vars that the host hasn't made.
local function missing(what: string): never
	error(`UnitComp: {what} isn't set`, 3)
end

local vars = lazy(function(): any
	return (require :: any)("../../Vars")
end)

local worldClass = lazy(function(): any
	return (require :: any)("../../core/World")
end)

local function air(): any
	return blocks().air
end

-- These modules make units or act on them, so they are required on first use.
local units = lazy(function(): any
	return (require :: any)("../Units")
end)

local damage = lazy(function(): any
	return (require :: any)("../Damage")
end)

local function isLogicAI(controller: any): boolean
	return controller ~= nil and logicAI().instanceOf(controller)
end

local function isCommandAI(controller: any): boolean
	return controller ~= nil and commandAI().instanceOf(controller)
end

local function isAIController(controller: any): boolean
	return controller ~= nil and aiController().instanceOf(controller)
end

local function isUnitPayload(payload: any): boolean
	return unitPayload().instanceOf(payload)
end

local function isBuildPayload(payload: any): boolean
	return buildPayload().instanceOf(payload)
end

-- EntityProcess.is(controller, "PlayerComp"), in place: each unit is asked several times a tick
local function isPlayer(controller: any): boolean
	local components = if type(controller) == "table" then controller.components else nil
	return type(components) == "table" and components.PlayerComp == true
end

-- floorOn() of who stands on this tile
local function floorOf(tile: any): any
	local none = air()
	return if tile == nil or tile.blockField ~= none then none else tile.floorField
end

function UnitComp.checkTarget(entity: any, targetAir: boolean, targetGround: boolean): boolean
	return (entity:isGrounded() and targetGround) or (entity:isFlying() and targetAir)
end

-- 0.001f and 0.09f
local GROUNDED, FLYING = f32(0.001), f32(0.09)

function UnitComp.isGrounded(entity: any): boolean
	return entity.elevation < GROUNDED
end

function UnitComp.isFlying(entity: any): boolean
	return entity.elevation >= FLYING
end

function UnitComp.canDrown(entity: any): boolean
	return entity:isGrounded() and entity.type.canDrown
end

function UnitComp.drownFloor(entity: any): any
	return entity:floorOn()
end

function UnitComp.wobble(entity: any)
	local at = f32(Time.time + Num.imod(entity.id, 10) * 12)
	local delta, elevation = Time.delta, entity.elevation
	entity.x = f32(entity.x + f32(f32(Mathf.sin(at, 25, f32(0.05)) * delta) * elevation))
	entity.y = f32(entity.y + f32(f32(Mathf.cos(at, 25, f32(0.05)) * delta) * elevation))
end

function UnitComp.moveAt(entity: any, vector: any, acceleration: number?)
	local accel = if acceleration == nil then entity.type.accel else acceleration
	-- t.set(vector); tmp2.set(t).sub(vel).limit(accel * vector.len() * Time.delta); vel.add(tmp2), in numbers: every unit that goes somewhere
	-- asks this once a tick
	local vel, tx, ty = entity.vel, vector.x, vector.y
	local dx, dy = f32(tx - vel.x), f32(ty - vel.y)
	local limit = f32(f32(accel * f32(math.sqrt(f32(f32(tx * tx) + f32(ty * ty))))) * Time.delta)
	local limit2, len2 = f32(limit * limit), f32(f32(dx * dx) + f32(dy * dy))
	if len2 > limit2 then
		local scale = f32(math.sqrt(f32(limit2 / len2)))
		dx, dy = f32(dx * scale), f32(dy * scale)
	end
	vel.x, vel.y = f32(vel.x + dx), f32(vel.y + dy)
end

function UnitComp.floorSpeedMultiplier(entity: any): number
	local type = entity.type
	local on = if entity.elevation >= FLYING or type.hovering then air() else entity:floorOn()
	local by = on.speedMultiplier
	return if by == 1 then entity.speedMultiplier else f32(f32(by ^ type.floorMultiplier) * entity.speedMultiplier)
end

-- Called when this unit was unloaded from a factory or spawn point.
function UnitComp.unloaded(_entity: any) end

function UnitComp.updateBoosting(entity: any, boost: boolean, event: boolean?)
	local type = entity.type
	if not type.canBoost or entity.dead then
		return
	end

	local shouldBoost = boost or entity:onSolid() or (entity:isFlying() and not entity:canLand())
	entity.elevation = Mathf.approachDelta(
		entity.elevation,
		Mathf.num(shouldBoost),
		if shouldBoost then type.riseSpeed else type.descentSpeed
	)
	if event then
		Events.fire(EventType.Trigger.unitCommandBoost)
	end
end

-- Move based on preferred unit movement type.
function UnitComp.movePref(entity: any, movement: any)
	if entity.type.omniMovement then
		entity:moveAt(movement)
	else
		entity:rotateMove(movement)
	end
end

function UnitComp.approach(entity: any, vector: any)
	entity.vel:approachDelta(vector, f32(entity.type.accel * entity:speed()))
end

function UnitComp.rotateMove(entity: any, vec: any)
	entity:moveAt(Tmp.v2:trns(entity.rotation, vec:len()))

	if not vec:isZero() then
		entity.rotation = Angles.moveToward(
			entity.rotation,
			vec:angle(),
			f32(f32(entity.type.rotateSpeed * Time.delta) * entity.speedMultiplier)
		)
	end
end

-- aimLook(position) or aimLook(x, y).
function UnitComp.aimLook(entity: any, x: any, y: number?)
	entity:aim(x, y)
	entity:lookAt(x, y)
end

function UnitComp.isPathImpassable(entity: any, tileX: number, tileY: number): boolean
	local Vars = vars()
	local type = entity.type
	if type.flying or not Vars.world.tiles:inInt(tileX, tileY) then
		return false
	end
	return type.pathCost(entity.team.id, Vars.pathfinder:get(tileX, tileY)) == -1
end

-- @return approx. square size of the physical hitbox for physics
function UnitComp.physicSize(entity: any): number
	return f32(entity.hitSize * f32(0.7))
end

-- @return whether there is solid, un-occupied ground under this unit.
function UnitComp.canLand(entity: any): boolean
	if entity:onSolid() then
		return false
	end
	local psize = entity:physicSize()
	local half = f32(psize / 2)
	return not units().any(f32(entity.x - half), f32(entity.y - half), psize, psize, function(f: any): boolean
		return f ~= entity and f:isGrounded()
	end)
end

function UnitComp.inRange(entity: any, other: any): boolean
	return entity:within(other, entity.type.range)
end

function UnitComp.hasWeapons(entity: any): boolean
	return entity.type:hasWeapons()
end

-- @return speed with boost & floor multipliers factored in.
function UnitComp.speed(entity: any): number
	local type = entity.type
	local strafePenalty = if entity.elevation < GROUNDED or not entity:isPlayer()
		then 1
		else Mathf.lerp(1, type.strafePenalty, f32(Angles.angleDist(entity.vel:angle(), entity.rotation) / 180))
	local boost = if type.canBoost then Mathf.lerp(1, type.boostMultiplier, entity.elevation) else 1
	return f32(f32(f32(type.speed * strafePenalty) * boost) * entity:floorSpeedMultiplier())
end

-- @return where the unit wants to look at.
function UnitComp.prefRotation(entity: any): number
	if entity:activelyBuilding() and entity.type.rotateToBuilding then
		return entity:angleTo(entity:buildPlan())
	elseif entity.mineTile ~= nil then
		return entity:angleTo(entity.mineTile)
	elseif entity:moving() and entity.type.omniMovement then
		return entity.vel:angle()
	end
	return entity.rotation
end

function UnitComp.ammof(_entity: any): number
	return 1
end

function UnitComp.displayable(entity: any): boolean
	return entity.type.hoverable
end

function UnitComp.isSyncHidden(entity: any, team: any): boolean
	--shooting reveals position so bullets can be seen
	return not entity.isShooting and entity:inFogTo(team)
end

function UnitComp.handleSyncHidden(entity: any)
	entity:remove()
	local netClient = vars().netClient
	if netClient == nil then
		missing("Vars.netClient")
	end
	netClient:clearRemovedEntity(entity.id)
end

function UnitComp.inFogTo(entity: any, viewer: any): boolean
	local Vars = vars()
	if entity.team == viewer or not Vars.state.rules.fog then
		return false
	end
	local fogControl = Vars.fogControl
	if fogControl == nil then
		return missing("Vars.fogControl")
	end

	local x, y = entity.x, entity.y
	if entity.hitSize <= 16 then
		return not fogControl:isVisible(viewer, x, y)
	else
		--for large hitsizes, check around the unit instead
		local trns = f32(entity.hitSize / 2)
		for _, p in Geometry.d8Field do
			if fogControl:isVisible(viewer, f32(x + f32(p.x * trns)), f32(y + f32(p.y * trns))) then
				return false
			end
		end
	end

	return true
end

function UnitComp.range(entity: any): number
	return entity.type.maxRange
end

-- The type's region is nil without textures, as on Java's server; its width counts as 0.
function UnitComp.clipSize(entity: any): number
	local type = entity.type
	if entity:isBuilding() then
		if vars().state.rules.infiniteResources then
			return MAX_VALUE
		end
		local width = if type.region ~= nil then type.region.width else 0
		return f32(f32(Num.max(type.clipSize, width) + type.buildRange) + tilesize * 4)
	end
	if entity:mining() then
		return f32(type.clipSize + type.mineRange)
	end
	return type.clipSize
end

-- Java's switch in sense(LAccess): what each sensor reads.
local sensors: { [any]: (any) -> number } = {}

local function flag(value: boolean): number
	return if value then 1 else 0
end

local function conv(coord: number): number
	return worldClass().conv(coord)
end

-- What of a player's view a sensor reads: 0 for a unit no player controls.
local function view(name: string, ofCamera: () -> number): (any) -> number
	return function(entity: any): number
		local player = entity.controller
		if not isPlayer(player) then
			return 0
		end
		return conv(if player.con == nil then ofCamera() else player.con[name])
	end
end

sensors[LAccess.totalItems] = function(entity)
	return entity.stack.amount
end
sensors[LAccess.itemCapacity] = function(entity)
	return entity.type.itemCapacity
end
sensors[LAccess.rotation] = function(entity)
	return entity.rotation
end
sensors[LAccess.health] = function(entity)
	return entity.health
end
sensors[LAccess.shield] = function(entity)
	return entity.shield
end
sensors[LAccess.maxHealth] = function(entity)
	return entity.maxHealth
end
sensors[LAccess.flying] = function(entity)
	return flag(entity:isFlying())
end
sensors[LAccess.x] = function(entity)
	return conv(entity.x)
end
sensors[LAccess.y] = function(entity)
	return conv(entity.y)
end
sensors[LAccess.velocityX] = function(entity)
	return f32(f32(entity.vel.x * 60) / tilesize)
end
sensors[LAccess.velocityY] = function(entity)
	return f32(f32(entity.vel.y * 60) / tilesize)
end
sensors[LAccess.dead] = function(entity)
	return flag(entity.dead or not entity:isAdded())
end
sensors[LAccess.team] = function(entity)
	return entity.team.id
end
sensors[LAccess.shooting] = function(entity)
	return flag(entity.isShooting)
end
sensors[LAccess.boosting] = function(entity)
	return flag(entity.type.canBoost and entity:isFlying())
end
sensors[LAccess.range] = function(entity)
	return f32(entity:range() / tilesize)
end
sensors[LAccess.shootX] = function(entity)
	return conv(entity.aimX)
end
sensors[LAccess.shootY] = function(entity)
	return conv(entity.aimY)
end
sensors[LAccess.cameraX] = view("viewX", function(): number
	return Core.camera.position.x
end)
sensors[LAccess.cameraY] = view("viewY", function(): number
	return Core.camera.position.y
end)
sensors[LAccess.cameraWidth] = view("viewWidth", function(): number
	return Core.camera.width
end)
sensors[LAccess.cameraHeight] = view("viewHeight", function(): number
	return Core.camera.height
end)
sensors[LAccess.mining] = function(entity)
	return flag(entity:mining())
end
sensors[LAccess.mineX] = function(entity)
	return if entity:mining() then entity.mineTile.x else -1
end
sensors[LAccess.mineY] = function(entity)
	return if entity:mining() then entity.mineTile.y else -1
end
sensors[LAccess.buildX] = function(entity)
	return if entity:isBuilding() then entity:buildPlan().x else -1
end
sensors[LAccess.buildY] = function(entity)
	return if entity:isBuilding() then entity:buildPlan().y else -1
end
sensors[LAccess.armor] = function(entity)
	return if entity.armorOverride >= 0 then entity.armorOverride else entity.armor
end
sensors[LAccess.flag] = function(entity)
	return entity.flag
end
sensors[LAccess.speed] = function(entity)
	return f32(f32(f32(entity.type.speed * 60) / tilesize) * entity.speedMultiplier)
end
sensors[LAccess.controlled] = function(entity)
	local controller = entity.controller
	if not entity:isValid() then
		return 0
	elseif isLogicAI(controller) then
		return ctrlProcessor
	elseif isPlayer(controller) then
		return ctrlPlayer
	elseif isCommandAI(controller) and controller:hasCommand() then
		return ctrlCommand
	end
	return 0
end
sensors[LAccess.payloadCount] = function(entity)
	return if entity.components.PayloadComp then entity.payloads.size else 0
end
sensors[LAccess.totalPayload] = function(entity)
	return if entity.components.PayloadComp then f32(entity:payloadUsed() / (tilesize * tilesize)) else 0
end
sensors[LAccess.payloadCapacity] = function(entity)
	return f32(entity.type.payloadCapacity / (tilesize * tilesize))
end
sensors[LAccess.size] = function(entity)
	return f32(entity.hitSize / tilesize)
end
sensors[LAccess.color] = function(entity)
	local color = entity.team.color
	return Color.toDoubleBits(color.r, color.g, color.b, 1)
end
sensors[LAccess.selectedRotation] = function(entity)
	return if isPlayer(entity.controller) then entity.controller.selectedRotation else 0
end
sensors[LAccess.pingX] = function(entity)
	local player = entity.controller
	return if isPlayer(player) and player:isPinging() then conv(player.pingX) else NAN
end
sensors[LAccess.pingY] = function(entity)
	local player = entity.controller
	return if isPlayer(player) and player:isPinging() then conv(player.pingY) else NAN
end

function UnitComp.sense(entity: any, sensor: any): number
	local read = sensors[sensor]
	return if read ~= nil then read(entity) else NAN
end

function UnitComp.senseObject(entity: any, sensor: any): any
	local controller = entity.controller
	if sensor == LAccess.type then
		return entity.type
	elseif sensor == LAccess.name then
		return if isPlayer(controller) then controller.name else nil
	elseif sensor == LAccess.firstItem then
		return if entity.stack.amount == 0 then nil else entity:item()
	elseif sensor == LAccess.controller then
		if not entity:isValid() then
			return nil
		end
		return if isLogicAI(controller) then controller.controller else entity
	elseif sensor == LAccess.payloadType then
		if not entity.components.PayloadComp or entity.payloads:isEmpty() then
			return nil
		end
		local payload = entity.payloads:peek()
		if isUnitPayload(payload) then
			return payload.unit.type
		end
		return if isBuildPayload(payload) then payload:block() else nil
	elseif sensor == LAccess.building then
		return if entity:isBuilding() and not entity:buildPlan().breaking then entity:buildPlan():tile().build else nil
	elseif sensor == LAccess.breaking then
		return if entity:isBuilding() and entity:buildPlan().breaking then entity:buildPlan():tile().build else nil
	elseif sensor == LAccess.selectedBlock then
		return if isPlayer(controller) then controller.selectedBlock else nil
	elseif sensor == LAccess.pingText then
		return if isPlayer(controller) and controller:isPinging() then controller.pingText else nil
	end
	return Senseable.noSensed
end

-- How many of a carrier's payloads `is` holds for.
local function countPayloads(entity: any, is: (any) -> boolean): number
	if not entity.components.PayloadComp then
		return 0
	end
	local count = 0
	for _, payload in entity.payloads do
		if is(payload) then
			count += 1
		end
	end
	return count
end

function UnitComp.senseContent(entity: any, content: any): number
	if content == entity.stack.item then
		return entity.stack.amount
	end
	if unitType().instanceOf(content) then
		return countPayloads(entity, function(p: any): boolean
			return isUnitPayload(p) and p.unit.type == content
		end)
	end
	if blockClass().instanceOf(content) then
		return countPayloads(entity, function(p: any): boolean
			return isBuildPayload(p) and p.build.block == content
		end)
	end
	if StatusEffect.instanceOf(content) then
		return if entity:hasEffect(content) then f32(entity:getDuration(content) / 60) else 0
	end
	return NAN
end

-- Gives a unit, and the player who controls it, a team. Only the server does.
local function changeTeam(entity: any, team: any)
	if isPlayer(entity.controller) then
		entity.controller:setTeam(team)
	end
	Marks.lost(entity)
	entity.team = team
end

function UnitComp.setProp(entity: any, prop: any, value: number)
	if prop == LAccess.health then
		entity.health = f32(Num.max(Num.min(value, entity.maxHealth), 0))
		if entity.health <= 0 and not entity.dead then
			entity:kill()
		end
	elseif prop == LAccess.shield then
		entity.shield = Num.max(f32(value), 0)
	elseif prop == LAccess.x then
		Marks.lost(entity)
		entity.x = worldClass().unconv(f32(value))
		Squares.moved(entity)
		if not entity:isLocal() then
			entity:snapInterpolation()
		end
	elseif prop == LAccess.y then
		Marks.lost(entity)
		entity.y = worldClass().unconv(f32(value))
		Squares.moved(entity)
		if not entity:isLocal() then
			entity:snapInterpolation()
		end
	elseif prop == LAccess.velocityX then
		entity.vel.x = f32(value * tilesize / 60)
	elseif prop == LAccess.velocityY then
		entity.vel.y = f32(value * tilesize / 60)
	elseif prop == LAccess.rotation then
		entity.rotation = f32(value)
	elseif prop == LAccess.team then
		if not vars().net:client() then
			changeTeam(entity, Team.get(Num.toInt(value)))
		end
	elseif prop == LAccess.flag then
		entity.flag = value
	elseif prop == LAccess.speed then
		entity:statusSpeed(Mathf.clamp(f32(value), 0, 1000))
	elseif prop == LAccess.armor then
		entity:statusArmor(Num.max(f32(value), 0))
	end
end

function UnitComp.setPropObject(entity: any, prop: any, value: any)
	if prop == LAccess.team then
		if type(value) == "table" and getmetatable(value) == Team and not vars().net:client() then
			changeTeam(entity, value)
		end
	elseif prop == LAccess.payloadType then
		--only serverside
		if entity.components.PayloadComp and not vars().net:client() then
			if value == nil then
				if entity.payloads.size > 0 then
					entity.payloads:pop()
				end
			elseif blockClass().instanceOf(value) then
				if value:synthetic() then
					local BuildPayload = buildPayload()
					local build = value:newBuilding():create(value, entity.team)
					if entity:canPickup(build) then
						entity:addPayload(BuildPayload.new(build))
					end
				end
			elseif unitType().instanceOf(value) then
				local UnitPayload = unitPayload()
				local unit = value:create(entity.team)
				if entity:canPickup(unit) then
					entity:addPayload(UnitPayload.new(unit))
				end
			end
		end
	end
end

function UnitComp.setPropContent(entity: any, content: any, value: number)
	if Item.instanceOf(content) then
		entity.stack.item = content
		entity.stack.amount = Mathf.clampInt(Num.toInt(value), 0, entity.type.itemCapacity)
	end
	if StatusEffect.instanceOf(content) then
		entity:setDuration(content, f32(f32(value) * 60))
	end
end

function UnitComp.canShoot(entity: any): boolean
	--cannot shoot while boosting
	return not entity.disarmed and not (entity.type.canBoost and entity:isFlying())
end

function UnitComp.isEnemy(entity: any): boolean
	return entity.type.isEnemy
end

function UnitComp.collides(entity: any, _other: any): boolean
	return entity:hittable()
end

function UnitComp.collision(entity: any, other: any, _x: number, _y: number)
	if EntityProcess.is(other, "BulletComp") then
		entity.controller:hit(other)
	end
end

function UnitComp.itemCapacity(entity: any): number
	return entity.type.itemCapacity
end

function UnitComp.bounds(entity: any): number
	return f32(entity.hitSize * 2)
end

function UnitComp.setController(entity: any, next: any)
	-- a turret's unit: the turret aims at what a player does
	local on = entity.tile
	if type(on) == "table" and on.idleFor ~= nil then
		Idle.wake(on)
	end
	entity.controller = next
	if next.unit ~= entity then
		next:setUnit(entity)
	end
end

function UnitComp.resetController(entity: any)
	entity:setController(entity.type:createController(entity))
end

function UnitComp.setUnitType(entity: any, def: any, controller: any)
	if entity.type ~= def then
		entity:setType(def)
	end
	entity:setController(controller)
end

-- @return the collision layer to use for unit physics. Returning anything outside of PhysicsProcess contents will crash
-- the game.
function UnitComp.collisionLayer(entity: any): number
	local type = entity.type
	if type.allowLegStep and type.legPhysicsLayer then
		return PhysicsProcess.layerLegs
	end
	return if entity:isGrounded() then PhysicsProcess.layerGround else PhysicsProcess.layerFlying
end

-- lookAt(angle), lookAt(position) or lookAt(x, y).
function UnitComp.lookAt(entity: any, x: any, y: number?)
	local angle: number
	if y ~= nil then
		angle = Angles.angle(entity.x, entity.y, x, y)
	elseif type(x) == "number" then
		angle = x
	elseif x.hasPlace or getmetatable(x) == Vec2 then
		angle = Angles.angle(entity.x, entity.y, x.x, x.y)
	else
		angle = entity:angleTo(x)
	end
	entity.rotation = Angles.moveToward(
		entity.rotation,
		angle,
		f32(f32(entity.type.rotateSpeed * Time.delta) * entity.speedMultiplier)
	)
end

function UnitComp.isAI(entity: any): boolean
	return isAIController(entity.controller)
end

-- @return whether the unit *can* be commanded, even if its controller is not currently CommandAI.
function UnitComp.allowCommand(entity: any): boolean
	return isCommandAI(entity.controller)
end

-- @return whether the unit has a CommandAI controller
function UnitComp.isCommandable(entity: any): boolean
	return isCommandAI(entity.controller)
end

function UnitComp.canTarget(entity: any, other: any): boolean
	if other == nil then
		return false
	end
	local type = entity.type
	if EntityProcess.is(other, "UnitComp") then
		return other:checkTarget(type.targetAir, type.targetGround)
	end
	return Building.instanceOf(other) and type.targetGround
end

function UnitComp.command(entity: any): any
	if isCommandAI(entity.controller) then
		return entity.controller
	end
	error("IllegalArgumentException: Unit cannot be commanded - check isCommandable() first.", 2)
end

function UnitComp.isMissile(entity: any): boolean
	return entity.components.TimedKillComp == true
end

function UnitComp.count(entity: any): number
	return entity.team:data():countType(entity.type)
end

function UnitComp.cap(entity: any): number
	return units().getCap(entity.team)
end

function UnitComp.setType(entity: any, type: any)
	entity.type = type
	entity.maxHealth = type.health
	entity.drag = type.drag
	entity.armor = type.armor
	entity.hitSize = type.hitSize
	Squares.moved(entity)

	if #entity.mounts ~= type.weapons.size then
		entity:setupWeapons(type)
	end
	local old = entity.abilities
	if #old ~= type.abilities.size or (#old > 0 and EmptyDataAbility.instanceOf(old[1])) then
		local abilities = table.create(type.abilities.size)
		for i = 1, type.abilities.size do
			abilities[i] = type.abilities:get(i - 1):copy()
			if i <= #old then
				abilities[i].data = old[i].data
			end
		end
		entity.abilities = abilities
	end
	if entity.controller == nil then
		entity:setController(type:createController(entity))
	end
end

function UnitComp.playerControllable(entity: any): boolean
	if not entity.type.playerControllable then
		return false
	end
	local ai = entity.controller
	return not (isLogicAI(ai) and ai.controller ~= nil and ai.controller.block.privileged)
end

function UnitComp.targetable(entity: any, targeter: any): boolean
	return entity.type:isTargetable(entity, targeter)
end

function UnitComp.killable(entity: any): boolean
	return entity.type:isKillable(entity)
end

function UnitComp.hittable(entity: any): boolean
	return entity.type:isHittable(entity)
end

function UnitComp.afterSync(entity: any)
	--set up type info after reading
	entity:setType(entity.type)
	entity.controller:setUnit(entity)
end

function UnitComp.afterRead(entity: any)
	entity:setType(entity.type)
	entity.controller:setUnit(entity)
	--reset controller state
	if not (isAIController(entity.controller) and entity.controller:keepState()) then
		entity:setController(entity.type:createController(entity))
	end
end

function UnitComp.afterReadAll(entity: any)
	entity.controller:afterRead(entity)
end

function UnitComp.add(entity: any)
	local Vars = vars()
	local type = entity.type
	entity.team:data():updateCount(type, 1)

	--check if over unit cap
	if
		type.useUnitCap
		and entity:count() > entity:cap()
		and not entity.spawnedByCore
		and not entity.dead
		and not Vars.state.rules.editor
	then
		Call.unitCapDeath(entity)
		entity.team:data():updateCount(type, -1)
	end

	Vars.unitPhysics:add(entity)
end

function UnitComp.remove(entity: any)
	Marks.lost(entity)
	local type, trail = entity.type, entity.trail
	entity.team:data():updateCount(type, -1)
	entity.controller:removed(entity)

	--make sure trail doesn't just go poof
	if trail ~= nil and trail:size() > 0 then
		local color = if type.trailColor == nil then entity.team.color else type.trailColor
		Fx.trailFade:at(entity.x, entity.y, trail:width(), color, trail:copy())
	end
end

function UnitComp.landed(entity: any)
	local type = entity.type
	if type.mechLandShake > 0 then
		Effect.shake(type.mechLandShake, type.mechLandShake, entity)
	end

	type:landed(entity)
end

function UnitComp.heal(entity: any, amount: number?)
	if amount ~= nil and entity.health < entity.maxHealth and amount > 0 then
		entity.wasHealed = true
	end
end

function UnitComp.updateDrowning(entity: any)
	if entity.drownTime == 0 and not entity:canDrown() then
		-- it stays 0
		return
	end
	local floor = entity:drownFloor()

	if floor ~= nil and floor.isLiquid and floor.drownTime > 0 and entity:canDrown() then
		local hitSize = entity.hitSize
		entity.lastDrownFloor = floor
		local span = f32(f32(f32(hitSize / 8) * entity.type.drownTimeMultiplier) * floor.drownTime)
		entity.drownTime = f32(entity.drownTime + f32(Time.delta / span))
		if Mathf.chanceDelta(f32(0.05)) then
			floor.drownUpdateEffect:at(entity.x, entity.y, hitSize, floor.mapColor)
		end

		if entity.drownTime >= f32(0.999) and not vars().net:client() then
			entity:kill()
			Events.fire(EventType.UnitDrownEvent.new(entity))
		end
	elseif entity.drownTime == 0 then
		return
	else
		entity.drownTime = f32(entity.drownTime - f32(Time.delta / 50))
	end

	entity.drownTime = Mathf.clamp(entity.drownTime)
end

-- update()'s bounds: a unit past the edge is pushed back, a grounded one is held in, and one far outside dies.
local function updateBounds(entity: any, Vars: any)
	local world, rules = Vars.world, Vars.state.rules
	local bot, left, top, right = 0, 0, world:unitHeight(), world:unitWidth()

	--TODO hidden map rules only apply to player teams? should they?
	if rules.limitMapArea and not entity.team:isAI() then
		bot = rules.limitY * tilesize
		left = rules.limitX * tilesize
		top = rules.limitHeight * tilesize + bot
		right = rules.limitWidth * tilesize + left
	end

	local x, y = entity.x, entity.y
	local moves = not Vars.net:client() or entity:isLocal()
	if x > left and y > bot and x < right - tilesize and y < top - tilesize then
		-- Inside, as nearly always: all of the below comes to adding 0 to its velocity, which makes a 0 of a -0.
		if moves then
			local vel = entity.vel
			vel.x += 0
			vel.y += 0
		end
		return
	end

	if moves then
		local dx, dy = 0, 0

		--repel unit out of bounds
		if x < left then
			dx = f32(dx + f32(-f32(x - left) / warpDst))
		end
		if y < bot then
			dy = f32(dy + f32(-f32(y - bot) / warpDst))
		end
		if x > right - tilesize then
			dx = f32(dx - f32(f32(x - (right - tilesize)) / warpDst))
		end
		if y > top - tilesize then
			dy = f32(dy - f32(f32(y - (top - tilesize)) / warpDst))
		end

		--cap velocity to prevent infinity when using timecontrol or similar mods
		local maxMagnitude = f32(10 / Num.max(Time.delta, 1))

		entity:velAddNet(
			Mathf.clamp(f32(dx * Time.delta), -maxMagnitude, maxMagnitude),
			Mathf.clamp(f32(dy * Time.delta), -maxMagnitude, maxMagnitude)
		)
		local margin = tilesize
		entity.x = Mathf.clamp(entity.x, left - margin, right - tilesize + margin)
		entity.y = Mathf.clamp(entity.y, bot - margin, top - tilesize + margin)
	end

	--clamp position if not flying
	if entity:isGrounded() then
		entity.x = Mathf.clamp(entity.x, left, right - tilesize)
		entity.y = Mathf.clamp(entity.y, bot, top - tilesize)
	end
	Squares.moved(entity)

	--kill when out of bounds
	local finalWorldBounds = Vars.finalWorldBounds
	if
		entity.x < -finalWorldBounds + left
		or entity.y < -finalWorldBounds + bot
		or entity.x >= right + finalWorldBounds
		or entity.y >= top + finalWorldBounds
	then
		entity:kill()
	end
end

-- Two parts of update() that Ranks runs, too.
local parts = {}
UnitComp.updateParts = parts

-- update()'s knockback: what flies or walks into the place where the enemy comes from is pushed out.
function parts.shoved(entity: any)
	if not entity:hittable() then
		return
	end
	local Vars = vars()
	if Vars.spawner == nil then
		missing("Vars.spawner")
	end
	local relativeSize = f32(f32(Vars.state.rules.dropZoneRadius + f32(entity.hitSize / 2)) + 1)
	for _, ground in Vars.spawner:getSpawns() do
		local sx, sy = ground:worldx(), ground:worldy()
		if entity:within(sx, sy, relativeSize) then
			local away = Tmp.v1:set(entity):sub(sx, sy)
			away:setLength(f32(f32(1.1) - f32(entity:dst(ground) / relativeSize)))
			entity:velAddNet(away:scl(f32(f32(0.45) * Time.delta)))
		end
	end
end

-- update()'s wreck: it smokes and falls until it hits the ground.
function parts.falls(entity: any)
	local type = entity.type
	--less drag when dead
	entity.drag = f32(0.01)

	--standard fall smoke
	if Mathf.chanceDelta(0.1) then
		Tmp.v1:rnd(Mathf.range(entity.hitSize))
		type.fallEffect:at(f32(entity.x + Tmp.v1.x), f32(entity.y + Tmp.v1.y))
	end

	--thruster fall trail
	if Mathf.chanceDelta(0.2) then
		local half = f32(type.engineOffset / 2)
		local offset = f32(half + f32(half * entity.elevation))
		local range = Mathf.range(type.engineSize)
		local back = f32(entity.rotation + 180)
		local x = f32(f32(entity.x + Angles.trnsx(back, offset)) + Mathf.range(range))
		local y = f32(f32(entity.y + Angles.trnsy(back, offset)) + Mathf.range(range))
		type.fallEngineEffect:at(x, y, Mathf.random())
	end

	--move down
	entity.elevation = f32(entity.elevation - f32(type.fallSpeed * Time.delta))

	if entity:isGrounded() or entity.health <= f32(-entity.maxHealth * type.wreckHealthMultiplier) then
		Call.unitDestroy(entity.id)
	end
end

function UnitComp.update(entity: any)
	local Vars = vars()
	local net, state = Vars.net, Vars.state
	local rules = state.rules

	entity.type:update(entity)

	-- Sometimes becomes NaN at extreme delta
	if entity.x ~= entity.x or entity.y ~= entity.y then
		entity:remove()
		return
	end

	local type = entity.type

	--update bounds

	if type.bounded then
		updateBounds(entity, Vars)
	end

	if entity.health ~= entity.health then
		entity.health = 0
		entity:kill()
	end

	--update drown/flying state

	-- floorOn(), isFlying() and isGrounded(), asked once: until its controller has its turn, hardly anything moves it
	local tile = entity:tileOn()
	local floor = floorOf(tile)
	local elevation = entity.elevation
	local flying, grounded = elevation >= FLYING, elevation < GROUNDED

	if flying ~= entity.wasFlying then
		if entity.wasFlying then
			if tile ~= nil then
				Fx.unitLand:at(entity.x, entity.y, if floor.isLiquid then 1 else 0.5, tile:getFloorColor())
			end
		end

		entity.wasFlying = flying
	end

	if grounded and not type.hovering and type.emitWalkEffect then
		local size = f32(entity.hitSize / 8)
		entity.splashTimer = f32(entity.splashTimer + Mathf.dst(entity.deltaX, entity.deltaY))
		if entity.splashTimer >= f32(7 + size) then
			local color = if tile ~= nil then tile:getFloorColor() else floor.mapColor
			floor.walkEffect:at(entity.x, entity.y, size, color)
			entity.splashTimer = 0

			if type.emitWalkSound then
				local pitch = Mathf.random(floor.walkSoundPitchMin, floor.walkSoundPitchMax)
				floor.walkSound:at(entity.x, entity.y, pitch, floor.walkSoundVolume)
			end
		end
	end

	entity:updateDrowning()

	if entity.wasHealed and entity.healTime <= -1 then
		entity.healTime = 1
	end
	entity.healTime = f32(entity.healTime - f32(Time.delta / 20))
	entity.wasHealed = false

	--die on captured sectors immediately
	if rules.sector ~= nil and entity.team:isOnlyAI() and state:getSector():isCaptured() then
		entity:kill()
	end

	if not Vars.headless and Vars.control ~= nil then
		local sound = Vars.control.sound
		sound:loop(type.loopSound, entity, type.loopSoundVolume)
		if type.moveSound ~= Sounds.none then
			local progress = Mathf.clamp(f32(entity.vel:len() / type.speed))
			local pitch = Mathf.lerp(type.moveSoundPitchMin, type.moveSoundPitchMax, progress)
			sound:loop(type.moveSound, entity, f32(type.moveSoundVolume * progress), pitch)
		end
	end

	--check if environment is unsupported
	if not type:supportsEnv(rules.env) and not entity.dead then
		Call.unitEnvDeath(entity)
		entity.team:data():updateCount(type, -1)
	end

	for _, a in entity.abilities do
		a:update(entity)
	end

	local trail = entity.trail
	if trail ~= nil then
		trail.length = type.trailLength

		local scale = if type.useEngineElevation then entity.elevation else 1
		local half = f32(type.engineOffset / 2)
		local offset = f32(half + f32(half * scale))

		local back = f32(entity.rotation + 180)
		trail:update(f32(entity.x + Angles.trnsx(back, offset)), f32(entity.y + Angles.trnsy(back, offset)))
	end

	local floorDrag = 1
	if #entity.abilities > 0 then
		-- which may have moved it, or changed what it stands on
		grounded = entity:isGrounded()
		floorDrag = if grounded then entity:floorOn().dragMultiplier else 1
	elseif grounded then
		floorDrag = floor.dragMultiplier
	end
	entity.drag = f32(f32(f32(type.drag * floorDrag) * entity.dragMultiplier) * rules.dragMultiplier)

	--apply knockback based on spawns
	if entity.team ~= rules.waveTeam and state:hasSpawns() and (not net:client() or entity:isLocal()) then
		parts.shoved(entity)
	end

	--simulate falling down
	if entity.dead or entity.health <= 0 then
		parts.falls(entity)
	end

	if tile ~= nil and tile.build ~= nil then
		tile.build:unitOnAny(entity)
	end

	if tile ~= nil and entity:isGrounded() and not type.hovering then
		--unit block update
		if tile.build ~= nil then
			tile.build:unitOn(entity)
		end

		--apply damage
		if floor.damageTaken > 0 then
			entity:damageContinuous(floor.damageTaken)
		end
	end

	--kill entities on tiles that are solid to them. A client's only boost
	local solid = if tile ~= nil and (type.canBoost or not net:client()) then entity:solidity() else nil
	if solid ~= nil and solid(entity:tileX(), entity:tileY()) then
		--boost if possible
		if type.canBoost then
			entity.elevation = 1
		elseif not net:client() and not (not Vars.headless and entity:isRemote()) then
			entity:kill()
		end
	end

	--AI only updates on the server
	if not net:client() and not entity.dead and entity:shouldUpdateController() then
		entity.controller:updateUnit()
	end

	--clear controller when it becomes invalid
	if not entity.controller:isValidController() then
		entity:resetController()
	end

	--remove units spawned by the core
	if entity.spawnedByCore and not entity:isPlayer() and not entity.dead then
		Call.unitDespawn(entity)
	end
end

function UnitComp.shouldUpdateController(_entity: any): boolean
	return true
end

-- @return a preview UI icon for this unit.
function UnitComp.icon(entity: any): any
	return entity.type.uiIcon
end

-- Actually destroys the unit, removing it and creating explosions.
function UnitComp.destroy(entity: any)
	if not entity:isAdded() or not entity:killable() then
		return
	end

	local Vars = vars()
	local rules = Vars.state.rules
	local type, team, item = entity.type, entity.team, entity:item()
	local x, y, hitSize, amount = entity.x, entity.y, entity.hitSize, entity.stack.amount

	local explosiveness = f32(2 + f32(f32(item.explosiveness * amount) * f32(1.53)))
	local flammability = f32(f32(item.flammability * amount) / f32(1.9))
	local power = f32(f32(item.charge * Mathf.pow(amount, f32(1.11))) * 160)

	if not entity.spawnedByCore then
		damage().dynamicExplosion(
			x,
			y,
			flammability,
			explosiveness,
			power,
			f32(f32(entity:bounds() + f32(type.legLength / f32(1.7))) / 2),
			rules.damageExplosions and Rules.unitCrashDamage(rules, team) > 0,
			item.flammability > 1,
			team,
			type.deathExplosionEffect,
			0
		)
	else
		type.deathExplosionEffect:at(x, y, f32(f32(entity:bounds() / 2) / 8))
	end

	local shake = if type.deathShake < 0 then f32(3 + f32(hitSize / 3)) else type.deathShake

	if type.createScorch then
		Effect.scorch(x, y, Num.toInt(f32(hitSize / 5)))
	end
	Effect.shake(shake, shake, entity)
	type.deathSound:at(entity, 1, type.deathSoundVolume)

	Events.fire(EventType.UnitDestroyEvent.new(entity))

	if explosiveness > 7 and (entity:isLocal() or entity.wasPlayer) then
		Events.fire(EventType.Trigger.suicideBomb)
	end

	for _, mount in entity.mounts do
		local weapon = mount.weapon
		if weapon.shootOnDeath and not (weapon.bullet.killShooter and mount.totalShots > 0) then
			if weapon.shootOnDeathEffect ~= nil and not entity.hasTarget then
				mount.allowShootEffects = false
				weapon.shootOnDeathEffect:at(entity.x, entity.y, entity.rotation)
			end
			mount.reload = 0
			mount.shoot = true
			weapon:update(entity, mount)
		end
	end

	--if this unit crash landed (was flying), damage stuff in a radius
	local crash = Rules.unitCrashDamage(rules, team)
	if type.flying and not entity.spawnedByCore and type.createWreck and crash > 0 then
		if Vars.indexer == nil then
			missing("Vars.indexer")
		end
		local shields = Vars.indexer:getEnemy(team, BlockFlag.shield)
		local crashDamage = f32(f32(f32(Mathf.pow(hitSize, 0.75) * type.crashDamageMultiplier) * 2.5) * crash)
		if
			shields:isEmpty()
			or not shields:containsBoolf(function(b: any): boolean
				return b[ExplosionShield] == true and b:absorbExplosion(entity.x, entity.y, crashDamage)
			end)
		then
			local radius = f32(Mathf.pow(hitSize, f32(0.94)) * 1.25)
			damage().damage(team, entity.x, entity.y, radius, crashDamage, true, false, true)
		end
	end

	if not Vars.headless and type.createScorch then
		for _, wreck in type.wreckRegions do
			if wreck:found() then
				local range = f32(type.hitSize / 4)
				Tmp.v1:rnd(range)
				Effect.decal(wreck, f32(entity.x + Tmp.v1.x), f32(entity.y + Tmp.v1.y), f32(entity.rotation - 90))
			end
		end
	end

	for _, a in entity.abilities do
		a:death(entity)
	end

	type:killed(entity)

	entity:remove()
end

-- @return name of direct or indirect player controller.
function UnitComp.getControllerName(entity: any): string?
	local controller = entity.controller
	if entity:isPlayer() then
		return entity:getPlayer():coloredName()
	end
	if isLogicAI(controller) and controller.controller ~= nil then
		return controller.controller.lastAccessed
	end
	return nil
end

function UnitComp.display(entity: any, table: any)
	entity.type:display(entity, table)
end

function UnitComp.draw(entity: any)
	entity.type:draw(entity)
end

function UnitComp.isPlayer(entity: any): boolean
	return isPlayer(entity.controller)
end

function UnitComp.getPlayer(entity: any): any?
	return if entity:isPlayer() then entity.controller else nil
end

function UnitComp.killed(entity: any)
	Marks.lost(entity)
	entity.wasPlayer = entity:isLocal()
	entity.health = Num.min(entity.health, 0)
	entity.dead = true

	--don't waste time when the unit is already on the ground, just destroy it
	if not entity.type.flying or not entity.type.createWreck then
		entity:destroy()
	else
		entity.type.wreckSound:at(entity, 1, entity.type.wreckSoundVolume)
	end
end

function UnitComp.kill(entity: any)
	if entity.dead or vars().net:client() or not entity:killable() then
		return
	end

	--deaths are synced; this calls killed()
	Call.unitDeath(entity.id)
end

function UnitComp.toString(entity: any): string
	local x, y = Num.floatToString(entity.x), Num.floatToString(entity.y)
	return `Unit#{entity.id}:{Obj.toString(entity.type)} ({x}, {y})`
end

return UnitComp
