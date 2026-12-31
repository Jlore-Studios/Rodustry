--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/InputHandler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: names that clash are renamed, a rejected action is an error, answers about plans are kept (KeptPlans), and a save that is being written hears whom a unit gave or took items (Idle.handed).

-- A player's input: what they place, configure and command. The remote methods are what a player, a processor or the AI
-- asks of the game; gen/Call runs them.
--
-- The translation:
-- - An int[] of ids or positions is a Luau array.
-- - The player's getters that share a field's name are the entities' (docs/ENTITY_COMPONENTS.md): player.team and
--   player.unit fields, as unit.team is, player:dead() a method, and player.unit(unit) is player:setUnit(unit).
-- - What a hosted game rejects throws upstream's ValidateException, an error whose value is one.
-- - A rejected config's undo is the packet gen/Call describes: the method's name, and the arguments by theirs.
-- - QueryEachable's fallback is varargs in Java, and an array here. Its two finds are one, told apart by whether a size
--   comes before the check.
-- - A handler is a class: DesktopInput's and MobileInput's metatable is InputHandler, and they call construct(self).
-- - Renames: the field allPlans is allPlansField. removeSelection(x1, y1, x2, y2, maxLength) keeps its name, and the one
--   with a boolean flush is removeSelectionBool. tryStopMine(Tile), whose tile can be null, is tryStopMineTile.
-- - Binding loads with the first handler: in Java, using QueryEachable, a class inside this one, doesn't initialize this
--   one either.
-- - A gesture's touchDown is touchDownGesture. InputProcessor's keeps the name, and Java tells them apart by their floats.
-- - controlGroups is from 1, and has nil where Java's array has null. Its n is its length.
--
-- - Drawing works in doubles, as Draw's header says, but for what a rectangle's test decides.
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
local Sounds = require("../gen/Sounds")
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
local AIController = require("../entities/units/AIController")
local Angles = require("../arc/math/Angles")
local Build = require("../world/Build")
local BuildPlan = require("../entities/units/BuildPlan")
local ChainedBuilding = require("../world/blocks/distribution/ChainedBuilding")
local ConstructBlock = require("../world/blocks/ConstructBlock")
local ControlBlock = require("../world/blocks/ControlBlock")
local Block: any = require("../world/Block")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Drawf: any = require("../graphics/Drawf")
local Fill = require("../arc/graphics/g2d/Fill")
local Geometry = require("../arc/math/geom/Geometry")
local Fonts = require("../ui/Fonts")
local GestureDetector: any = require("../arc/input/GestureDetector")
local Icon = require("../gen/Icon")
local Idle = require("../entities/Idle")
local InputProcessor: any = require("../arc/input/InputProcessor")
local IntSeq = require("../arc/struct/IntSeq")
local IntSet = require("../arc/struct/IntSet")
local Interval = require("../arc/util/Interval")
local KeptPlans = require("./KeptPlans")
local Layer = require("../graphics/Layer")
local Lines = require("../arc/graphics/g2d/Lines")
local LogicAI = require("../ai/types/LogicAI")
local Obj = require("../java/Obj")
local Pal = require("../graphics/Pal")
local Placement = require("./Placement")
local QuadTree = require("../arc/math/geom/QuadTree")
local Queue = require("../arc/struct/Queue")
local Rect = require("../arc/math/geom/Rect")
local Team = require("../game/Team")
local Tile = require("../world/Tile")
local Touchable = require("../arc/scene/event/Touchable")
local UnitTypes = require("../content/UnitTypes")
local WidgetGroup: any = require("../arc/scene/ui/layout/WidgetGroup")
local World = require("../core/World")

local ActionType = Administration.ActionType
local f32 = Num.f32
local tilesize = Vars.tilesize
local itemTransferRange, maxPingTextLength = Vars.itemTransferRange, Vars.maxPingTextLength
-- Player.deathDelay
local deathDelay = 60

local unitSelectRadScl = 1

local InputHandler: any = {}
InputHandler.__index = InputHandler

-- not sure where else to put this - maps unique commands based on position to a list of units that will be turned into a
-- unit group
local queuedCommands = ObjectMap.new()
InputHandler.queuedCommands = queuedCommands

local stancesOut = Seq.new()
local removedPlans = IntSeq.new()
local intSet = IntSet.new()
-- Maximum line length.
local maxLength = 100
InputHandler.maxLength = maxLength
local r1, r2 = Rect.new(), Rect.new()
local tmpUnits = Seq.new(false)
local tmpBuildings = Seq.new(false)

local function is(x: any, name: string): boolean
	return EntityProcess.is(x, name)
end

-- netServer.admins.allowAction(player, type, setter) and allowAction(player, type, tile, setter)
local function allowAction(player: any, type_: any, ...: any): boolean
	return Vars.netServer.admins:allowAction(player, type_, ...)
end

local function invalid(player: any, text: string): never
	error(ValidateException.new(player, text), 0)
end

local QueryEachable = {}
QueryEachable.__index = QueryEachable
InputHandler.QueryEachable = QueryEachable

export type QueryEachable = typeof(setmetatable(
	{} :: { tree: any, fallback: { any }, handler: any?, kept: any? },
	QueryEachable
))

-- Loading a key binding reads the settings, which a handler has and a server's remote methods and QueryEachable may not.
local function binding(): any
	return (require :: any)("./Binding")
end

function InputHandler.construct(self: any)
	if InputHandler.controlGroupBindings == nil then
		local Binding = binding()
		local controlGroupBindings: { any } = {}
		for i = 1, 10 do
			controlGroupBindings[i] = Binding[string.format("blockSelect%02d", i)]
		end
		InputHandler.controlGroupBindings = controlGroupBindings
	end

	-- If true, there is a cutscene currently occurring in logic.
	self.logicCutscene = false
	self.logicHideHud = false
	self.logicCamPan = Vec2.new()
	self.logicCamSpeed = f32(0.1)
	self.logicCutsceneZoom = -1

	-- If any of these functions return true, input is locked.
	self.inputLocks = Seq.with(function(): boolean
		return Vars.renderer:isCutscene()
	end, function(): boolean
		return self.logicCutscene
	end)
	self.controlInterval = Interval.new()
	self.block = nil
	self.overrideLineRotation = false
	self.rotation = 1
	self.droppingItem = false
	self.itemDepositCooldown = 0
	self.uiGroup = nil
	self.isBuilding, self.buildWasAutoPaused, self.wasShooting = true, false, false
	self.controlledType = nil
	self.recentRespawnTimer = 0

	self.lastSchematic = nil
	self.detector = nil
	self.line = { x = 0, y = 0, rotation = 0, last = false }
	self.resultplan = nil
	self.bplan = BuildPlan.new()
	self.linePlans = Seq.new()
	self.selectPlans = Seq.new()
	self.lastPlans = Queue.new()
	self.lastUnit = nil
	self.spectating = nil

	--for RTS controls
	self.selectedUnits = Seq.new()
	self.commandBuildings = Seq.new(false)
	self.commandMode = false
	self.commandRect = false
	self.tappedOne = false
	self.commandRectX, self.commandRectY = 0, 0
	-- Groups of units saved to different hotkeys
	self.controlGroups = { n = #InputHandler.controlGroupBindings }

	self.plansOut = Seq.new()
	self.playerPlanTree = QuadTree.new(Rect.new())
	self.selectPlanTree = QuadTree.new(Rect.new())
	-- what is known of the plans, from one picture to the next
	self.keptPlans = KeptPlans.new(self)

	self.group = WidgetGroup.new()
	self.group.touchableField = Touchable.childrenOnly
	-- the ui, which a server's remote methods do without
	self.inv = (require("../ui/fragments/BlockInventoryFragment") :: any).new()
	self.config = (require("../ui/fragments/BlockConfigFragment") :: any).new()
	self.planConfig = (require("../ui/fragments/PlanConfigFragment") :: any).new()

	self.overlappingPlan = nil
	self.overlappingPlayer = nil

	self:createPlanLists()

	Events.on(EventType.UnitDestroyEvent, function(e: any)
		if
			e.unit ~= nil
			and e.unit:isPlayer()
			and e.unit:getPlayer():isLocal()
			and e.unit.type.weapons:containsBoolf(function(w: any): boolean
				return w.bullet.killShooter
			end)
		then
			Vars.player.shooting = false
		end
	end)

	Events.on(EventType.WorldLoadEvent, function()
		self:initQuadtrees()
	end)

	Events.on(EventType.ResetEvent, function()
		self:reset()
	end)
end

function InputHandler.initQuadtrees(self: any)
	self.playerPlanTree = QuadTree.new(Rect.new(0, 0, Vars.world:unitWidth(), Vars.world:unitHeight()))
	self.selectPlanTree = QuadTree.new(Rect.new(0, 0, Vars.world:unitWidth(), Vars.world:unitHeight()))
	self:createPlanLists()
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
	Idle.handed(build)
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
		Idle.handed(build)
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
	-- Upstream looks through all of the positions for each plan.
	local removed: { [number]: boolean } = {}
	for _, pos in positions do
		removed[pos] = true
	end
	while it:hasNext() do
		local plan = it:next()

		if removed[Point2.pack(plan.x, plan.y)] then
			plan.removed = true
			it:remove()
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

	Call.takeItems(build, item, math.min(player.unit:maxAccepted(item), amount), player.unit)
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
			player.unit.stack.amount <= 0
			or not Units.canInteract(player, build)
			--to avoid rejecting deposit packets that happen to overlap due to packet speed differences, the actual cap is double the cooldown with 2 deposits.
			or (not player:isLocal() and not player.itemDepositRate:allow(
				Num.toInt(f32(f32(Vars.state.rules.itemDepositCooldown * 1000) * 2)),
				2
			))
			or not allowAction(player, ActionType.depositItem, build.tile, function(action)
				action.itemAmount = player.unit.stack.amount
				action.item = player.unit:item()
			end)
		)
	then
		invalid(player, "Player cannot transfer an item.")
	end

	local unit = player.unit
	local item = unit:item()
	local accepted = build:acceptStack(item, unit.stack.amount, unit)

	Call.transferItemTo(unit, item, accepted, unit.x, unit.y, build)

	Events.fire(EventType.DepositEvent.new(build, player, item, accepted))
