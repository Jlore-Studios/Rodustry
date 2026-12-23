--!strict
-- Rodustry: original file (GPL-3.0).
-- A touch screen's input against data/upstream/vectors/ai-input-mobile.json (tools/extract/VectorsAiMobile.java): in 40
-- real worlds, a handler has 50 steps each. A step puts it in some state, makes a gesture, updates it and draws it, all by
-- the same draws as Java makes. The handler's fields, its plans, its unit and the calls it made match after the gesture
-- and after the update, floats to the bit, and so does what it draws.

local BuildPayload: any = require("../../../src/core/world/blocks/payloads/BuildPayload")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local EffectState: any = require("../../../src/core/entities/EffectState")
local EntityProcess: any = require("../../../src/core/entities/EntityProcess")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local Fonts: any = require("../../../src/core/ui/Fonts")
local Fx: any = require("../../../src/core/content/Fx")
local GameState = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local Icon: any = require("../../../src/core/gen/Icon")
local KeyCode: any = require("../../../src/core/arc/input/KeyCode")
local Lines: any = require("../../../src/core/arc/graphics/g2d/Lines")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MobileInput: any = require("../../../src/core/input/MobileInput")
local MockInput = require("../../../src/core/arc/mock/MockInput")
local Num = require("../../../src/core/java/Num")
local Pal = require("../../../src/core/graphics/Pal")
local PlaceMode = require("../../../src/core/input/PlaceMode")
local Binding: any = require("../../../src/core/input/Binding")
local Rand = require("../../../src/core/arc/math/Rand")
local Schematic: any = require("../../../src/core/game/Schematic")
local Schematics: any = require("../../../src/core/game/Schematics")
local Seq = require("../../../src/core/arc/struct/Seq")
local StringMap: any = require("../../../src/core/arc/struct/StringMap")
local Team: any = require("../../../src/core/game/Team")
local Teams: any = require("../../../src/core/game/Teams")
local Time: any = require("../../../src/core/arc/util/Time")
local ValidateException: any = require("../../../src/core/net/ValidateException")
local Vars: any = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/core/core/World")
local assert = require("../../assert")
local drawn = require("../../drawn")
local fs = require("@lune/fs")
local inputs = require("../../inputs")
local json = require("../../../tools/json")
local keep = require("../../keep")

local OP, RESULT, STATE, CALLED = inputs.OP, inputs.RESULT, inputs.STATE, inputs.CALLED
local PLAYER, EVENT, LAST, FOUND = inputs.PLAYER, inputs.EVENT, inputs.LAST, inputs.FOUND
local PLACED, W, H = inputs.PLACED, inputs.W, inputs.H
local bits, code, id, one, pick, row = inputs.bits, inputs.code, inputs.id, inputs.one, inputs.pick, inputs.row
local item, blockOf, plannedConfig = inputs.item, inputs.blockOf, inputs.plannedConfig
local spot, units, builds, flags = inputs.spot, inputs.units, inputs.builds, inputs.flags
local State = GameState.State
local f32 = Num.f32

-- stylua: ignore
local FLAGS = {
	"keyboard", "autotarget", "autotarget", "doubletapmine", "swapdiagonal", "blockreplace", "conveyorpathfinding",
	"buildautopause", "distinctcontrolgroups",
}
local KEYS = { "select", "diagonalPlacement", "rotatePlaced", "deselect", "boost" }

-- The case at hand.
local on: any, player: any, keys: any

local Keys: any = setmetatable({}, { __index = MockInput })
Keys.__index = Keys
function Keys.mouseX(self: any): number
	return self.x
end
function Keys.mouseY(self: any): number
	return self.y
end
function Keys.keyDown(self: any, key: any): boolean
	return self.down[key] == true
end
function Keys.keyTap(self: any, key: any): boolean
	return self.tapped[key] == true
end
function Keys.keyRelease(self: any, key: any): boolean
	return self.released[key] == true
