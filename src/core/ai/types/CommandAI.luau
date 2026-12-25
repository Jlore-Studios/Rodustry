--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/CommandAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads are optional arguments; command's and commandQueue's fields take Field.

-- A unit that takes orders, a player's or RtsAI's: where to go, what to attack, the command that says how it behaves
-- (UnitCommand, which can bring a controller of its own) and its stances.
--
-- The translation:
--   - The fields command and commandQueue share their names with methods, so they are commandField and
--     commandQueueField: ai:command(c) assigns a command, and ai.commandField is the one it has.
--   - commandPosition(pos) and commandTarget(target), which also tell the command's controller, are told apart from
--     commandPosition(pos, stopWhenInRange) and commandTarget(target, stopAtTarget), which don't, by the second argument.
--   - setStance(stance) and setStance(stance, enabled) are one method, as upstream's two overloads are.
local AIController = require("../../entities/units/AIController")
local Angles = require("../../arc/math/Angles")
local Bits = require("../../arc/struct/Bits")
local BuildVisibility = require("../../world/meta/BuildVisibility")
local Building = require("../../entities/Building")
local EntityProcess = require("../../entities/EntityProcess")
local Groups = require("../../gen/Groups")
local IntSeq = require("../../arc/struct/IntSeq")
local ItemUnitStance = require("../ItemUnitStance")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Seq = require("../../arc/struct/Seq")
local Tile = require("../../world/Tile")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local UnitCommand = require("../UnitCommand")
local UnitPayload = require("../../world/blocks/payloads/UnitPayload")
local UnitStance = require("../UnitStance")
local Vars = require("../../Vars")
local Vec2 = require("../../arc/math/geom/Vec2")
local World = require("../../core/World")

local Call = require("../../gen/Call")
local ControlPathfinder = require("../ControlPathfinder")
local Units = require("../../entities/Units")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local is = EntityProcess.is
local timerTarget, timerTarget3, timerTarget4 =
	AIController.timerTarget, AIController.timerTarget3, AIController.timerTarget4

local maxCommandQueueSize, avoidInterval = 50, 10
local moveTarget, offsetedDestination, currentDestination = Vec2.new(), Vec2.new(), Vec2.new()
local tmpPayload = UnitPayload.new(nil)
local transferStateNone, transferStateLoad, transferStateUnload = 0, 1, 2

local CommandAI = setmetatable({}, AIController)
CommandAI.__index = CommandAI

export type CommandAI = any

function CommandAI.construct(self: CommandAI)
	AIController.construct(self)
	self.commandQueueField = Seq.new(5)
	self.targetPos = nil
	self.targetBuild = nil
	self.attackTarget = nil
	-- Group of units that were all commanded to reach the same point.
	self.group = nil
	self.groupIndex = 0
	-- All encountered unreachable buildings of this AI. Why a sequence? Because contains() is very rarely called on it.
	self.unreachableBuildings = IntSeq.new(8)
	-- ID of unit read as target. This is set up after reading. Do not access!
	self.readAttackTarget = -1

	self.stopAtTarget = false
	self.stopWhenInRange = false
	self.lastTargetPos = nil
	self.blockingUnit = false
	self.timeSpentBlocked = 0
	self.payloadPickupCooldown = 0
	self.transferState = transferStateNone

	-- Current command this unit is following.
	self.commandField = nil
	-- Stance, usually related to firing mode. Each bit is a stance ID.
	self.stances = Bits.new(Vars.content:unitStances().size)
	-- Current controller instance based on command.
	self.commandController = nil
	-- Last command type assigned. Used for detecting command changes.
	self.lastCommand = nil
end

function CommandAI.new(): CommandAI
	local self = setmetatable({}, CommandAI)
	CommandAI.construct(self)
	return self
end

function CommandAI.instanceOf(x: any): boolean
	return AIController.isA(x, CommandAI)
end

