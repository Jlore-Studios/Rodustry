--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/InputHandler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the remote methods and QueryEachable.

-- A player's input: what they place, configure and command. The remote methods are what a player, a processor or the AI
-- asks of the game; gen/Call runs them.
--
-- The translation:
-- - An int[] of ids or positions is a Luau array.
-- - The player's getters that share a field's name are the entities' (docs/ENTITY_COMPONENTS.md): player.team and
--   unit.team are fields, player:unit() and player:dead() methods, and player.unit(unit) is player:setUnit(unit).
-- - Sounds are nil (LICENSES.md) and play nothing, but the pitch Java draws for one is still drawn.
-- - What a hosted game rejects throws upstream's ValidateException, an error whose value is one.
-- - A rejected config's undo is the packet gen/Call describes: the method's name, and the arguments by theirs.
-- - QueryEachable's fallback is varargs in Java, and an array here. Its two finds are one, told apart by whether a size
--   comes before the check.
--
-- Not yet ported: the handler itself, which a client has, and what a client does as a unit goes into a building.
local Administration = require("../net/Administration")
local Call = require("../gen/Call")
local Color = require("../arc/graphics/Color")
local CommandAI = require("../ai/types/CommandAI")
local EntityProcess = require("../entities/EntityProcess")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Fx = require("../content/Fx")
local Groups = require("../gen/Groups")
local JavaString = require("../java/JavaString")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local PhysicsProcess = require("../async/PhysicsProcess")
local Point2 = require("../arc/math/geom/Point2")
local Seq = require("../arc/struct/Seq")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local UnitCommand = require("../ai/UnitCommand")
local UnitGroup = require("../ai/UnitGroup")
local UnitPayload = require("../world/blocks/payloads/UnitPayload")
local UnitStance = require("../ai/UnitStance")
local Units = require("../entities/Units")
local ValidateException = require("../net/ValidateException")
local Vars = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local BuildVisibility = require("../world/meta/BuildVisibility")

local ActionType = Administration.ActionType
local f32 = Num.f32
local tilesize = Vars.tilesize
local itemTransferRange, maxPingTextLength = Vars.itemTransferRange, Vars.maxPingTextLength
-- Player.deathDelay
local deathDelay = 60

local InputHandler = {}

-- not sure where else to put this - maps unique commands based on position to a list of units that will be turned into a
-- unit group
local queuedCommands = ObjectMap.new()
InputHandler.queuedCommands = queuedCommands

local stancesOut = Seq.new()

local function is(x: any, name: string): boolean
	return EntityProcess.is(x, name)
end

local function notPorted(what: string): never
	error(`InputHandler: not yet ported ({what})`, 3)
end

-- netServer.admins.allowAction(player, type, setter) and allowAction(player, type, tile, setter)
local function allowAction(player: any, type_: any, ...: any): boolean
	return Vars.netServer.admins:allowAction(player, type_, ...)
end

local function invalid(player: any, text: string): never
	error(ValidateException.new(player, text), 0)
end

--methods to override

function InputHandler.transferItemEffect(item: any, x: number, y: number, to: any?)
	if to == nil then
		return
	end
	InputHandler.createItemTransfer(item, 1, x, y, to, nil)
end

function InputHandler.takeItems(build: any?, item: any, amount: number, to: any?)
	if to == nil or build == nil then
		return
	end

	local removed = build:removeStack(item, math.min(to:maxAccepted(item), amount))
	if removed == 0 then
		return
	end

	to:addItem(item, removed)
	for j = 0, Mathf.clampInt(Num.idiv(removed, 3), 1, 8) - 1 do
		Time.run(j * 3, function()
			InputHandler.transferItemEffect(item, build.x, build.y, to)
		end)
	end
end

function InputHandler.transferItemToUnit(item: any, x: number, y: number, to: any?)
	if to == nil then
		return
	end
	InputHandler.createItemTransfer(item, 1, x, y, to, function()
		to:addItem(item)
	end)
end

function InputHandler.setItem(build: any?, item: any, amount: number)
	if build == nil or build.items == nil then
		return
	end
	build.items:set(item, amount)
end

function InputHandler.setItems(build: any?, items: { any })
	if build == nil or build.items == nil then
		return
	end

	for _, stack in items do
		build.items:set(stack.item, stack.amount)
	end
