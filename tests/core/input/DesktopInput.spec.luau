--!strict
-- Rodustry: original file (GPL-3.0).
-- The desktop's input against data/upstream/vectors/ai-input-desktop.json (tools/extract/VectorsAiInput.java): in 40 real
-- worlds, a handler has 40 updates each, with keys, axes, a mouse, a scene, an interface and a game that are what the
-- same draws make them in Java. After every update its fields, its plans, its unit's aim and speed and the calls it made
-- match, floats to the bit, and so does what it then draws.
--
-- What it builds, the hints, the schematic's controls and the buttons over the blocks, is ai-desktop.json's
-- (tools/extract/VectorsAiDesktop.java), step by step.

local BuildPayload: any = require("../../../src/core/world/blocks/payloads/BuildPayload")
local CommandAI: any = require("../../../src/core/ai/types/CommandAI")
local Core: any = require("../../../src/core/arc/Core")
local DesktopInput: any = require("../../../src/core/input/DesktopInput")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local EntityProcess: any = require("../../../src/core/entities/EntityProcess")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local Fonts: any = require("../../../src/core/ui/Fonts")
local Icon: any = require("../../../src/core/gen/Icon")
local IntSeq: any = require("../../../src/core/arc/struct/IntSeq")
local KeyBind: any = require("../../../src/core/arc/input/KeyBind")
local KeyCode: any = require("../../../src/core/arc/input/KeyCode")
local Lines: any = require("../../../src/core/arc/graphics/g2d/Lines")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local PlaceMode = require("../../../src/core/input/PlaceMode")
local PlanetGenerator: any = require("../../../src/core/maps/generators/PlanetGenerator")
local Planets: any = require("../../../src/core/content/Planets")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local GameState = require("../../../src/core/core/GameState")
local MockInput = require("../../../src/core/arc/mock/MockInput")
local Binding: any = require("../../../src/core/input/Binding")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Queue = require("../../../src/core/arc/struct/Queue")
local Rand = require("../../../src/core/arc/math/Rand")
local Schematic: any = require("../../../src/core/game/Schematic")
local Schematics: any = require("../../../src/core/game/Schematics")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings: any = require("../../../src/core/arc/Settings")
local StringMap: any = require("../../../src/core/arc/struct/StringMap")
local Team: any = require("../../../src/core/game/Team")
local Teams: any = require("../../../src/core/game/Teams")
local Time: any = require("../../../src/core/arc/util/Time")
local Tooltip: any = require("../../../src/core/arc/scene/ui/Tooltip")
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
local screens = require("../../screens")

local OP, RESULT, STATE, CALLED = inputs.OP, inputs.RESULT, inputs.STATE, inputs.CALLED
local PLAYER, EVENT, LAST, FOUND = inputs.PLAYER, inputs.EVENT, inputs.LAST, inputs.FOUND
local PLACED, W, H = inputs.PLACED, inputs.W, inputs.H
local bits, code, one, pick, row = inputs.bits, inputs.code, inputs.one, inputs.pick, inputs.row
local item, blockOf, plannedConfig = inputs.item, inputs.blockOf, inputs.plannedConfig
local spot, units, builds, flags = inputs.spot, inputs.units, inputs.builds, inputs.flags
local State = GameState.State

-- A clock Java's vectors can't be sure of: a time is either ahead of it or long gone.
local NOW = 1700000000000
local SOON = NOW + 1000000

-- stylua: ignore
local ANY_KEYS = {
	"boost", "respawn", "control", "select", "deselect", "breakBlock", "clearBuilding", "pauseBuilding", "schematicSelect",
	"rebuildSelect", "schematicFlipX", "schematicFlipY", "diagonalPlacement", "rotatePlaced", "commandMode", "commandQueue",
	"createControlGroup", "selectAcrossScreen", "pan", "mouseMove", "detachCamera", "teleportCursor", "ping", "pickupCargo",
	"dropCargo",
}
-- stylua: ignore
local COMMAND_KEYS = {
	"selectAllUnits", "selectAllUnitTransport", "selectAllUnitFactories", "blockSelect01", "blockSelect01", "blockSelect02",
	"blockSelect02", "blockSelect10",
}
-- stylua: ignore
local UI_KEYS = {
	"minimap", "planetMap", "research", "schematicMenu", "toggleBlockStatus", "togglePowerLines", "playerList",
	"debugHitboxes",
}
-- stylua: ignore
local FLAGS = {
	"hints", "buildautopause", "smoothcamera", "commandmodehold", "distinctcontrolgroups", "doubletapmine", "blockreplace",
	"conveyorpathfinding", "swapdiagonal",
}