function CommandAI.currentCommand(self: CommandAI): any
	return if self.commandField == nil then UnitCommand.moveCommand else self.commandField
end

-- Attempts to assign a command to this unit. If not supported by the unit type, does nothing.
function CommandAI.command(self: CommandAI, command: any)
	local unit = self.unit
	if unit.type.commands:contains(command) then
		-- clear old state.
		unit.mineTile = nil
		unit:clearBuilding()
		self.commandField = command
	end
end

function CommandAI.hasStance(self: CommandAI, stance: any?): boolean
	return stance ~= nil and self.stances:get(stance.id)
end

function CommandAI.setStance(self: CommandAI, stance: any, enabled: boolean?)
	if enabled == false then
		self:disableStance(stance)
		return
	end
	-- this happens when an older save reads the default "shoot" stance, or any other removed stance
	if stance == UnitStance.stop then
		return
	end

	self.stances:andNot(stance.incompatibleStanceBits)
	self.stances:set(stance.id)
	self:stanceChanged()
end

function CommandAI.disableStance(self: CommandAI, stance: any)
	self.stances:clear(stance.id)
	self:stanceChanged()
end

function CommandAI.stanceChanged(self: CommandAI)
	local controller = self.commandController
	if controller ~= nil and not CommandAI.instanceOf(controller) then
		controller:stanceChanged()
	end
end

function CommandAI.init(self: CommandAI)
	if self.commandField == nil then
		local type = self.unit.type
		self.commandField = if type.defaultCommand == nil and type.commands.size > 0
			then type.commands:first()
			else type.defaultCommand
		if self.commandField == nil then
			self.commandField = UnitCommand.moveCommand
		end
	end
end

function CommandAI.isLogicControllable(self: CommandAI): boolean
	return not self:hasCommand()
end

function CommandAI.isAttacking(self: CommandAI): boolean
	local unit = self.unit
	return self.targetField ~= nil and unit:within(self.targetField, f32(unit:range() + 10))
end

function CommandAI.updateUnit(self: CommandAI)
	local unit = self.unit
	-- most have no stance, and what follows asks for one after another
	local stances = not self.stances:isEmpty()
	if
		self.commandField == UnitCommand.mineCommand
		and not self:hasStance(UnitStance.mineAuto)
		and not ItemUnitStance.all():containsBoolf(function(stance: any): boolean
			return self:hasStance(stance)
		end)
	then
		self:setStance(UnitStance.mineAuto)
	end

	-- pursue the target if relevant
	if
		stances
		and self:hasStance(UnitStance.pursueTarget)
		and not self:hasStance(UnitStance.patrol)
		and self.targetField ~= nil
		and self.attackTarget == nil
		and self.targetPos == nil
	then
		self:commandTarget(self.targetField, false)
	end

	-- pursue the target for patrol, keeping the current position
	if
		stances
		and self:hasStance(UnitStance.patrol)
		and self:hasStance(UnitStance.pursueTarget)
		and self.targetField ~= nil
		and self.attackTarget == nil
	then
		-- commanding a target overwrites targetPos, so add it to the queue
		if self.targetPos ~= nil then
			self.commandQueueField:add(self.targetPos:cpy())
		end
		self:commandTarget(self.targetField, false)
	end

	-- remove invalid targets
	if self.commandQueueField:any() then
		self.commandQueueField:removeAll(function(e: any): boolean
			return is(e, "HealthComp") and not e:isValid()
		end)
	end

	-- assign defaults
	if self.commandField == nil and unit.type.commands.size > 0 then
		self.commandField = if unit.type.defaultCommand == nil
			then unit.type.commands:first()
			else unit.type.defaultCommand
	end

	-- update command controller based on index.
	local curCommand = self.commandField
	if self.lastCommand ~= curCommand then
		self.lastCommand = curCommand
		self.commandController = if curCommand == nil then nil else curCommand.controller(unit)
	end

	-- use the command controller if it is provided, and bail out.
	local controller = self.commandController
	if controller ~= nil then
		if controller.unit ~= unit then
			controller:setUnit(unit)
		end
		controller:updateUnit()
	else
		self:defaultBehavior()
		if unit.type.canBoost and self:shouldBoost() then
			-- auto land when near target
			if
				(self.attackTarget ~= nil and unit:within(self.attackTarget, unit:range()))
				or (
					self:hasStance(UnitStance.patrol)
					and self.targetField ~= nil
					and unit:within(self.targetField, unit:range())
				)
			then
				unit:updateBoosting(false)
			else
				unit:updateBoosting(true, true)
			end
		else
			-- boosting control is not supported, so just don't.
			unit:updateBoosting(false)
		end
	end