end
function Keys.axis(self: any, key: any): number
	return self.axes[key] or 0
end
Keys.axisTap = Keys.axis
function Keys.isTouched(self: any, pointer: number?): boolean
	return (pointer or 0) < self.touches
end
function Keys.clear(self: any)
	self.down, self.tapped, self.released, self.axes = {}, {}, {}, {}
end

local function press(rand: any)
	for _ = 1, rand:randomInt(2) do
		local key = Binding[pick(rand, KEYS)]
		local how = rand:randomInt(2)
		if how == 2 then
			keys.released[key] = true
		else
			keys.down[key] = true
		end
		if how == 1 then
			keys.tapped[key] = true
		end
	end
	if one(rand, 2) then
		keys.axes[Binding.moveX] = rand:randomInt(-1, 1)
		keys.axes[Binding.moveY] = rand:randomInt(-1, 1)
	end
	if one(rand, 2) then
		keys.axes[Binding.zoom] = rand:randomInt(-2, 2) * 0.75
	end
	keys.touches = rand:randomInt(2)
end

local function planAt(rand: any, x: number, y: number): any
	local block = blockOf(rand, PLACED)
	local rotation = rand:randomInt(3)
	local plan: any
	if one(rand, 3) then
		plan = BuildPlan.new(Mathf.clampInt(x, 0, W - 1), Mathf.clampInt(y, 0, H - 1))
	else
		plan = BuildPlan.new(x, y, rotation, block, plannedConfig(rand))
	end
	plan.animScale = rand:random(1)
	return plan
end

local function damage(build: any, to: number)
	build.health = to
	Vars.indexer:notifyHealthChanged(build)
end

local function idle()
	on.block = nil
	on.selectPlans:clear()
	on.mode = PlaceMode.none
	on.lineMode, on.schematicMode, on.rebuildMode, on.commandMode = false, false, false, false
	on.lastSchematic = nil
	player.unit.plans:clear()
end

local function anyUnit(rand: any, from: number, to: number): any
	return units[rand:randomInt(from, to) + 1]
end
local function anyBuild(rand: any): any
	return builds:get(rand:randomInt(builds.size - 1))
end

-- Something for a gesture to act on.
local preparations: { [number]: (rand: any, x: number, y: number) -> () } = {}
preparations[0] = function(rand)
	on.block = blockOf(rand, PLACED)
	on.rotation = rand:randomInt(3)
	on.mode = PlaceMode.placing
	if one(rand, 2) then
		on.block.lastConfig = plannedConfig(rand)
	end
	if one(rand, 1) then
		on.lastBlock = on.block
	end
	if one(rand, 1) then
		on.selectPlans:clear()
	end
end
preparations[1] = preparations[0]
preparations[2] = function(rand, x, y)
	-- plans, the last of them under the finger
	if one(rand, 1) then
		on.block = nil
	end
	for i = rand:randomInt(3), 0, -1 do
		local px, py = spot(rand)
		local plan = planAt(rand, if i == 0 then x else px, if i == 0 then y else py)
		on.selectPlans:add(plan)
		if one(rand, 1) then
			on.lastPlaced = plan
		end
		if one(rand, 3) then
			player.unit.plans:addLast(plan:copy())
		end
	end
	on.selecting = one(rand, 1)
	on.down = true
	on.shiftDeltaX = rand:range(10)
	on.shiftDeltaY = rand:range(10)
end
preparations[3], preparations[4] = preparations[2], preparations[2]
preparations[5] = function(rand)
	for _ = 0, rand:randomInt(3) do
		local px, py = spot(rand)
		local plan = planAt(rand, px, py)
		if one(rand, 1) then
			plan.animScale = if one(rand, 1) then 0 else f32(0.0001)
		end
		on.removals:add(plan)
	end