end

function InputHandler.removeQueueBlock(x: number, y: number, breaking: boolean)
	if not Vars.player:dead() then
		Vars.player.unit:removeBuild(x, y, breaking)
	end
end

function InputHandler.requestUnitPayload(player: any?, target: any?)
	if player == nil or not is(player.unit, "PayloadComp") or target == nil then
		return
	end

	local unit = player.unit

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
	if player == nil or not is(player.unit, "PayloadComp") or build == nil then
		return
	end

	local unit = player.unit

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

-- Upstream's client fails here where it doesn't know the unit, and that ends its connection: an enemy's in the fog, say.
local function pickupSound(unit: any?)
	if unit ~= nil then
		Sounds.payloadPickup:at(unit, Mathf.random(f32(0.9), f32(1.1)))
	end
end

function InputHandler.pickedBuildPayload(unit: any?, build: any?, onGround: boolean)
	if build ~= nil and is(unit, "PayloadComp") then
		local pay: any = unit
		if onGround then
			if build.block.buildVisibility ~= BuildVisibility.hidden and build:canPickup() and pay:canPickup(build) then
				pay:pickup(build)
			else
				pickupSound(unit)
				Fx.unitPickup:at(build)
				build.tile:remove()
			end
		else
			local current = build:getPayload()
			if current ~= nil and pay:canPickupPayload(current) then
				local taken = build:takePayload()
				if taken ~= nil then
					pickupSound(unit)
					pay:addPayload(taken)
					Fx.unitPickup:at(build)
				end
			end
		end
	elseif build ~= nil and onGround then
		pickupSound(unit)
		Fx.unitPickup:at(build)
		build.tile:remove()
	end
end

function InputHandler.requestDropPayload(player: any?, x: number, y: number)
	if player == nil or Vars.net:client() or player:dead() then
		return
	end

	local pay = player.unit

	if pay.payloads:isEmpty() then
		return
	end

	if
		Vars.net:server()
		and not allowAction(player, ActionType.dropPayload, player.unit:tileOn(), function(action)
			action.payload = pay.payloads:peek()
		end)
	then
		invalid(player, "Player cannot drop a payload.")
	end

	--apply margin of error
	Tmp.v1:set(x, y):sub(pay):limit(tilesize * 4):add(pay)
	local cx, cy = Tmp.v1.x, Tmp.v1.y

	Call.payloadDropped(player.unit, cx, cy)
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
		(Vars :: any).netClient:clearRemovedEntity(unit.id)
	end

	local unitPay = UnitPayload.new(unit)

	if build:acceptPayload(build, unitPay) then
		Fx.unitDrop:at(build)
		build:handlePayload(build, unitPay)
	end
end

function InputHandler.dropItem(player: any?, angle: number)
	if player == nil or player.unit == nil then
		return
	end

	if Vars.net:server() and player.unit.stack.amount <= 0 then
		invalid(player, "Player cannot drop an item.")
	end

	local unit = player.unit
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
		Sounds.blockRotate:at(build, f32(1 + Mathf.range(f32(0.1))), 1)
	end
	Events.fire(EventType.BuildRotateEvent.new(build, if player == nil then nil else player.unit, previous))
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
	build:configured(if player == nil or player:dead() then nil else player.unit, value)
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

	if player.team == build.team and build:canControlSelect(player.unit) then
		local before = player.unit

		Call.unitBuildingControlSelect(player.unit, build)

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
			player.justSwitchFrom = player.unit
			player.justSwitchTo = unit
		end

		--TODO range check for docking?
		local before = player.unit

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

	if not player:dead() and not player.unit.spawnedByCore then
		local docked = player.unit.dockedType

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
				unit:set(player.unit)
				--translate backwards so it doesn't spawn stuck in the unit
				if player.unit:isFlying() and unit.type.flying then
					Tmp.v1:trns(
						f32(player.unit.rotation + 180),
						f32(f32(player.unit.hitSize / 2) + f32(unit.hitSize / 2))
					)
					unit.x = f32(unit.x + Tmp.v1.x)
					unit.y = f32(unit.y + Tmp.v1.y)
				end
				unit.rotation = player.unit.rotation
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

function InputHandler.createPlanLists(self: any)
	local all: any = QueryEachable.new(self.playerPlanTree, { self.linePlans })
	all.handler = self
	all.kept = self.keptPlans
	self.allPlansField = all
	self.allSelectLines = QueryEachable.new(nil, { self.selectPlans, self.linePlans })
	self.allRenderPlansConfig = QueryEachable.new(self.playerPlanTree, { self.selectPlans })
end

-- A part of upstream's update(), which fills the tree in every frame.
function InputHandler.updatePlanTree(self: any)
	local player, kept = Vars.player, self.keptPlans
	if kept:changed(kept.queue, self.playerPlanTree, if player:dead() then nil else player.unit.plans) then
		self.playerPlanTree:clear()
		if not player:dead() then
			player.unit.plans:each(function(plan: any)
				self.playerPlanTree:insert(plan)
			end)
		end
		kept:doubt()
	end
end

function InputHandler.updateSelectQuadtree(self: any)
	local kept = self.keptPlans
	if kept:changed(kept.hand, self.selectPlanTree, self.selectPlans) then
		self.selectPlanTree:fill(self.selectPlans)
		kept:doubt()
	end
end

-- Adds an input lock; if this function returns true, input is locked. Used for mod 'cutscenes' or custom camera panning.
function InputHandler.addLock(self: any, lock: () -> boolean)
	self.inputLocks:add(lock)
end

-- Returns whether most input is locked, for 'cutscenes'
function InputHandler.locked(self: any): boolean
	return self.inputLocks:containsBoolf(function(lock: any): boolean
		return lock()
	end)
end

function InputHandler.allPlans(self: any): any
	return self.allPlansField
end

function InputHandler.isUsingSchematic(self: any): boolean
	return not self.selectPlans:isEmpty()
end

function InputHandler.spectate(self: any, unit: any)
	self.spectating = unit
	Core.camera.position:set(unit)
end

function InputHandler.reset(self: any)
	self.logicCutscene = false
	self.logicHideHud = false
	self.commandBuildings:clear()
	self.selectedUnits:clear()
	self.itemDepositCooldown = 0
	table.clear(self.controlGroups)
	self.controlGroups.n = #InputHandler.controlGroupBindings
	self.lastUnit = nil
	self.lastPlans:clear()
	Vars.player.shooting = false
	Vars.player.pingTime = 0
end

function InputHandler.getSyncedPlans(self: any, out: any)
	for _, plan in self.lastPlans do
		if not plan.breaking then
			out:add(plan)
		end
	end
end

function InputHandler.update(self: any)
	local player = Vars.player
	if self.spectating ~= nil and (not self.spectating:isValid() or self.spectating.team ~= player.team) then
		self.spectating = nil
	end

	if self.logicCutscene and not Vars.renderer:isCutscene() then
		Core.camera.position:lerpDelta(self.logicCamPan, self.logicCamSpeed)
	else
		self.logicCutsceneZoom = -1
	end

	self.itemDepositCooldown = f32(self.itemDepositCooldown - f32(Time.delta / 60))

	self.commandBuildings:removeAll(function(b: any): boolean
		return not b:isValid() or not b:isCommandable() or b.team ~= player.team
	end)

	if not self.commandMode then
		self.commandRect = false
	end

	local lastPlans = self.lastPlans
	if player:isBuilder() then
		local playerPlans = player.unit.plans
		if player.unit ~= self.lastUnit and playerPlans.size <= 1 then
			playerPlans:ensureCapacity(lastPlans.size)
			for _, plan in lastPlans do
				playerPlans:addLast(plan)
			end
		end
		if
			lastPlans.size ~= playerPlans.size
			or (lastPlans.size > 0 and playerPlans.size > 0 and lastPlans:first() ~= playerPlans:first())
		then
			lastPlans:clear()
			for _, plan in playerPlans do
				lastPlans:addLast(plan)
			end
		end
	end

	self.lastUnit = player.unit

	self:updatePlanTree()

	player.typing = Vars.ui.chatfrag:shown()

	if player:dead() then
		self.droppingItem = false
	end

	if player:isBuilder() then
		player.unit.updateBuilding = self.isBuilding
	end

	--you don't want selected blocks while locked, looks weird
	if self:locked() then
		self.block = nil
	end

	player.selectedBlock = self.block
	player.selectedRotation = self.rotation

	self.wasShooting = player.shooting

	--only reset the controlled type and control a unit after the timer runs out
	--essentially, this means the client waits for ~1 second after controlling something before trying to control something
	--else automatically
	if not player:dead() then
		self.recentRespawnTimer = f32(self.recentRespawnTimer - f32(Time.delta / 70))
		if self.recentRespawnTimer <= 0 and player.justSwitchFrom ~= player.unit then
			self.controlledType = player.unit.type
		end
	end

	if self.controlledType ~= nil and player:dead() and self.controlledType.playerControllable then
		local unit = Units.closest(player.team, player.x, player.y, function(u: any): boolean
			return not u:isPlayer() and u.type == self.controlledType and u:playerControllable() and not u.dead
		end)

		if unit ~= nil then
			--only trying controlling once a second to prevent packet spam
			if not Vars.net:client() or self.controlInterval:get(0, 70) then
				self.recentRespawnTimer = 1
				Call.unitControl(player, unit)
			end
		end
	end
end