end

function CommandAI.shouldBoost(self: CommandAI): boolean
	return self:hasStance(UnitStance.boost) or self.commandField == UnitCommand.enterPayloadCommand
end

function CommandAI.clearCommands(self: CommandAI)
	self.commandQueueField:clear()
	self.targetPos = nil
	self.attackTarget = nil
end

function CommandAI.tryPickupUnit(self: CommandAI, pay: any)
	local unit = self.unit
	local target = Units.closest(unit.team, unit.x, unit.y, unit.type.hitSize * 2, function(u: any): boolean
		return u:isAI()
			and u ~= unit
			and u:isGrounded()
			and pay:canPickup(u)
			and u:within(unit, f32(u.hitSize + unit.hitSize))
	end)
	if target ~= nil then
		Call.pickedUnitPayload(unit, target)
	end
end

function CommandAI.findMainTarget(
	self: CommandAI,
	x: number,
	y: number,
	range: number,
	air: boolean,
	ground: boolean
): any?
	local unit = self.unit
	if
		not unit.type.autoFindTarget
		and not self:hasStance(UnitStance.patrol)
		and not (self.targetPos == nil or self:nearAttackTarget(unit.x, unit.y, unit:range()))
	then
		return nil
	end
	return AIController.findMainTarget(self, x, y, range, air, ground)
end