-- The case at hand.
local on: any, player: any, keys: any
local cursors: { any } = {}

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
function Keys.ctrl(self: any): boolean
	return self.control
end
function Keys.clear(self: any)
	self.down, self.tapped, self.released, self.axes, self.control = {}, {}, {}, {}, false
end
-- 0 held, 1 pressed, 2 let go.
function Keys.press(self: any, name: string, how: number)
	local key = Binding[name]
	assert.equal(key ~= nil, true, name)
	if how == 2 then
		self.released[key] = true
	else
		self.down[key] = true
	end
	if how == 1 then
		self.tapped[key] = true
	end
end

local presses: { [number]: (rand: any) -> () } = {}
presses[0] = function(rand)
	keys:press("select", rand:randomInt(2))
end
presses[1] = presses[0]
presses[2] = function(rand)
	keys:press("breakBlock", rand:randomInt(2))
end
presses[3] = function(rand)
	local name = if one(rand, 1) then "schematicSelect" else "rebuildSelect"
	keys:press(name, rand:randomInt(2))
	if one(rand, 1) then
		keys:press("breakBlock", rand:randomInt(2))
	end
end
presses[4] = function(rand)
	keys:press("commandMode", rand:randomInt(1))
	keys:press(pick(rand, COMMAND_KEYS), 1)
	if one(rand, 2) then
		keys:press("selectAcrossScreen", 0)
	end
	if one(rand, 1) then
		keys:press("createControlGroup", 0)
	end
end
presses[5] = function(rand)
	local name = if one(rand, 1) then "pickupCargo" else "dropCargo"
	keys:press(name, rand:randomInt(1))
end
presses[6] = function(rand)
	keys:press(pick(rand, UI_KEYS), 1)
end
presses[7] = function()
	keys:press("control", 0)
	keys:press("select", 1)
end
presses[8] = function() end

local function press(rand: any)
	presses[rand:randomInt(8)](rand)
	for _ = 1, rand:randomInt(2) do
		local name = pick(rand, ANY_KEYS)
		keys:press(name, rand:randomInt(2))
	end
	if one(rand, 1) then
		keys.axes[Binding.moveX] = rand:randomInt(-1, 1)
		keys.axes[Binding.moveY] = rand:randomInt(-1, 1)
	end
	if one(rand, 3) then
		keys.axes[Binding.rotate] = rand:randomInt(-2, 2) * 0.75
	end
	if one(rand, 3) then
		keys.axes[Binding.zoom] = rand:randomInt(-2, 2) * 0.75
	end
	keys.control = one(rand, 3)
end

-- What the last thing prepared needs of the keys: the first one's how, and the rest held.
local wanted: { string } = {}
local wantedHow = 0
local function needs(how: number, ...: string)
	wantedHow, wanted = how, { ... }
end

-- Something for the keys to act on.
local preparations: { [number]: (rand: any, x: number, y: number) -> () } = {}
preparations[0] = function(rand)
	on.block = if one(rand, 3) then nil else blockOf(rand, PLACED)
	on.rotation = rand:randomInt(3)
	if on.block ~= nil and one(rand, 2) then
		on.block.lastConfig = plannedConfig(rand)
	end
end
preparations[1] = preparations[0]
preparations[2] = function(rand, x, y)
	-- a plan under the mouse
	on.block = nil
	local plan: any
	if one(rand, 2) then
		plan = BuildPlan.new(x, y)
	else
		local rotation = rand:randomInt(3)
		plan = BuildPlan.new(x, y, rotation, blockOf(rand, PLACED))
	end
	plan.initialized = one(rand, 3)
	if one(rand, 3) then
		plan.progress = rand:random(1)
	end
	player.unit.plans:addLast(plan)
	if one(rand, 1) then
		local x2 = rand:randomInt(W - 1)
		local y2 = rand:randomInt(H - 1)
		local rotation = rand:randomInt(3)
		player.unit.plans:addLast(BuildPlan.new(x2, y2, rotation, blockOf(rand, PLACED)))
	end
	if one(rand, 2) then
		on.splan = plan
	end
	on.mode = PlaceMode.none
