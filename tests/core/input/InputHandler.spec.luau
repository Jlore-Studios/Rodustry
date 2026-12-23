--!strict
-- Rodustry: original file (GPL-3.0).
-- A player's input against data/upstream/vectors/ai-input.json (tools/extract/VectorsAiInput.java): a handler lays lines,
-- flushes, turns and removes plans, taps buildings, mines, drops items and commands units in 120 real worlds, by the same
-- draws as Java's. After every operation its plans, its selections and its fields match, floats to the bit.
--
-- The world, the units and the handler are the port's. The player (until PlayerComp is ported), the pointer, the
-- renderer's cutscene and the three fragments are probes, as they are in Java.

local drawn = require("../../drawn")
local fs = require("@lune/fs")
local keep = require("../../keep")
local Block: any = require("../../../src/core/world/Block")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local Lines: any = require("../../../src/core/arc/graphics/g2d/Lines")
local Pal: any = require("../../../src/core/graphics/Pal")
local UnitCommand: any = require("../../../src/core/ai/UnitCommand")
local Vec2: any = require("../../../src/core/arc/math/geom/Vec2")
local Color: any = require("../../../src/core/arc/graphics/Color")
local DrawList: any = require("../../../src/view/DrawList")
local WidgetGroup: any = require("../../../src/core/arc/scene/ui/layout/WidgetGroup")
local Table: any = require("../../../src/core/arc/scene/ui/layout/Table")
local Scene: any = require("../../../src/core/arc/scene/Scene")
local KeyCode: any = require("../../../src/core/arc/input/KeyCode")
local InputProcessor: any = require("../../../src/core/arc/input/InputProcessor")
local GestureDetector: any = require("../../../src/core/arc/input/GestureDetector")
local Element: any = require("../../../src/core/arc/scene/Element")
local Icon: any = require("../../../src/core/gen/Icon")
local Fonts: any = require("../../../src/core/ui/Fonts")
local BuildPayload: any = require("../../../src/core/world/blocks/payloads/BuildPayload")
local EntityProcess: any = require("../../../src/core/entities/EntityProcess")
local StringMap: any = require("../../../src/core/arc/struct/StringMap")
local Schematic: any = require("../../../src/core/game/Schematic")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local CommandAI = require("../../../src/core/ai/types/CommandAI")
local Core: any = require("../../../src/core/arc/Core")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local GameState = require("../../../src/core/core/GameState")
local Groups = require("../../../src/core/gen/Groups")
local InputHandler: any = require("../../../src/core/input/InputHandler")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MockApplication: any = require("../../../src/core/arc/mock/MockApplication")
local Num = require("../../../src/core/java/Num")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Rand = require("../../../src/core/arc/math/Rand")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team: any = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Time = require("../../../src/core/arc/util/Time")
local Tmp = require("../../../src/core/arc/util/Tmp")
local UnitTypes = require("../../../src/core/content/UnitTypes")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local inputs = require("../../inputs")
local json = require("../../../tools/json")

local f32 = Num.f32
local State = GameState.State

local OP = inputs.OP
local RESULT = inputs.RESULT
local CALLED = inputs.CALLED
local LAST = inputs.LAST
local FOUND = inputs.FOUND
local PLACED = inputs.PLACED
local UNIT_TYPES = inputs.UNIT_TYPES
local W = inputs.W
local H = inputs.H
local BELT = inputs.BELT
local bits = inputs.bits
local row = inputs.row
local pick = inputs.pick
local one = inputs.one
local item = inputs.item
local blockOf = inputs.blockOf
local int32 = inputs.int32
local plannedConfig = inputs.plannedConfig
local code = inputs.code
local belt = inputs.belt
local updateTeams = inputs.updateTeams
local makeCase = inputs.makeCase
local clearHandler = inputs.clearHandler
local aim = inputs.aim
local plans = inputs.plans
local state = inputs.state
local spot = inputs.spot
local delta = inputs.delta
local startLog = inputs.startLog
local endLog = inputs.endLog
local drawAtlas = inputs.drawAtlas
local hashOf = inputs.hashOf
local sumsDiffer = inputs.sumsDiffer
local units = inputs.units
local builds = inputs.builds
local flags = inputs.flags
local drawing = inputs.drawing
local PlayerProbe = inputs.PlayerProbe

-- The case at hand.
local handler: any, player: any, pointer: any, config: any

local function withGame(fn: () -> ())
	inputs.withGame(function(...)
		handler, player, pointer, config = ...
		fn()
	end)
end

local function found(which: number, plan: any)
	row(FOUND, which, if plan == nil then -1 else plan.x, if plan == nil then -1 else plan.y)
end

local function chosen(rand: any): any
	return builds:get(rand:randomInt(builds.size - 1))
end

local operations: { [number]: (rand: any, op: number) -> () } = {}

operations[0] = function(rand: any)
	handler.block = if one(rand, 4) then nil else blockOf(rand, PLACED)
	handler.overrideLineRotation = one(rand, 3)
	handler.rotation = rand:randomInt(3)
	pointer.diagonal = one(rand, 1)
	Core.settings:put("blockreplace", not one(rand, 3))
	Core.settings:put("conveyorpathfinding", not one(rand, 3))
	Core.settings:put("swapdiagonal", one(rand, 1))
	Core.settings:put("doubletapmine", one(rand, 1))
end

local function lines(rand: any, op: number)
	if handler.block == nil then
		handler.block = blockOf(rand, PLACED)
	end
	if op == 4 then
		handler:updateLine(spot(rand))
	elseif op == 3 then
		local from = rand:randomInt(BELT - 1)
		local fromX, fromY = belt(from)
		local toX, toY = belt(rand:randomInt(BELT - 1))
		if one(rand, 1) then
			handler.block = Vars.content:block(if one(rand, 2) then "armored-conveyor" else "titanium-conveyor")
		end
		pointer.diagonal = not one(rand, 3)
		handler:updateLine(fromX, fromY, toX + (if one(rand, 5) then 1 else 0), toY)
	else
		local x, y = spot(rand)
		local span = if op == 1 then 4 else 14
		local x2 = x + rand:randomInt(-span, span)
		local y2 = if one(rand, 2) then y else y + rand:randomInt(-span, span)
		handler:updateLine(x, y, x2, y2)
	end
	if handler.linePlans.size > 0 and one(rand, 1) then
		-- a unit in the way
		local on = handler.linePlans:get(rand:randomInt(handler.linePlans.size - 1))
		units[rand:randomInt(1, 5) + 1]:set(on:drawx(), on:drawy())
		updateTeams()
	end
	local how = rand:randomInt(4)
	if how == 0 then
		handler:flushPlans(handler.linePlans)
	elseif how == 1 then
		handler:flushPlansReverse(handler.linePlans)
	elseif how == 2 then
		handler:flushSelectPlans(handler.linePlans)
	end