end

function InputHandler.setTileItems(item: any, amount: number, positions: { number })
	for _, pos in positions do
		local build: any = Vars.world:build(pos)
		if build ~= nil and build.items ~= nil then
			build.items:set(item, amount)
		end
	end
end

function InputHandler.clearItems(build: any?)
	if build == nil or build.items == nil then
		return
	end
	build.items:clear()
end

function InputHandler.setLiquid(build: any?, liquid: any, amount: number)
	if build == nil or build.liquids == nil then
		return
	end
	build.liquids:set(liquid, amount)
end

function InputHandler.setLiquids(build: any?, liquids: { any })
	if build == nil or build.liquids == nil then
		return
	end

	for _, stack in liquids do
		build.liquids:set(stack.liquid, stack.amount)
	end
end

function InputHandler.setTileLiquids(liquid: any, amount: number, positions: { number })
	for _, pos in positions do
		local build: any = Vars.world:build(pos)
		if build ~= nil and build.liquids ~= nil then
			build.liquids:set(liquid, amount)
		end
	end
end

function InputHandler.clearLiquids(build: any?)
	if build == nil or build.liquids == nil then
		return
	end
	build.liquids:clear()
end

function InputHandler.transferItemTo(unit: any?, item: any?, amount: number, x: number, y: number, build: any?)
	if build == nil or build.items == nil or item == nil then
		return
	end

	if unit ~= nil and unit:item() == item then
		unit.stack.amount = math.max(unit.stack.amount - amount, 0)
	end

	for i = 0, Mathf.clampInt(Num.idiv(amount, 3), 1, 8) - 1 do
		Time.run(i * 3, function()
			InputHandler.createItemTransfer(item, amount, x, y, build, function() end)
		end)
	end
	if amount > 0 then
		build:handleStack(item, amount, unit)
	end
end

function InputHandler.deletePlans(player: any?, positions: { number })
	if
		Vars.net:server()
		and not allowAction(player, ActionType.removePlanned, function(action)
			action.plans = positions
		end)
	then
		invalid(player, "Player cannot remove plans.")
	end

	if player == nil then
		return
	end

	local it = player.team:data().plans:iterator()
	--O(n^2) search here; no way around it
	while it:hasNext() do
		local plan = it:next()

		for _, pos in positions do
			if plan.x == Point2.x(pos) and plan.y == Point2.y(pos) then
				plan.removed = true
				it:remove()
				break
			end
		end
	end
end

function InputHandler.pingLocation(player: any?, x: number, y: number, text: string?)
	if
		Vars.net:server()
		and not allowAction(player, ActionType.pingLocation, function(action)
			action.pingX = x
			action.pingY = y
			action.pingText = text
		end)
	then
		invalid(player, "Player was not allowed to ping a location.")
	end

	if player ~= nil and Vars.player ~= nil and player.team == Vars.player.team then
		player.pingX = x
		player.pingY = y
		player.pingTime = 1
		if text ~= nil and JavaString.length(text) > maxPingTextLength then
			text = JavaString.fromChars(JavaString.toChars(text), 0, maxPingTextLength) .. "..."
		end
		player.pingText = if text == "" then nil else text
	end
end

function InputHandler.createItemTransfer(item: any, amount: number, x: number, y: number, to: any, done: (() -> ())?)
	Fx.itemTransfer:at(x, y, amount, item.color, to)
	if done ~= nil then
		Time.run(Fx.itemTransfer.lifetime, done)
	end
end

