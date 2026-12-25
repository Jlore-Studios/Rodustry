--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/units/AIController.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are optional arguments; target's and fallback's fields take Field.

-- What controls a unit that no player does: it picks targets, aims the weapons and moves the unit. The AI types extend
-- it (src/core/ai/types).
--
-- The translation:
--   - Java's fields target and fallback share their names with methods, so they are targetField and fallbackField.
--     unit(Unit) is setUnit, and unit() is the field (UnitController's header).
--   - pathfind(pathTarget, stopAtTargetTile = true, avoidance = false), circle(target, circleLength, speed =
--     prefSpeed()) and moveTo(target, circleLength, smooth = 100, keepDistance = unit.isFlying(), offset = nil, arrive =
--     false) are upstream's overloads.
--   - vec, the one vector Java's controllers share, is AIController.vec: a method that takes a Vec2 may have been given
--     it.
--   - Java's floats round at each step here too, so a controller moves its unit as Java's does, to the bit
--     (data/upstream/vectors/ai-*.json).
--   - instanceOf(x) says whether x is an AIController. A subclass defines its own with isA.
local Angles = require("../../arc/math/Angles")
local BlockStatus = require("../../world/meta/BlockStatus")
local Building = require("../Building")
local EntityProcess = require("../EntityProcess")
local Geometry = require("../../arc/math/geom/Geometry")
local Interval = require("../../arc/util/Interval")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Sized = require("../Sized")
local Team = require("../../game/Team")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local UnitController = require("./UnitController")
local Vars = require("../../Vars")
local Vec2 = require("../../arc/math/geom/Vec2")

local PhysicsProcess = require("../../async/PhysicsProcess")
local Predict = require("../Predict")
local Units = require("../Units")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local is = EntityProcess.is
-- Vars.tilesize
local TILE = 8

local AIController = {}
AIController.__index = AIController

export type AIController = any

local vec = Vec2.new()
AIController.vec = vec

local rotateBackTimer = 60 * 5
AIController.timerTarget = 0
AIController.timerTarget2 = 1
AIController.timerTarget3 = 2
AIController.timerTarget4 = 3
local timerTarget, timerTarget2 = 0, 1

local commandAIModule: any = nil
-- CommandAI extends this class, so it's required here, on first use.
local function commandAI(): any
	if commandAIModule == nil then
		commandAIModule = (require :: any)("../../ai/types/CommandAI")
	end
	return commandAIModule
end

-- Whether x's class is class, or extends it.
function AIController.isA(x: any, class: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local mt = getmetatable(x)
	while type(mt) == "table" do
		if rawequal(mt, class) then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

function AIController.instanceOf(x: any): boolean
	return AIController.isA(x, AIController)
end

-- `x instanceof Sized s ? s.hitSize() : 0`, whichever of a unit, a bullet or a building x is.
function AIController.sizeOf(x: any): number
	return if x.hitSize ~= nil then Sized.hitSize(x) else 0
end

-- Whether x is a building of blockClass's building class, by its Java name (`x instanceof ConstructBuild`).
function AIController.isBuild(x: any, blockClass: any, name: string): boolean
	return Building.instanceOf(x, blockClass[name])
end

function AIController.construct(self: AIController)
	self.unit = nil
	self.timer = Interval.new(4)
	self.fallbackField = nil
	self.noTargetTime = 0

	-- main target that is being faced
	self.targetField = nil
	self.bomberTarget = nil
	self.turningAway = false

	self:resetTimers()
end

function AIController.new(): AIController
	local self = setmetatable({}, AIController)
	AIController.construct(self)
	return self
end

function AIController.resetTimers(self: AIController)
	self.timer:reset(timerTarget, Mathf.random(40))
	self.timer:reset(timerTarget2, Mathf.random(60))
end

function AIController.updateUnit(self: AIController)
	-- use fallback AI when possible
	if self:useFallback() then
		if self.fallbackField == nil then
			self.fallbackField = self:fallback()
		end
		local fallback = self.fallbackField
		if fallback ~= nil then
			if fallback.unit ~= self.unit then
				fallback:setUnit(self.unit)
			end
			fallback:updateUnit()
			return
		end
	end

	self:updateVisuals()
	self:updateTargeting()
	self:updateMovement()
end

function AIController.hasStance(self: AIController, stance: any?): boolean
	local ai = self.unit.controller
	if commandAI().instanceOf(ai) then
		return ai:hasStance(stance)
	end
	return false
end

-- Called when the parent CommandAI changes its stance.
function AIController.stanceChanged(_self: AIController) end

-- Whether controller state should not be reset after reading. Do not override unless you know exactly what you are doing.
function AIController.keepState(_self: AIController): boolean
	return false
end

AIController.hit = UnitController.hit
AIController.isValidController = UnitController.isValidController
AIController.removed = UnitController.removed

function AIController.afterRead(_self: AIController, _unit: any) end

function AIController.isLogicControllable(_self: AIController): boolean
	return true
end

function AIController.stopShooting(self: AIController)
	for _, mount in self.unit.mounts do
		-- ignore mount controllable stats too, they should not shoot either
		mount.shoot = false
	end
end

function AIController.fallback(_self: AIController): any?
	return nil
end

function AIController.useFallback(_self: AIController): boolean
	return false
end

function AIController.updateVisuals(self: AIController)
	local unit = self.unit
	if unit:isFlying() then
		if unit.type.wobble then
			unit:wobble()
		end

		unit:lookAt(unit:prefRotation())
	end
end

function AIController.updateMovement(_self: AIController) end

function AIController.updateTargeting(self: AIController)
	if self.unit:hasWeapons() then
		self:updateWeapons()
	end
end

-- target.within(x, y, range + size / 2), where a building or what has a hitbox has a size
local function inReach(target: any, x: number, y: number, range: number): boolean
	local size = target.hitSize
	local half = if size == nil then 0 elseif type(size) == "number" then size / 2 else size(target) / 2
	local reach = f32(range + half)
	if target.hasPlace then
		local dx, dy = f32(x - target.x), f32(y - target.y)
		return f32(f32(dx * dx) + f32(dy * dy)) < f32(reach * reach)
	end
	return target:within(x, y, reach)
end

-- What Units.invalidateTarget asks of a target besides how far it is: whether it is somebody else's, alive, and may be shot at.
local function fits(target: any, team: any): boolean
	local has = target.components
	if type(has) ~= "table" then
		return true
	end
	return not (
		(has.TeamComp and target.team == team)
		or (has.HealthComp and not target:isValid())
		or (has.UnitComp and not target:targetable(team))
	)
end

-- For ground units: Looks at the target, or the movement position. Does not apply to non-omni units.
function AIController.faceTarget(self: AIController)
	local unit, target = self.unit, self.targetField
	local type_ = unit.type
	if type_.omniMovement or is(unit, "MechComp") then
		if
			target ~= nil
			-- Units.invalidateTarget(target, unit, range)
			and inReach(target, unit.x, unit.y, unit:range())
			and fits(target, unit.team)
			and type_.faceTarget
			and type_:hasWeapons()
		then
			unit:lookAt(Predict.intercept(unit, target, type_.weapons:first().bullet))
		else
			local vel = unit.vel
			-- moving()
			if not (f32(f32(vel.x * vel.x) + f32(vel.y * vel.y)) < f32(0.01)) then
				unit:lookAt(vel:angle())
			end
		end
	end
end

function AIController.faceMovement(self: AIController)
	local unit = self.unit
	if (unit.type.omniMovement or is(unit, "MechComp")) and unit:moving() then
		unit:lookAt(unit.vel:angle())
	end
end

function AIController.invalid(self: AIController, target: any?): boolean
	local unit = self.unit
	return Units.invalidateTarget(target, unit.team, unit.x, unit.y)
end

local velCanPass: any, elevationSolidity: any = nil, nil

-- unit.canPass(tile.x, tile.y), for a tile of the world
local function passes(unit: any, tile: any): boolean
	if velCanPass == nil then
		velCanPass = (require :: any)("../comp/VelComp").canPass
		elevationSolidity = (require :: any)("../comp/ElevationMoveComp").solidity
	end
	if unit.solidity == elevationSolidity and unit.canPass == velCanPass then
		-- it asks EntityCollisions.solid, unless it flies
		return not tile:solid() or unit:isFlying() or unit:ignoreSolids()
	end
	return unit:canPass(tile.x, tile.y)
end

function AIController.pathfind(self: AIController, pathTarget: number, stopAtTargetTile: boolean?, avoidance: boolean?)
	local unit = self.unit
	local costType = unit.type.flowfieldPathType

	local tile = unit:tileOn()
	if tile == nil then
		return
	end
	local targetTile = Vars.pathfinder:getField(unit.team, costType, pathTarget):getNextTileInt(
		tile,
		if avoidance == true and unit:collisionLayer() == PhysicsProcess.layerGround then unit.id else 0
	)

	if (tile == targetTile and stopAtTargetTile ~= false) or not passes(unit, targetTile) then
		return
	end

	unit:movePref(vec:trns(Angles.angle(unit.x, unit.y, targetTile.x * TILE, targetTile.y * TILE), self:prefSpeed()))
end

function AIController.alterPathfind(_self: AIController, vector: any): any
	return vector
end

function AIController.targetInvalidated(self: AIController)
	-- immediately find a new target
	self.timer:reset(timerTarget, -1)
end

function AIController.updateWeapons(self: AIController)
	local unit = self.unit
	-- of its turn, which only a mount that aims or looks asks for
	local cos: number?, sin: number = nil, 0
	local ret = self:retarget()

	if ret then
		self.targetField =
			self:findMainTarget(unit.x, unit.y, unit:range(), unit.type.targetAir, unit.type.targetGround)
	end

	self.noTargetTime = f32(self.noTargetTime + Time.delta)

	local team, unitX, unitY = unit.team, unit.x, unit.y
	-- Of the target that was looked at last, whether it fits(). The mounts have the same one, nearly always.
	local judged: any, fit = nil, false
	-- a controller that has its own say is asked each time
	local plain = self.checkTarget == AIController.checkTarget
	local main = self.targetField
	local gone
	if main ~= nil and self.invalid == AIController.invalid then
		judged, fit = main, fits(main, team)
		gone = not fit
	else
		gone = self:invalid(main)
	end
	if gone then
		if is(main, "HealthComp") and not main:isValid() then
			self:targetInvalidated()
		end
		self.targetField = nil
	else
		self.noTargetTime = 0
	end

	unit.isShooting = false
	local single, waiting = unit.type.singleTarget, self.noTargetTime < rotateBackTimer
	-- shouldShoot() and shouldFire(), once they matter
	local shoots: boolean?, fires = nil, false
	-- Where the last mount aimed, and at whom with which bullet: two that mirror each other aim at the same place.
	local led: any, speed, keeps, leadX, leadY = nil, 0, false, 0, 0

	for _, mount in unit.mounts do
		local weapon = mount.weapon

		-- let uncontrollable weapons do their own thing
		if not weapon.controllable or weapon.noAttack then
			continue
		end

		if not weapon.aiControllable then
			mount.rotate = false
			continue
		end

		if single then
			mount.target = self.targetField
		end
		local target = mount.target
		-- a mount that has nobody and doesn't look: nothing below changes what is so already
		if target == nil and (single or not ret) and waiting and not mount.shoot and not mount.rotate then
			continue
		end

		local bullet = weapon.bullet
		local wrange = weapon:range()
		if cos == nil then
			local radians = f32(f32(unit.rotation - 90) * Mathf.degreesToRadians)
			cos, sin = Mathf.cos(radians), Mathf.sin(radians)
		end
		-- Angles.trnsx and trnsy, with one look at the angle's sine and cosine
		local x, y = weapon.x, weapon.y
		local mountX = f32(unitX + f32(f32(x * cos) - f32(y * sin)))
		local mountY = f32(unitY + f32(f32(x * sin) + f32(y * cos)))

		if not single then
			if ret then
				target = self:findTarget(mountX, mountY, wrange, bullet.collidesAir, bullet.collidesGround)
				mount.target = target
			end
			if plain then
				if target ~= nil and target ~= judged then
					judged, fit = target, fits(target, team)
				end
				if target ~= nil and not fit then
					target = nil
					mount.target = nil
				end
			elseif self:checkTarget(target, mountX, mountY, wrange) then
				target = nil
				mount.target = nil
			end
		end

		local shoot = false

		if target ~= nil then
			-- which checkTarget asks as well
			local near = inReach(target, mountX, mountY, wrange)
			if not near and plain and not single then
				target = nil
				mount.target = nil
			elseif near then
				if shoots == nil then
					shoots = self:shouldShoot()
				end
				shoot = shoots :: boolean
			end
		end

		if target ~= nil then
			if unit.type.autoDropBombs and not shoot then
				local bomber = self.bomberTarget
				if
					bomber == nil
					or not bomber:isAdded()
					or not bomber:within(unit, f32(unit.hitSize / 2 + Sized.hitSize(bomber) / 2))
				then
					self.bomberTarget = Units.closestTarget(unit.team, unit.x, unit.y, unit.hitSize, function(u: any)
						return not u:isFlying()
					end, function(_t: any)
						return true
					end)
				end
				shoot = self.bomberTarget ~= nil
			end

			if target ~= led or bullet.speed ~= speed or bullet.keepVelocity ~= keeps then
				local to = Predict.intercept(unit, target, bullet)
				led, speed, keeps, leadX, leadY = target, bullet.speed, bullet.keepVelocity, to.x, to.y
			end
			mount.aimX = leadX
			mount.aimY = leadY
		end

		mount.rotate = shoot
		if shoot then
			if not fires then
				fires = self:shouldFire()
			end
			mount.shoot = fires
			if fires then
				unit.isShooting = true
			end
			unit.aimX = mount.aimX
			unit.aimY = mount.aimY
		else
			mount.shoot = false
			if target == nil and not waiting and not Angles.within(mount.rotation, weapon.baseRotation, f32(0.01)) then
				mount.rotate = true
				Tmp.v1:trns(f32(unit.rotation + weapon.baseRotation), 5)
				mount.aimX = f32(mountX + Tmp.v1.x)
				mount.aimY = f32(mountY + Tmp.v1.y)
			end
		end
	end
end

function AIController.checkTarget(self: AIController, target: any?, x: number, y: number, range: number): boolean
	return Units.invalidateTarget(target, self.unit.team, x, y, range)
end

-- Whether the unit should actually fire bullets (as opposed to just targeting something).
function AIController.shouldFire(_self: AIController): boolean
	return true
end

function AIController.shouldShoot(_self: AIController): boolean
	return true
end

local function flagged(unit: any, flag: any, enemy: boolean): any
	local indexer = Vars.indexer
	return if enemy then indexer:getEnemy(unit.team, flag) else indexer:getFlagged(unit.team, flag)
end

function AIController.targetFlag(self: AIController, x: number, y: number, flag: any, enemy: boolean): any?
	local unit = self.unit
	if unit.team == Team.derelict then
		return nil
	end
	return Geometry.findClosest(x, y, flagged(unit, flag, enemy))
end

function AIController.targetFlagActive(self: AIController, x: number, y: number, flag: any, enemy: boolean): any?
	local unit = self.unit
	if unit.team == Team.derelict then
		return nil
	end
	return Geometry.findClosest(x, y, flagged(unit, flag, enemy), function(t: any): boolean
		return ((t.items ~= nil and t.items:any()) or t:status() ~= BlockStatus.noInput) and t.block.targetable
	end)
end

function AIController.target(
	self: AIController,
	x: number,
	y: number,
	range: number,
	air: boolean,
	ground: boolean
): any?
	local unit = self.unit
	return Units.closestTarget(unit.team, x, y, range, function(u: any): boolean
		return u:checkTarget(air, ground)
	end, function(t: any): boolean
		return ground and (unit.type.targetUnderBlocks or not t.block.underBullets)
	end)
end

function AIController.retarget(self: AIController): boolean
	return self.timer:get(timerTarget, if self.targetField == nil then 40 else 90)
end

function AIController.findMainTarget(
	self: AIController,
	x: number,
	y: number,
	range: number,
	air: boolean,
	ground: boolean
): any?
	return self:findTarget(x, y, range, air, ground)
end

function AIController.findTarget(
	self: AIController,
	x: number,
	y: number,
	range: number,
	air: boolean,
	ground: boolean
): any?
	return self:target(x, y, range, air, ground)
end

function AIController.commandTarget(_self: AIController, _moveTo: any?) end

function AIController.commandPosition(_self: AIController, _pos: any?) end

-- Called after this controller is assigned a unit.
function AIController.init(_self: AIController) end

function AIController.getClosestSpawner(self: AIController): any?
	return Geometry.findClosest(self.unit.x, self.unit.y, Vars.spawner:getSpawns())
end

local unitPayloadModule: any = nil

function AIController.unloadPayloads(self: AIController)
	local unit, target = self.unit, self.targetField
	if unitPayloadModule == nil then
		unitPayloadModule = (require :: any)("../../world/blocks/payloads/UnitPayload")
	end
	local UnitPayload = unitPayloadModule
	if
		is(unit, "PayloadComp")
		and unit:hasPayload()
		and Building.instanceOf(target)
		and UnitPayload.instanceOf(unit.payloads:peek())
	then
		if target:within(unit, Num.max(f32(unit.type.range + 1), 75)) then
			unit:dropLastPayload()
		end
	end
end

function AIController.circleAttack(self: AIController, circleLength: number)
	local unit, target = self.unit, self.targetField
	if target == nil then
		return
	end

	vec:set(target):sub(unit)

	local ang = unit:angleTo(target)
	local diff = Angles.angleDist(ang, unit.rotation)

	if is(target, "UnitComp") and target:collisionLayer() == unit:collisionLayer() then
		local avoidDist = f32(target:physicSize() + 30)
		if self.turningAway then
			vec:setLength(self:prefSpeed()):scl(-1)
			unit:movePref(vec)

			if not unit:within(target, f32(f32(unit.type.circleTargetRadius * 0.5) + target:physicSize())) then
				self.turningAway = false
			end
			return
		elseif unit:within(target, avoidDist) then
			self.turningAway = true
		end
	end

	if diff > 70 and vec:len() < circleLength then
		vec:setAngle(unit.vel:angle())
	elseif unit.type.omniMovement then
		-- non-omni movement units don't need to do this as the turning is already smoothed out
		vec:setAngle(Angles.moveToward(unit.vel:angle(), vec:angle(), 6))
	end

	vec:setLength(self:prefSpeed())

	unit:movePref(vec)
end

function AIController.circle(self: AIController, target: any?, circleLength: number, speed: number?)
	local by = if speed == nil then self:prefSpeed() else speed
	if target == nil then
		return
	end

	vec:set(target):sub(self.unit)

	if vec:len() < circleLength then
		vec:rotate(f32(f32(f32(circleLength - vec:len()) / circleLength) * 180))
	end

	vec:setLength(by)

	self.unit:movePref(vec)
end

function AIController.moveTo(
	self: AIController,
	target: any?,
	circleLength: number,
	smooth: number?,
	keepDistance: boolean?,
	offset: any?,
	arrive: boolean?
)
	local unit = self.unit
	local keep = if keepDistance == nil then unit:isFlying() else keepDistance
	if target == nil then
		return
	end

	local speed = self:prefSpeed()
	local x, y
	if target.hasPlace or getmetatable(target) == Vec2 then
		x, y = target.x, target.y
	else
		x, y = target:getX(), target:getY()
	end

	-- vec.set(target).sub(unit), and how long that is
	local dx, dy = f32(x - unit.x), f32(y - unit.y)
	local far2 = f32(f32(dx * dx) + f32(dy * dy))

	local length = if circleLength <= f32(0.001)
		then 1
		else Mathf.clamp(f32(f32(f32(math.sqrt(far2)) - circleLength) / (smooth or 100)), -1, 1)

	-- vec.setLength(speed * length)
	local len = f32(speed * length)
	local len2 = f32(len * len)
	if far2 ~= 0 and far2 ~= len2 then
		local by = f32(math.sqrt(f32(len2 / far2)))
		dx, dy = f32(dx * by), f32(dy * by)
	end
	vec.x, vec.y = dx, dy

	if arrive and length > 0 then
		local accel = unit.type.accel
		Tmp.v3
			:set(f32(f32(-unit.vel.x / accel) * 2), f32(f32(-unit.vel.y / accel) * 2))
			:add(f32(x - unit.x), f32(y - unit.y))

		if unit.type.omniMovement or unit.type.rotateMoveFirst then
			vec:add(Tmp.v3):limit(f32(speed * length))
		else
			-- directly move the unit to prevent a backwards movement vector from messing things up
			unit:moveAt(Tmp.v3:limit(f32(speed * length)))
		end
	end

	if length < -0.5 then
		if keep then
			vec:rotate(180)
		else
			vec:setZero()
		end
	elseif length < 0 then
		vec:setZero()
	end

	if offset ~= nil then
		vec:add(offset)
		vec:setLength(f32(speed * length))
	end

	-- ignore invalid movement values
	dx, dy = vec.x, vec.y
	-- not a number or infinite, or zero
	if dx - dx ~= 0 or dy - dy ~= 0 or (dx == 0 and dy == 0) then
		return
	end

	if not unit.type.omniMovement and unit.type.rotateMoveFirst then
		local angle = vec:angle()
		unit:lookAt(angle)
		if Angles.within(unit.rotation, angle, 3) then
			unit:movePref(vec)
		end
	else
		unit:movePref(vec)
	end
end

function AIController.prefSpeed(self: AIController): number
	return self.unit:speed()
end

-- Java's unit(Unit).
function AIController.setUnit(self: AIController, unit: any)
	if self.unit == unit then
		return
	end

	self.unit = unit
	self:init()
end

return AIController