end
operations[1], operations[2], operations[3], operations[4] = lines, lines, lines, lines

operations[5] = function(rand: any)
	local x, y = spot(rand)
	local x2 = x + rand:randomInt(-8, 8)
	local y2 = y + rand:randomInt(-8, 8)
	local max = rand:randomInt(6)
	local flush = one(rand, 1)
	flags.host = one(rand, 2)
	local how = rand:randomInt(3)
	if how == 0 then
		handler:removeSelection(x, y, x2, y2)
	elseif how == 1 then
		handler:removeSelection(x, y, x2, y2, max)
	elseif how == 2 then
		handler:removeSelectionBool(x, y, x2, y2, flush)
	else
		handler:removeSelectionBool(x, y, x2, y2, flush, max)
	end
	flags.host = false
end

local function turns(rand: any)
	for _ = rand:randomInt(3), 0, -1 do
		local block = blockOf(rand, PLACED)
		local x, y = spot(rand)
		local rotation = rand:randomInt(3)
		handler.selectPlans:add(BuildPlan.new(x, y, rotation, block, plannedConfig(rand)))
	end
	if one(rand, 1) then
		handler:rotatePlans(handler.selectPlans, rand:randomInt(-1, 1))
	else
		handler:flipPlans(handler.selectPlans, one(rand, 1))
	end
	if one(rand, 1) then
		handler:updateSelectQuadtree()
	end
end
operations[6], operations[7] = turns, turns

operations[8] = function(rand: any)
	for _ = 1, 6 do
		local x, y = spot(rand)
		local sized = rand:randomInt(1, 4)
		local plan = handler:getPlan(x, y)
		found(3, plan)
		found(4, handler:getPlan(x, y, sized, plan))
		local want = blockOf(rand, PLACED)
		local function other(p: any): boolean
			return p.block ~= want
		end
		found(5, handler:allPlans():find(x, y, sized, other))
		found(6, handler:allPlans():find(x, y, other))
	end
	local function any(): boolean
		return true
	end
	for _ = 1, 6 do
		local x, y = spot(rand)
		local sized = rand:randomInt(1, 3)
		row(
			FOUND,
			10,
			code(Block.findPlan(handler:allPlans(), x, y, sized, any)),
			code(Block.findPlan(handler.selectPlans, x, y, sized, any))
		)
	end
	local out = Seq.new()
	handler:getSyncedPlans(out)
	row(RESULT, out.size)
end

operations[9] = function(rand: any)
	for _ = 1, 12 do
		local x, y = spot(rand)
		local rotation = rand:randomInt(3)
		local block = blockOf(rand, PLACED)
		local queue = player.unit.plans
		local ignore = if queue.size > 0 and one(rand, 1) then queue:get(rand:randomInt(queue.size - 1)) else nil
		if queue.size > 0 and one(rand, 1) then
			local near = if ignore ~= nil and one(rand, 1) then ignore else queue:get(rand:randomInt(queue.size - 1))
			x = near.x + rand:randomInt(-2, 2)
			y = near.y + rand:randomInt(-2, 2)
		elseif one(rand, 3) then
			local on = chosen(rand)
			x, y = on.tile.x, on.tile.y
			block = if on.current ~= nil and on.prevBuild ~= nil then on.current else on.block
		end
		row(
			RESULT,
			bits(handler:validPlace(x, y, block, rotation)),
			bits(handler:validPlace(x, y, block, rotation, ignore)),
			bits(handler:validPlace(x, y, block, rotation, ignore, true)),
			bits(handler:planMatches(BuildPlan.new(x, y, rotation, block)))
		)
	end
end

operations[10] = function(rand: any)
	for _ = 1, 4 do
		local x, y = spot(rand)
		row(RESULT, bits(handler:validBreak(x, y)))
		handler:tryBreakBlock(x, y)
	end
end

local function taps(rand: any)
	config.mouse = one(rand, 3)
	handler.buildWasAutoPaused = one(rand, 1)
	for _ = 1, 3 do
		local build = if one(rand, 6) then nil else chosen(rand)
		if build ~= nil and not build:isValid() then
			build = nil
		end
		row(RESULT, bits(handler:tileTapped(build)))
	end
	row(RESULT, bits(config.on ~= nil and handler:checkConfigTap()))
end
operations[11], operations[12] = taps, taps

local function updates(rand: any)
	delta(rand)
	flags.cutscene = one(rand, 6)
	handler.logicCutscene = one(rand, 5)
	local x = rand:random(100)
	handler.logicCamPan:set(x, rand:random(100))
	flags.chatting = one(rand, 3)
	player.shooting = one(rand, 1)
	handler.isBuilding = not one(rand, 3)
	player.justSwitchFrom = if one(rand, 5) then player.unit else nil
	row(RESULT, bits(handler:locked()))
	handler:update()
end
operations[13], operations[14], operations[15], operations[16] = updates, updates, updates, updates

operations[17] = function(rand: any)
	flags.over = one(rand, 5)
	for _ = 1, 8 do
		-- near the player's unit, so that it reaches some
		local x = f32(player.unit.x + rand:range(60))
		local tile = Vars.world:tileWorld(x, f32(player.unit.y + rand:range(60)))
		if tile == nil then
			continue
		end
		local can = handler:canMine(tile)
		local began = handler:tryBeginMine(tile)
		row(RESULT, bits(can), bits(began), code(player.unit.mineTile))
		if one(rand, 1) then
			row(RESULT, bits(handler:tryStopMineTile(if one(rand, 1) then tile else nil)))
		elseif one(rand, 1) then
			row(RESULT, bits(handler:tryStopMine()))
		end
	end
end

operations[18] = function(rand: any)
	for _ = 1, 6 do
		local tile = chosen(rand).tile
		local can = handler:canRepairDerelict(tile)
		row(RESULT, bits(can), bits(one(rand, 1) and handler:tryRepairDerelict(tile)))
	end
	row(RESULT, bits(handler:canRepairDerelict(nil)))