function InputHandler.commandUnits(
	player: any?,
	unitIds: { number }?,
	buildTarget: any?,
	unitTarget: any?,
	posTarget: any?,
	queueCommand: boolean,
	finalBatch: boolean
)
	if player == nil or unitIds == nil then
		return
	end

	if
		Vars.net:server()
		and not allowAction(player, ActionType.commandUnits, function(action)
			action.unitIDs = unitIds
		end)
	then
		invalid(player, "Player cannot command units.")
	end

	local teamTarget: any = if buildTarget == nil then unitTarget else buildTarget
	local targetAsVec = Vec2.new():set(if teamTarget ~= nil then teamTarget else posTarget)
	local toAdd = queuedCommands:getProv(targetAsVec, Seq.new :: any)
	local anyCommandedTarget = false

	if unitTarget ~= nil or buildTarget ~= nil then
		Events.fire(EventType.Trigger.unitCommandAttack)
	else
		Events.fire(EventType.Trigger.unitCommandPosition)
	end

	for _, id in unitIds do
		local unit: any = Groups.unit:getByID(id)
		if unit ~= nil and unit.team == player.team then
			local ai: any = unit.controller
			if CommandAI.instanceOf(ai) then
				--implicitly order it to move
				if ai.commandField == nil or ai.commandField.switchToMove then
					ai:command(UnitCommand.moveCommand)
				end

				if
					teamTarget ~= nil
					and teamTarget.team ~= player.team
					and not (is(teamTarget, "UnitComp") and not unit:canTarget(teamTarget))
					and not (is(teamTarget, "BuildingComp") and not unit.type.targetGround)
				then
					anyCommandedTarget = true
					if queueCommand then
						ai:commandQueue(teamTarget)
					else
						ai.commandQueueField:clear()
						ai:commandTarget(teamTarget)
					end
				elseif posTarget ~= nil then
					if queueCommand then
						ai:commandQueue(posTarget)
					else
						ai.commandQueueField:clear()
						ai:commandPosition(posTarget)
					end
				end

				unit.lastCommanded = player:coloredName()
				if ai.commandQueueField.size <= 0 then
					ai.group = nil
				end

				toAdd:add(unit)
			end
		end
	end

	--in the "final batch" of commands, assign formations based on EVERYTHING that was commanded.
	if finalBatch then
		--each physics layer has its own group
		local groups: { [number]: any } = {}
		local units = queuedCommands:remove(targetAsVec)

		for _, unit: any in units do
			local ai: any = unit.controller
			if CommandAI.instanceOf(ai) then
				--only assign a group when this is not a queued command
				if ai.commandQueueField.size == 0 and #unitIds > 1 then
					local layer = unit:collisionLayer()

					if layer == -1 then
						layer = 0
					end

					if groups[layer] == nil then
						groups[layer] = UnitGroup.new()
					end

					groups[layer].units:add(unit)
					ai.group = groups[layer]
				end
			end
		end

		for i = 0, PhysicsProcess.layers - 1 do
			local group = groups[i]
			if group ~= nil and group.units.size > 0 then
				group:calculateFormation(targetAsVec, i)
			end
		end
	end

	if #unitIds > 0 and player == Vars.player and not Vars.state:isPaused() then
		if anyCommandedTarget then
			Fx.attackCommand:at(teamTarget)
		else
			Fx.moveCommand:at(posTarget)
		end
	end
end

function InputHandler.setUnitCommand(player: any?, unitIds: { number }?, command: any?)
	if player == nil or unitIds == nil or command == nil then
		return
	end

	if
		Vars.net:server()
		and not allowAction(player, ActionType.commandUnits, function(action)
			action.unitIDs = unitIds
			action.unitCommand = command
		end)
	then
		invalid(player, "Player cannot command units.")
	end

	for _, id in unitIds do
		local unit: any = Groups.unit:getByID(id)
		local ai: any = if unit ~= nil and unit.team == player.team then unit.controller else nil
		if CommandAI.instanceOf(ai) and unit.type:allowCommand(unit, command) then
			local reset = command.resetTarget or ai:currentCommand().resetTarget
			ai:command(command)
			if reset then
				ai.targetPos = nil
				ai.attackTarget = nil
			end
			unit.lastCommanded = player:coloredName()

			--make sure its current stance is valid with its current command
			stancesOut:clear()
			unit.type:getUnitStances(unit, stancesOut)
			for _, stance in Vars.content:unitStances() do
				--disable stances that the unit does not support anymore (TODO: this is slow!)
				if ai:hasStance(stance) and not stancesOut:contains(stance) then
					ai:disableStance(stance)
				end
			end
		end
	end
end

function InputHandler.setUnitStanceChunked(ids: any, stance: any, enable: boolean)
	ids:chunked(1000, function(values: { number })
		Call.setUnitStance(Vars.player, values, stance, enable)
	end)
end