end
preparations[3] = preparations[2]
preparations[4] = function(rand, x, y)
	on.block = nil
	for _ = 0, rand:randomInt(2) do
		local block = blockOf(rand, PLACED)
		local px, py = spot(rand)
		local rotation = rand:randomInt(3)
		on.selectPlans:add(BuildPlan.new(px, py, rotation, block, plannedConfig(rand)))
	end
	if one(rand, 1) then
		local bridge = Vars.content:block("bridge-conveyor")
		on.selectPlans:add(BuildPlan.new(x, y, 0, bridge, Point2.new(2, 0)))
		on.selectPlans:add(BuildPlan.new(x + 2, y, 0, bridge))
	end
	on.schematicX = x + rand:randomInt(-1, 1)
	on.schematicY = y
	if one(rand, 1) then
		on.lastSchematic = Schematic.new(Seq.new(), StringMap.new(), 3, 1)
	end
	if one(rand, 2) then
		needs(1, "deselect")
	end
end
preparations[5] = function(rand, x, y)
	local mode = rand:randomInt(3)
	on.mode = if mode == 0
		then nil
		elseif mode == 1 then PlaceMode.none
		elseif mode == 2 then PlaceMode.breaking
		else PlaceMode.placing
	if on.mode == PlaceMode.placing then
		on.block = blockOf(rand, PLACED)
	end
	on.selectX = if one(rand, 2) then -1 else x + rand:randomInt(-6, 6)
	on.selectY = if one(rand, 4) then -1 else y + rand:randomInt(-6, 6)
	on.schemX = if one(rand, 3) then -1 else x + rand:randomInt(-6, 6)
	on.schemY = if one(rand, 4) then -1 else y + rand:randomInt(-6, 6)
	on.deleting = one(rand, 1)
	if one(rand, 2) then
		on.lastLineX, on.lastLineY = x, y - rand:randomInt(1)
		needs(rand:randomInt(1, 2), "diagonalPlacement")
	end
end
preparations[6] = preparations[5]
preparations[7] = function(rand)
	on.block = nil
	for _ = 1, rand:randomInt(3) do
		on.selectedUnits:add(units[rand:randomInt(1, 7) + 1])
	end
	for _ = 1, rand:randomInt(2) do
		on.commandBuildings:add(builds:get(rand:randomInt(builds.size - 1)))
	end
	on.commandMode = true
	if one(rand, 1) then
		-- one that isn't in the world
		local gone = Vars.content:unit("dagger"):create(Team.sharded)
		gone.id = inputs.FIRST + 50
		on.selectedUnits:add(gone)
	end
end
preparations[8] = function(rand, x, y)
	on.block = nil
	local what = item(rand)
	player.unit.stack:set(what, rand:randomInt(12))
	on.droppingItem = one(rand, 1)
	if one(rand, 1) then
		player.unit.mineTile = Vars.world:tile(x, y)
	end
	on.prevSelected = Vars.world:tile(x, y)
	if one(rand, 1) then
		player.unit.plans:clear()
		needs(1, "deselect")
	end
end
preparations[-1] = function()
	on.block = nil
	on.selectPlans:clear()
	on.mode = PlaceMode.none
	player.unit.plans:clear()
end