end
preparations[6] = function(rand, x, y)
	-- a line, or an area to break
	on.mode = if one(rand, 1) then PlaceMode.placing else PlaceMode.breaking
	on.block = if on.mode == PlaceMode.placing or one(rand, 3) then blockOf(rand, PLACED) else nil
	on.lastBlock = if one(rand, 1) then on.block else nil
	on.commandMode = false
	on.lineMode = true
	on.lineStartX = x + rand:randomInt(-6, 6)
	on.lineStartY = y + rand:randomInt(-6, 6)
	on.lastLineX = if one(rand, 1) then x else on.lineStartX
	on.lastLineY = if one(rand, 1) then y else on.lineStartY
	if on.mode == PlaceMode.placing and one(rand, 1) then
		on:updateLine(on.lineStartX, on.lineStartY, x, y)
	end
end
preparations[7] = preparations[6]
preparations[8] = function(rand, x, y)
	-- what to copy, or to build again
	on.block = nil
	on.commandMode, on.lineMode = false, false
	on.schematicMode = not one(rand, 5)
	on.rebuildMode = one(rand, 1)
	on.mode = if on.rebuildMode and not one(rand, 5) then PlaceMode.rebuildSelect else PlaceMode.schematicSelect
	on.lineStartX = x + rand:randomInt(-6, 6)
	on.lineStartY = y + rand:randomInt(-6, 6)
	on.lastLineX, on.lastLineY = x, y
	if on.rebuildMode then
		for _ = 0, rand:randomInt(3) do
			local px = Mathf.clampInt(x + rand:randomInt(-6, 6), 0, W - 1)
			local py = Mathf.clampInt(y + rand:randomInt(-6, 6), 0, H - 1)
			local rotation = rand:randomInt(3)
			local plans = Vars.state.teams:get(Team.sharded).plans
			plans:addLast(Teams.BlockPlan.new(px, py, rotation, blockOf(rand, PLACED), nil))
		end
	end
end
preparations[9] = preparations[8]
preparations[10] = function(rand)
	idle()
	for _ = 1, rand:randomInt(3) do
		on.selectedUnits:add(anyUnit(rand, 1, 7))
	end
	for _ = 1, rand:randomInt(2) do
		on.commandBuildings:add(anyBuild(rand))
	end
	on.commandMode = not one(rand, 5)
	on.queueCommandMode = one(rand, 1)
	if one(rand, 1) then
		on.commandRect = true
		on.commandRectX = rand:random(W * 8)
		on.commandRectY = rand:random(H * 8)
		on.tappedOne = one(rand, 3)
	end
end
preparations[11] = preparations[10]
preparations[12] = function(rand, x, y)
	on.block = nil
	local what = item(rand)
	player.unit.stack:set(what, rand:randomInt(12))
	on.droppingItem = one(rand, 1)
	if one(rand, 1) then
		player.unit.mineTile = Vars.world:tile(x, y)
	end
end
preparations[13] = function(rand, x, y)
	-- what is left of another team's, or of none, under the finger
	idle()
	local tile = Vars.world:tile(x, y)
	if tile.build == nil then
		local block = blockOf(rand, { "copper-wall", "router", "duo" })
		local team = pick(rand, { Team.crux, Team.derelict, Team.sharded })
		tile:setBlock(block, team, rand:randomInt(3))
	end
	if tile.build ~= nil and one(rand, 1) then
		damage(tile.build, 5)
	end
	Vars.state.rules.coreCapture = one(rand, 1)
end
preparations[14] = function(rand)
	idle()
	on.manualShooting = one(rand, 3)
	player.unit.mineTile = nil
	local build = anyBuild(rand)
	if one(rand, 1) then
		damage(build, 7)
	end
	on.target = if one(rand, 1) then anyUnit(rand, 1, 8) else build
	if one(rand, 1) then
		on.lastTarget = on.target
	end
	on.crosshairScale = rand:random(1)
	local near = if one(rand, 1) then on.target else anyUnit(rand, 6, 8)
	if one(rand, 1) then
		local x = f32(near.x + rand:range(30))
		player.unit:set(x, f32(near.y + rand:range(30)))
	end