function InputHandler.setUnitCommandChunked(ids: any, command: any)
	ids:chunked(1000, function(values: { number })
		Call.setUnitCommand(Vars.player, values, command)
	end)
end

function InputHandler.setUnitStance(player: any?, unitIds: { number }?, stance: any?, enable: boolean)
	if player == nil or unitIds == nil or stance == nil then
		return
	end

	if
		Vars.net:server()
		and not allowAction(player, ActionType.commandUnits, function(action)
			action.unitIDs = unitIds
		end)
	then
		invalid(player, "Player cannot command units.")
	end

	for _, id in unitIds do
		local unit: any = Groups.unit:getByID(id)
		local ai: any = if unit ~= nil and unit.team == player.team then unit.controller else nil
		if CommandAI.instanceOf(ai) then
			if stance == UnitStance.stop then --not a real stance, just cancels orders
				ai:clearCommands()
			elseif unit.type:allowStance(unit, stance) then
				--if toggle is not allowed, the stance will always be set to true when pressed
				ai:setStance(stance, not stance.toggle or enable)
			end
			unit.lastCommanded = player:coloredName()
		end
	end
end

function InputHandler.commandBuilding(player: any?, buildings: { number }, target: any?)
	if player == nil or target == nil then
		return
	end

	if
		Vars.net:server()
		and not allowAction(player, ActionType.commandBuilding, function(action)
			action.buildingPositions = buildings
		end)
	then
		invalid(player, "Player cannot command buildings.")
	end

	for _, pos in buildings do
		local build: any = Vars.world:build(pos)

		if build == nil or build.team ~= player.team or not build:isCommandable() then
			continue
		end

		build:onCommand(target)
		build:updateLastAccess(player)

		if not Vars.state:isPaused() and player == Vars.player then
			Fx.moveCommand:at(target)
		end

		Events.fire(EventType.BuildingCommandEvent.new(player, build, target))
	end
end

function InputHandler.requestItem(player: any?, build: any?, item: any, amount: number)
	if
		player == nil
		or build == nil
		or not build:interactable(player.team)
		or not player:within(build, itemTransferRange)
		or player:dead()
		or amount <= 0
	then
		return
	end

	if
		Vars.net:server()
		and (
			not Units.canInteract(player, build)
			or not allowAction(player, ActionType.withdrawItem, build.tile, function(action)
				action.item = item
				action.itemAmount = amount
			end)
		)
	then
		invalid(player, "Player cannot request items.")
	end

	Call.takeItems(build, item, math.min(player:unit():maxAccepted(item), amount), player:unit())
	Events.fire(EventType.WithdrawEvent.new(build, player, item, amount))
end

function InputHandler.transferInventory(player: any?, build: any?)
	if
		player == nil
		or build == nil
		or not player:within(build, itemTransferRange)
		or build.items == nil
		or player:dead()
		or not build:allowDeposit()
	then
		return
	end

	if
		Vars.net:server()
		and (
			player:unit().stack.amount <= 0
			or not Units.canInteract(player, build)
			--to avoid rejecting deposit packets that happen to overlap due to packet speed differences, the actual cap is double the cooldown with 2 deposits.
			or (not player:isLocal() and not player.itemDepositRate:allow(
				Num.toInt(f32(f32(Vars.state.rules.itemDepositCooldown * 1000) * 2)),
				2
			))
			or not allowAction(player, ActionType.depositItem, build.tile, function(action)
				action.itemAmount = player:unit().stack.amount
				action.item = player:unit():item()
			end)
		)
	then
		invalid(player, "Player cannot transfer an item.")
	end

	local unit = player:unit()
	local item = unit:item()
	local accepted = build:acceptStack(item, unit.stack.amount, unit)

	Call.transferItemTo(unit, item, accepted, unit.x, unit.y, build)

	Events.fire(EventType.DepositEvent.new(build, player, item, accepted))
end

function InputHandler.removeQueueBlock(x: number, y: number, breaking: boolean)
	if not Vars.player:dead() then
		Vars.player:unit():removeBuild(x, y, breaking)
	end
end

