--!strict
-- Rodustry: original file (GPL-3.0).
-- The blocks to build, the keys that pick them, what is hovered over and the units commanded, step by step against
-- Java's. The ops and the stand-ins are tools/extract/VectorsUnitsPlacement.java's: what hovers tells its name.
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local Binding: any = nil
local Blocks = require("../../../../src/core/content/Blocks") :: any
local BuildPlan = require("../../../../src/core/entities/units/BuildPlan")
local Camera = require("../../../../src/core/arc/graphics/Camera")
local Category = require("../../../../src/core/type/Category") :: any
local CommandAI = require("../../../../src/core/ai/types/CommandAI") :: any
local ConstructBlock = require("../../../../src/core/world/blocks/ConstructBlock") :: any
local ContentLoader = require("../../../../src/core/core/ContentLoader")
local Core = require("../../../../src/core/arc/Core") :: any
local Env = require("../../../../src/core/world/meta/Env")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType") :: any
local Fonts = require("../../../../src/core/ui/Fonts") :: any
local fragments = require("../../../fragments")
local GameState = require("../../../../src/core/core/GameState") :: any
local GroundAI = require("../../../../src/core/ai/types/GroundAI") :: any
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local Icon = require("../../../../src/core/gen/Icon") :: any
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local ItemModule = require("../../../../src/core/world/modules/ItemModule") :: any
local keep = require("../../../keep")
local KeyCode = require("../../../../src/core/arc/input/KeyCode") :: any
local LiquidModule = require("../../../../src/core/world/modules/LiquidModule") :: any
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local PlacementFragment = require("../../../../src/core/ui/fragments/PlacementFragment")
local Planets = require("../../../../src/core/content/Planets") :: any
local screens = require("../../../screens")
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local Seq = require("../../../../src/core/arc/struct/Seq")
local Team = require("../../../../src/core/game/Team") :: any
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local Tile = require("../../../../src/core/world/Tile")
local Tiles = require("../../../../src/core/world/Tiles")
local Time = require("../../../../src/core/arc/util/Time")
local UI = require("../../../../src/core/core/UI") :: any
local UnitCommand = require("../../../../src/core/ai/UnitCommand") :: any
local UnitStance = require("../../../../src/core/ai/UnitStance") :: any
local Vars = require("../../../../src/core/Vars") :: any
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local World = require("../../../../src/core/core/World") :: any

local tell, bits, f32 = fragments.tell, fragments.bits, Num.f32
local Type = InputEvent.InputEventType

local vectors: any = nil

local UNLOCKS = {
	"conveyor",
	"junction",
	"router",
	"duo",
	"copper-wall",
	"mechanical-drill",
	"sorter",
	"scatter",
	"bridge-conveyor",
	"titanium-conveyor",
	"hail",
	"distributor",
}
local BUTTONS = {
	"block-conveyor",
	"block-router",
	"block-junction",
	"block-duo",
	"block-copper-wall",
	"block-sorter",
	"category-turret",
	"category-production",
	"category-distribution",
	"category-defense",
	"category-power",
	"blockinfo",
	"category-units",
}
local ARMY = {
	"dagger",
	"dagger",
	"nova",
	"mono",
	"poly",
	"mega",
	"flare",
	"crawler",
	"fortress",
	"horizon",
	"renale",
	"dummy",
	"scathe-missile",
}

local function shows(text: string): (any, any) -> ()
	return function(_self, into)
		into:add(text)
	end
end

local function ids(of: { number }): string
	return table.concat(of :: any, ",")
end

local function pointer(e: any, kind: any)
	local event = InputEvent.new()
	event.type = kind
	event.pointer = -1
	e:fire(event)
end