end
preparations[15] = preparations[14]
preparations[16] = function(rand)
	-- something to take, or a place to leave it at
	idle()
	local what = rand:randomInt(3)
	if what == 0 then
		on.payloadTarget = anyUnit(rand, 1, 8)
	elseif what <= 2 then
		on.payloadTarget = anyBuild(rand)
	else
		local x = rand:random(W * 8)
		on.payloadTarget = Vec2.new(x, rand:random(H * 8))
	end
	if what == 0 and one(rand, 5) then
		on.payloadTarget = Vars.content:unit("dagger"):create(Team.sharded)
	end
	if not one(rand, 2) then
		player.unit:set(on.payloadTarget.x, on.payloadTarget.y)
		player:set(on.payloadTarget.x, on.payloadTarget.y)
	end
	if EntityProcess.is(player.unit, "PayloadComp") and one(rand, 1) then
		player.unit:addPayload(BuildPayload.new(Vars.content:block("copper-wall"), Team.sharded))
	end
end
preparations[17] = preparations[16]
preparations[18] = function(rand)
	idle()
	if one(rand, 1) then
		on.unitTapped = anyUnit(rand, 1, 8)
	end
	if one(rand, 1) then
		on.buildingTapped = anyBuild(rand)
	end
	Vars.state.rules.possessionAllowed = not one(rand, 3)
end
preparations[19] = function(rand, x, y)
	on.lastSchematic = Schematic.new(Seq.new(), StringMap.new(), 3, 1)
	local px, py = spot(rand)
	on.selectPlans:add(planAt(rand, px, py))
	local rotation = rand:randomInt(3)
	on.selectPlans:add(BuildPlan.new(x, y, rotation, blockOf(rand, PLACED)))
end
preparations[20] = function(rand)
	-- the edges of the screen
	keys.x = pick(rand, { 0, 30, 60, 740, 770, 800 })
	keys.y = pick(rand, { 0, 30, 60, 540, 570, 600 })
end
preparations[21] = idle

local BUTTON = KeyCode.mouseLeft

-- What a finger does, by one of a listener's methods.
local gestures: { [number]: (rand: any, x: number, y: number) -> () } = {}
gestures[0] = function(rand, x, y)
	row(RESULT, bits(on:touchDown(x, y, if one(rand, 3) then 1 else 0, BUTTON)))
end
gestures[1] = gestures[0]
gestures[2] = function(_, x, y)
	row(RESULT, bits(on:touchUp(x, y, 0, BUTTON)))
end
gestures[3], gestures[4] = gestures[2], gestures[2]
gestures[5] = function(_, x, y)
	Vars.headless = false -- for the effects
	local ok, result = pcall(on.longPress, on, x, y)
	Vars.headless = true
	if not ok then
		error(result, 0)
	end
	row(RESULT, bits(result))
	local made: { any } = {}
	for _, e in Groups.all do
		if getmetatable(e) == EffectState then
			table.insert(made, e)
		end
	end
	for _, e in made do
		local which = if e.effect == Fx.select then 0 elseif e.effect == Fx.tapBlock then 1 else 2
		row(FOUND, 30, which, bits(e.x), bits(e.y), bits(e.rotation))
		e:remove()
	end
end
gestures[6] = gestures[5]
gestures[7] = function(rand, x, y)
	row(RESULT, bits(on:tap(x, y, rand:randomInt(1, 3), BUTTON)))
end
gestures[8], gestures[9], gestures[10] = gestures[7], gestures[7], gestures[7]
gestures[11] = function(rand, x, y)
	local dx = rand:range(60)
	local dy = rand:range(60)
	if one(rand, 1) then
		on.down = true
	end
	row(RESULT, bits(on:pan(x, y, dx, dy)))