function InputHandler.requestUnitPayload(player: any?, target: any?)
	if player == nil or not is(player:unit(), "PayloadComp") or target == nil then
		return
	end

	local unit = player:unit()

	if
		target:isAI()
		and target:isGrounded()
		and unit:canPickup(target)
		and target:within(unit, f32(f32(unit.type.hitSize * 2) + f32(target.type.hitSize * 2)))
	then
		Call.pickedUnitPayload(unit, target)
	end
end

function InputHandler.requestBuildPayload(player: any?, build: any?)
	if player == nil or not is(player:unit(), "PayloadComp") or build == nil then
		return
	end

	local unit = player:unit()

	if not unit:within(build, f32(f32(tilesize * build.block.size * f32(1.2)) + tilesize * 5)) then
		return
	end

	if
		Vars.net:server()
		and not allowAction(player, ActionType.pickupBlock, build.tile, function(action)
			action.unit = unit
		end)
	then
		invalid(player, "Player cannot pick up a block.")
	end

	if Vars.state.teams:canInteract(unit.team, build.team) then
		--pick up block's payload
		local current = build:getPayload()
		if current ~= nil and unit:canPickupPayload(current) then
			Call.pickedBuildPayload(unit, build, false)
			--pick up whole building directly
		elseif
			build.block.buildVisibility ~= BuildVisibility.hidden
			and build:canPickup()
			and unit:canPickup(build)
		then
			Call.pickedBuildPayload(unit, build, true)
		end
	end
end

function InputHandler.pickedUnitPayload(unit: any?, target: any?)
	if target ~= nil and is(unit, "PayloadComp") then
		(unit :: any):pickup(target)
	elseif target ~= nil then
		target:remove()
	end
end

-- Sounds.payloadPickup.at(unit, Mathf.random(0.9f, 1.1f))
local function pickupSound()
	Mathf.random(f32(0.9), f32(1.1))
end

function InputHandler.pickedBuildPayload(unit: any?, build: any?, onGround: boolean)
	if build ~= nil and is(unit, "PayloadComp") then
		local pay: any = unit
		if onGround then
			if build.block.buildVisibility ~= BuildVisibility.hidden and build:canPickup() and pay:canPickup(build) then
				pay:pickup(build)
			else
				pickupSound()
				Fx.unitPickup:at(build)
				build.tile:remove()
			end
		else
			local current = build:getPayload()
			if current ~= nil and pay:canPickupPayload(current) then
				local taken = build:takePayload()
				if taken ~= nil then
					pickupSound()
					pay:addPayload(taken)
					Fx.unitPickup:at(build)
				end
			end
		end
	elseif build ~= nil and onGround then
		pickupSound()
		Fx.unitPickup:at(build)
		build.tile:remove()
	end
end

function InputHandler.requestDropPayload(player: any?, x: number, y: number)
	if player == nil or Vars.net:client() or player:dead() then
		return
	end

	local pay = player:unit()

	if pay.payloads:isEmpty() then
		return
	end

	if
		Vars.net:server()
		and not allowAction(player, ActionType.dropPayload, player:unit():tileOn(), function(action)
			action.payload = pay.payloads:peek()
		end)
	then
		invalid(player, "Player cannot drop a payload.")
	end

	--apply margin of error
	Tmp.v1:set(x, y):sub(pay):limit(tilesize * 4):add(pay)
	local cx, cy = Tmp.v1.x, Tmp.v1.y

	Call.payloadDropped(player:unit(), cx, cy)
end

function InputHandler.payloadDropped(unit: any?, x: number, y: number)
	if is(unit, "PayloadComp") then
		local pay: any = unit
		local prevx, prevy = pay.x, pay.y
		pay:set(x, y)
		pay:dropLastPayload()
		pay:set(prevx, prevy)
	end
end

function InputHandler.unitEnteredPayload(unit: any?, build: any?)
	if unit == nil or build == nil or unit.team ~= build.team then
		return
	end

	unit:remove()

	--reset the enter command
	local ai: any = unit.controller
	if CommandAI.instanceOf(ai) and ai.commandField == UnitCommand.enterPayloadCommand then
		ai:clearCommands()
		ai.commandField = UnitCommand.moveCommand
	end

	--clear removed state of unit so it can be synced
	if Vars.net:client() then
		notPorted("netClient")
	end

	local unitPay = UnitPayload.new(unit)

	if build:acceptPayload(build, unitPay) then
		Fx.unitDrop:at(build)
		build:handlePayload(build, unitPay)
	end