function CommandAI.defaultBehavior(self: CommandAI)
	local unit = self.unit
	local type = unit.type
	local world, tilesize = Vars.world, Vars.tilesize
	local command = self.commandField
	local client = Vars.net:client()

	if not client and is(unit, "PayloadComp") then
		self.payloadPickupCooldown = f32(self.payloadPickupCooldown - Time.delta)

		-- auto-drop everything
		if command == UnitCommand.unloadPayloadCommand and unit:hasPayload() then
			Call.payloadDropped(unit, unit.x, unit.y)
		end

		-- try to pick up what's under it
		if command == UnitCommand.loadUnitsCommand then
			self:tryPickupUnit(unit)
		end

		-- try to pick up a block
		if command == UnitCommand.loadBlocksCommand and (self.targetPos == nil or unit:within(self.targetPos, 1)) then
			local build = world:buildWorld(unit.x, unit.y)

			if build ~= nil and Vars.state.teams:canInteract(unit.team, build.team) then
				-- pick up block's payload
				local current = build:getPayload()
				if current ~= nil and unit:canPickupPayload(current) then
					Call.pickedBuildPayload(unit, build, false)
					-- pick up whole building directly
				elseif
					build.block.buildVisibility ~= BuildVisibility.hidden
					and build:canPickup()
					and unit:canPickup(build)
				then
					Call.pickedBuildPayload(unit, build, true)
				end
			end
		end
	end

	if not client and command == UnitCommand.enterPayloadCommand and type.allowedInPayloads then
		local build = if self.targetPos == nil then unit:buildOn() else self.targetBuild
		if build ~= nil and build:canControlSelect(unit) then
			tmpPayload.unit = unit
			if build.team == unit.team and build:acceptPayload(build, tmpPayload) then
				Call.unitEnteredPayload(unit, build)
				return -- no use updating after this, the unit is gone!
			end
		end
	end

	self:updateVisuals()
	self:updateTargeting()

	if self.attackTarget ~= nil and self:invalid(self.attackTarget) then
		self.attackTarget = nil
		self.targetPos = nil
	end

	-- move on to the next target
	if self.attackTarget == nil and self.targetPos == nil then
		self:finishPath()
	end

	-- most have no stance
	local stances = not self.stances:isEmpty()
	local ramming = stances and self:hasStance(UnitStance.ram)

	if self.attackTarget ~= nil then
		local attackTarget = self.attackTarget
		if self.targetPos == nil then
			self.targetPos = Vec2.new()
			self.lastTargetPos = self.targetPos
		end
		-- don't target where target dummies are right now, target their block
		self.targetPos:set(
			if is(attackTarget, "TargetDummyComp") and attackTarget.building ~= nil
				then attackTarget.building
				else attackTarget
		)

		if
			unit:isGrounded()
			and Building.instanceOf(attackTarget)
			and attackTarget.tile:solid()
			and type.pathCostId ~= ControlPathfinder.costIdLegs
			and not ramming
		then
			local best = attackTarget:findClosestEdge(unit, Tile.solid)
			if best ~= nil then
				self.targetPos:set(best)
			end
		end
	end

	local alwaysArrive = false

	local engageRange = f32(type.range - 10)
	local withinAttackRange = self.attackTarget ~= nil and unit:within(self.attackTarget, engageRange) and not ramming

	if self.targetPos ~= nil then
		local targetPos = self.targetPos
		local move, isFinalPoint = true, self.commandQueueField.size == 0
		-- actual final point that it needs to go to
		currentDestination.x, currentDestination.y = targetPos.x, targetPos.y
		local targetBuild = world:buildWorld(targetPos.x, targetPos.y)
		self.targetBuild = targetBuild
		if
			unit:isGrounded()
			and targetBuild ~= nil
			and targetBuild.tile:solid()
			and targetBuild.block.acceptsUnitPayloads
			and type.pathCostId ~= ControlPathfinder.costIdLegs
			and not ramming
		then
			local best = targetBuild:findClosestEdge(unit, Tile.solid)
			if best ~= nil then
				currentDestination:set(best)
			end
		end
		-- target straight-line point it is currently moving to; can include pathfinding sub-waypoints
		moveTarget.x, moveTarget.y = currentDestination.x, currentDestination.y
		-- destination + formation offset
		offsetedDestination.x, offsetedDestination.y = currentDestination.x, currentDestination.y

		-- the enter payload command requires an exact position
		local group = self.group
		if
			group ~= nil
			and group.valid
			and self.groupIndex < group.units.size
			and command ~= UnitCommand.enterPayloadCommand
		then
			local index = self.groupIndex
			offsetedDestination:add(group.positions[index * 2 + 1], group.positions[index * 2 + 2])
		end

		local target = self.targetField
		if
			(
				stances
				and self:hasStance(UnitStance.patrol)
				and not self:hasStance(UnitStance.pursueTarget)
				and target ~= nil
				and unit:within(target, f32(type.range - 2))
				and not type.circleTarget
			)
			or (command == UnitCommand.enterPayloadCommand and unit:within(currentDestination, 4))
			or (targetBuild ~= nil and not type.circleTarget and unit:within(
				targetBuild,
				f32(targetBuild.block.size * tilesize / 2 * f32(0.9))
			))
			or (command == UnitCommand.loopPayloadCommand and unit:within(offsetedDestination, 10))
		then
			move = false
		end

		if unit:isGrounded() and not ramming then
			if self.timer:get(timerTarget3, avoidInterval) then
				local max = unit.hitSize / 2
				local dstPos = Tmp.v1:trns(unit.rotation, max)
				local radius = Num.max(7, max)
				local margin = 4
				self.blockingUnit = Units.nearbyCheck(
					f32(f32(unit.x + dstPos.x) - radius / 2),
					f32(f32(unit.y + dstPos.y) - radius / 2),
					radius,
					radius,
					function(u: any): boolean
						if u == unit or not u:within(unit, f32(f32(u.hitSize / 2 + unit.hitSize / 2) + margin)) then
							return false
						end
						local ai = u.controller
						return CommandAI.instanceOf(ai)
							and ai.targetPos ~= nil
							-- stop for other unit only if it's closer to the target
							and (ai.targetPos:equals(targetPos) and u:dst2(targetPos) < unit:dst2(targetPos))
							-- don't stop if they're facing the same way
							and not Angles.within(unit.rotation, u.rotation, 15)
							-- must be near an obstacle, stopping in open ground is pointless
							and ControlPathfinder.isNearObstacle(unit, unit:tileX(), unit:tileY(), u:tileX(), u:tileY())
					end
				)
			end

			local maxBlockTime = 60 * 5

			if self.blockingUnit then
				self.timeSpentBlocked = f32(self.timeSpentBlocked + Time.delta)

				if self.timeSpentBlocked >= maxBlockTime * 2 then
					self.timeSpentBlocked = 0
				end
			else
				self.timeSpentBlocked = 0
			end

			local unreachable = false

			-- if the unit is next to the target, stop asking the pathfinder how to get there, it's a waste of CPU
			if withinAttackRange then
				move = true
				moveTarget:set(offsetedDestination)
			else
				local result = Vars.controlPath:getPathPosition(unit, offsetedDestination, currentDestination)

				unreachable = result.unreachable
				move = move and result.move and (not self.blockingUnit or self.timeSpentBlocked > maxBlockTime)
				if result.move then
					moveTarget:set(result.dest)
				end

				-- do not wiggle in place
				if
					type.naval
					and result.next ~= nil
					and not unit:canPass(result.next.x, result.next.y)
					and move
					and unit:tileOn() == world:tileWorld(moveTarget.x, moveTarget.y)
				then
					move = false
				end
			end

			-- rare case where unit must be perfectly aligned (happens with 1-tile gaps)
			alwaysArrive = moveTarget:epsilonEquals(unit:tileX() * tilesize, unit:tileY() * tilesize)
			-- we've reached the final point if the returned coordinate is equal to the supplied input
			isFinalPoint = offsetedDestination:epsilonEquals(moveTarget, f32(4.1)) and isFinalPoint

			-- if the path is invalid, stop trying and record the end as unreachable
			if
				unit.team:isAI()
				and (
					unreachable
					or unit:isPathImpassable(World.toTile(offsetedDestination.x), World.toTile(offsetedDestination.y))
				)
			then
				if Building.instanceOf(self.attackTarget) then
					self.unreachableBuildings:addUnique(self.attackTarget:pos())
				end
				self.attackTarget = nil
				self:finishPath()
				return
			end
		else
			moveTarget:set(offsetedDestination)
		end

		if command == UnitCommand.loopPayloadCommand then
			alwaysArrive = true
		end

		if move then
			if type.circleTarget and self.attackTarget ~= nil then
				self.targetField = self.attackTarget
				self:circleAttack(type.circleTargetRadius)
			else
				self:moveTo(
					moveTarget,
					if withinAttackRange
						then engageRange
						elseif unit:isGrounded() then 0
						elseif self.attackTarget ~= nil and not ramming then engageRange
						else 0,
					if unit:isFlying() then 40 else 100,
					false,
					nil,
					isFinalPoint or alwaysArrive
				)
			end
		end

		-- if stopAtTarget is set, stop trying to move to the target once it is reached - used for defending
		if self.attackTarget ~= nil and self.stopAtTarget and unit:within(self.attackTarget, f32(engageRange - 1)) then
			self.attackTarget = nil
		end

		if
			unit:isFlying()
			and move
			and not (type.circleTarget and not type.omniMovement)
			and (self.attackTarget == nil or not unit:within(self.attackTarget, type.range))
		then
			unit:lookAt(offsetedDestination)
		else
			self:faceTarget()
		end

		-- reached destination, end pathfinding
		if
			self.attackTarget == nil
			and (
				unit:within(
					offsetedDestination,
					if command.exactArrival and self.commandQueueField.size == 0
						then 1
						else Num.max(5, unit.hitSize / 2)
				)
				-- for circling units, it doesn't need to reach the exact waypoint.
				or (
					not type.omniMovement
					and type.flying
					and not type.rotateMoveFirst
					and not command.exactArrival
					and Angles.angleDist(unit:angleTo(offsetedDestination), unit.rotation) > 60
					and unit:within(
						offsetedDestination,
						Num.min(50, f32(f32(f32(360 / type.rotateSpeed) * type.speed) / f32(Mathf.pi * 2)))
					)
				)
			)
		then
			self:finishPath()
		end

		if
			self.stopWhenInRange
			and self.targetPos ~= nil
			and unit:within(offsetedDestination, f32(engageRange * f32(0.9)))
		then
			self:finishPath()
			self.stopWhenInRange = false
		end
	elseif self.targetField ~= nil then
		if type.circleTarget and self:shouldFire() then
			self:circleAttack(type.circleTargetRadius)
		else
			self:faceTarget()
		end
	end