function InputHandler.checkUnit(self: any)
	local player = Vars.player
	if self.controlledType ~= nil and self.controlledType.playerControllable then
		local unit = Units.closest(player.team, player.x, player.y, function(u: any): boolean
			return not u:isPlayer() and u.type == self.controlledType and not u.dead
		end)
		if unit == nil and self.controlledType == UnitTypes.block then
			local cont = Vars.world:buildWorld(player.x, player.y)
			unit = if cont ~= nil and cont[ControlBlock] and cont:canControl() then cont:unit() else nil
		end

		if unit ~= nil then
			if Vars.net:client() then
				Call.unitControl(player, unit)
			else
				unit:setController(player)
			end
		end
	end
end

function InputHandler.tryPickupPayload(_self: any)
	local player = Vars.player
	local unit = player.unit
	if not is(unit, "PayloadComp") then
		return
	end

	local target = Units.closest(player.team, unit.x, unit.y, f32(unit.type.hitSize * 2), function(u: any): boolean
		return u:isAI() and u:isGrounded() and unit:canPickup(u) and u:within(unit, f32(u.hitSize + unit.hitSize))
	end)
	if target ~= nil then
		Call.requestUnitPayload(player, target)
	else
		local build = Vars.world:buildWorld(unit.x, unit.y)
		if build == nil then
			return
		end
		local current = build:getPayload()

		if
			Vars.state.teams:canInteract(unit.team, build.team)
			and (
				(current ~= nil and unit:canPickupPayload(current))
				or (
					build.block.buildVisibility ~= BuildVisibility.hidden
					and build:canPickup()
					and unit:canPickup(build)
				)
			)
		then
			Call.requestBuildPayload(player, build)
		end
	end
end

function InputHandler.tryDropPayload(_self: any)
	local player = Vars.player
	local unit = player.unit
	if not is(unit, "PayloadComp") or not unit:canDropPayload() then
		return
	end

	Call.requestDropPayload(player, player.x, player.y)
end

function InputHandler.getMouseX(_self: any): number
	return Core.input:mouseX()
end

function InputHandler.getMouseY(_self: any): number
	return Core.input:mouseY()
end

function InputHandler.buildPlacementUI(_self: any, _table: any) end

function InputHandler.buildUI(_self: any, _group: any) end

function InputHandler.updateState(self: any)
	if Vars.state:isMenu() then
		self.controlledType = nil
		self.logicCutscene = false
		self.config:forceHide()
		self.commandMode, self.commandRect = false, false
	end
end

--TODO when shift is held? ctrl?
function InputHandler.multiUnitSelect(_self: any): boolean
	return false
end

function InputHandler.selectUnitsRect(self: any)
	if self.commandMode and self.commandRect then
		if not self.tappedOne then
			local x, y = self.commandRectX, self.commandRectY
			local units =
				self:selectedCommandUnits(x, y, f32(Core.input:mouseWorldX() - x), f32(Core.input:mouseWorldY() - y))
			if self:multiUnitSelect() then
				--tiny brain method of unique addition
				self.selectedUnits:removeAll(units)
			else
				--nothing selected, clear units
				self.selectedUnits:clear()
			end
			self.commandBuildings:clear()

			self.selectedUnits:addAll(units)
			if self.selectedUnits:isEmpty() then
				self.commandBuildings:addAll(
					self:selectedCommandBuildings(
						x,
						y,
						f32(Core.input:mouseWorldX() - x),
						f32(Core.input:mouseWorldY() - y)
					)
				)
			end
			Events.fire(EventType.Trigger.unitCommandChange)
		end
		self.commandRect = false
	end
end

function InputHandler.selectTypedUnits(self: any)
	if self.commandMode then
		local unit = self:selectedCommandUnit(Core.input:mouseWorldX(), Core.input:mouseWorldY())
		if unit ~= nil then
			self.selectedUnits:clear()
			local r = Core.camera:bounds(Tmp.r1)
			self.selectedUnits:addAll(self:selectedCommandUnits(r.x, r.y, r.width, r.height, function(u: any): boolean
				return u.type == unit.type
			end))
			Events.fire(EventType.Trigger.unitCommandChange)
		end
	end
end

function InputHandler.tapCommandUnit(self: any)
	if self.commandMode then
		local unit = self:selectedCommandUnit(Core.input:mouseWorldX(), Core.input:mouseWorldY())
		local build = Vars.world:buildWorld(Core.input:mouseWorldX(), Core.input:mouseWorldY())
		if unit ~= nil then
			if not self.selectedUnits:contains(unit) then
				self.selectedUnits:add(unit)
			else
				self.selectedUnits:remove(unit)
			end
			self.commandBuildings:clear()
		else
			--deselect
			self.selectedUnits:clear()

			if build ~= nil and build.team == Vars.player.team and build:isCommandable() then
				if self.commandBuildings:contains(build) then
					self.commandBuildings:remove(build)
				else
					self.commandBuildings:add(build)
				end
			else
				self.commandBuildings:clear()
			end
		end
		Events.fire(EventType.Trigger.unitCommandChange)
	end
end