local function play(name: string)
	local content = Vars.content
	local function block(of: string): any
		return content:block(of)
	end
	local screen =
		{ hud = true, chat = false, console = false, shift = false, control = false, x = 142, y = 379, tapped = -1 }
	local function says(field: string): () -> any
		return function()
			return (screen :: any)[field]
		end
	end
	Vars.mobile = false
	Events.clear()
	for _, of in content:blocks() do
		of.unlocked = false
		of.lastConfig = nil
	end
	local unlocks = {}
	for i, of in UNLOCKS do
		unlocks[i] = block(of)
		unlocks[i].unlocked = i <= 5
	end

	local state = GameState.new()
	Vars.state = state
	state:set(GameState.State.playing)
	local rules = state.rules
	local groundZero = SectorPresets.groundZero.sector
	rules.sector = if name == "placement0" or name == "placement5" then nil else groundZero
	rules.planet = Planets.serpulo
	for i = 1, 5 do
		rules.researched:add(unlocks[i])
	end
	local world: any = setmetatable({ tiles = Tiles.new(20, 20) }, World)
	Vars.world = world
	for x = 0, 19 do
		for y = 0, 19 do
			local tile: any = Tile.new(x, y)
			tile.floorField = Blocks.stone
			tile.display = shows(`ground {x}`)
			world.tiles:set(x, y, tile)
		end
	end
	world.tiles:get(1, 14).overlayField = Blocks.oreCopper
	world.tiles:get(2, 14).blockField = Blocks.sandWall
	world.tiles:get(3, 14).floorField = Blocks.water
	world.tiles:get(4, 14).overlayField = Blocks.characterOverlayWhite
	world.tiles:get(4, 14).overlayData = 5 - 64 -- the letter 5, turned three times, as a byte

	Vars.indexer = {
		isBlockPresent = function(): boolean
			return false
		end,
		getAllPresentOres = function(): any
			return Seq.new()
		end,
	}

	local units = { content:unit("alpha"):create(Team.sharded), content:unit("dagger"):create(Team.sharded) }
	local player: any = { team = Team.sharded, unit = units[1] }
	function player.isBuilder(self: any): boolean
		return self.unit:canBuild()
	end
	function player.core(self: any): any
		return self.team:core()
	end
	Vars.player = player
	for _, unit in units do
		unit.isLocal = function(self: any): boolean
			return self == player.unit
		end
	end
	local cores = Team.sharded:data().cores
	local coreBlock = block("core-shard")
	local core = coreBlock:newBuilding():create(coreBlock, Team.sharded)
	core.items = ItemModule.new()
	cores:add(core)

	local builds: { any } = {}
	local names = { "abc", "bcaab", "c", "cab", "current" }
	local function flows(module: any, of: string, what: string): any
		function module.updateFlow()
			tell(of, what .. " flow")
		end
		function module.stopFlow()
			tell(of, what .. " stop")
		end
		return module
	end
	for i, of in { "sorter", "router", "liquid-router", "scrap-wall" } do
		local build = block(of):newBuilding()
		build.block = block(of)
		build.team = if i == 2 then Team.crux else Team.sharded
		local config = if i == 1 then content:item("lead") else nil
		build.config = function(): any
			return config
		end
		build.fog, build.hidden = false, false
		build.inFogTo = function(self: any): boolean
			return self.fog
		end
		build.displayable = function(self: any): boolean
			return not self.hidden
		end
		build.items = if i ~= 4 then flows(ItemModule.new(), names[i], "items") else nil
		build.liquids = if i >= 3 then flows(LiquidModule.new(), names[i], "liquids") else nil
		builds[i] = build
	end
	local current = ConstructBlock.get(1):newBuilding()
	current.block = ConstructBlock.get(1)
	current.team = Team.sharded
	current.current = block("junction")
	current.inFogTo = function(): boolean
		return false
	end
	builds[5] = current
	for i, build in builds do
		local tile = world.tiles:get(1 + i, 10)
		build.display = shows(names[i])
		tile.blockField = build.block
		tile.build = build
		build.tile = tile
	end

	local flier = content:unit("flare"):create(Team.sharded)
	flier.x, flier.y = 8, 40
	-- only what is in the world can be hovered over
	flier.added, units[1].added = true, true
	flier.display = shows("flier")

	local army: { any } = {}
	for i, of in ARMY do
		local unitType = content:unit(of)
		army[i] = unitType:create(Team.sharded)
		army[i].id = 100 + i
		local ai = CommandAI.new()
		army[i]:setController(ai)
		ai.commandField = unitType.defaultCommand or unitType.commands[1]
	end

	fragments.client = tonumber(string.sub(name, -1)) :: number % 2 == 1
	Vars.net.send = function(_self: any, packet: any, reliable: boolean)
		if packet.call == "setUnitCommand" then
			tell("setUnitCommand", ids(packet.unitIds), packet.command.name, reliable)
		elseif packet.call == "setUnitStance" then
			tell("setUnitStance", ids(packet.unitIds), packet.stance.name, packet.enable, reliable)
		else
			tell(packet.call)
		end
	end
	local input: any = {
		selectedUnits = Seq.new(),
		commandMode = false,
		rotation = 0,
		block = nil,
		buildPlacementUI = function(_self: any, into: any)
			into:add("abc"):left()
		end,
	}
	Vars.control = { input = input }
	Vars.ui = {
		chatfrag = { shown = says("chat") },
		consolefrag = { shown = says("console") },
		hudfrag = { shown = says("hud") },
		content = {
			show = function(_self: any, of: any)
				tell("info", of.name)
			end,
		},
		showInfoFade = function(_self: any, text: string)
			tell("fade", text)
		end,
		-- UI's, which has it for the names there are
		getIcon = function(_self: any, of: string): any
			return Icon.icons:get(of)
		end,
	}
	Events.on(EventType.BlockInfoEvent, function()
		tell("blockInfoEvent")
	end)
	Events.on(EventType.Trigger.unitCommandChange, function()
		tell("changed")
	end)
	Core.app.setClipboardText = function(_self: any, text: string)
		tell("clipboard", string.format("%x", utf8.codepoint(text)), utf8.len(text))
	end

	Binding = Binding or require("../../../../src/core/input/Binding")
	local keys = {}
	for i = 1, 10 do
		keys[i] = Binding[string.format("blockSelect%02d", i)]
	end
	for _, key in
		{
			Binding.blockSelectLeft,
			Binding.blockSelectRight,
			Binding.blockSelectUp,
			Binding.blockSelectDown,
			Binding.categoryPrev,
			Binding.categoryNext,
			Binding.blockInfo,
			Binding.pick,
			UnitStance.stop.keybind,
			UnitStance.holdFire.keybind,
			UnitCommand.moveCommand.keybind,
			UnitCommand.rebuildCommand.keybind,
		}
	do
		table.insert(keys, key)
	end
	local at = Core.input
	at.mouseX, at.mouseY = says("x"), says("y")
	at.keyTap = function(_self: any, key: any): boolean
		return screen.tapped >= 0 and keys[screen.tapped + 1] == key
	end
	at.keyDown = function(_self: any, key: any): boolean
		return screen.shift and key == KeyCode.shiftLeft or screen.control and key == KeyCode.controlLeft
	end

	local f = PlacementFragment.new()
	local root: any, other: any = nil, nil
	local fresh, late = 0, true

	-- The nth of the units commanded, if they show.
	local function stackAt(n: number): any
		local commandTable = f.commandTable
		if commandTable:getScene() == nil then
			return nil
		end
		local stacks = {}
		commandTable:forEach(function(e: any)
			if e.name == "stack amount" then
				table.insert(stacks, e.parent.parent)
			end
		end)
		return stacks[n + 1]
	end
	local function stack(n: number, key: any)
		local e = stackAt(n)
		if e == nil then
			return
		end
		for _, kind in { Type.touchDown, Type.touchUp } do
			local event = InputEvent.new()
			event.type = kind
			event.keyCode = key
			-- over its icon: what isn't touchable isn't clicked
			local to = e:localToStageCoordinates(Vec2.new(e:getWidth() / 2, e:getHeight() / 2))
			event.stageX, event.stageY = to.x, to.y
			e:fire(event)
		end
	end
	local function commands(): { any }
		local buttons = {}
		f.commandTable:forEach(function(e: any)
			if Obj.instanceOf(e, ImageButton) then
				table.insert(buttons, e)
			end
		end)
		return buttons
	end
	local function touched(e: any)
		if e ~= nil and e:getScene() ~= nil then
			local event = InputEvent.new()
			event.type = Type.enter
			event.pointer = 0
			e:fire(event)
		end
	end
	local function button(v: number, run: (any) -> ())
		local found = root:find(BUTTONS[v + 1])
		if found ~= nil then
			run(found)
		end
	end
	local function named(of: any): string
		if of == nil then
			return "null"
		elseif of == flier then
			return "flier"
		elseif type(of) == "number" then
			return tostring(of)
		elseif table.find(units, of) ~= nil then
			return of.type.name
		end
		local i = table.find(builds, of)
		if i ~= nil then
			return names[i]
		elseif Obj.instanceOf(of, Tile) then
			return `tile {of.x}`
		end
		return of.name
	end
	local function truly(of: any, field: string): (number) -> ()
		return function(v)
			of[field] = v > 0
		end
	end

	fragments.playSteps(vectors[name], function(to)
		root = to
		f:build(to)
		other = TextField.new("abc")
		to:addChild(other)
	end, {
		client = function(v)
			fragments.client = v > 0
			if v == 0 and screen.tapped > 17 then
				screen.tapped = -1
			end
		end,
		research = function(v)
			if not rules.researched:remove(unlocks[v + 1]) then
				rules.researched:add(unlocks[v + 1])
			end
		end,
		tap = function(v)
			screen.tapped = if v > 17 and not fragments.client then -1 else v
		end,
		late = function(v)
			late = v > 0
		end,
		frame = function()
			fresh = if late then 0 else Time.millis() + 1000000
			f.blockSelectSeqMillis = fresh
		end,
		after = function()
			tell(screen.tapped >= 0, f.blockSelectSeqMillis ~= fresh)
			screen.tapped = -1
		end,
		shift = truly(screen, "shift"),
		control = truly(screen, "control"),
		close = function()
			for _, of in unlocks do
				of.unlocked = false
			end
			rules.researched:clear()
		end,
		turned = function()
			tell(input.rotation)
		end,
		self = function(v)
			units[1]:set(8, 40)
			local tree = Team.sharded:data():tree()
			tree:clear()
			if v > 0 then
				tree:insert(units[1])
			end
		end,
		hoverable = function(v)
			flier.type.hoverable = v > 0
		end,
		away = function(v)
			flier:set(8 + v, 40)
		end,
		name = function(v)
			local long = "abc cab abc cab abc cab abc cab abc"
			unlocks[1].localizedName = if v > 0 then long else "conveyor"
			content:item("copper").localizedName = if v > 0 then long else "copper"
		end,
		hold = function(v)
			touched(stackAt(v))
		end,
		holdCommand = function(v)
			touched(commands()[v + 1])
		end,
		wheel = function()
			Core.scene:setScrollFocus(f.blockPane)
		end,
		wheeled = function()
			tell(Core.scene:getScrollFocus() == f.blockPane)
		end,
		mouse = function(v)
			screen.x, screen.y = v // 1000, v % 1000
		end,
		hud = truly(screen, "hud"),
		chat = truly(screen, "chat"),
		console = truly(screen, "console"),
		focus = function(v)
			Core.scene:setKeyboardFocus(if v > 0 then other else nil)
		end,
		button = function(v)
			button(v, function(b)
				b:fireClick()
			end)
		end,
		enter = function(v)
			button(v, function(b)
				pointer(b, Type.enter)
			end)
		end,
		exit = function(v)
			button(v, function(b)
				pointer(b, Type.exit)
			end)
		end,
		block = function(v)
			input.block = if v < 0 then nil else unlocks[v + 1]
		end,
		unlock = function(v)
			unlocks[v + 1].unlocked = true
			Events.fire(EventType.UnlockEvent.new(unlocks[v + 1]))
		end,
		item = function()
			Events.fire(EventType.UnlockEvent.new(content:item("lead")))
		end,
		load = function()
			Events.fire(EventType.WorldLoadEvent.new())
		end,
		reset = function()
			Events.fire(EventType.ResetEvent.new())
		end,
		update = function()
			Events.fire(EventType.Trigger.update)
		end,
		rebuild = function()
			f:rebuild()
		end,
		campaign = function(v)
			rules.sector = if v > 0 then groundZero else nil
		end,
		erekir = function(v)
			rules.planet = if v > 0 then Planets.erekir else Planets.serpulo
			rules.env = if v > 0 then Planets.erekir.defaultEnv else Vars.defaultEnv
		end,
		space = function(v)
			rules.env = if v > 0 then Env.space else Vars.defaultEnv
		end,
		ban = function(v)
			if not rules.bannedBlocks:remove(unlocks[v + 1]) then
				rules.bannedBlocks:add(unlocks[v + 1])
			end
		end,
		limit = function(v)
			rules.blockLimits:put(block("router"), v)
			local routers = Team.sharded:data():getBuildings(block("router"))
			routers:clear()
			routers:add(builds[2])
		end,
		editor = truly(rules, "editor"),
		infinite = truly(rules, "infiniteResources"),
		cost = function(v)
			rules.buildCostMultiplier = v
		end,
		stock = function(v)
			for _, item in content:items() do
				core.items:set(item, v)
			end
		end,
		core = function(v)
			cores:clear()
			if v > 0 then
				cores:add(core)
			end
		end,
		team = function(v)
			player.team = if v > 0 then Team.blue else Team.sharded
		end,
		unit = function(v)
			player.unit = units[v + 1]
		end,
		mobile = truly(Vars, "mobile"),
		fog = truly(builds[1], "fog"),
		hidden = truly(builds[2], "hidden"),
		plan = function(v)
			local plans = units[1].plans
			plans:clear()
			if v == 1 then
				plans:addLast(BuildPlan.new(2, 10))
			elseif v == 2 then
				plans:addLast(BuildPlan.new(1, 9, 0, block("mechanical-drill"), nil))
			elseif v == 3 then
				plans:addLast(BuildPlan.new(2, 10, 0, block("sorter"), content:item("copper")))
			end
		end,
		fly = function(v)
			local tree = Team.sharded:data():tree()
			tree:clear()
			if v > 0 then
				tree:insert(flier)
			end
		end,
		type = function(v)
			flier.type = content:unit(if v > 0 then "mono" else "flare")
		end,
		scroll = function(v)
			f.blockPane:setScrollYForce(v)
		end,
		limits = function(v)
			rules.limitMapArea = v > 0
			rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight = 0, 0, 4, 20
		end,
		margin = function(v)
			Core.scene.marginBottom = v
		end,
		commanding = truly(input, "commandMode"),
		army = function(v)
			input.selectedUnits:clear()
			for i, unit in army do
				if bit32.btest(v, bit32.lshift(1, i - 1)) then
					input.selectedUnits:add(unit)
				end
			end
		end,
		change = function()
			Events.fire(EventType.Trigger.unitCommandChange)
		end,
		ai = function(v)
			army[v + 1]:setController(GroundAI.new())
		end,
		order = function(v)
			local unit = army[v // 10 + 1]
			local commands = Seq.with()
			for _, command in unit.type.commands do
				commands:add(command)
			end
			unit.controller.commandField = commands:get(v % 10 % commands.size)
		end,
		stance = function(v)
			army[v // 10 + 1].controller:setStance(content:unitStances():get(v % 10))
		end,
		command = function(v)
			local buttons = commands()
			if fragments.client and buttons[v + 1] ~= nil then
				buttons[v + 1]:fireClick()
			end
		end,
		pick = function(v)
			stack(v, KeyCode.mouseLeft)
		end,
		drop = function(v)
			stack(v, KeyCode.mouseRight)
		end,
		point = function(v)
			local e = stackAt(v)
			if e ~= nil then
				pointer(e, Type.enter)
			end
		end,
		tell = function()
			local selected, chosen = {}, {}
			for i, cat in Category.all do
				selected[i] = named(f.selectedBlocks:get(cat)) .. ","
			end
			for _, unit in input.selectedUnits do
				table.insert(chosen, unit.id .. ",")
			end
			tell(
				f.currentCategory.name,
				named(input.block),
				if input.block == nil then "none" else named(input.block.lastConfig),
				named(f.menuHoverBlock),
				named(f:hover()),
				f.blockSelectSeq,
				f.blockSelectEnd,
				bits(f.scrollPositions:get(f.currentCategory, -1)),
				named(f.lastFlowBuild),
				named(f.nextFlowBuild),
				f.toggler:getZIndex(),
				table.concat(selected),
				table.concat(chosen)
			)
		end,
	})
end

local function played(from: number, to: number): () -> ()
	return function()
		if vectors == nil then
			vectors = json.decode(fs.readFile("data/upstream/vectors/units-placement.json"))
		end
		-- the statics of the content classes are those of the content loaded last
		local content = ContentLoader.new()
		local unicode = Fonts.getUnicode
		local billions, millions, thousands = UI.billions, UI.millions, UI.thousands
		local ok, e = pcall(screens.hosted, vectors, function()
			Events.clear()
			Core.bundle = I18NBundle.createEmptyBundle()
			local map = ObjectMap.new()
			for key, text in vectors.bundle do
				map:put(key, text)
			end
			Core.bundle:setProperties(map)
			UI.loadUnits()
			Core.input.mouseReturn = Vec2.new()
			Core.input.getCurrentEventTime = function(): number
				return 0
			end
			Core.camera = Camera.new()
			Core.camera.position:set(f32(80.5), f32(60.25))
			Core.camera:resize(200, 150)
			Core.camera:update()
			Vars.content = content
			content:createBaseContent()
			content:init()
			for _, all in { content:items(), content:blocks(), content:units() } do
				for _, of in all do
					of.uiIcon = Core.atlas:find(of.name .. "-shown")
					of.localizedName = of.name
				end
			end
			Fonts.getUnicode = function(of: string): number
				return if of == "conveyor" then 0xe801 elseif of == "duo" then 0xf8ff else 0
			end
			local function client(): boolean
				return fragments.client
			end
			Vars.net = {
				active = client,
				client = client,
				server = function(): boolean
					return false
				end,
			}
			for i = from, to do
				play(`placement{i}`)
			end
		end)
		Fonts.getUnicode = unicode
		UI.billions, UI.millions, UI.thousands = billions, millions, thousands
		if not ok then
			error(e, 0)
		end
	end
end

return keep({ Core, Vars }, {
	["blocks are picked, hovered over and units commanded as Java's"] = played(0, 0),
	["long combos, what is picked with its config and units of few orders"] = played(5, 5),
	["and through random steps"] = played(1, 4),
})