end

function InputHandler.dropItem(player: any?, angle: number)
	if player == nil or player:unit() == nil then
		return
	end

	if Vars.net:server() and player:unit().stack.amount <= 0 then
		invalid(player, "Player cannot drop an item.")
	end

	local unit = player:unit()
	Fx.dropItem:at(unit.x, unit.y, angle, Color.white, unit:item())
	unit:clearItem()
end

function InputHandler.rotateBlock(player: any?, build: any?, direction: boolean)
	if build == nil then
		return
	end

	if
		Vars.net:server()
		and (
			not Units.canInteract(player, build)
			or not allowAction(player, ActionType.rotate, build.tile, function(action)
				action.rotation = Mathf.modInt(build.rotation + Mathf.signBool(direction), 4)
			end)
		)
	then
		invalid(player, "Player cannot rotate a block.")
	end

	if player ~= nil then
		build:updateLastAccess(player)
	end
	local previous = build.rotation
	build.rotation = Mathf.modInt(build.rotation + Mathf.signBool(direction), 4)
	build:updateProximity()
	build:noSleep()
	Fx.rotateBlock:at(build.x, build.y, build.block.size)
	if not Vars.headless then
		-- Sounds.blockRotate's pitch
		Mathf.range(f32(0.1))
	end
	Events.fire(EventType.BuildRotateEvent.new(build, if player == nil then nil else player:unit(), previous))
end

function InputHandler.tileConfig(player: any, build: any?, value: any?)
	if build == nil and Vars.net:server() then
		invalid(player, "building is null")
	end
	if build == nil then
		return
	end

	if
		Vars.net:server()
		and (
			not Units.canInteract(player, build)
			or not allowAction(player, ActionType.configure, build.tile, function(action)
				action.config = value
			end)
		)
	then
		if player.con ~= nil then
			--undo the config on the client
			player.con:send({ call = "tileConfig", player = player, build = build, value = build:config() }, true)
		end

		if not player:isLocal() then
			invalid(player, "Player cannot configure a tile.")
		else
			return
		end
	end
	if player ~= nil then
		build:updateLastAccess(player)
	end
	build:configured(if player == nil or player:dead() then nil else player:unit(), value)
	Events.fire(EventType.ConfigEvent.new(build, player, value))
end

--only useful for servers or local mods, and is not replicated across clients
--uses unreliable packets due to high frequency
function InputHandler.tileTap(player: any?, tile: any?)
	if tile == nil then
		return
	end

	Events.fire(EventType.TapEvent.new(player, tile))
end

function InputHandler.buildingControlSelect(player: any?, build: any?)
	if player == nil or build == nil or player:dead() then
		return
	end

	--make sure player is allowed to control the building
	if
		Vars.net:server()
		and (
			(not Vars.state.rules.possessionAllowed and player:bestCore() ~= build)
			or not allowAction(player, ActionType.buildSelect, function(action)
				action.tile = build.tile
			end)
		)
	then
		invalid(player, "Player cannot control a building.")
	end

	if player.team == build.team and build:canControlSelect(player:unit()) then
		local before = player:unit()

		Call.unitBuildingControlSelect(player:unit(), build)

		if not before.dead and before.spawnedByCore and not before:isPlayer() then
			Call.unitDespawn(before)
		end
	end
end

function InputHandler.unitBuildingControlSelect(unit: any?, build: any)
	if unit == nil or unit.dead then
		return
	end

	--client skips checks to prevent ghost units
	if unit.team == build.team and (Vars.net:client() or build:canControlSelect(unit)) then
		build:onControlSelect(unit)
	end
end