end

operations[19] = function(rand: any)
	local x, y = spot(rand)
	local x2 = x + rand:randomInt(-12, 12)
	handler:rebuildArea(x, y, x2, y + rand:randomInt(-12, 12))
end

local function drops(rand: any)
	local what = item(rand)
	player.unit.stack:set(what, rand:randomInt(12))
	local x = f32(player.x + rand:range(30))
	local y = f32(player.y + rand:range(30))
	local can = handler:canTapPlayer(x, y)
	local tapped = handler:tryTapPlayer(x, y)
	row(RESULT, bits(can), bits(tapped), bits(handler:canDropItem()), bits(handler:isDroppingItem()))
	handler.droppingItem = not one(rand, 4)
	if one(rand, 5) then
		Vars.state:set(State.paused)
	end
	if one(rand, 1) then
		handler.itemDepositCooldown = rand:range(2)
	end
	local build = if one(rand, 4) then nil else chosen(rand)
	local depositCooldown = nil
	if build ~= nil then
		if one(rand, 1) then
			build = player.team:core()
		end
		row(RESULT, bits(handler:canDepositItem(build)))
		depositCooldown = build.block.depositCooldown
		build.block.depositCooldown = if one(rand, 2) then rand:random(2) else -1
		row(RESULT, bits(handler:canDepositItem(build)))
	end
	handler:tryDropItems(build, x, y)
	if build ~= nil then
		build.block.depositCooldown = depositCooldown
	end
	Vars.state:set(State.playing)
end
operations[20], operations[21] = drops, drops

local function selects(rand: any, op: number)
	handler.commandMode = not one(rand, 5)
	handler.commandRect = not one(rand, 5)
	handler.tappedOne = one(rand, 5)
	handler.multi = one(rand, 3)
	handler.commandRectX = rand:random(W * 8)
	handler.commandRectY = rand:random(H * 8)
	if op == 22 then
		handler:selectUnitsRect()
	elseif op == 23 then
		for _ = rand:randomInt(2), 0, -1 do
			handler:tapCommandUnit()
		end
	else
		handler:selectTypedUnits()
	end
end
operations[22], operations[23], operations[24] = selects, selects, selects

operations[25] = function(rand: any)
	handler.commandMode = not one(rand, 5)
	if one(rand, 3) then
		for i = if one(rand, 2) then 399 else rand:randomInt(190, 410), 0, -1 do
			handler.selectedUnits:add(units[if i >= 200 then i % 2 + 1 else i % 3 + 3])
		end
	end
	local x = rand:random(800)
	local y = rand:random(600)
	if one(rand, 1) then
		x, y = 400, 300
	end
	if one(rand, 1) then
		handler:commandTap(x, y)
	else
		handler:commandTap(x, y, one(rand, 1))
	end
	if handler.selectedUnits.size > 20 then
		handler.selectedUnits:clear()
	end
	for _, u in units do
		local ai = u.controller
		if CommandAI.instanceOf(ai) then
			row(
				FOUND,
				7,
				code(u),
				if ai.targetPos == nil then -1 else bits(ai.targetPos.x),
				code(ai.attackTarget),
				ai.commandQueueField.size,
				ai.groupIndex,
				if ai.group == nil then -1 else ai.group.units.size
			)
		end
	end
end

operations[26] = function(rand: any)
	row(
		RESULT,
		code(handler:selectedUnit()),
		code(handler:selectedControlBuild()),
		bits(handler:mouseAngle(player.x, player.y)),
		bits(handler:canShoot()),
		bits(handler:isPlacing()),
		bits(handler:selectedBlock()),
		bits(handler:isBreaking()),
		bits(handler:onConfigurable()),
		bits(handler:getMouseX()),
		bits(handler:getMouseY())
	)
	pointer.rebuild = one(rand, 1)
	local at = rand:random(800)
	local tile = handler:tileAt(at, rand:random(600))
	row(RESULT, bits(handler:isRebuildSelecting()), code(tile), handler:rawTileX(), handler:rawTileY())
	local x, y = Core.input:mouseWorldX(), Core.input:mouseWorldY()
	row(RESULT, code(handler:selectedCommandUnit(x, y)), code(handler:selectedEnemyUnit(x, y)))
	local w = rand:range(100)
	for _, u in handler:selectedCommandUnits(x, y, w, rand:range(100)) do
		row(FOUND, 8, code(u))
	end
	w = rand:range(100)
	for _, b in handler:selectedCommandBuildings(x, y, w, rand:range(100)) do
		row(FOUND, 9, b:pos())
	end
end

local function payloads(rand: any, op: number)
	if not one(rand, 3) then
		player.unit = units[2] -- which carries payloads
	end
	if player.unit.components.PayloadComp then
		local near = chosen(rand)
		if near:isValid() and one(rand, 1) then
			player.unit:set(near.x, near.y)
		end
		if one(rand, 2) then
			player.unit:set(f32(units[rand:randomInt(1, 5) + 1].x + 2), units[2].y)
		end
		updateTeams()
		if op == 27 then
			handler:tryPickupPayload()
		end
		row(RESULT, player.unit.payloads.size)
		if op == 28 then
			handler:tryDropPayload()
		end
		row(RESULT, player.unit.payloads.size)
	else
		handler:tryPickupPayload()
		handler:tryDropPayload()
	end
	-- what it took is gone from the world
	builds:removeAll(function(b: any): boolean
		return b.tile.build ~= b
	end)
end
operations[27], operations[28] = payloads, payloads

operations[29] = function(rand: any)
	handler.controlledType = if one(rand, 4)
		then nil
		elseif one(rand, 3) then UnitTypes.block
		else Vars.content:unit(pick(rand, UNIT_TYPES))
	local on = chosen(rand)
	player:set(on.x, on.y)
	handler:checkUnit()
end