preparations[14] = function(rand)
	-- over something to take, or to leave it on
	local over = if one(rand, 1)
		then units[rand:randomInt(#units - 1) + 1]
		else builds:get(rand:randomInt(builds.size - 1))
	player.unit:set(over.x, over.y)
	player:set(over.x, over.y)
	if EntityProcess.is(player.unit, "PayloadComp") and one(rand, 1) then
		player.unit:addPayload(BuildPayload.new(Vars.content:block("copper-wall"), Team.sharded))
	end
	local name = if one(rand, 1) then "dropCargo" else "pickupCargo"
	needs(rand:randomInt(1), name)
end
preparations[15] = preparations[14]
preparations[16] = function(rand)
	-- a block that would shoot where others do, or has a config
	if one(rand, 1) then
		on.block = Vars.content:block("duo")
		Vars.state.rules.placeRangeCheck = true
		for _, b in builds do
			b.wasVisible = true
		end
	else
		on.block = Vars.content:block("sorter")
		on.block.lastConfig = item(rand)
	end
	on.mode = PlaceMode.none
end
preparations[17] = function(rand)
	-- a control group with units that are gone
	on.block = nil
	on.commandMode = true
	local first = units[rand:randomInt(1, 5) + 1].id
	on.controlGroups[1] = IntSeq.with(first, 5, 6, units[rand:randomInt(1, 5) + 1].id, 7)
	needs(1, "blockSelect01", "commandMode")
end
preparations[18] = function(rand, x, y)
	-- breaks what it copies, or places a line from its end, or breaks from far away
	local how = rand:randomInt(3)
	on.selectPlans:clear()
	on.block = nil
	on.mode = PlaceMode.breaking
	on.selectX = x + rand:randomInt(-6, 6)
	on.selectY = y + rand:randomInt(-6, 6)
	on.schemX, on.schemY = on.selectX, on.selectY
	if how <= 1 then
		needs(2, "breakBlock", "schematicSelect")
	elseif how == 2 then
		on.mode = PlaceMode.placing
		on.block = Vars.content:block("conveyor")
		needs(2, "select", "boost")
	else
		on.selectX = x - rand:randomInt(50, 120)
		if one(rand, 1) then
			needs(0, "breakBlock", "schematicSelect")
		else
			needs(0, "breakBlock")
		end
		if one(rand, 2) then
			on.schemX = -1
		end
	end
end
preparations[19] = preparations[18]
preparations[20] = function(_, x, y)
	local tile = Vars.world:tile(x, y)
	if tile.build == nil then
		tile:setBlock(Vars.content:block("duo"), Team.sharded, 0)
	end
	on.recentRespawnTimer = 0
	needs(1, "select", "control")
end
preparations[21] = function()
	needs(1, "teleportCursor")
end
preparations[22] = preparations[21]
preparations[23] = function(rand, x, y)
	-- mines what is under the mouse, or no longer does
	on.block = nil
	on.selectPlans:clear()
	on.mode = PlaceMode.none
	player.unit.plans:clear()
	local tile = Vars.world:tile(x, y)
	if one(rand, 1) then
		player.unit.mineTile = tile
	end
	on.prevSelected = if one(rand, 1) then tile else nil
	needs(1, "select")
end
preparations[24] = function(rand)
	preparations[-1](rand, 0, 0)
	on.isBuilding = one(rand, 1)
	player.shooting = true
	needs(1, "pauseBuilding")
end
preparations[9] = function(rand, x, y)
	-- what is left of another team's, or of none, under the mouse
	on.block = nil
	on.selectPlans:clear()
	local tile = Vars.world:tile(x, y)
	if tile.build == nil then
		local block = blockOf(rand, { "copper-wall", "router", "conveyor" })
		local team = if one(rand, 3) then Team.crux else Team.derelict
		tile:setBlock(block, team, rand:randomInt(3))
	end
	if one(rand, 1) then
		needs(1, "select")
	end
end
preparations[10] = function(rand, x, y)
	-- what was destroyed around the mouse
	on.block = nil
	on.selectX, on.selectY = -1, -1
	on.mode = PlaceMode.none
	on.schemX = x + rand:randomInt(-6, 0)
	on.schemY = y + rand:randomInt(-6, 0)
	for _ = 0, rand:randomInt(3) do
		local px = Mathf.clampInt(x + rand:randomInt(-6, 6), 0, W - 1)
		local py = Mathf.clampInt(y + rand:randomInt(-6, 6), 0, H - 1)
		local rotation = rand:randomInt(3)
		local plans = Vars.state.teams:get(Team.sharded).plans
		plans:addLast(Teams.BlockPlan.new(px, py, rotation, blockOf(rand, PLACED), nil))
	end
	needs(2, "rebuildSelect")
end
preparations[11] = function(rand)
	Core.settings:put("detach-camera", one(rand, 1))
	on.panning = true
	needs(1, "detachCamera")
end
preparations[12] = function(rand, x, y)
	-- the player's plans, the last of them under the mouse
	on.block = nil
	on.selectPlans:clear()
	on.mode = PlaceMode.none
	on.movedPlan = one(rand, 3)
	for _ = 0, rand:randomInt(2) do
		local px = rand:randomInt(W - 1)
		local py = rand:randomInt(H - 1)
		local rotation = rand:randomInt(3)
		player.unit.plans:addLast(BuildPlan.new(px, py, rotation, blockOf(rand, PLACED)))
	end
	local rotation = rand:randomInt(3)
	player.unit.plans:addLast(BuildPlan.new(x, y, rotation, blockOf(rand, PLACED)))
	needs(2, "select")
end
preparations[13] = function(rand)
	on.block = nil
	on.commandMode = true
	for _ = 0, rand:randomInt(2) do
		on.selectedUnits:add(units[rand:randomInt(1, 7) + 1])
	end
	for _ = 0, rand:randomInt(2) do
		on.commandBuildings:add(builds:get(rand:randomInt(builds.size - 1)))
	end
	needs(1, if one(rand, 1) then "commandQueue" else pick(rand, COMMAND_KEYS), "commandMode")
end

local function cursor(which: any): number
	local index = table.find(cursors, which)
	return if index ~= nil then 99 + index else which.ordinal
end

-- The handler's own fields.
local function own()
	local last = on.lastSchematic
	row(
		STATE,
		if on.mode == nil then -1 else on.mode.ordinal,
		cursor(on.cursorType),
		on.selectX,
		on.selectY,
		on.schemX,
		on.schemY,
		on.lastLineX,
		on.lastLineY,
		on.schematicX,
		on.schematicY,
		bits(on.selectScale),
		code(on.splan),
		bits(on.deleting),
		bits(on.shouldShoot),
		bits(on.panning),
		bits(on.movedPlan),
		code(on.prevSelected),
		on.lastCtrlGroup,
		bits(on.changedCursor),
		bits(on.buildPlanMouseOffsetX),
		bits(on.buildPlanMouseOffsetY),
		bits(on.tappedOne),
		bits(on.commandRectX),
		bits(on.commandRectY),
		bits(on.buildWasAutoPaused),
		bits(on.recentRespawnTimer),
		if last == nil then -1 else last.tiles.size,
		if last == nil then -1 else last.width,
		if last == nil then -1 else last.height,
		bits(on.bplan.config == nil)
	)
	for i = 1, #DesktopInput.controlGroupBindings do
		local group = on.controlGroups[i]
		if group == nil then
			continue
		end
		row(FOUND, 20, i - 1, group.size)
		for j = 0, group.size - 1 do
			row(FOUND, 21, group:get(j))
		end
	end
end

local function state()
	inputs.state()
	own()
	local unit = player.unit
	local shoot, targets = 0, 0
	for _, u in units do
		local ai = u.controller
		if CommandAI.instanceOf(ai) then
			local to, attacked = ai.targetPos, ai.attackTarget
			row(FOUND, 22, code(u), if to == nil then -1 else bits(to.x), code(attacked), ai.commandQueueField.size)
		end
	end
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
		bits(on.movement.x),
		bits(on.movement.y),
		bits(player.boosting),
		bits(player.mouseX),
		bits(player.mouseY),
		if EntityProcess.is(unit, "PayloadComp") then unit.payloads.size else -1,
		targets
	)
end

-- What may follow an update.
local others: { [number]: (rand: any) -> () } = {}
others[0] = function(rand)
	local button = pick(rand, { KeyCode.mouseLeft, KeyCode.mouseRight, KeyCode.mouseMiddle })
	on.commandMode = not one(rand, 3)
	if one(rand, 1) then
		on.selectedUnits:add(units[rand:randomInt(1, 5) + 1])
	end
	local tapped = on:tap(keys.x, keys.y, rand:randomInt(1, 2), button)
	row(RESULT, bits(tapped), bits(on:touchDownGesture(keys.x, keys.y, 0, button)))
end
others[1] = function(rand)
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
others[2] = function(rand)
	local x = rand:random(100)
	on:panCamera(Vec2.new(x, rand:random(100)))
end
others[3] = function(rand)
	if one(rand, 1) then
		Vars.state:set(State.menu)
	end
	on:updateState()
end
others[4] = function(rand)
	if one(rand, 5) then
		on:reset()
	end
end
for i = 5, 7 do
	others[i] = function() end
end

-- What the scene, the interface and the game are like in a step.
local function setting(rand: any, focuses: { any })
	local settings, rules = Core.settings, Vars.state.rules
	if one(rand, 5) then
		local flag = pick(rand, FLAGS)
		settings:put(flag, not settings:getBool(flag))
	end
	if settings:getBool("detach-camera") and one(rand, 2) then
		settings:put("detach-camera", false)
	end
	flags.over = one(rand, 7)
	flags.field = one(rand, 15)
	flags.dialog = one(rand, 15)
	flags.keyboard = one(rand, 9)
	flags.scroll = one(rand, 5)
	flags.focus = focuses[rand:randomInt(3)]
	flags.chatting = one(rand, 11)
	flags.minimap = one(rand, 11)
	flags.hud = not one(rand, 5)
	flags.console = one(rand, 11)
	flags.cutscene = one(rand, 15)
	player.gone = one(rand, 9)
	player.shooting = one(rand, 2)
	flags.host = one(rand, 5)
	flags.client = one(rand, 11) and not flags.host
	if one(rand, 9) then
		rules.editor = true
	end
	rules.infiniteResources = one(rand, 5)
	rules.sector = if one(rand, 5) then Planets.serpulo.sectors:get(15) else nil
	Vars.state.gameOver = one(rand, 7)
	Vars.state.won = one(rand, 1)
	rules.pvp = one(rand, 3)
	local mode = rand:randomInt(15)
	Vars.state:set(if mode == 0 then State.menu elseif mode <= 2 then State.paused else State.playing)
	if one(rand, 5) then
		on.spectating = units[rand:randomInt(#units - 1) + 1]
	end
	on.selectMillis = if one(rand, 1) then SOON else 0
	on.lastCtrlGroupSelectMillis = if one(rand, 1) then SOON else 0
	on.lastPayloadKeyTapMillis = if one(rand, 3) then SOON else 0
	on.lastPayloadKeyHoldMillis = if one(rand, 3) then SOON else 0
end

local function clocks(): { number }
	return { on.selectMillis, on.lastCtrlGroupSelectMillis, on.lastPayloadKeyTapMillis, on.lastPayloadKeyHoldMillis }
end

local function step(rand: any, i: number, focuses: { any })
	inputs.aim(rand)
	local x = Mathf.clampInt(World.toTile(Core.input:mouseWorldX()), 0, W - 1)
	local y = Mathf.clampInt(World.toTile(Core.input:mouseWorldY()), 0, H - 1)
	wanted = {}
	preparations[rand:randomInt(24)](rand, x, y)
	keys:clear()
	press(rand)
	for j, name in wanted do
		keys:press(name, if j == 1 then wantedHow else 0)
	end
	Binding.commandQueue.value = KeyBind.Axis.new(if one(rand, 1) then KeyCode.c else KeyCode.mouseMiddle)
	local rules = Vars.state.rules
	local editor = rules.editor
	setting(rand, focuses)
	local set = clocks()
	if one(rand, 5) then
		Core.settings:remove("distinctcontrolgroups")
	end
	for _, mount in player.unit.mounts do
		mount.target = units[7]
	end
	inputs.delta(rand)
	row(OP, i)
	row(RESULT, bits(on:showHint()))
	local ok, problem = pcall(on.update, on)
	if not ok then
		if getmetatable(problem) ~= ValidateException then
			error(problem, 0)
		end
		row(RESULT, 9999)
	end
	for j, at in clocks() do
		row(RESULT, j - 1, bits(at ~= set[j]))
	end
	others[rand:randomInt(7)](rand)
	row(
		RESULT,
		bits(on:isBreaking()),
		bits(on:selectedBlock()),
		bits(on:isPlacing()),
		bits(on:getMouseX()),
		bits(on:getMouseY())
	)
	Vars.state:set(State.playing)
	rules.sector = nil
	rules.editor = editor
	Vars.state.gameOver = false
	player.gone = false
	flags.host, flags.client = false, false
	inputs.updateTeams()
	state()
end

local function draw(rand: any, list: any)
	Time.globalTime = rand:random(200)
	Time.time = rand:random(200)
	Vars.renderer.camerascale = if one(rand, 1) then 1 else rand:random(1.5, 6)
	Core.camera:update()
	list:begin()
	on:drawBottom()
	Lines.stroke(3)
	on:drawTop()
	Draw.rect("probe", 1, 2)
	Lines.line(3, 4, 5, 6)
	list:finish()
	Draw.reset()
	Draw.z(0)
end

local function runCase(case: any, steps: number, list: any, focuses: { any }): string?
	local rand = Rand.new(case.seed)
	table.clear(flags)
	inputs.startLog({ kept = {} })
	Time.clear()
	Time.setInternalTime(1000)
	Time.time = 1000
	Mathf.rand:setSeed(case.seed + 2)
	on = DesktopInput.new()
	on.inv, on.config, on.planConfig = inputs.inventory, setmetatable({}, inputs.Config), inputs.planConfig
	Vars.control.input = on
	inputs.use(on, keys, on.config)
	keys:clear()
	player.boosting, player.mouseX, player.mouseY = false, 0, 0
	for _, flag in FLAGS do
		Core.settings:put(flag, one(rand, 1))
	end
	Core.settings:put("detach-camera", false)
	Core.settings:put("drawhitboxes", false)
	Core.settings:put("blockstatus", false)
	Core.settings:put("lasersopacity", 60)
	Core.settings:put("preferredlaseropacity", 100)
	inputs.makeCase(rand)
	inputs.clearHandler(rand)
	inputs.startLog(case.log)
	Mathf.rand:setSeed(case.seed + 1)
	for i = 0, steps - 1 do
		local ok, problem = pcall(step, rand, i, focuses)
		if not ok then
			return `step {i}: {problem}`
		elseif inputs.bad() ~= nil then
			return `step {i}, {inputs.bad()}`
		end
		ok, problem = pcall(draw, rand, list)
		if not ok then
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
		Time.time = 1000
		Time.delta = 1
	end
	for _, flag in { "detach-camera", "drawhitboxes", "blockstatus" } do
		row(RESULT, bits(Core.settings:getBool(flag)))
	end
	row(RESULT, Core.settings:getInt("lasersopacity"), Core.settings:getInt("preferredlaseropacity"))
	row(LAST, Mathf.rand:nextInt(), rand:nextInt())
	Time.clear()
	return inputs.endLog(case.log)
end

-- The interface and the scene, as the case's flags have them.
local function interface(): { any }
	local function flag(name: string): () -> any
		return function(): any
			return flags[name]
		end
	end
	local function called(n: number): any
		return {
			toggle = function()
				row(CALLED, n)
			end,
		}
	end
	local Element: any = require("../../../src/core/arc/scene/Element")
	local focuses: { any } = { Element.new(), Element.new(), Element.new() }
	focuses[0] = nil
	Core.scene = {
		hasMouse = flag("over"),
		hasField = flag("field"),
		hasDialog = flag("dialog"),
		hasKeyboard = flag("keyboard"),
		hasScroll = flag("scroll"),
		getKeyboardFocus = flag("focus"),
	}
	Core.graphics.cursor = function(_: any, which: any)
		row(CALLED, 41, cursor(which))
	end
	cursors = { {}, {}, {}, {} }
	local list, minimap = called(42), called(43)
	list.content = focuses[2]
	minimap.elem, minimap.shown = focuses[3], flag("minimap")
	Vars.ui = {
		chatfrag = { shown = flag("chatting") },
		listfrag = list,
		minimapfrag = minimap,
		hudfrag = { shown = flag("hud") },
		consolefrag = { shown = flag("console") },
		planet = called(44),
		research = called(45),
		schematics = called(46),
		repairCursor = cursors[1],
		drillCursor = cursors[2],
		targetCursor = cursors[3],
		unloadCursor = cursors[4],
		showTextInput = function(_: any, title: string, text: string, length: number, def: string, fn: (string) -> ())
			row(CALLED, 47, #title, #text, length, #def)
			fn("here")
		end,
	}
	Vars.renderer.scaleCamera = function(_: any, by: number)
		row(CALLED, 40, bits(by))
	end
	-- What a block's own drawing lights is its own lane's to check.
	Vars.renderer.lights = { add = function() end, line = function() end }
	Vars.renderer.pixelate = true
	return focuses
end

return keep({ Core, Fonts, Icon, Time, Vars }, {
	["a desktop's handler goes by its keys and its mouse as Java's does, and draws the same"] = function()
		local data = json.decode(fs.readFile("data/upstream/vectors/ai-input-desktop.json"))
		assert.equal(#data.cases, 40)
		inputs.withGame(function(_, player_)
			player = player_
			Time.millis = function(): number
				return NOW
			end
			keys = setmetatable(MockInput.new(), Keys)
			keys.x, keys.y = 0, 0
			Core.input = keys
			local list = inputs.drawing(data.font)
			local focuses = interface()
			Vars.schematics = Schematics.new()
			-- The generator's own, which isn't ported, has PlanetGenerator's sectors.
			Planets.serpulo.generator = setmetatable({}, PlanetGenerator)
			Events.on(EventType.LineConfirmEvent, function()
				row(EVENT, 4)
			end)
			Events.on(EventType.TapEvent, function(e: any)
				row(EVENT, 5, code(e.tile))
			end)
			on = DesktopInput.new()
			inputs.startLog(data.fresh)
			for _, at in clocks() do
				row(RESULT, at)
			end
			row(RESULT, bits(on.panScale), bits(on.panSpeed), bits(on.panBoostSpeed), bits(on.movement.x))
			own()
			assert.equal(inputs.endLog(data.fresh), nil, "a new handler")

			local key = Binding.commandQueue.value
			local wrong = {}
			for _, case in data.cases do
				local bad = runCase(case, data.steps, list, focuses)
				if bad ~= nil then
					table.insert(wrong, `{case.seed}: {bad}`)
				end
			end
			Binding.commandQueue.value = key
			assert.equal(
				#wrong,
				0,
				`{#wrong} of {#data.cases} cases: ` .. table.concat(wrong, "\n    ", 1, math.min(#wrong, 25))
			)
		end)
	end,

	["the hints and the schematic's controls are Java's, step by step"] = function()
		local data = json.decode(fs.readFile("data/upstream/vectors/ai-desktop.json"))
		screens.hosted(data, function()
			local told: { string } = {}
			Core.settings = Settings.new()
			local input = DesktopInput.new()
			function input.showSchematicSave()
				table.insert(told, "save;")
			end
			local hud, gone = false, false
			Vars.ui = {
				hudfrag = {
					shown = function(): boolean
						return hud
					end,
				},
			}
			local unit = { plans = Queue.new(), spawnedByCore = false }
			function unit.isBuilding(_self: any): boolean
				return not unit.plans:isEmpty()
			end
			Vars.player = {
				unit = unit,
				dead = function(): boolean
					return gone
				end,
			}
			local function setting_(name: string): (number) -> ()
				return function(v)
					Core.settings:put(name, v > 0)
				end
			end
			local function plan(): any
				return BuildPlan.new(1, 2, 0, Vars.content:block("router"))
			end
			screens.play(data.cases.hints, function(root)
				input:buildUI(root)
			end, {
				hud = function(v)
					hud = v > 0
				end,
				hints = setting_("hints"),
				autopause = setting_("buildautopause"),
				building = function(v)
					input.isBuilding = v > 0
				end,
				planning = function(v)
					unit.plans:clear()
					if v > 0 then
						unit.plans:addLast(plan())
					end
				end,
				gone = function(v)
					gone = v > 0
				end,
				core = function(v)
					unit.spawnedByCore = v > 0
				end,
				select = function(v)
					input.selectPlans:clear()
					if v > 0 then
						input.selectPlans:add(plan())
					end
				end,
				last = function(v)
					input.lastSchematic = if v == 0 then nil else Schematic.new(Seq.new(), StringMap.new(), 1, 1)
					if v == 2 then
						input.lastSchematic.file = {}
					end
				end,
			}, told, true)
		end, data.bundle)
	end,

	["the buttons over the blocks are Java's, and show the dialogs that they name"] = function()
		local data = json.decode(fs.readFile("data/upstream/vectors/ai-desktop.json"))
		screens.hosted(data, function()
			local told: { string } = {}
			Core.settings = Settings.new()
			local input = DesktopInput.new()
			local campaign = false
			Vars.ui = {}
			for _, name in { "schematics", "database", "research", "planet" } do
				Vars.ui[name] = {
					show = function()
						table.insert(told, name .. ";")
					end,
				}
			end
			Vars.state = {
				isCampaign = function(): boolean
					return campaign
				end,
			}
			screens.play(data.cases.placement, function(root)
				root:tableCons(function(t: any)
					input:buildPlacementUI(t)
				end):size(400, 100)
			end, {
				campaign = function(v)
					campaign = v > 0
				end,
				-- a tooltip shows by the clock, so this is what each says
				tip = function(v)
					for _, listener in screens.element(v):getListeners() do
						if getmetatable(listener) == Tooltip then
							for _, e in listener:getContainer():getChildren() do
								table.insert(told, `{e:getText()};`)
							end
						end
					end
				end,
			}, told, true)
		end, data.bundle)
	end,
})