end
gestures[12] = gestures[11]
gestures[13] = function(rand, x, y)
	row(RESULT, bits(on:panStop(x, y, 0, BUTTON)))
	local from = rand:random(20, 200)
	local to = rand:random(20, 200)
	if one(rand, 1) then
		on.lastZoom = rand:random(1, 5)
	end
	if one(rand, 3) then
		on.lastZoom = 0
	end
	row(RESULT, bits(on:zoom(from, to)))
end
gestures[14] = function(rand)
	local x = rand:randomInt(W - 1)
	local y = rand:randomInt(H - 1)
	local x2 = rand:randomInt(W - 1)
	local made = Vars.schematics:create(x, y, x2, rand:randomInt(H - 1))
	made.tiles:add(Schematic.Stile.new(Vars.content:block("item-source"), 0, 0, nil, 0))
	local how = rand:randomInt(2)
	if how == 2 then
		on:useSchematic(made)
	else
		on:useSchematic(made, how == 1)
	end
end
gestures[15] = function(rand)
	if one(rand, 1) then
		on:rotatePlans(on.selectPlans, if one(rand, 1) then 1 else -1)
	else
		on:flipPlans(on.selectPlans, one(rand, 1))
	end
end
gestures[16] = gestures[15]
gestures[17] = function(rand)
	if one(rand, 1) then
		Vars.state:set(State.menu)
	end
	on:updateState()
end
gestures[18] = function(rand)
	if one(rand, 2) then
		on:reset()
	end
	on:autoPan()
end
gestures[19] = function()
	local out = Seq.new()
	on:getSyncedPlans(out)
	inputs.plans(6, out)
end
gestures[20] = function()
	Events.fire(EventType.UnitDestroyEvent.new(player.unit))
end
gestures[21] = function(rand)
	local px, py = spot(rand)
	row(RESULT, bits(on:checkOverlapPlacement(px, py, blockOf(rand, PLACED))))
end

-- The handler's own fields.
local function own()
	local last, to = on.lastSchematic, on.payloadTarget
	row(
		STATE,
		on.mode.ordinal,
		on.lineStartX,
		on.lineStartY,
		on.lastLineX,
		on.lastLineY,
		bits(on.lineScale),
		bits(on.crosshairScale),
		code(on.lastTarget),
		bits(on.shiftDeltaX),
		bits(on.shiftDeltaY),
		bits(on.selecting),
		bits(on.lineMode),
		bits(on.schematicMode),
		bits(on.rebuildMode),
		bits(on.queueCommandMode),
		id(on.lastBlock),
		code(on.lastPlaced),
		bits(on.down),
		bits(on.manualShooting),
		code(on.target),
		if to == nil then -1 else bits(to.x),
		if to == nil then -1 else bits(to.y),
		code(on.unitTapped),
		code(on.buildingTapped),
		bits(on.vector.x),
		bits(on.vector.y),
		bits(on.movement.x),
		bits(on.movement.y),
		bits(on.targetPos.x),
		bits(on.targetPos.y),
		bits(on.lastZoom),
		bits(on.edgePan),
		bits(on.tappedOne),
		bits(on.commandRectX),
		bits(on.commandRectY),
		if last == nil then -1 else last.tiles.size,
		if last == nil then -1 else last.width,
		if last == nil then -1 else last.height,
		bits(on.bplan.animScale)
	)
	inputs.plans(5, on.removals)
end

local function state()
	inputs.state()
	own()
	local unit = player.unit
	local shoot, targets = 0, 0
	for _, mount in unit.mounts do
		targets += if mount.target ~= nil then 1 else 0
		shoot = Num.int32(shoot * 4 + (if mount.shoot then 1 else 0) + (if mount.rotate then 2 else 0))
	end
	row(
		PLAYER,
		bits(unit.x),
		bits(unit.y),
		bits(unit.rotation),
		bits(unit.vel.x),
		bits(unit.vel.y),
		bits(unit.aimX),
		bits(unit.aimY),
		bits(unit.isShooting),
		shoot,
		bits(player.boosting),
		bits(player.mouseX),
		bits(player.mouseY),
		if EntityProcess.is(unit, "PayloadComp") then unit.payloads.size else -1,
		targets
	)