operations[30] = function(rand: any)
	handler.logicCutscene = one(rand, 1)
	if one(rand, 1) then
		Vars.state:set(State.menu)
	end
	handler:updateState()
	Vars.state:set(State.playing)
	row(RESULT, bits(handler.logicCutscene))
	handler:spectate(
		if one(rand, 1)
			then units[rand:randomInt(#units - 1) + 1]
			elseif handler.spectating == nil then units[4]
			else handler.spectating
	)
	row(RESULT, bits(Core.camera.position.x))
	handler.logicCutscene = one(rand, 1)
	local x = rand:random(200)
	handler:panCamera(Tmp.v6:set(x, rand:random(200)))
	handler.logicCutscene = false
	handler.logicHideHud = one(rand, 1)
	if one(rand, 1) then
		player.shooting = true
		Events.fire(EventType.UnitDestroyEvent.new(units[if one(rand, 2) then 4 else 1]))
		row(RESULT, bits(player.shooting))
	end
	if one(rand, 5) then
		handler:reset()
	end
end

-- What the world does: blocks to rebuild, a plan from elsewhere, a player who dies or comes back.
local function changes(rand: any)
	for _ = rand:randomInt(3), 0, -1 do
		local block = blockOf(rand, PLACED)
		local x = rand:randomInt(W - 1)
		local y = rand:randomInt(H - 1)
		local rotation = rand:randomInt(3)
		Vars.state.teams
			:get(Team.sharded).plans
			:addLast(Teams.BlockPlan.new(x, y, rotation, block, plannedConfig(rand)))
	end
	if one(rand, 2) then
		local x = rand:randomInt(W - 1)
		player.unit:addBuild(BuildPlan.new(x, rand:randomInt(H - 1)))
	end
	-- some that take no commands, which the next update lets go
	if one(rand, 1) then
		for _ = 1, 4 do
			handler.commandBuildings:add(chosen(rand))
		end
	end
	player.gone = one(rand, 3)
	if one(rand, 1) then
		player:set(player.unit.x, player.unit.y)
	end
	if one(rand, 5) then
		player.unit = units[rand:randomInt(5) + 1]
	end
end
operations[31], operations[32] = changes, changes

-- What the handler draws.

local others: { any } = {}

local function somewhere(rand: any): any
	local at = rand:randomInt(3)
	if at == 0 then
		return units[rand:randomInt(#units - 1) + 1]
	end
	return if at == 1 then chosen(rand) else nil
end

local function anywhere(rand: any): (number, number)
	local x = rand:random(W * 8)
	return x, rand:random(H * 8)
end

-- Orders for the units and buildings that are selected.
local function orders(rand: any)
	handler.commandMode = not one(rand, 5)
	handler.selectedUnits:clear()
	for i = 1, 6 do
		local unit = units[i]
		if one(rand, 3) then
			continue
		end
		handler.selectedUnits:add(unit)
		local ai = unit.controller
		if not CommandAI.instanceOf(ai) then
			continue
		end
		local command = rand:randomInt(4)
		ai:command(
			if command == 0
				then UnitCommand.enterPayloadCommand
				elseif command == 1 then UnitCommand.repairCommand
				elseif command == 2 then UnitCommand.loopPayloadCommand
				else UnitCommand.moveCommand
		)
		if command == 2 and EntityProcess.is(unit, "PayloadComp") and not unit:hasPayload() and one(rand, 1) then
			unit:addPayload(BuildPayload.new(Vars.content:block("router"), unit.team))
		end
		local on = somewhere(rand)
		local x, y = anywhere(rand)
		ai.targetPos = if one(rand, 3) then nil elseif on ~= nil then Vec2.new(on:getX(), on:getY()) else Vec2.new(x, y)
		if command == 0 and one(rand, 1) then
			-- into a building that takes units, or may
			local take = builds:select(function(b: any): boolean
				return b.block.acceptsUnitPayloads
			end)
			if take.size > 0 then
				local into = take:get(rand:randomInt(take.size - 1))
				ai.targetPos = Vec2.new(into.x, into.y)
			end
		end
		ai.attackTarget = if one(rand, 1) then somewhere(rand) else nil
		ai.commandQueueField:clear()
		for _ = 1, rand:randomInt(3) do
			local next_ = somewhere(rand)
			x, y = anywhere(rand)
			ai.commandQueueField:add(if next_ ~= nil then next_ else Vec2.new(x, y))
		end
	end
	handler.commandBuildings:clear()
	for _, build in builds do
		if not build:isCommandable() or one(rand, 2) then
			continue
		end
		local x, y = anywhere(rand)
		if not one(rand, 2) then
			build:onCommand(Vec2.new(x, y))
		end
		handler.commandBuildings:add(build)
	end
end

local function drawnPlan(rand: any): any
	local block = blockOf(rand, PLACED)
	local x = rand:randomInt(W - 1)
	local y = rand:randomInt(H - 1)
	local rotation = rand:randomInt(3)
	local plan = if one(rand, 5) then BuildPlan.new(x, y) else BuildPlan.new(x, y, rotation, block, plannedConfig(rand))
	plan.animScale = rand:random(1)
	if one(rand, 5) then
		plan.progress = rand:random(1)
	end
	plan.initialized = one(rand, 1)
	return plan
end

-- Plans that draw by each other: a bridge and its end, or belts side by side, where the camera looks.
local function linked(rand: any): { any }
	local x = math.clamp(Num.toInt(Core.camera.position.x / 8), 1, W - 6)
	local y = math.clamp(Num.toInt(Core.camera.position.y / 8), 1, H - 2)
	if one(rand, 1) then
		local bridge = Vars.content:block("bridge-conveyor")
		local to = rand:randomInt(1, 3)
		return { BuildPlan.new(x, y, 0, bridge, Point2.new(to, 0)), BuildPlan.new(x + to, y, 0, bridge) }
	end
	local belt_ = Vars.content:block("conveyor")
	return { BuildPlan.new(x, y, 0, belt_), BuildPlan.new(x + 1, y, 1, belt_), BuildPlan.new(x + 1, y - 1, 1, belt_) }
end

type Drawing = {
	rand: any,
	x: number,
	y: number,
	x2: number,
	y2: number,
	rotation: number,
	block: any,
	valid: boolean,
}

local drawings: { [number]: (at: Drawing) -> () } = {}

drawings[0] = function(at)
	handler:drawCommand(units[at.rand:randomInt(#units - 1) + 1])
	handler:drawCommand(chosen(at.rand))
end

drawings[1] = function(at)
	orders(at.rand)
	handler:drawCommanded()
end

drawings[2] = function(at)
	local rand = at.rand
	orders(rand)
	handler.commandRect = one(rand, 1)
	handler.multi = one(rand, 1)
	handler.commandRectX = rand:random(W * 8)
	handler.commandRectY = rand:random(H * 8)
	handler:drawUnitSelection()
end

drawings[3] = function(at)
	local rand = at.rand
	for _, other in others do
		other.team = if one(rand, 5) then Team.crux else Team.sharded
		other.unit = units[rand:randomInt(1, 5) + 1]
		other:set(anywhere(rand))
		if other.unit:canBuild() and one(rand, 1) then
			-- Upstream compares a player's place with the tile's, so this is where nothing is drawn.
			local x = rand:randomInt(1, W - 1)
			local own = BuildPlan.new(x, rand:randomInt(1, H - 1), 0, Vars.content:block("copper-wall"))
			other.unit.plans:addFirst(own)
			other.unit.updateBuilding = true
			x = own.x + (if one(rand, 3) then 1 else 0)
			other:set(x, own.y + (if one(rand, 3) then 1 else 0))
			if one(rand, 1) then
				other.unit:set(own:drawx(), own:drawy())
			end
		end
		if not one(rand, 2) then
			other.previewPlansDirty = true
			if one(rand, 1) then
				other.previews:clear()
			end
			-- the same plan again, new to this player
			for j = 0, other.previews.size - 1 do
				if one(rand, 1) then
					local again = other.previews:get(j):copy()
					again.animScale = rand:random(1)
					other.previews:set(j, again)
				end
			end
			for _ = 1, rand:randomInt(5) do
				other.previews:add(drawnPlan(rand))
			end
			if one(rand, 1) then
				for _, plan in linked(rand) do
					other.previews:add(plan)
				end
			end
		end
	end
	local previews = others[rand:randomInt(#others - 1) + 1].previews
	if previews.size > 0 and not one(rand, 2) then
		local on = previews:get(rand:randomInt(previews.size - 1))
		pointer.x, pointer.y = 400, 300
		Core.camera.position:set(on:drawx(), on:drawy())
		Core.camera:update()
	end
	handler:drawOtherBuildPlans()
	local whose = handler.overlappingPlayer
	row(
		RESULT,
		code(handler.overlappingPlan),
		if whose == nil then -1 else whose.id,
		bits(others[1].previewPlansDirty),
		bits(others[2].previewPlansDirty)
	)
	for _, other in others do
		plans(5, other.previews)
	end
end

drawings[4] = function(at)
	local rand = at.rand
	if player.unit:canBuild() then
		for _ = 1, rand:randomInt(5) do
			player.unit.plans:addLast(drawnPlan(rand))
		end
		if one(rand, 1) then
			for _, plan in linked(rand) do
				-- some begun, some to break, which draw no links of their own
				if one(rand, 3) then
					plan.progress = rand:random(0.02)
				end
				if one(rand, 3) then
					plan.breaking = true
				end
				player.unit.plans:addLast(plan)
			end
		end
	end
	handler.playerPlanTree:clear()
	for _, plan in player.unit.plans or {} do
		handler.playerPlanTree:insert(plan)
	end
	handler:drawBuildPlans()
	plans(6, player.unit.plans)
end

drawings[5] = function(at)
	handler:drawBreaking(drawnPlan(at.rand))
	handler:drawBreaking(at.x2, at.y2)
	handler:drawSelected(at.x, at.y, at.block, Pal.accent)
end

drawings[6] = function(at)
	local rand = at.rand
	for _, build in builds do
		build.wasVisible = one(rand, 1)
	end
	if one(rand, 2) then
		Vars.state.rules.placeRangeCheck = true
	end
	handler:drawOverlapCheck(at.block, at.x, at.y, one(rand, 5))
end

drawings[7] = function(at)
	local rand, x, y, x2, y2 = at.rand, at.x, at.y, at.x2, at.y2
	for _ = 1, rand:randomInt(3) do
		handler.selectPlans:add(drawnPlan(rand))
	end
	if at.valid then
		handler:drawBreakSelection(x, y, x2, y2)
	elseif at.rotation == 0 then
		handler:drawBreakSelection(x, y, x2, y2, rand:randomInt(8))
	else
		local length = rand:randomInt(40)
		handler:drawBreakSelection(x, y, x2, y2, length, one(rand, 1))
	end
end

drawings[8] = function(at)
	handler:drawRebuildSelection(at.x, at.y, at.x2, at.y2)
end

drawings[9] = function(at)
	handler:drawSelection(at.x, at.y, at.x2, at.y2, at.rand:randomInt(12), Pal.heal, Pal.sap, one(at.rand, 1))
end

drawings[10] = function(at)
	local rand, block = at.rand, at.block
	local plan = drawnPlan(rand)
	if plan.block == nil then
		plan.block = block
	end
	if one(rand, 1) then
		-- one that draws where it links to
		local bridge = one(rand, 1)
		plan.block = Vars.content:block(if bridge then "bridge-conveyor" else "power-node")
		local to = Point2.new(rand:randomInt(1, 3), 0)
		plan.config = if bridge then to else { to }
		handler.selectPlans:add(BuildPlan.new(plan.x + to.x, plan.y, 0, plan.block))
		handler:updateSelectQuadtree()
	end
	handler:drawPlan(plan)
	row(RESULT, bits(plan.cachedValid))
	handler:drawPlan(plan, at.valid)
	handler:drawOverPlan(plan)
	handler:drawOverPlan(plan, at.valid)
	block.lastConfig = plannedConfig(rand)
	handler:drawPlan(at.x2, at.y2, block, at.rotation)
end

drawings[11] = function(at)
	handler:drawArrow(at.block, at.x, at.y, at.rotation)
	handler:drawArrow(at.block, at.x2, at.y2, at.rotation, at.valid)
end

local function drawOne(rand: any, kind: number)
	if one(rand, 2) then
		-- after something that left its colors and stroke
		Draw.color(Pal.heal)
		Draw.mixcol(Pal.sap, 0.5)
		Lines.stroke(3)
	end
	local x = rand:randomInt(W - 1)
	local y = rand:randomInt(H - 1)
	local x2 = x + rand:randomInt(-12, 12)
	local y2 = y + rand:randomInt(-12, 12)
	local rotation = rand:randomInt(3)
	local block = blockOf(rand, PLACED)
	drawings[kind]({
		rand = rand,
		x = x,
		y = y,
		x2 = x2,
		y2 = y2,
		rotation = rotation,
		block = block,
		valid = one(rand, 1),
	})
end

-- What a new handler has.
local function fresh()
	row(
		RESULT,
		bits(handler.logicHideHud),
		bits(handler.logicCamPan.x),
		bits(handler.logicCamSpeed),
		bits(handler.itemDepositCooldown),
		bits(handler.isBuilding),
		bits(handler.buildWasAutoPaused),
		bits(handler.commandMode),
		bits(handler.commandRect),
		bits(handler.tappedOne),
		bits(handler.commandRectX),
		bits(handler.commandRectY),
		#InputHandler.controlGroupBindings,
		bits(handler.lastSchematic == nil),
		bits(handler.detector == nil),
		bits(handler.uiGroup == nil),
		bits(handler.overrideLineRotation),
		handler.rotation,
		bits(handler.droppingItem),
		bits(handler.logicCutscene),
		bits(handler.logicCutsceneZoom),
		bits(handler.wasShooting),
		bits(handler.recentRespawnTimer),
		handler.line.rotation,
		bits(handler.line.last),
		bits(handler.bplan.block == nil)
	)
end

local function runCase(case: any, ops: number): string?
	local rand = Rand.new(case.seed)
	startLog({ kept = {} })
	Time.clear()
	Time.setInternalTime(1000)
	Time.time = 1000
	Mathf.rand:setSeed(case.seed + 2)
	makeCase(rand)
	clearHandler(rand)
	startLog(case.log)
	Mathf.rand:setSeed(case.seed + 1)
	for i = 0, ops - 1 do
		aim(rand)
		local op = if i == 0 then 0 else rand:randomInt(32)
		row(OP, i, op)
		local ok, problem = pcall(operations[op], rand, op)
		if not ok then
			return `step {i}, operation {op}: {problem}`
		end
		updateTeams()
		state()
		if inputs.bad() ~= nil then
			return `step {i}, operation {op}, {inputs.bad()}`
		end
	end
	row(LAST, Mathf.rand:nextInt(), rand:nextInt())
	Time.clear()
	return endLog(case.log)
end

-- As runCase, with a drawing after each operation.
local function drawCase(case: any, steps: number, list: any): string?
	local rand = Rand.new(case.seed)
	startLog({ kept = {} })
	Time.clear()
	Time.setInternalTime(1000)
	Time.time = 1000
	Mathf.rand:setSeed(case.seed + 2)
	makeCase(rand)
	clearHandler(rand)
	startLog(case.log)
	Mathf.rand:setSeed(case.seed + 1)
	for _, other in others do
		other.previews:clear()
		other.previewPlanTree, other.planEachable, other.previewPlansDirty = nil, nil, false
	end
	local players = Groups.player
	for i = 0, steps - 1 do
		aim(rand)
		local op = if i == 0 then 0 else rand:randomInt(32)
		operations[op](rand, op)
		updateTeams()
		aim(rand)
		Time.globalTime = rand:random(200)
		Time.time = rand:random(200)
		Time.delta = if one(rand, 1) then 1 else 2.5
		local kind = rand:randomInt(11)
		Vars.renderer.camerascale = if one(rand, 1) then 1 else rand:random(1.5, 6)
		Fonts.outline:setUseIntegerPositions(one(rand, 1))
		local want = case.drawn[i + 1]
		list:begin()
		Groups.player = {
			each = function(_: any, fn: (any) -> ())
				fn(player)
				for _, other in others do
					fn(other)
				end
			end,
		} :: any
		local ok, problem = pcall(drawOne, rand, kind)
		Groups.player = players
		if not ok then
			return `step {i}, operation {op}, drawing {kind}: {problem}`
		end
		Draw.rect("probe", 1, 2)
		Lines.line(3, 4, 5, 6)
		list:finish()
		Draw.reset()
		Draw.z(0)
		if want[1] ~= kind then
			return `step {i}, operation {op}: drawing {kind}, Java's is {want[1]}`
		end
		local why = drawn.difference(list, want[2])
		if why == nil and hashOf(list) ~= want[3] then
			why = "a name or a color differs in what Java's file leaves out"
		end
		if why == nil then
			why = sumsDiffer(list, want)
		end
		if why ~= nil then
			return `step {i}, operation {op}, drawing {kind}: {why}`
		end
		local font = Fonts.outline
		row(
			RESULT,
			8,
			bits(font:usesIntegerPositions()),
			bits(font:getData().scaleX),
			bits(font:getData().scaleY),
			bits(font:getColor():toFloatBits())
		)
		Time.delta = 1
		Time.time = 1000
		state()
		if inputs.bad() ~= nil then
			return `step {i}, operation {op}, drawing {kind}, {inputs.bad()}`
		end
	end
	row(LAST, Mathf.rand:nextInt(), rand:nextInt())
	Time.clear()
	return endLog(case.log)
end

-- The handler's place in the scene and among the processors.

-- Says what is asked of it, and claims nothing.
local Told: any = setmetatable({}, InputHandler)
Told.__index = Told

local function named(name: string): any
	local element = Element.new()
	element.name = name
	return element
end

function Told.buildPlacementUI(_self: any, on: any)
	row(CALLED, 20, on:getChildren().size)
	on:addChild(named("placement"))
end
function Told.buildUI(_self: any, group: any)
	row(CALLED, 21, if group.parent == nil then -1 else group.parent:getChildren():indexOf(group))
end
function Told.keyDown(_self: any, key: any): boolean
	row(CALLED, 22, key.ordinal)
	return false
end
function Told.touchDown(_self: any, x: number, y: number, finger: number, button: any): boolean
	row(CALLED, 23, x, y, finger, button.ordinal)
	return false
end
function Told.touchDownGesture(_self: any, x: number, y: number, finger: number, button: any): boolean
	row(CALLED, 24, bits(x), bits(y), finger, button.ordinal)
	return false
end
function Told.touchUp(_self: any, x: number, y: number, finger: number, button: any): boolean
	row(CALLED, 25, x, y, finger, button.ordinal)
	return false
end
function Told.tap(_self: any, x: number, y: number, count: number, button: any): boolean
	row(CALLED, 26, bits(x), bits(y), count, button.ordinal)
	return false
end
function Told.pan(_self: any, x: number, y: number, dx: number, dy: number): boolean
	row(CALLED, 27, bits(x), bits(y), bits(dx), bits(dy))
	return false
end
function Told.panStop(_self: any, x: number, y: number, finger: number, button: any): boolean
	row(CALLED, 28, bits(x), bits(y), finger, button.ordinal)
	return false
end
function Told.zoom(_self: any, from: number, to: number): boolean
	row(CALLED, 29, bits(from), bits(to))
	return false
end
function Told.pinch(_self: any, a: any, b: any, c: any, d: any): boolean
	row(CALLED, 30, bits(a.x), bits(b.x), bits(c.x), bits(d.x))
	return false
end
function Told.pinchStop(_self: any)
	row(CALLED, 31)
end

local function told(): any
	local self: any = setmetatable({}, Told)
	InputHandler.construct(self)
	local function builds_(number: number): any
		return {
			build = function()
				row(CALLED, number)
			end,
		}
	end
	self.inv, self.config, self.planConfig = builds_(16), builds_(17), builds_(18)
	return self
end

local function scenery(of: any, hud: any?, inputTable: any?)
	for _, p in Core.input:getInputProcessors() do
		local kind = 4
		if p == of then
			kind = 1
		elseif getmetatable(p) == GestureDetector then
			local listener = p:getListener()
			kind = if listener ~= nil and listener.handler == of then 2 else 3
		end
		row(RESULT, 1, kind)
	end
	row(RESULT, 2, bits(of.detector == nil), bits(of.uiGroup == nil))
	if of.detector ~= nil then
		local d = of.detector
		row(
			RESULT,
			6,
			bits(d.tapRectangleWidth),
			bits(d.tapRectangleHeight),
			bits(d.longPressSeconds),
			d.tapCountInterval,
			d.maxFlingDelay
		)
	end
	-- the trees are new, and empty
	local plans_, select = of.playerPlanTree, of.selectPlanTree
	row(
		RESULT,
		7,
		bits(plans_.bounds.width),
		bits(plans_.bounds.height),
		bits(select.bounds.width),
		plans_.totalObjects,
		select.totalObjects
	)
	of.selectPlans:clear()
	of.selectPlans:add(BuildPlan.new(1, 1, 0, Vars.content:block("router")))
	of:updateSelectQuadtree()
	if hud == nil or inputTable == nil then
		return
	end
	for _, e in hud:getChildren() do
		local kind = if e == of.group
			then 1
			elseif e == of.uiGroup then 2
			elseif e == inputTable then 3
			elseif e.name == "overlaymarker" then 4
			else 5
		row(RESULT, 3, kind, e.touchableField.ordinal, bits(e.fillParent))
	end
	for _, e in inputTable:getChildren() do
		row(RESULT, 4, bits(e.name == "placement"))
	end
	row(RESULT, 5, bits(of.group.parent == hud), of.group:getChildren().size)
end

local function touches()
	local all = Core.input:getInputMultiplexer()
	local left, right = KeyCode.mouseLeft, KeyCode.mouseRight
	all:keyDown(KeyCode.a)
	-- a tap, a drag, and two fingers
	all:touchDown(100, 50, 0, left)
	all:touchUp(100, 50, 0, left)
	all:touchDown(100, 50, 0, right)
	all:touchDragged(150, 60, 0)
	all:touchDragged(170, 90, 0)
	all:touchUp(170, 90, 0, right)
	all:touchDown(10, 20, 0, left)
	all:touchDown(60, 20, 1, left)
	all:touchDragged(90, 20, 1)
	all:touchUp(90, 20, 1, left)
	all:touchUp(10, 20, 0, left)
end

local function inScene()
	local first = told()
	Core.input:getInputProcessors():clear()
	Core.input:addProcessor(setmetatable({}, InputProcessor))
	Vars.world:resize(23, 17)
	-- detectors of something else, and of nothing
	Core.input:addProcessor(GestureDetector.new(setmetatable({}, GestureDetector.GestureListener)))
	Core.input:addProcessor(GestureDetector.new(nil))
	-- without a scene
	Core.scene = nil
	first:add()
	scenery(first)
	-- one with no listener can't be touched
	Core.input:getInputProcessors():removeBoolf(function(p: any): boolean
		return getmetatable(p) == GestureDetector and p:getListener() == nil
	end)
	touches()
	first:add()
	scenery(first)
	first:remove()
	scenery(first)
	-- with one, and a table of the last handler's
	Core.scene = Scene.new()
	local hud = WidgetGroup.new()
	Core.scene.root:addChild(hud)
	Vars.ui.hudGroup = hud
	local inputTable = Table.new()
	inputTable.name = "inputTable"
	inputTable:addChild(named("old"))
	hud:addChild(named("first"))
	hud:addChild(inputTable)
	hud:addChild(named("overlaymarker"))
	hud:addChild(named("last"))
	first:add()
	scenery(first, hud, inputTable)
	-- another handler, as a game that turns from touch to mouse makes
	local second = told()
	second:add()
	scenery(first, hud, inputTable)
	scenery(second, hud, inputTable)
	first:remove()
	scenery(first, hud, inputTable)
	second:remove()
	scenery(second, hud, inputTable)
	second:remove()
	scenery(second, hud, inputTable)
	-- without the table
	inputTable:remove()
	first:add()
	scenery(first, hud, inputTable)
	first:remove()
	scenery(first, hud, inputTable)
end

-- Runs fn with a game that has a player, a pointer and a handler, and puts everything back.
return keep({ Core, Fonts, Icon, Vars }, {
	["a handler places, plans, taps, mines, drops and commands as Java's does"] = function()
		withGame(function()
			local data = json.decode(fs.readFile("data/upstream/vectors/ai-input.json"))
			assert.equal({ data.w, data.h, #data.cases }, { W, H, 120 })
			startLog(data.fresh)
			fresh()
			assert.equal(endLog(data.fresh), nil, "a new handler")
			-- no ore is, upstream
			Vars.content:block("ore-copper").playerUnmineable = true
			local wrong = {}
			for _, case in data.cases do
				local bad = runCase(case, data.ops)
				if bad ~= nil then
					table.insert(wrong, `{case.seed}: {bad}`)
				end
			end
			assert.equal(
				#wrong,
				0,
				`{#wrong} of {#data.cases} cases: ` .. table.concat(wrong, "\n    ", 1, math.min(#wrong, 25))
			)
		end)
	end,

	["a handler draws what Java's does"] = function()
		withGame(function()
			local data = json.decode(fs.readFile("data/upstream/vectors/ai-input-draws.json"))
			assert.equal(#data.cases, 40)
			local list = drawing(data.font)
			others = {}
			for i = 0, 1 do
				others[i + 1] = setmetatable({
					id = 301 + i,
					name = "other",
					color = Color.new(0.25 + i * 0.5, 0.5, 0.75, 1),
					previews = Seq.new(),
				}, PlayerProbe)
			end
			-- Java's draws no text here either: its renderer is pixelated.
			local labels = 0
			local text = Block.drawPlaceText
			Block.drawPlaceText = function(_: any, name: any, x: any, y: any, color: any, line: any): number
				-- whose plan it is, over it, in their color and with no line under it
				local whose, over_ = handler.overlappingPlayer, handler.overlappingPlan
				assert.equal(name, whose.name)
				assert.equal(x, over_.x)
				assert.equal(y, over_.y)
				assert.equal(color, whose.color)
				assert.equal(line, false)
				labels += 1
				return 0
			end
			local wrong = {}
			local ok, problem = pcall(function()
				for _, case in data.cases do
					local bad = drawCase(case, data.steps, list)
					if bad ~= nil then
						table.insert(wrong, `{case.seed}: {bad}`)
					end
				end
			end)
			Block.drawPlaceText = text
			if not ok then
				error(problem, 0)
			end
			assert.equal(labels > 0, true)
			assert.equal(
				#wrong,
				0,
				`{#wrong} of {#data.cases} cases: ` .. table.concat(wrong, "\n    ", 1, math.min(#wrong, 25))
			)
		end)
	end,

	["a handler comes and goes as Java's does, and hears what is pressed"] = function()
		withGame(function()
			local data = json.decode(fs.readFile("data/upstream/vectors/ai-input-draws.json"))
			-- a GestureDetector times its long press on the application
			Core.app = MockApplication.new()
			startLog(data.scene)
			inScene()
			assert.equal(endLog(data.scene), nil)
		end)
	end,

	["saving a schematic asks what Java's does, in its order"] = function()
		withGame(function()
			local want = json.decode(fs.readFile("data/upstream/vectors/ai-input-draws.json")).saved
			local asked: { string } = {}
			local typed: any, confirmed: any = nil, nil
			local function shown(s: any): string
				return `{s.width} {s.tags:get("name", "-")} {s.tags:get("description", "-")}`
			end
			local function schematic(width: number, name: string?): any
				local tags = StringMap.new()
				if name ~= nil then
					tags:put("name", name)
				end
				return Schematic.new(Seq.new(), tags, width, 1)
			end
			Vars.ui = {
				showTextInput = function(_: any, title: string, text: string, length: number, def: string, fn: any)
					table.insert(asked, `text {title} {text} {length} <{def}>`)
					typed = fn
				end,
				showConfirm = function(_: any, title: string, text: string, fn: any)
					table.insert(asked, `confirm {title} {text}`)
					confirmed = fn
				end,
				showInfoFade = function(_: any, info: string)
					table.insert(asked, `fade {info}`)
				end,
				schematics = {
					showInfo = function(_: any, s: any)
						table.insert(asked, `info {shown(s)}`)
					end,
				},
			}
			local list = Seq.new()
			for i, name in { "one", "two", "two" } do
				list:add(schematic(i, name))
			end
			Vars.schematics = {
				all = function(): any
					return list
				end,
				add = function(_: any, s: any)
					table.insert(asked, `add {shown(s)}`)
					list:add(s)
				end,
				overwrite = function(_: any, target: any, with: any)
					table.insert(asked, `overwrite {shown(target)} with {shown(with)}`)
				end,
			}
			Events.on(EventType.SchematicCreateEvent, function(e: any)
				table.insert(asked, `event {shown(e.schematic)}`)
			end)
			local first = told()
			-- nothing to save
			first.lastSchematic = nil
			first:showSchematicSave()
			table.insert(asked, "then")
			-- a new name, no name, a name that two have, and again
			for i, name in { "new", "", "two", "new", "one" } do
				first.lastSchematic = schematic(9 + i, nil)
				confirmed = nil
				first:showSchematicSave()
				-- what is saved is what was there as the question came up
				first.lastSchematic = schematic(99, "later")
				typed(name)
				table.insert(asked, "then")
				if confirmed ~= nil and name ~= "one" then
					confirmed()
				end
			end
			assert.equal(table.concat(asked, "\n"), table.concat(want, "\n"))
		end)
	end,

	["a client forgets that a unit was removed as it goes into a building"] = function()
		withGame(function()
			local heard: { any } = {}
			local unit: any = { id = 77, team = Team.sharded, controller = {} }
			function unit.remove(_: any)
				table.insert(heard, "remove")
			end
			local build = {
				team = Team.sharded,
				acceptPayload = function(): boolean
					table.insert(heard, "accept")
					return false
				end,
			}
			Vars.net = {
				client = function(): boolean
					return true
				end,
			}
			assert.errors(function()
				InputHandler.unitEnteredPayload(unit, build)
			end, "InputHandler: not yet ported (Vars.netClient)")
			table.clear(heard)
			Vars.netClient = {
				clearRemovedEntity = function(_: any, id_: number)
					table.insert(heard, id_)
				end,
			}
			InputHandler.unitEnteredPayload(unit, build)
			assert.equal(table.concat(heard, " "), "remove 77 accept")
		end)
	end,

	["a selection's own colors, and what a handler can't do yet, which errors by name"] = function()
		withGame(function()
			Core.batch = DrawList.new()
			Core.atlas = drawAtlas()
			makeCase(Rand.new(1))
			clearHandler(Rand.new(1))
			local list = Core.batch
			handler:drawSelection(1, 1, 4, 4, 0, nil, nil, false)
			-- its lines, in the colors it takes when none are given: four of accentBack, then four of accent
			assert.equal(list.count, 8)
			for i = 0, 7 do
				local want = if i < 4 then Pal.accentBack else Pal.accent
				assert.equal(int32(list:color(i)), bits(want:toFloatBits()))
			end
			assert.errors(function()
				InputHandler.useSchematic(handler, nil)
			end, "useSchematic is abstract")
		end)
	end,

	["a finger takes hold of the player from further away than a mouse, whenever the game learns which it has"] = function()
		local asked = {}
		Vars.player = {
			within = function(_: any, _x: number, _y: number, range: number): boolean
				table.insert(asked, range)
				return false
			end,
		}
		for _, mobile in { false, true, false } do
			Vars.mobile = mobile
			assert.equal(InputHandler.canTapPlayer({}, 0, 0), false)
		end
		assert.equal(asked, { 11, 17, 11 })
	end,
})