function InputHandler.unitControl(player: any?, unit: any?)
	if player == nil then
		return
	end

	--make sure player is allowed to control the unit
	if
		Vars.net:server()
		and (
			not Vars.state.rules.possessionAllowed
			or not allowAction(player, ActionType.control, function(action)
				action.unit = unit
			end)
		)
	then
		invalid(player, "Player cannot control a unit.")
	end

	--clear player unit when they possess a core
	if unit == nil then --just clear the unit (is this used?)
		player:clearUnit()
		--make sure it's AI controlled, so players can't overwrite each other
	elseif unit:isAI() and unit.team == player.team and not unit.dead and unit:playerControllable() then
		if Vars.net:client() and player:isLocal() then
			player.justSwitchFrom = player:unit()
			player.justSwitchTo = unit
		end

		--TODO range check for docking?
		local before = player:unit()

		player:setUnit(unit)

		if before ~= nil then
			if before.spawnedByCore then
				unit.dockedType = before.type
			elseif before.dockedType ~= nil and before.dockedType.coreUnitDock then
				--direct dock transfer???
				unit.dockedType = before.dockedType
			end

			if before.spawnedByCore and not before:isPlayer() then
				Call.unitDespawn(before)
			end
		end

		Time.run(Fx.unitSpirit.lifetime, function()
			Fx.unitControl:at(unit.x, unit.y, 0, unit)
		end)
		if not player:dead() then
			Fx.unitSpirit:at(player.x, player.y, 0, unit)
		end
	elseif Vars.net:server() then
		--reject forwarding the packet if the unit was dead, AI or team
		invalid(player, "Player attempted to control invalid unit.")
	end

	Events.fire(EventType.UnitControlEvent.new(player, unit))
end

function InputHandler.unitClear(player: any?)
	if player == nil then
		return
	end

	--make sure player is allowed to control the building
	if Vars.net:server() and not allowAction(player, ActionType.respawn, function(_action) end) then
		invalid(player, "Player cannot respawn.")
	end

	if not player:dead() and not player:unit().spawnedByCore then
		local docked = player:unit().dockedType

		--get best core unit type as approximation
		if docked == nil then
			local closest = player:bestCore()
			if closest ~= nil then
				docked = closest.block.unitType
			end
		end

		--respawn if necessary
		if docked ~= nil and docked.coreUnitDock then
			--TODO animation, etc
			Fx.spawn:at(player)

			if not Vars.net:client() then
				local unit = docked:create(player.team)
				unit:set(player:unit())
				--translate backwards so it doesn't spawn stuck in the unit
				if player:unit():isFlying() and unit.type.flying then
					Tmp.v1:trns(
						f32(player:unit().rotation + 180),
						f32(f32(player:unit().hitSize / 2) + f32(unit.hitSize / 2))
					)
					unit.x = f32(unit.x + Tmp.v1.x)
					unit.y = f32(unit.y + Tmp.v1.y)
				end
				unit.rotation = player:unit().rotation
				--unit.impulse(0f, -3f);
				--TODO should there be an impulse?
				unit:setController(player)
				unit.spawnedByCore = true
				unit:add()
			end

			--skip standard respawn code
			return
		end
	end
	--should only get to this code if docking failed or this isn't a docking unit

	--problem: this gets called on both ends. it shouldn't be.
	Fx.spawn:at(player)
	player:clearUnit()
	player:checkSpawn()
	player.deathTimer = deathDelay + 1 --for instant respawn
end

-- In the interest of preserving compatibility, this implementation replaces Eachable with its own methods, and requires
-- blocks to cast it to use it properly. It's a massive hack.
local QueryEachable = {}
QueryEachable.__index = QueryEachable
InputHandler.QueryEachable = QueryEachable

export type QueryEachable = typeof(setmetatable({} :: { tree: any, fallback: { any } }, QueryEachable))

function QueryEachable.new(tree: any, fallback: { any }): QueryEachable
	return setmetatable({ tree = tree, fallback = fallback }, QueryEachable)
end

--you're not supposed to use this method anymore
function QueryEachable.each(_self: QueryEachable, _cons: (any) -> ()) end

function QueryEachable.find(self: QueryEachable, x: number, y: number, a: any, b: any?): any
	local size: number, check: any = a, b
	if check == nil then
		size, check = 1, a
	end
	if self.tree ~= nil then
		local plan = self.tree:find(
			x * tilesize - tilesize / 2 * size,
			y * tilesize - tilesize / 2 * size,
			size * tilesize,
			size * tilesize,
			check
		)
		if plan ~= nil then
			return plan
		end
	end
	for _, fallback in self.fallback do
		local result = fallback:find(check)
		if result ~= nil then
			return result
		end
	end
	return nil
end

function QueryEachable.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == QueryEachable
end

return InputHandler