end

function CommandAI.finishPath(self: CommandAI)
	local unit = self.unit
	local command = self.commandField
	-- the enter payload command never finishes until they are actually accepted
	if command == UnitCommand.enterPayloadCommand and self.commandQueueField.size == 0 and self.targetPos ~= nil then
		local build = Vars.world:buildWorld(self.targetPos.x, self.targetPos.y)
		if build ~= nil and build.block.acceptsUnitPayloads then
			return
		end
	end

	if not Vars.net:client() and command == UnitCommand.loopPayloadCommand and is(unit, "PayloadComp") then
		if self.transferState == transferStateNone then
			self.transferState = if unit:hasPayload() then transferStateUnload else transferStateLoad
		end

		if self.payloadPickupCooldown > 0 then
			return
		end

		if self.transferState == transferStateUnload then
			-- drop until there's a failure
			local prev = -1
			while unit:hasPayload() and prev ~= unit.payloads.size do
				prev = unit.payloads.size
				Call.payloadDropped(unit, unit.x, unit.y)
			end

			-- wait for everything to unload before running code below
			if unit:hasPayload() then
				return
			end
			self.payloadPickupCooldown = 60
		elseif self.transferState == transferStateLoad then
			-- pick up units until there's a failure
			local prev = -1
			while prev ~= unit.payloads.size do
				prev = unit.payloads.size
				self:tryPickupUnit(unit)
			end

			-- wait to load things before running code below
			if not unit:hasPayload() then
				return
			end
			self.payloadPickupCooldown = 60
		end

		-- it will never finish
		if self.commandQueueField.size == 0 then
			return
		end
	end

	self.transferState = transferStateNone

	local prev = self.targetPos
	self.targetPos = nil

	if self.commandQueueField.size > 0 then
		local next = self.commandQueueField:removeInt(0)
		local isPosition = getmetatable(next) == Vec2
		if is(next, "TeamComp") then
			self:commandTarget(next, self.stopAtTarget)
		elseif isPosition then
			self:commandPosition(next)
		end

		if prev ~= nil and (self:hasStance(UnitStance.patrol) or command == UnitCommand.loopPayloadCommand) then
			self.commandQueueField:add(prev:cpy())
		end

		-- make sure spot in formation is reachable
		if self.group ~= nil then
			self.group:updateRaycast(self.groupIndex, if isPosition then next else Tmp.v3:set(next))
		end
	else
		if self.group ~= nil then
			self.group = nil
		end
	end