function InputHandler.commandTap(self: any, screenX: number, screenY: number, queue: boolean?)
	if self.commandMode then
		--right click: move to position

		--move to location - TODO right click instead?
		local player = Vars.player
		local target = Core.input:mouseWorld(screenX, screenY):cpy()

		if self.selectedUnits.size > 0 then
			local attackBuild = Vars.world:buildWorld(target.x, target.y)
			local attackUnit = nil

			if attackBuild == nil or attackBuild.team == player.team then
				attackBuild = nil
				attackUnit = self:selectedEnemyUnit(target.x, target.y)
			end

			local ids: { number } = table.create(self.selectedUnits.size)
			for i, unit in self.selectedUnits do
				ids[i + 1] = unit.id
			end

			local maxChunkSize = 200

			if #ids > maxChunkSize then
				for i = 0, #ids - 1, maxChunkSize do
					local data = table.move(ids, i + 1, math.min(i + maxChunkSize, #ids), 1, {})
					Call.commandUnits(
						player,
						data,
						attackBuild,
						attackUnit,
						target,
						queue == true,
						i + maxChunkSize >= #ids
					)
				end
			else
				Call.commandUnits(player, ids, attackBuild, attackUnit, target, queue == true, true)
			end
		end

		if self.commandBuildings.size > 0 then
			Call.commandBuilding(
				player,
				self.commandBuildings
					:mapInt(function(b: any): number
						return b:pos()
					end)
					:toArray(),
				target
			)
		end
	end
end

function InputHandler.drawBottom(_self: any) end

function InputHandler.drawTop(_self: any) end

function InputHandler.drawOverSelect(_self: any) end

-- For a unit or a building.
function InputHandler.drawCommand(self: any, sel: any)
	if is(sel, "UnitComp") then
		Drawf.poly(
			sel.x,
			sel.y,
			6,
			sel.hitSize / unitSelectRadScl + Mathf.absin(4, 1),
			0,
			if self.selectedUnits:contains(sel) then Pal.remove else Pal.accent
		)
	else
		Drawf.poly(
			sel.x,
			sel.y,
			4,
			sel:hitSize() / 1.4 + 0.5 + Mathf.absin(4, 1),
			0,
			if self.commandBuildings:contains(sel) then Pal.remove else Pal.accent
		)
	end
end

-- drawCommanded() draws all of it in its layers, and drawCommanded(flying) the units that fly or those that don't.
function InputHandler.drawCommanded(self: any, flying: boolean?)
	if flying == nil then
		Draw.draw(Layer.plans, function()
			self:drawCommanded(true)
		end)

		Draw.draw(Layer.groundUnit - 1, function()
			self:drawCommanded(false)
		end)

		Draw.draw(Layer.overlayUI, function()
			self:drawCommandedTargets()
		end)
		return
	end

	local lineLimit = 6.5
	local sides = 6
	local alpha = 0.5

	if self.commandMode then
		--happens sometimes
		self.selectedUnits:removeAll(function(u: any): boolean
			return not u:allowCommand()
		end)

		for _, unit in self.selectedUnits do
			local controller = unit.controller
			local ai: any = if CommandAI.instanceOf(controller) then controller else nil
			local color: any = if Obj.instanceOf(controller, LogicAI) then Team.malis.color else Pal.accent

			local lastPos: any = nil

			if ai ~= nil then
				local cmd = ai:currentCommand()
				lastPos = if ai.attackTarget ~= nil then ai.attackTarget else ai.targetPos

				if (unit:isFlying() or unit.type.allowLegStep) ~= flying then
					continue
				end

				--draw target line
				if ai.targetPos ~= nil and cmd.drawTarget then
					local lineDest = if ai.attackTarget ~= nil then ai.attackTarget else ai.targetPos
					Drawf.limitLine(
						unit,
						lineDest,
						unit.hitSize / unitSelectRadScl + 1,
						lineLimit,
						color:write(Tmp.c1):aFloat(alpha)
					)

					if ai.attackTarget == nil then
						Drawf.square(lineDest:getX(), lineDest:getY(), 3.5, color:write(Tmp.c1):aFloat(alpha))

						if cmd == UnitCommand.enterPayloadCommand then
							local build = Vars.world:buildWorld(lineDest:getX(), lineDest:getY())
							if build ~= nil and build.block.acceptsUnitPayloads and build.team == unit.team then
								Drawf.selected(build, color)
							else
								Drawf.cross(lineDest:getX(), lineDest:getY(), 7, Pal.remove)
							end
						end
					end
				end
			end

			local rad = unit.hitSize / unitSelectRadScl + 1

			Fill.lightInner(
				unit.x,
				unit.y,
				sides,
				math.max(0, rad * 0.8),
				rad,
				0,
				Tmp.c3:set(color):aFloat(0),
				Tmp.c2:set(color):aFloat(0.7)
			)

			Lines.stroke(1)
			Draw.color(color)
			Lines.poly(unit.x, unit.y, sides, rad + 0.5)
			--uncomment for a dark border
			--Draw.color(Pal.gray);
			--Lines.poly(unit.x, unit.y, sides, rad + 1.5f);
			Draw.reset()

			if lastPos == nil then
				lastPos = unit
			end

			if ai ~= nil then
				--draw command queue
				if ai:currentCommand().drawTarget and ai.commandQueueField.size > 0 then
					for _, next_: any in ai.commandQueueField do
						Drawf.limitLine(lastPos, next_, lineLimit, lineLimit, color:write(Tmp.c1):aFloat(alpha))
						lastPos = next_

						if getmetatable(next_) == Vec2 then
							Drawf.square(next_.x, next_.y, 3.5, color:write(Tmp.c1):aFloat(alpha))
						else
							Drawf.target(next_:getX(), next_:getY(), 6, Pal.remove)
						end
					end
				end

				if
					ai.targetPos ~= nil
					and ai:currentCommand() == UnitCommand.loopPayloadCommand
					and is(unit, "PayloadComp")
				then
					Draw.color(color, f32(f32(0.4) + Mathf.absin(5, 0.5)))
					local region = (if unit:hasPayload() then Icon.download else Icon.upload):getRegion()
					local offset, size = 11, 8
					Draw.rect(region, ai.targetPos.x, ai.targetPos.y + offset, size, size / region:ratio())

					if ai.commandQueueField.size > 0 then
						region = (if not unit:hasPayload() then Icon.download else Icon.upload):getRegion()
						local first = ai.commandQueueField:first()
						Draw.rect(region, first:getX(), first:getY() + offset, size, size / region:ratio())
					end
					Draw.color()
				end
			end
		end

		if flying then
			local color: any = Pal.accent
			for _, commandBuild in self.commandBuildings do
				if commandBuild ~= nil then
					Drawf.square(commandBuild.x, commandBuild.y, commandBuild:hitSize() / 1.4 + 1)
					local cpos = commandBuild:getCommandPosition()

					if cpos ~= nil then
						Drawf.limitLine(
							commandBuild,
							cpos,
							commandBuild:hitSize() / 2,
							lineLimit,
							color:write(Tmp.c1):aFloat(alpha)
						)
						Drawf.square(cpos.x, cpos.y, 3.5, color:write(Tmp.c1):aFloat(alpha))
					end
				end
			end
		end
	end

	Draw.reset()
end

function InputHandler.drawCommandedTargets(self: any)
	if self.commandMode then
		for _, unit in self.selectedUnits do
			local ai: any = unit.controller
			if CommandAI.instanceOf(ai) then
				local cmd = ai:currentCommand()

				if ai.attackTarget ~= nil and cmd.drawTarget then
					Drawf.target(ai.attackTarget:getX(), ai.attackTarget:getY(), 6, Pal.remove)
				end
			end
		end
	end
end

function InputHandler.drawUnitSelection(self: any)
	if self.commandRect and self.commandMode then
		local x2, y2 = Core.input:mouseWorldX(), Core.input:mouseWorldY()
		local x, y = self.commandRectX, self.commandRectY
		local units = self:selectedCommandUnits(x, y, f32(x2 - x), f32(y2 - y))
		for _, unit in units do
			self:drawCommand(unit)
		end
		if units:isEmpty() then
			for _, build in self:selectedCommandBuildings(x, y, f32(x2 - x), f32(y2 - y)) do
				self:drawCommand(build)
			end
		end

		Draw.color(Pal.accent, 0.3)
		Fill.crect(x, y, x2 - x, y2 - y)
	end

	if self.commandMode and not self.commandRect then
		local sel = self:selectedCommandUnit(Core.input:mouseWorldX(), Core.input:mouseWorldY())

		if
			sel ~= nil
			and not (not self:multiUnitSelect() and self.selectedUnits.size == 1 and self.selectedUnits:contains(sel))
		then
			self:drawCommand(sel)
		end
	end
end

-- Draws build plans of other players.
function InputHandler.drawOtherBuildPlans(self: any)
	Tmp.v3:set(Core.input:mouseWorld())
	self.overlappingPlan = nil
	self.overlappingPlayer = nil

	Groups.player:each(function(player: any)
		local plans = player:getPreviewPlans()
		if player == Vars.player or player.team ~= Vars.player.team then
			plans:clear() --don't keep irrelevant plans around
			return
		end

		if player.previewPlanTree == nil then
			player.previewPlanTree = QuadTree.new(self.playerPlanTree.bounds)
			player.planEachable = QueryEachable.new(player.previewPlanTree, {})
		end

		if player.previewPlansDirty then
			player.previewPlansDirty = false
			--retain animation state
			for _, plan in plans do
				local prev = player.previewPlanTree:find(plan:drawx(), plan:drawy(), 1, 1, function(b: any): boolean
					return b.block == plan.block and b.x == plan.x and b.y == plan.y
				end)
				if prev ~= nil then
					plan.animScale = prev.animScale
				end
			end
			player.previewPlanTree:fill(plans)
		end

		local current = if player:isBuilder() then player.unit:buildPlan() else nil
		Core.camera:bounds(Tmp.r1)

		player.previewPlanTree:intersect(Tmp.r1:grow(tilesize * 2), function(plan: any)
			if
				plan.block == nil
				or plan:isDone()
				or (
					current ~= nil
					and player.x == current.x
					and player.y == current.y
					and player.unit:activelyBuilding()
				)
			then
				return
			end

			if Tmp.r2:setCentered(plan:drawx(), plan:drawy(), plan.block.size * tilesize):contains(Tmp.v3) then
				self.overlappingPlan = plan
				self.overlappingPlayer = player
			end

			plan.animScale = Mathf.lerpDelta(plan.animScale, 1, f32(0.2))
			plan.block:drawOtherPlayerPlan(
				plan,
				player.planEachable,
				if self.overlappingPlan == plan then 0.7 else 0.25
			)
		end)
	end)

	local plan, player = self.overlappingPlan, self.overlappingPlayer
	if plan ~= nil then
		Drawf.arrow(
			plan:drawx(),
			plan:drawy(),
			player.x,
			player.y,
			plan.block.size * tilesize * 0.6 + tilesize / 2,
			2,
			player.color
		)
		Drawf.selected(plan.x, plan.y, plan.block, player.color)
		plan.block:drawPlaceText(player.name, plan.x, plan.y, player.color, false)
	end
end

-- Whether a plan in the queue can still be placed, or is being built.
local function queueValid(self: any, plan: any): boolean
	return Build.validPlace(plan.block, Vars.player.team, plan.x, plan.y, plan.rotation) or self:planMatches(plan)
end

-- validPlace(plan), of one that isn't in the queue yet.
local function handValid(self: any, plan: any): boolean
	return self:validPlace(plan.x, plan.y, plan.block, plan.rotation)
end

function InputHandler.drawBuildPlans(self: any)
	local player = Vars.player
	if not player:isBuilder() then
		return
	end

	local u = player.unit
	local current = u:buildPlan()

	-- Whether a plan is being built, by the player or already.
	local function started(plan: any): boolean
		return plan.progress > f32(0.01)
			or (
				current == plan
				and plan.initialized
				and (u:within(plan.x * tilesize, plan.y * tilesize, u.type.buildRange) or Vars.state:isEditor())
			)
	end

	Core.camera:bounds(Tmp.r1)
	self.plansOut:clear()
	self.playerPlanTree:intersect(Tmp.r1, self.plansOut)

	for _, plan in self.plansOut do
		if started(plan) then
			continue
		end

		plan.animScale = 1
		if plan.breaking then
			self:drawBreaking(plan)
		else
			plan.block:drawPlan(plan, self.allPlansField, self.keptPlans:valid(plan, queueValid), 1)
		end
	end

	Core.camera:bounds(Tmp.r3)

	Draw.reset()
	local nothing = Block.drawPlanConfigTop

	--TODO: cannot query for links that are offscreen
	for _, plan in u.plans do
		-- Most blocks have nothing to draw there.
		if plan.breaking or plan.block.drawPlanConfigTop == nothing or started(plan) then
			continue
		end

		if Tmp.r2:setCentered(plan:drawx(), plan:drawy(), plan.block:planConfigClipSize()):overlaps(Tmp.r3) then
			Draw.mixcol(Color.white, f32(f32(0.24) + Mathf.absin(Time.globalTime, 6, f32(0.28))))
			plan.block:drawPlanConfigTop(plan, self.allRenderPlansConfig)
			Draw.reset()
		end
	end
end

function InputHandler.drawSelected(_self: any, x: number, y: number, block: any, color: any)
	Drawf.selected(x, y, block, color)
end

-- drawBreaking(plan), and drawBreaking(x, y) for the block at a tile.
function InputHandler.drawBreaking(self: any, a: any, y: number?)
	if y == nil then
		local plan = a
		if plan.breaking then
			self:drawBreaking(plan.x, plan.y)
		else
			self:drawSelected(plan.x, plan.y, plan.block, Pal.remove)
		end
		return
	end
	local tile = Vars.world:tile(a, y)
	if tile == nil then
		return
	end
	self:drawSelected(a, y, tile:block(), Pal.remove)
end

function InputHandler.drawOverlapCheck(_self: any, block: any, cursorX: number, cursorY: number, valid: boolean)
	if not valid and Vars.state.rules.placeRangeCheck then
		local blocker = Build.getEnemyOverlap(block, Vars.player.team, cursorX, cursorY)
		if blocker ~= nil and blocker.wasVisible then
			Drawf.selected(blocker, Pal.remove)
			local x, y = cursorX * tilesize + block.offset, cursorY * tilesize + block.offset
			local v =
				Tmp.v1:set(cursorX, cursorY):scl(tilesize):add(block.offset, block.offset):sub(blocker):scl(-1):nor()
			local vx, vy = v.x, v.y
			Drawf.dashLineDst(
				Pal.remove,
				x + vx * block.size * tilesize / 2,
				y + vy * block.size * tilesize / 2,
				blocker.x + vx * -blocker.block.size * tilesize / 2,
				blocker.y + vy * -blocker.block.size * tilesize / 2
			)
		end
	end
end

function InputHandler.planMatches(_self: any, plan: any): boolean
	local tile = Vars.world:tile(plan.x, plan.y)
	return tile ~= nil
		and AIController.isBuild(tile.build, ConstructBlock, "ConstructBuild")
		and tile.build.current == plan.block
end

-- Upstream's is abstract: DesktopInput and MobileInput have one each. checkHidden is true when it isn't passed.
function InputHandler.useSchematic(_self: any, _schem: any, _checkHidden: boolean?)
	error("useSchematic is abstract", 2)
end

function InputHandler.rotatePlans(self: any, plans: any, direction: number)
	local ox, oy = self:schemOriginX(), self:schemOriginY()

	plans:each(function(plan: any)
		if plan.breaking then
			return
		end

		local off = if plan.block.size % 2 == 0 then -0.5 else 0

		plan:pointConfig(function(p: any)
			local cx, cy = f32(p.x + off), f32(p.y + off)
			local lx = cx

			if direction >= 0 then
				cx = -cy
				cy = lx
			else
				cx = cy
				cy = -lx
			end
			p:set(Mathf.floor(f32(cx - off)), Mathf.floor(f32(cy - off)))
		end)

		--rotate actual plan, centered on its multiblock position
		local offset = plan.block.offset
		local wx, wy = f32((plan.x - ox) * tilesize + offset), f32((plan.y - oy) * tilesize + offset)
		local x = wx
		if direction >= 0 then
			wx = -wy
			wy = x
		else
			wx = wy
			wy = -x
		end
		plan.x = World.toTile(f32(wx - offset)) + ox
		plan.y = World.toTile(f32(wy - offset)) + oy
		plan.rotation = plan.block:planRotation(Mathf.modInt(plan.rotation + direction, 4))
	end)
end

function InputHandler.flipPlans(self: any, plans: any, x: boolean)
	local origin = (if x then self:schemOriginX() else self:schemOriginY()) * tilesize

	plans:each(function(plan: any)
		if plan.breaking then
			return
		end

		local offset = plan.block.offset
		local value = f32(-f32((if x then plan.x else plan.y) * tilesize - origin + offset) + origin)

		if x then
			plan.x = Num.toInt(f32(f32(value - offset) / tilesize))
		else
			plan.y = Num.toInt(f32(f32(value - offset) / tilesize))
		end

		plan:pointConfig(function(p: any)
			if x then
				if plan.block.size % 2 == 0 then
					p.x -= 1
				end
				p.x = -p.x
			else
				if plan.block.size % 2 == 0 then
					p.y -= 1
				end
				p.y = -p.y
			end
		end)

		--flip rotation
		plan.block:flipRotation(plan, x)
	end)
end

function InputHandler.schemOriginX(self: any): number
	return self:rawTileX()
end

function InputHandler.schemOriginY(self: any): number
	return self:rawTileY()
end

-- Returns the selection plan that overlaps this position, or nil.
function InputHandler.getPlan(self: any, x: number, y: number, size_: number?, skip: any?): any?
	local size = if size_ == nil then 1 else size_
	local offset = (size + 1) % 2 * tilesize / 2
	r2:setSize(tilesize * size)
	r2:setCenter(x * tilesize + offset, y * tilesize + offset)
	self.resultplan = nil

	local function test(plan: any): boolean
		-- Most plans are farther off than the two are large. What a breaking one removes may be of any size.
		local far = (size + (if plan.breaking then Vars.maxBlockSize else plan.block.size)) / 2 + 1
		local dx, dy = plan.x - x, plan.y - y
		if dx > far or dx < -far or dy > far or dy < -far or plan == skip then
			return false
		end
		local other = plan:tile()

		if other == nil then
			return false
		end

		local block = if not plan.breaking then plan.block else other:block()
		r1:setSize(block.size * tilesize)
		r1:setCenter(f32(other:worldx() + block.offset), f32(other:worldy() + block.offset))

		return r2:overlaps(r1)
	end

	if not Vars.player:dead() then
		for _, plan in Vars.player.unit.plans do
			if test(plan) then
				return plan
			end
		end
	end

	return self.selectPlans:find(test)
end

-- drawBreakSelection(x1, y1, x2, y2), then maxLength and useSelectPlans, which is true if left out.
function InputHandler.drawBreakSelection(
	self: any,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	length: number?,
	useSelectPlans: boolean?
)
	local limit = length or maxLength
	local player = Vars.player
	local air = Vars.content:block("air")
	local result = Placement.normalizeDrawArea(air, x1, y1, x2, y2, false, limit, 1)
	local dresult = Placement.normalizeArea(x1, y1, x2, y2, self.rotation, false, limit)

	for x = dresult.x, dresult.x2 do
		for y = dresult.y, dresult.y2 do
			local tile = Vars.world:tileBuilding(x, y)
			if tile == nil or not self:validBreak(tile.x, tile.y) then
				continue
			end

			self:drawBreaking(tile.x, tile.y)
		end
	end

	Tmp.r1:set(result.x, result.y, f32(result.x2 - result.x), f32(result.y2 - result.y))

	Draw.color(Pal.remove)
	Lines.stroke(1)

	if not player:dead() then
		for _, plan in player.unit.plans do
			if not plan.breaking and plan:bounds(Tmp.r2):overlaps(Tmp.r1) then
				self:drawBreaking(plan)
			end
		end
	end

	if useSelectPlans ~= false then
		for _, plan in self.selectPlans do
			if not plan.breaking and plan:bounds(Tmp.r2):overlaps(Tmp.r1) then
				self:drawBreaking(plan)
			end
		end
	end

	for _, plan in player.team:data().plans do
		if plan.block:bounds(plan.x, plan.y, Tmp.r2):overlaps(Tmp.r1) then
			self:drawSelected(plan.x, plan.y, plan.block, Pal.remove)
		end
	end

	Lines.stroke(2)

	Draw.color(Pal.removeBack)
	Lines.rect(result.x, result.y - 1, result.x2 - result.x, result.y2 - result.y)
	Draw.color(Pal.remove)
	Lines.rect(result.x, result.y, result.x2 - result.x, result.y2 - result.y)
end

function InputHandler.drawRebuildSelection(self: any, x1: number, y1: number, x2: number, y2: number)
	self:drawSelection(x1, y1, x2, y2, 0, Pal.sapBulletBack, Pal.sapBullet, false)

	local result = Placement.normalizeDrawArea(Vars.content:block("air"), x1, y1, x2, y2, false, 0, 1)

	Tmp.r1:set(result.x, result.y, f32(result.x2 - result.x), f32(result.y2 - result.y))

	for _, plan in Vars.player.team:data().plans do
		if plan.block:bounds(plan.x, plan.y, Tmp.r2):overlaps(Tmp.r1) then
			self:drawSelected(plan.x, plan.y, plan.block, Pal.sapBullet)
		end
	end

	local dresult = Placement.normalizeArea(x1, y1, x2, y2, self.rotation, false, 999999999)

	intSet:clear()
	for x = dresult.x, dresult.x2 do
		for y = dresult.y, dresult.y2 do
			local tile = Vars.world:tileBuilding(x, y)

			if tile ~= nil and intSet:add(tile:pos()) and self:canRepairDerelict(tile) then
				self:drawSelected(tile.x, tile.y, tile:block(), Pal.sapBullet)
			end
		end
	end
end

-- drawSelection(x1, y1, x2, y2, maxLength), then col1, col2 and withText: accentBack, accent and true if left out.
function InputHandler.drawSelection(
	_self: any,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	length: number,
	col1: any?,
	col2: any?,
	withText: boolean?
)
	local result = Placement.normalizeDrawArea(Vars.content:block("air"), x1, y1, x2, y2, false, length, 1)

	Lines.stroke(2)

	Draw.color(col1 or Pal.accentBack)
	Lines.rect(result.x, result.y - 1, result.x2 - result.x, result.y2 - result.y)
	Draw.color(col2 or Pal.accent)
	Lines.rect(result.x, result.y, result.x2 - result.x, result.y2 - result.y)

	if withText ~= false then
		local font = Fonts.outline
		font:setColor(col2 or Pal.accent)
		local ints = font:usesIntegerPositions()
		font:setUseIntegerPositions(false)
		local z = Draw.z()
		Draw.z(Layer.endPixeled)
		local scale = Vars.renderer.camerascale
		font:getData():setScale(1 / scale)

		local width = Num.toInt((result.x2 - result.x) / tilesize)
		local height = Num.toInt((result.y2 - result.y) / tilesize)
		local area = width * height
		local offset = f32(f32(5 / scale) * tilesize)

		local mouseX, mouseY = Core.input:mouseWorldX(), Core.input:mouseWorldY()
		font:draw(
			`{width}x{height} ({area})`,
			mouseX + (if mouseX > x1 * tilesize then offset else -offset),
			mouseY + (if mouseY > y1 * tilesize then offset else -offset)
		)

		font:setColor(Color.white)
		font:getData():setScale(1)
		font:setUseIntegerPositions(ints)
		Draw.z(z)
	end
end

function InputHandler.flushSelectPlans(self: any, plans: any)
	local selectPlans = self.selectPlans
	for _, plan in plans do
		if plan.block ~= nil and self:validPlace(plan.x, plan.y, plan.block, plan.rotation, nil, true) then
			local other = self:getPlan(plan.x, plan.y, plan.block.size, nil)
			if other == nil then
				selectPlans:add(plan:copy())
			elseif
				not other.breaking
				and other.x == plan.x
				and other.y == plan.y
				and other.block.size == plan.block.size
			then
				selectPlans:remove(other)
				selectPlans:add(plan:copy())
			end
		end
	end
end

local function flushPlan(self: any, plan: any, tail: boolean?)
	if plan.block ~= nil and self:validPlace(plan.x, plan.y, plan.block, plan.rotation, nil, true) then
		local copy = plan:copy()
		plan.block:onNewPlan(copy)
		Vars.player.unit:addBuild(copy, tail)
		self.playerPlanTree:insert(copy)
	end
end

function InputHandler.flushPlansReverse(self: any, plans: any)
	--reversed iteration.
	for i = plans.size - 1, 0, -1 do
		flushPlan(self, plans:get(i), false)
	end
end

function InputHandler.flushPlans(self: any, plans: any)
	for _, plan in plans do
		flushPlan(self, plan)
	end
end

function InputHandler.drawOverPlan(self: any, plan: any, valid: boolean?)
	local ok = if valid == nil then self:validPlace(plan.x, plan.y, plan.block, plan.rotation) else valid
	Draw.reset()
	Draw.mixcol(
		if not ok then Pal.breakInvalid else Color.white,
		f32((if not ok then f32(0.4) else f32(0.24)) + Mathf.absin(Time.globalTime, 6, f32(0.28)))
	)
	Draw.alpha(1)
	plan.block:drawPlanConfigTop(plan, self.allSelectLines)
	Draw.reset()
end

-- drawPlan(plan), drawPlan(plan, valid), and drawPlan(x, y, block, rotation), a placement icon for a specific block.
function InputHandler.drawPlan(self: any, a: any, b: any, block: any?, rotation: number?)
	if block == nil then
		local plan, valid = a, b
		if valid == nil then
			valid = self.keptPlans:valid(plan, handValid)
			plan.cachedValid = valid
		end
		plan.block:drawPlan(plan, self.allPlansField, valid)
		return
	end
	local bplan = self.bplan
	bplan:set(a, b, rotation, block)
	if block.saveConfig then
		bplan.config = block.lastConfig
	end
	bplan.animScale = 1
	block:drawPlan(bplan, self.allPlansField, self:validPlace(a, b, block, rotation))
end

-- Remove everything from the queue in a selection.
function InputHandler.removeSelection(self: any, x1: number, y1: number, x2: number, y2: number, length: number?)
	self:removeSelectionBool(x1, y1, x2, y2, false, length)
end

local function removeOverlapping(it: any)
	while it:hasNext() do
		local plan = it:next()
		if not plan.breaking and plan:bounds(Tmp.r2):overlaps(Tmp.r1) then
			it:remove()
		end
	end
end

-- Remove everything from the queue in a selection.
function InputHandler.removeSelectionBool(
	self: any,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	flush: boolean,
	length: number?
)
	local player = Vars.player
	local result =
		Placement.normalizeArea(x1, y1, x2, y2, self.rotation, false, if length == nil then maxLength else length)
	for x = 0, math.abs(result.x2 - result.x) do
		for y = 0, math.abs(result.y2 - result.y) do
			local wx = x1 + x * Mathf.sign(x2 - x1)
			local wy = y1 + y * Mathf.sign(y2 - y1)

			local tile = Vars.world:tileBuilding(wx, wy)

			if tile == nil then
				continue
			end

			if not flush then
				self:tryBreakBlock(wx, wy)
			elseif
				self:validBreak(tile.x, tile.y)
				and not self.selectPlans:containsBoolf(function(r: any): boolean
					return r:tile() ~= nil and r:tile() == tile
				end)
			then
				self.selectPlans:add(BuildPlan.new(tile.x, tile.y))
			end
		end
	end

	--remove build plans
	Tmp.r1:set(
		result.x * tilesize,
		result.y * tilesize,
		(result.x2 - result.x) * tilesize,
		(result.y2 - result.y) * tilesize
	)

	if not player:dead() then
		removeOverlapping(player.unit.plans:iterator())

		--don't remove plans on desktop, where flushing is false
		if flush then
			removeOverlapping(self.selectPlans:iterator())
		end
	end

	removedPlans:clear()

	--remove blocks to rebuild
	local broken = player.team:data().plans:iterator()
	while broken:hasNext() do
		local plan = broken:next()
		if plan.block:bounds(plan.x, plan.y, Tmp.r2):overlaps(Tmp.r1) then
			removedPlans:add(Point2.pack(plan.x, plan.y))
			plan.removed = true
			broken:remove()
		end
	end

	--TODO array may be too large?
	if removedPlans.size > 0 and Vars.net:active() then
		Call.deletePlans(player, removedPlans:toArray())
	end
end

-- With two arguments, the line goes to the mouse's tile.
function InputHandler.updateLine(self: any, x1: number, y1: number, x2_: number?, y2_: number?)
	local x2 = if x2_ == nil then self:tileX(self:getMouseX()) else x2_
	local y2 = if y2_ == nil then self:tileY(self:getMouseY()) else y2_
	local linePlans = self.linePlans
	linePlans:clear()
	self:iterateLine(x1, y1, x2, y2, function(l: any)
		self.rotation = l.rotation
		local plan = BuildPlan.new(l.x, l.y, l.rotation, self.block, self.block:nextConfig())
		plan.animScale = 1
		linePlans:add(plan)
	end)

	if Core.settings:getBool("blockreplace") then
		linePlans:each(function(plan: any)
			local replace = plan.block:getReplacement(plan, linePlans)
			if replace:unlockedNow() then
				plan.block = replace
			end
		end)

		self.block:handlePlacementLine(linePlans)
	end
end

function InputHandler.checkConfigTap(self: any): boolean
	return self.config:isShown()
		and self.config:getSelected():onConfigureTapped(Core.input:mouseWorldX(), Core.input:mouseWorldY())
end

-- Handles tile tap events that are not platform specific.
function InputHandler.tileTapped(self: any, build: any?): boolean
	local config, inv, player = self.config, self.inv, Vars.player
	self.planConfig:hide()
	if build == nil then
		inv:hide()
		config:hideConfig()
		self.commandBuildings:clear()
		return false
	end
	local consumed, showedInventory = false, false

	--select building for commanding
	if build:isCommandable() and self.commandMode then
		--TODO handled in tap.
		consumed = true
	elseif build.block.configurable and build:interactable(player.team) then --check if tapped block is configurable
		consumed = true
		if
			(not config:isShown() and build:shouldShowConfigure(player)) --if the config fragment is hidden, show
			--alternatively, the current selected block can 'agree' to switch config tiles
			or (
				config:isShown()
				and config:getSelected():onConfigureBuildTapped(build)
				and build:shouldShowConfigure(player)
			)
		then
			if build.block.configureSound ~= nil then
				build.block.configureSound:at(build.x, build.y, 1, 1, Vars.control.sound.uiBus)
			end
			config:showConfig(build)
		end
		--otherwise...
	elseif not config:hasConfigMouse() then --make sure a configuration fragment isn't on the cursor
		--then, if it's shown and the current block 'agrees' to hide, hide it.
		if config:isShown() and config:getSelected():onConfigureBuildTapped(build) then
			consumed = true
			config:hideConfig()
		end

		if config:isShown() then
			consumed = true
		end
	end

	--call tapped event
	if not consumed and build:interactable(player.team) then
		build:tapped()
	end

	--consume tap event if necessary
	if build:interactable(player.team) and build.block.consumesTap then
		consumed = true
	elseif
		build:interactable(player.team)
		and build.block:synthetic()
		and (not consumed or build.block.allowConfigInventory)
	then
		if build.block.hasItems and build.items:total() > 0 then
			inv:showFor(build)
			consumed = true
			showedInventory = true
		end
	end

	if not showedInventory then
		inv:hide()
	end

	return consumed
end

-- Tries to select the player to drop off items, returns true if successful.
function InputHandler.tryTapPlayer(self: any, x: number, y: number): boolean
	if self:canTapPlayer(x, y) then
		self.droppingItem = true
		return true
	end
	return false
end

function InputHandler.canTapPlayer(self: any, x: number, y: number): boolean
	local player = Vars.player
	-- playerSelectRange, which is read here: this module can load before the game knows that it is on a phone.
	return player:within(x, y, if Vars.mobile then 17 else 11)
		and not player:dead()
		and player.unit.stack.amount > 0
		and self.block == nil
end

-- Tries to begin mining a tile, returns true if successful.
function InputHandler.tryBeginMine(self: any, tile: any): boolean
	if not Vars.player:dead() and self:canMine(tile) then
		Vars.player.unit.mineTile = tile
		return true
	end
	return false
end

-- Tries to stop mining, returns true if mining was stopped.
function InputHandler.tryStopMine(_self: any): boolean
	if not Vars.player:dead() and Vars.player.unit:mining() then
		Vars.player.unit.mineTile = nil
		return true
	end
	return false
end

function InputHandler.tryStopMineTile(_self: any, tile: any?): boolean
	if not Vars.player:dead() and Vars.player.unit.mineTile == tile then
		Vars.player.unit.mineTile = nil
		return true
	end
	return false
end

function InputHandler.tryRepairDerelict(self: any, selected: any?): boolean
	if selected ~= nil and self:canRepairDerelict(selected) then
		local build = selected.build
		Vars.player.unit:addBuild(
			BuildPlan.new(build:tileX(), build:tileY(), build.rotation, selected:block(), build:config())
		)
		return true
	end
	return false
end

function InputHandler.canRepairDerelict(_self: any, tile: any?): boolean
	local player = Vars.player
	return tile ~= nil
		and tile.build ~= nil
		and not player:dead()
		and not Vars.state.rules.editor
		and player.team ~= Team.derelict
		and tile.build.team == Team.derelict
		and tile.build.block:unlockedNowHost()
		and Build.validPlace(tile:block(), player.team, tile.build:tileX(), tile.build:tileY(), tile.build.rotation)
end

function InputHandler.canMine(_self: any, tile: any): boolean
	local player = Vars.player
	return not Core.scene:hasMouse()
		and not player:dead()
		and player.unit:validMine(tile)
		and player.unit:acceptsItem(player.unit:getMineResult(tile))
		and not ((not Core.settings:getBool("doubletapmine") and tile:floor().playerUnmineable) and tile:overlay().itemDrop == nil)
		and not (
			(not Core.settings:getBool("doubletapmine") and tile:overlay().playerUnmineable)
			and tile:overlay().itemDrop ~= nil
		)
end

-- Returns the tile at the specified MOUSE coordinates.
function InputHandler.tileAt(self: any, x: number, y: number): any?
	return Vars.world:tile(self:tileX(x), self:tileY(y))
end

function InputHandler.rawTileX(_self: any): number
	return World.toTile(Core.input:mouseWorld().x)
end

function InputHandler.rawTileY(_self: any): number
	return World.toTile(Core.input:mouseWorld().y)
end

function InputHandler.tileX(self: any, cursorX: number): number
	local vec = Core.input:mouseWorld(cursorX, 0)
	if self:selectedBlock() then
		vec:sub(self.block.offset, self.block.offset)
	end
	return World.toTile(vec.x)
end

function InputHandler.tileY(self: any, cursorY: number): number
	local vec = Core.input:mouseWorld(0, cursorY)
	if self:selectedBlock() then
		vec:sub(self.block.offset, self.block.offset)
	end
	return World.toTile(vec.y)
end

-- Forces the camera to a position and enables panning on desktop.
function InputHandler.panCamera(self: any, position: any)
	if not self:locked() then
		Core.camera.position:set(position)
	end
end

function InputHandler.selectedBlock(self: any): boolean
	return self:isPlacing()
end

function InputHandler.isPlacing(self: any): boolean
	return self.block ~= nil
end

function InputHandler.isBreaking(_self: any): boolean
	return false
end

function InputHandler.isRebuildSelecting(_self: any): boolean
	return Core.input:keyDown(binding().rebuildSelect)
end

function InputHandler.mouseAngle(self: any, x: number, y: number): number
	return Core.input:mouseWorld(self:getMouseX(), self:getMouseY()):sub(x, y):angle()
end

function InputHandler.selectedUnit(_self: any): any?
	local player = Vars.player
	local unit = Units.closest(
		player.team,
		Core.input:mouseWorld().x,
		Core.input:mouseWorld().y,
		40,
		function(u: any): boolean
			return u:isAI() and u:playerControllable()
		end
	)
	if unit ~= nil then
		unit:hitbox(Tmp.r1)
		Tmp.r1:grow(6)
		if Tmp.r1:contains(Core.input:mouseWorld()) then
			return unit
		end
	end

	local cont = Vars.world:buildWorld(Core.input:mouseWorld().x, Core.input:mouseWorld().y)
	if
		cont ~= nil
		and cont[ControlBlock]
		and cont:canControl()
		and cont.team == player.team
		and cont:unit() ~= player.unit
		and cont:unit():isAI()
	then
		return cont:unit()
	end

	return nil
end

function InputHandler.selectedControlBuild(_self: any): any?
	local player = Vars.player
	local build = Vars.world:buildWorld(Core.input:mouseWorld().x, Core.input:mouseWorld().y)
	if build ~= nil and not player:dead() and build:canControlSelect(player.unit) and build.team == player.team then
		return build
	end
	return nil
end

-- The nearer of two units to a point, by their edges: what Java's min(filter, u -> u.dst(x, y) - u.hitSize / 2f) goes by.
local function nearest(units: any, filter: (any) -> boolean, x: number, y: number): any?
	return units:minFloatf(filter, function(u: any): number
		return f32(u:dst(x, y) - f32(u.hitSize / 2))
	end)
end

function InputHandler.selectedCommandUnit(_self: any, x: number, y: number): any?
	local tree = Vars.player.team:data():tree()
	tmpUnits:clear()
	local rad = 4
	tree:intersect(f32(x - rad / 2), f32(y - rad / 2), rad, rad, tmpUnits)
	return nearest(tmpUnits, function(u: any): boolean
		return u:isCommandable()
	end, x, y)
end

function InputHandler.selectedEnemyUnit(_self: any, x: number, y: number): any?
	local player = Vars.player
	tmpUnits:clear()
	local rad = 4

	for _, data in Vars.state.teams.present do
		if data.team ~= player.team then
			data:tree():intersect(f32(x - rad / 2), f32(y - rad / 2), rad, rad, tmpUnits)
		end
	end

	return nearest(tmpUnits, function(u: any): boolean
		return not u:inFogTo(player.team)
	end, x, y)
end

local function selection(x: number, y: number, w: number, h: number): any
	local rad = 4
	return Tmp.r1:set(f32(x - rad / 2), f32(y - rad / 2), f32(rad * 2 + w), f32(rad * 2 + h)):normalize()
end

function InputHandler.selectedCommandBuildings(_self: any, x: number, y: number, w: number, h: number): any
	local tree = Vars.player.team:data().buildingTree
	tmpBuildings:clear()
	if tree == nil then
		return tmpBuildings
	end
	tree:intersect(selection(x, y, w, h), function(b: any)
		if b:isCommandable() then
			tmpBuildings:add(b)
		end
	end)
	return tmpBuildings
end

function InputHandler.selectedCommandUnits(
	_self: any,
	x: number,
	y: number,
	w: number,
	h: number,
	predicate: ((any) -> boolean)?
): any
	local tree = Vars.player.team:data():tree()
	tmpUnits:clear()
	tree:intersect(selection(x, y, w, h), tmpUnits)
	tmpUnits:removeAll(function(u: any): boolean
		return not u:isCommandable() or not (predicate == nil or predicate(u))
	end)
	return tmpUnits
end

-- The listener that hands a GestureDetector's gestures to a handler.
local function gestures(handler: any): any
	local listener: any = { handler = handler }
	for name, method in GestureDetector.GestureListener do
		if type(method) == "function" then
			listener[name] = function(_: any, ...: any): any
				return handler[name](handler, ...)
			end
		end
	end
	listener.touchDown = function(_: any, x: number, y: number, pointer: number, button: any): boolean
		return handler:touchDownGesture(x, y, pointer, button)
	end
	return listener
end

function InputHandler.remove(self: any)
	Core.input:removeProcessor(self)
	self.group:remove()
	if Core.scene ~= nil then
		local table_ = Core.scene:find("inputTable")
		if table_ ~= nil then
			table_:clear()
		end
	end
	if self.detector ~= nil then
		Core.input:removeProcessor(self.detector)
	end
	if self.uiGroup ~= nil then
		self.uiGroup:remove()
		self.uiGroup = nil
	end
end

function InputHandler.add(self: any)
	Core.input:getInputProcessors():removeBoolf(function(i: any): boolean
		if Obj.instanceOf(i, GestureDetector) then
			local listener = i:getListener()
			return listener ~= nil and Obj.instanceOf(listener.handler, InputHandler)
		end
		return Obj.instanceOf(i, InputHandler)
	end)
	self.detector = GestureDetector.new(20, 0.5, f32(0.3), f32(0.15), gestures(self))
	Core.input:addProcessor(self.detector)
	Core.input:addProcessor(self)
	if Core.scene ~= nil then
		local table_ = Core.scene:find("inputTable")
		if table_ ~= nil then
			table_:clear()
			self:buildPlacementUI(table_)
		end

		self.uiGroup = WidgetGroup.new()
		self.uiGroup.touchableField = Touchable.childrenOnly
		self.uiGroup:setFillParent(true)
		local hudGroup = Vars.ui.hudGroup
		hudGroup:addChild(self.uiGroup)
		self.uiGroup:toBack()
		self:buildUI(self.uiGroup)

		self.group:setFillParent(true)
		hudGroup:addChildBefore(Core.scene:find("overlaymarker"), self.group)

		self.inv:build(self.group)
		self.config:build(self.group)
		self.planConfig:build(self.group)
	end

	self:initQuadtrees()
end

function InputHandler.canShoot(self: any): boolean
	local player = Vars.player
	return self.block == nil
		and not self:onConfigurable()
		and not self:isDroppingItem()
		and not player.unit:activelyBuilding()
		and not (is(player.unit, "MechComp") and player.unit:isFlying())
		and not player.unit:mining()
		and not self.commandMode
end

function InputHandler.onConfigurable(_self: any): boolean
	return false
end

function InputHandler.isDroppingItem(self: any): boolean
	return self.droppingItem
end

function InputHandler.canDropItem(self: any): boolean
	return self.droppingItem and not self:canTapPlayer(Core.input:mouseWorldX(), Core.input:mouseWorldY())
end

function InputHandler.tryDropItems(self: any, build: any?, x: number, y: number)
	local player = Vars.player
	if player:dead() then
		return
	end

	if not self.droppingItem or player.unit.stack.amount <= 0 or self:canTapPlayer(x, y) or Vars.state:isPaused() then
		self.droppingItem = false
		return
	end

	self.droppingItem = false

	local stack = player.unit.stack

	if
		build ~= nil
		and build:acceptStack(stack.item, stack.amount, player.unit) > 0
		and build:interactable(player.team)
		and build.block.hasItems
		and player.unit.stack.amount > 0
	then
		if build:allowDeposit() and self:canDepositItem(build) then
			Call.transferInventory(player, build)
			self.itemDepositCooldown = Vars.state.rules.itemDepositCooldown
		end
	else
		Call.dropItem(player:angleTo(x, y))
	end
end

function InputHandler.canDepositItem(self: any, build: any): boolean
	--takes advantage of itemDepositCooldown being able to be negative, allows the cooldown to be different for each building
	if build.block.depositCooldown >= 0 then
		return f32(self.itemDepositCooldown - Vars.state.rules.itemDepositCooldown) <= -build.block.depositCooldown
	end
	return self.itemDepositCooldown <= 0
end

function InputHandler.rebuildArea(self: any, x1: number, y1: number, x2: number, y2: number)
	local player = Vars.player
	local result = Placement.normalizeArea(x1, y1, x2, y2, self.rotation, false, 999999999)
	Tmp.r1:set(
		result.x * tilesize,
		result.y * tilesize,
		(result.x2 - result.x) * tilesize,
		(result.y2 - result.y) * tilesize
	)

	local broken = player.team:data().plans:iterator()
	while broken:hasNext() do
		local plan = broken:next()
		if plan.block:bounds(plan.x, plan.y, Tmp.r2):overlaps(Tmp.r1) then
			player.unit:addBuild(BuildPlan.new(plan.x, plan.y, plan.rotation, plan.block, plan.config))
		end
	end

	intSet:clear()
	-- Java's loop reads the shared result each time
	local x = result.x
	while x <= result.x2 do
		local y = result.y
		while y <= result.y2 do
			local tile = Vars.world:tileBuilding(x, y)

			if tile ~= nil and tile.build ~= nil and intSet:add(tile:pos()) then
				self:tryRepairDerelict(tile)
			end
			y += 1
		end
		x += 1
	end
end

function InputHandler.tryBreakBlock(self: any, x: number, y: number)
	if self:validBreak(x, y) then
		self:breakBlock(x, y)
	end
end

function InputHandler.validPlace(
	self: any,
	x: number,
	y: number,
	type_: any,
	rotation: number,
	ignore: any?,
	ignoreUnits: boolean?
): boolean
	local player = Vars.player
	if
		not (
			if ignoreUnits
				then Build.validPlaceIgnoreUnits(type_, player.team, x, y, rotation, true, true)
				else Build.validPlace(type_, player.team, x, y, rotation)
		)
	then
		return false
	end

	if player:isBuilder() and player.unit.plans.size > 0 then
		Tmp.r1:setCentered(f32(x * tilesize + type_.offset), f32(y * tilesize + type_.offset), type_.size * tilesize)
		self.plansOut:clear()
		self.playerPlanTree:intersect(Tmp.r1, self.plansOut)

		local s = type_.size * tilesize

		return self.playerPlanTree:find(
			f32(f32(x * tilesize + type_.offset) - s / 2),
			f32(f32(y * tilesize + type_.offset) - s / 2),
			s,
			s,
			function(plan: any): boolean
				return plan ~= ignore
					and not plan.breaking
					and not (type_:canReplace(plan.block) and plan.x == x and plan.y == y)
			end
		) == nil
	end

	return true
end

function InputHandler.validBreak(_self: any, x: number, y: number): boolean
	return Build.validBreak(Vars.player.team, x, y)
end

function InputHandler.breakBlock(_self: any, x: number, y: number)
	if not Vars.player:isBuilder() then
		return
	end

	local tile = Vars.world:tile(x, y)
	if tile ~= nil and tile.build ~= nil then
		tile = tile.build.tile
	end
	Vars.player.unit:addBuild(BuildPlan.new(tile.x, tile.y))
end

function InputHandler.drawArrow(self: any, block: any, x: number, y: number, rotation: number, valid: boolean?)
	local ok = if valid == nil then self:validPlace(x, y, block, rotation) else valid
	local trns = block.size // 2 * tilesize
	local d = Geometry.d4(rotation)
	local offsetx = x * tilesize + block.offset + d.x * trns
	local offsety = y * tilesize + block.offset + d.y * trns

	Draw.color(if not ok then Pal.removeBack else Pal.accentBack)
	local regionArrow = Core.atlas:find("place-arrow")
	local width, height = regionArrow.width * regionArrow:scl(), regionArrow.height * regionArrow:scl()

	Draw.rect(regionArrow, offsetx, offsety - 1, width, height, rotation * 90 - 90)

	Draw.color(if not ok then Pal.remove else Pal.accent)
	Draw.rect(regionArrow, offsetx, offsety, width, height, rotation * 90 - 90)
end

function InputHandler.iterateLine(
	self: any,
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	cons: (any) -> ()
)
	local points: any
	local block = self.block
	local mobile = Vars.mobile
	local diagonal = Core.input:keyDown(binding().diagonalPlacement)

	if Core.settings:getBool("swapdiagonal") and mobile then
		diagonal = not diagonal
	end

	if block ~= nil and block.swapDiagonalPlacement then
		diagonal = not diagonal
	end

	local endRotation = -1
	local start = Vars.world:build(startX, startY)
	local end_ = Vars.world:build(endX, endY)
	local endChained = end_ ~= nil and end_[ChainedBuilding] == true
	if diagonal and (block == nil or block.allowDiagonal) then
		if
			block ~= nil
			and start ~= nil
			and start[ChainedBuilding]
			and endChained
			and block:canReplace(end_.block)
			and block:canReplace(start.block)
		then
			points = Placement.upgradeLine(startX, startY, endX, endY)
		else
			points = Placement.pathfindLine(block ~= nil and block.conveyorPlacement, startX, startY, endX, endY)
		end
	elseif block ~= nil and block.allowRectanglePlacement then
		points = Placement.normalizeRectangle(startX, startY, endX, endY, block.size)
	else
		points = Placement.normalizeLine(startX, startY, endX, endY)
	end
	if points.size > 1 and endChained then
		local secondToLast = points:get(points.size - 2)
		local build = Vars.world:build(secondToLast.x, secondToLast.y)
		if not (build ~= nil and build[ChainedBuilding]) then
			endRotation = end_.rotation
		end
	end

	if block ~= nil then
		block:changePlacementPath(points, self.rotation, diagonal)
	end

	local angle = Angles.angle(startX, startY, endX, endY)
	local baseRotation = self.rotation
	if not self.overrideLineRotation or diagonal then
		baseRotation = if startX == endX and startY == endY
			then self.rotation
			else Num.toInt(f32(f32(angle + 45) / 90)) % 4
	end

	Tmp.r3:set(-1, -1, 0, 0)

	local line = self.line
	local i = 0
	while i < points.size do
		local point = points:get(i)

		if
			block ~= nil
			and Tmp.r2
				:setSize(block.size * tilesize)
				:setCenter(f32(point.x * tilesize + block.offset), f32(point.y * tilesize + block.offset))
				:overlaps(Tmp.r3)
		then
			i += 1
			continue
		end

		local next_ = if i == points.size - 1 then nil else points:get(i + 1)
		line.x = point.x
		line.y = point.y
		if
			(not self.overrideLineRotation or diagonal)
			and not (block ~= nil and block.ignoreLineRotation and not mobile)
		then
			local result = baseRotation
			if next_ ~= nil then
				result = Tile.relativeToInt(point.x, point.y, next_.x, next_.y)
			elseif endRotation ~= -1 then
				result = endRotation
			elseif block.conveyorPlacement and i > 0 then
				local prev = points:get(i - 1)
				result = Tile.relativeToInt(prev.x, prev.y, point.x, point.y)
			end
			if result ~= -1 then
				line.rotation = result
			end
		else
			line.rotation = self.rotation
		end
		line.last = next_ == nil
		cons(line)

		Tmp.r3
			:setSize(block.size * tilesize)
			:setCenter(f32(point.x * tilesize + block.offset), f32(point.y * tilesize + block.offset))
		i += 1
	end
end

-- What InputProcessor and GestureListener do by default. Their touchDowns are two overloads in Java, one of ints and one of
-- floats, and a handler is both, so the gesture's is touchDownGesture here.
for _, defaults in { InputProcessor, GestureDetector.GestureListener } do
	for name, method in defaults do
		if type(method) == "function" and InputHandler[name] == nil then
			InputHandler[name] = method
		end
	end
end
InputHandler.touchDownGesture = GestureDetector.GestureListener.touchDown

function InputHandler.showSchematicSave(self: any)
	if self.lastSchematic == nil then
		return
	end

	local last = self.lastSchematic
	local ui, schematics = Vars.ui, Vars.schematics

	local function named(text: string)
		local replacement = schematics:all():find(function(s: any): boolean
			return s:name() == text
		end)
		if replacement ~= nil then
			ui:showConfirm("@confirm", "@schematic.replace", function()
				schematics:whenRoom(0, function()
					schematics:overwrite(replacement, last)
					ui:showInfoFade("@schematic.saved")
					ui.schematics:showInfo(replacement)
				end)
			end)
		else
			schematics:whenRoom(1, function()
				last.tags:put("name", text)
				last.tags:put("description", "")
				schematics:add(last)
				ui:showInfoFade("@schematic.saved")
				ui.schematics:showInfo(last)
				Events.fire(EventType.SchematicCreateEvent.new(last))
			end)
		end
	end

	-- Where not even one may change, there is no use in a name.
	schematics:whenRoom(0, function()
		ui:showTextInput("@schematic.add", "@name", 1000, "", named)
	end)
end

-- In the interest of preserving compatibility, this implementation replaces Eachable with its own methods, and requires
-- blocks to cast it to use it properly. It's a massive hack.
function QueryEachable.new(tree: any, fallback: { any }): QueryEachable
	return setmetatable({ tree = tree, fallback = fallback, handler = nil :: any?, kept = nil :: any? }, QueryEachable)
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
	-- allPlans' override: the selection's tree, as the handler has it now
	if self.handler ~= nil then
		return self.handler.selectPlanTree:find(
			x * tilesize - tilesize / 2 * size,
			y * tilesize - tilesize / 2 * size,
			size * tilesize,
			size * tilesize,
			check
		)
	end
	return nil
end

function QueryEachable.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == QueryEachable
end

return InputHandler