end

-- What the scene, the interface and the game are like in a step.
local function setting(rand: any)
	local rules = Vars.state.rules
	local flag = pick(rand, FLAGS)
	if one(rand, 2) then
		Core.settings:put(flag, not Core.settings:getBool(flag))
	end
	flags.over = one(rand, 11)
	flags.field = one(rand, 11)
	flags.dialog = one(rand, 11)
	flags.keyboard = one(rand, 9)
	flags.scroll = one(rand, 5)
	flags.console = one(rand, 5)
	flags.cutscene = one(rand, 15)
	flags.scale = rand:random(1, 6)
	player.gone = one(rand, 9)
	player.shooting = one(rand, 2)
	flags.host = one(rand, 4)
	flags.client = one(rand, 7) and not flags.host
	if one(rand, 9) then
		rules.editor = true
	end
	rules.infiniteResources = one(rand, 5)
	local mode = rand:randomInt(15)
	Vars.state:set(if mode == 0 then State.menu elseif mode <= 2 then State.paused else State.playing)
	if one(rand, 5) then
		on.spectating = units[rand:randomInt(#units - 1) + 1]
	end
	for _, mount in player.unit.mounts do
		mount.target = units[7]
	end
end

-- Runs what a wrong player's action may stop, as a server's does.
local function validated(fn: () -> ())
	local ok, problem = pcall(fn)
	if not ok then
		if getmetatable(problem :: any) ~= ValidateException then
			error(problem, 0)
		end
		row(RESULT, 9999)
	end
end

local function step(rand: any, i: number)
	inputs.aim(rand)
	local x = Mathf.clampInt(World.toTile(Core.input:mouseWorldX()), 0, W - 1)
	local y = Mathf.clampInt(World.toTile(Core.input:mouseWorldY()), 0, H - 1)
	preparations[rand:randomInt(21)](rand, x, y)
	keys:clear()
	press(rand)
	local rules = Vars.state.rules
	local editor = rules.editor
	setting(rand)
	inputs.delta(rand)
	local op = rand:randomInt(21)
	row(OP, i, op)
	validated(function()
		gestures[op](rand, keys.x, keys.y)
	end)
	inputs.updateTeams()
	state()
	row(
		RESULT,
		bits(on:showCancel()),
		bits(on:hasSchematic()),
		bits(on:isPlacing()),
		bits(on:isBreaking()),
		bits(on:isRebuildSelecting()),
		bits(on:selectedBlock()),
		bits(on:isLinePlacing()),
		bits(on:isAreaBreaking()),
		bits(on:getMouseX()),
		bits(on:getMouseY())
	)
	validated(function()
		on:update()
	end)
	Vars.state:set(State.playing)
	player.gone = false
	flags.host, flags.client = false, false
	inputs.updateTeams()
	state()
	return editor
end

local function draw(rand: any, list: any)
	Time.globalTime = rand:random(200)
	Time.time = rand:random(200)
	Vars.renderer.camerascale = if one(rand, 1) then 1 else rand:random(1.5, 6)
	-- at 2/3 a crosshair has no size, and which way it points is all rounding
	if math.abs(Mathf.lerpDelta(on.crosshairScale, 1, f32(0.2)) - 2 / 3) < 0.01 then
		on.crosshairScale = f32(0.9)
	end
	Core.camera:update()
	list:begin()
	if one(rand, 2) then
		Draw.mixcol(Pal.sap, 0.5)
	end
	Lines.stroke(3)
	on:drawBottom()
	on:drawTop()
	on:drawOverSelect()
	Draw.rect("probe", 1, 2)
	Lines.line(3, 4, 5, 6)
	list:finish()
	Draw.reset()
	Draw.z(0)
	inputs.plans(7, on.selectPlans)
	inputs.plans(8, on.removals)
	row(RESULT, bits(on.crosshairScale), code(on.lastTarget), bits(on.bplan.animScale))
end

local function runCase(case: any, steps: number, list: any): string?
	local rand = Rand.new(case.seed)
	table.clear(flags)
	inputs.startLog({ kept = {} })
	Time.clear()
	Time.setInternalTime(1000)
	Time.time = 1000
	Mathf.rand:setSeed(case.seed + 2)
	on = MobileInput.new()
	on.inv, on.config, on.planConfig = inputs.inventory, setmetatable({}, inputs.Config), inputs.planConfig
	Vars.control.input = on
	inputs.use(on, keys, on.config)
	keys:clear()
	player.boosting, player.mouseX, player.mouseY = false, 0, 0
	for _, flag in FLAGS do
		Core.settings:put(flag, one(rand, 1))
	end
	inputs.makeCase(rand)
	inputs.clearHandler(rand)
	inputs.startLog(case.log)
	Mathf.rand:setSeed(case.seed + 1)
	for i = 0, steps - 1 do
		local ok, editor = pcall(step, rand, i)
		if not ok then
			return `step {i}: {editor}`
		elseif inputs.bad() ~= nil then
			return `step {i}, {inputs.bad()}`
		end
		local fine, problem = pcall(draw, rand, list)
		if not fine then
			return `step {i}, drawing: {problem}`
		end
		local want = case.drawn[i + 1]
		local why = drawn.difference(list, want[2])
		if why == nil and inputs.hashOf(list) ~= want[3] then
			why = "a name or a color differs in what Java's file leaves out"
		end
		why = why or inputs.sumsDiffer(list, want)
		if why ~= nil then
			return `step {i}, drawing: {why}`
		end
		Vars.state.rules.editor = editor
		Time.time = 1000
		Time.delta = 1
	end
	row(LAST, Mathf.rand:nextInt(), rand:nextInt())
	Time.clear()
	return inputs.endLog(case.log)
end

-- The interface and the scene, as the case's flags have them.
local function interface()
	local function flag(name: string): () -> any
		return function(): any
			return flags[name]
		end
	end
	Core.scene = {
		hasMouse = flag("over"),
		hasField = flag("field"),
		hasDialog = flag("dialog"),
		hasKeyboard = flag("keyboard"),
		hasScroll = flag("scroll"),
	}
	Vars.ui.consolefrag = { shown = flag("console") }
	Vars.renderer.scaleCamera = function(_: any, by: number)
		row(CALLED, 40, bits(by))
	end
	Vars.renderer.setScale = function(_: any, to: number)
		row(CALLED, 48, bits(to))
	end
	Vars.renderer.getScale = flag("scale")
	-- What a block's own drawing lights is its own lane's to check.
	Vars.renderer.lights = { add = function() end, line = function() end }
	Vars.renderer.pixelate = true
end

return keep({ Core, Fonts, Icon, Time, Vars }, {
	["a touch screen's handler does with its gestures what Java's does, and draws the same"] = function()
		local data = json.decode(fs.readFile("data/upstream/vectors/ai-input-mobile.json"))
		assert.equal(#data.cases, 40)
		inputs.withGame(function(_, player_)
			player = player_
			Vars.mobile = true
			keys = setmetatable(MockInput.new(), Keys)
			keys.x, keys.y, keys.touches = 0, 0, 0
			Core.input = keys
			local list = inputs.drawing(data.font)
			interface()
			Vars.schematics = Schematics.new()
			Core.settings:put("effects", true)
			Events.on(EventType.LineConfirmEvent, function()
				row(EVENT, 4)
			end)
			Events.on(EventType.TapEvent, function(e: any)
				row(EVENT, 5, code(e.tile))
			end)
			on = MobileInput.new()
			inputs.startLog(data.fresh)
			own()
			assert.equal(inputs.endLog(data.fresh), nil, "a new handler")

			local wrong = {}
			for _, case in data.cases do
				local bad = runCase(case, data.steps, list)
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
})