end

function CommandAI.removed(self: CommandAI, _unit: any)
	self:clearCommands()
end

function CommandAI.commandQueue(self: CommandAI, location: any)
	if self.targetPos == nil and self.attackTarget == nil then
		if is(location, "TeamComp") then
			self:commandTarget(location, self.stopAtTarget)
		elseif getmetatable(location) == Vec2 then
			self:commandPosition(location)
		end
	elseif self.commandQueueField.size < maxCommandQueueSize and not self.commandQueueField:contains(location) then
		self.commandQueueField:add(location)
	end
end

function CommandAI.afterRead(self: CommandAI, _unit: any)
	if self.readAttackTarget ~= -1 then
		self.attackTarget = Groups.unit:getByID(self.readAttackTarget)
		self.readAttackTarget = -1
	end
end

function CommandAI.shouldFire(self: CommandAI): boolean
	return not self:hasStance(UnitStance.holdFire)
end

function CommandAI.hit(self: CommandAI, bullet: any)
	local unit = self.unit
	local owner = bullet.owner
	if
		unit.team:isAI()
		-- excluding bullets
		and (not is(owner, "BulletComp") and is(owner, "TeamComp"))
		and owner.team ~= unit.team
		and self.attackTarget == nil
		-- can only counter-attack every few seconds to prevent rapidly changing targets
		and not (is(owner, "UnitComp") and not owner:checkTarget(unit.type.targetAir, unit.type.targetGround))
		and self.timer:get(timerTarget4, 60 * 10)
	then
		self:commandTarget(owner, true)
	end
end

function CommandAI.keepState(_self: CommandAI): boolean
	return true
end

function CommandAI.findTarget(self: CommandAI, x: number, y: number, range: number, air: boolean, ground: boolean): any?
	if not self:nearAttackTarget(x, y, range) then
		return AIController.findTarget(self, x, y, range, air, ground)
	end
	return if Units.isHittable(self.attackTarget, air, ground) then self.attackTarget else nil
end

function CommandAI.nearAttackTarget(self: CommandAI, x: number, y: number, range: number): boolean
	local target = self.attackTarget
	return target ~= nil and target:within(x, y, f32(f32(range + 3) + AIController.sizeOf(target) / 2))
end

function CommandAI.retarget(self: CommandAI): boolean
	-- retarget faster when there is an explicit target
	return self.timer:get(timerTarget, if self.attackTarget ~= nil then 10 else 20)
end

function CommandAI.hasCommand(self: CommandAI): boolean
	return self.targetPos ~= nil
end

function CommandAI.setupLastPos(self: CommandAI)
	self.lastTargetPos = self.targetPos
end

function CommandAI.commandPosition(self: CommandAI, pos: any?, stopWhenInRange: boolean?)
	if pos == nil then
		return
	end

	if stopWhenInRange == nil then
		self:commandPosition(pos, false)
		if self.commandController ~= nil then
			self.commandController:commandPosition(pos)
		end
		return
	end

	-- this is an allocation, but it's relatively rarely called anyway, and outside mutations must be prevented
	self.targetPos = pos:cpy()
	self.lastTargetPos = self.targetPos
	if self.commandField ~= nil and self.commandField.snapToBuilding then
		local build = Vars.world:buildWorld(self.targetPos.x, self.targetPos.y)
		if build ~= nil and build.team == self.unit.team then
			self.targetPos:set(build)
		end
	end
	self.attackTarget = nil
	self.stopWhenInRange = stopWhenInRange
end

function CommandAI.commandTarget(self: CommandAI, moveTo: any?, stopAtTarget: boolean?)
	if stopAtTarget == nil then
		self:commandTarget(moveTo, false)
		if self.commandController ~= nil then
			self.commandController:commandTarget(moveTo)
		end
		return
	end

	self.attackTarget = moveTo
	self.stopAtTarget = stopAtTarget
end

return CommandAI
