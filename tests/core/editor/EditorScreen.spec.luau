--!strict
-- Rodustry: original file (GPL-3.0).
-- The map editor's screen and the dialog of a map's information against data/upstream/vectors/editor-screen.json
-- (tools/extract/VectorsEditorScreen.java, which says what each step does): the scene's whole tree and drawing after
-- every step, the editor's state, and what the maps, the platform, the logic and the game are asked.
local fs = require("@lune/fs")
local assert = require("../../assert")
local dialogs = require("../../editordialogs")
local entities = require("../../entities")
local json = require("../../../tools/json")
local keep = require("../../keep")
local scenes = require("../../scenes")
local Actions = require("../../../src/core/arc/scene/actions/Actions") :: any
local Blocks = require("../../../src/core/content/Blocks") :: any
local Color = require("../../../src/core/arc/graphics/Color")
local Control = require("../../../src/core/core/Control") :: any
local Core = require("../../../src/core/arc/Core") :: any
local CoreBlock = require("../../../src/core/world/blocks/storage/CoreBlock") :: any
local EditorTool = require("../../../src/core/editor/EditorTool") :: any
local Env = require("../../../src/core/world/meta/Env")
local Fi = require("../../../src/core/arc/files/Fi") :: any
local GameState = require("../../../src/core/core/GameState") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local ImageButton = require("../../../src/core/arc/scene/ui/ImageButton")
local Input = require("../../../src/core/arc/Input")
local InputListener = require("../../../src/core/arc/scene/event/InputListener")
local Items = require("../../../src/core/content/Items") :: any
local JsonIO = require("../../../src/core/io/JsonIO")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local Locale = require("../../../src/core/java/Locale")
local Log = require("../../../src/core/arc/util/Log") :: any
local Logic = require("../../../src/core/core/Logic") :: any
local Map = require("../../../src/core/maps/Map") :: any
local MapEditor = require("../../../src/core/editor/MapEditor") :: any
local MapEditorDialog = require("../../../src/core/editor/MapEditorDialog")
local MapInfoDialog = require("../../../src/core/editor/MapInfoDialog")
local MapObjectives = require("../../../src/core/game/MapObjectives") :: any
local Maps = require("../../../src/core/maps/Maps") :: any
local Mathf = require("../../../src/core/arc/math/Mathf") :: any
local Num = require("../../../src/core/java/Num")
local OS = require("../../../src/core/arc/util/OS") :: any
local Obj = require("../../../src/core/java/Obj")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap") :: any
local Planets = require("../../../src/core/content/Planets") :: any
local Player = require("../../../src/core/entities/Player") :: any
local Rules = require("../../../src/core/game/Rules") :: any
local ScrollPane = require("../../../src/core/arc/scene/ui/ScrollPane")
local SectorPresets = require("../../../src/core/content/SectorPresets") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Slider = require("../../../src/core/arc/scene/ui/Slider")
local StringMap = require("../../../src/core/arc/struct/StringMap") :: any
local Team = require("../../../src/core/game/Team") :: any
local Teams = require("../../../src/core/game/Teams") :: any
local TextButton = require("../../../src/core/arc/scene/ui/TextButton")
local Texture = require("../../../src/core/arc/graphics/Texture") :: any
local Throwable = require("../../../src/core/java/Throwable")
local Time = require("../../../src/core/arc/util/Time") :: any
local Timer = require("../../../src/core/arc/util/Timer")
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Version = require("../../../src/core/core/Version") :: any
local Weapon = require("../../../src/core/type/Weapon") :: any
local Weathers = require("../../../src/core/content/Weathers") :: any
local World = require("../../../src/core/core/World") :: any

local vectors = dialogs.shared(json.decode(fs.readFile("data/upstream/vectors/editor-screen.json")))
local tell = dialogs.tell

local KEYS = {
	KeyCode.escape,
	KeyCode.r,
	KeyCode.e,
	KeyCode.z,
	KeyCode.y,
	KeyCode.s,
	KeyCode.g,
	KeyCode.num1,
	KeyCode.num2,
	KeyCode.num5,
	KeyCode.num0,
	KeyCode.b,
	KeyCode.v,
	KeyCode.l,
	KeyCode.i,
}

local TYPED = { "", "abc", "conv", "  ore   COP ", "zzz", "30", "9999", "x", "0", "60", "600", "599", "." }

-- What's written in a map's information.
local WRITTEN = {
	"",
	"abc",
	"a name that is a good deal longer than the fifty letters it may have",
	"{bundles:{en:{a:b}}}",
	"[abc",
	"[{class:NoiseFilter,seed:0}]",
	string.rep("ab", 700),
}

local screen: any, info: any
local file, saved = -1, 0

-- A map, a picture, what is neither, one that's too wide, one that's too high, and two that just aren't.
local FILES = { "a.msav", "b.png", "c.msav", "wide.png", "high.png", "widest.png", "highest.png" }

local function bits(...: number): string
	local all = {}
	for _, n in { ... } do
		local b = buffer.create(4)
		buffer.writef32(b, 0, n)
		table.insert(all, tostring(buffer.readu32(b, 0)))
	end
	return table.concat(all, " ")
end

local function said(e: any): string
	local thrown = Throwable.of(e)
	return `{Throwable.simpleName(thrown.className)}: {thrown:getMessage() or "null"}`
end

local function tellTags(tags: any)
	local keys = {}
	for _, entry in tags do
		if entry.key ~= "saved" then
			table.insert(keys, entry.key)
		end
	end
	table.sort(keys)
	for _, key in keys do
		tell(`{key}={if tags:get(key) == nil then "null" else tags:get(key)}`)
	end
end

local function flags(...: boolean): string
	local all = {}
	for _, flag in { ... } do
		table.insert(all, tostring(flag))
	end
	return table.concat(all)
end

local function state()
	local editor, view = Vars.editor, screen:getView()
	tell(
		`{editor:width()}x{editor:height()}`,
		Num.floatToString(editor.brushSize),
		editor.rotation,
		editor.drawBlock:toString(),
		editor.drawTeam:toString()
	)
	tell(flags(editor.showBuildings, editor.showTerrain, editor.showFloor, editor:canUndo(), editor:canRedo()))
	tell(view:getTool().name, view:getTool().mode, view:isGrid())
	tell(Num.floatToString(view.zoomField), Num.floatToString(view.offsetx), Num.floatToString(view.offsety))
	tell(flags(screen.saved, screen.shownWithMap, screen.lastSavedRules == nil, screen:isShown(), screen:hasPane()))
	local focus = Core.scene:getScrollFocus()
	tell(
		if focus == nil
			then "null"
			elseif focus == view then "view"
			elseif Obj.instanceOf(focus, ScrollPane) then "pane"
			else "other"
	)
	local rules = Vars.state.rules
	tell(Vars.state:getState().name, flags(rules.editor, rules.allowEditRules), rules.objectiveFlags.size)
end

local function some(name: string, custom: boolean?, path: string): any
	local map = Map.new(Fi.new(path), 9, 7, StringMap.of("name", name), custom == true)
	map.texture = Texture.new("map", 40, 40)
	return map
end

local function few()
	local field = screen:find("editor/search")
	field:setProgrammaticChangeEvents(true)
	field:setText("conv")
end

local function works()
	local world, sharded = Vars.world, Team.sharded
	world:tile(0, 0):setBlock(Blocks.itemSource, sharded)
	world:tile(0, 0).build:configureAny(Items.copper)
	for x = 1, 3 do
		world:tile(x, 0):setBlock(Blocks.conveyor, sharded, 0)
	end
	world:tile(4, 0):setBlock(Blocks.container, sharded)
	world:tile(0, 5):setBlock(Blocks.solarPanel, sharded)
	world:tile(1, 5):setBlock(Blocks.battery, sharded)
	world:tile(1, 5).build.power.status = 0
	local graph = world:tile(0, 5).build.power.graph
	for x = 0, 1 do
		graph:add(world:tile(x, 5).build)
	end
	graph:checkAdd()
	world:tile(7, 4):setBlock(Blocks.coreShard, sharded)
	world:tile(8, 1):setBlock(Blocks.copperWall, sharded)
	-- a shield that cools, which is on nine tiles, and a team without a core
	world:tile(3, 3):setBlock(Blocks.forceProjector, sharded)
	world:tile(3, 3).build.buildup = 5000
	world:tile(8, 6):setBlock(Blocks.copperWall, Team.crux)
	local rules = Vars.state.rules
	rules.teams:get(Team.crux).fillItems = true
	-- the team of the waves is there without one
	rules.waves = true
	Vars.state.teams:getActive():add(Team.crux:data())
	rules.disableUnitCap = true
	rules.planet = Planets.serpulo
	Items.beryllium.shownPlanets:add(Planets.erekir)
	Time.setInternalTime(0)
	Vars.state.teams:registerCore(world:tile(7, 4).build)
	Vars.state.rules.teams:get(sharded).fillItems = true
	Time.run(5, function()
		tell("ran")
	end)
	Time.run(5000, function()
		tell("late")
	end)
	UnitTypes.dagger:spawn(sharded, 30, 30)
	UnitTypes.dagger.weapons:first().bullet:create(nil, sharded, 20, 20, 0)
end

local function worked()
	local world = Vars.world
	for x = 1, 4 do
		tell(world:tile(x, 0).build.items:get(Items.copper))
	end
	local items = world:tile(7, 4).build.items
	tell(items:get(Items.lead), items:get(Items.beryllium), bits(world:tile(1, 5).build.power.status))
	tell(Groups.unit:size(), Groups.bullet:size(), bits(Time.delta))
	tell(bits(world:tile(3, 3).build.buildup, Time.time))
	-- nothing that waited is left
	local delta = Time.delta
	Time.delta = 10000
	Time.update()
	Time.delta = delta
end

local TAGS: { (tags: any) -> () } = {
	function(tags)
		tags:put("name", "  Some Map ")
	end,
	function(tags)
		tags:put("steamid", "1234")
	end,
	function(tags)
		tags:put("author", "abc")
	end,
	function(tags)
		tags:put("description", "abc")
	end,
	function(tags)
		tags:put("description", "abcd")
	end,
	function(tags)
		tags:remove("steamid")
	end,
	function(tags)
		tags:put("name", "   ")
	end,
	function(tags)
		tags:put("width", "3")
	end,
	function(tags)
		tags:put("height", "4")
	end,
	function(tags)
		tags:put(
			"genfilters",
			"[{class:mindustry.maps.filters.NoiseFilter,seed:5,scl:3,threshold:0.4,octaves:2,falloff:0.5,floor:sand,block:sand-wall}]"
		)
	end,
}

-- The steps of the screen's cases.
local function screenSteps(): { [string]: (number) -> () }
	return {
		show = function()
			screen:show()
		end,
		hide = function()
			screen:hide()
		end,
		resume = function()
			screen:resumeEditing()
		end,
		again = function(v)
			screen:resumeAfterPlaytest(some("", true, FILES[v + 1]))
		end,
		dispose = function()
			screen:dispose()
		end,
		resetSaved = function()
			screen:resetSaved()
		end,
		moved = function(v)
			local view = screen:getView()
			view.offsetx, view.offsety = v, -v
		end,
		slide = function(v)
			dialogs.all(Slider)[1]:setValue(v)
		end,
		rebuild = function()
			screen:rebuildBlockSelection()
		end,
		generateDialog = function()
			tell(screen:getGenerateDialog():isShown())
		end,
		small = function()
			Vars.editor:beginEdit(9, 7)
			dialogs.untell()
			Vars.editor:tile(3, 3):setFloor(Blocks.sand:asFloor())
			Vars.editor:flushOp()
			few()
		end,
		few = few,
		at = function(v)
			local e = dialogs.all(ImageButton)[v + 1]
			local at = e:localToStageCoordinates(Vec2.new(Num.f32(e:getWidth() / 2), Num.f32(e:getHeight() / 2)))
			scenes.pointer.x, scenes.pointer.y = Num.toInt(at.x), Num.toInt(at.y)
		end,
		upright = function(v)
			Core.scene:touchUp(scenes.pointer.x, scenes.pointer.y, v, KeyCode.mouseRight)
		end,
		hit = function(v)
			scenes.pointer.tapped = KEYS[v + 1]
		end,
		mods = function(v)
			scenes.pointer.mods = v
		end,
		file = function(v)
			file = v
		end,
		map = function(v)
			saved = v
		end,
		state = state,
		tiles = function()
			Vars.world.tiles:eachTile(function(tile)
				tell(`{tile:blockID()},{tile:floorID()},{tile:overlayID()}{if tile.build == nil then "" else "b"}`)
			end)
		end,
		tag = function(v)
			TAGS[v + 1](Vars.editor.tags)
		end,
		maps = function(v)
			local allMaps = Vars.maps.maps
			allMaps:clear()
			if v < 0 then
				return
			end
			local map = some(if v == 4 then "Some Map" else "some MAP", v == 0 or v == 3, "other.msav")
			map.workshop = v == 2
			if v >= 2 then
				map.tags:put("steamid", "77")
			end
			allMaps:addAll({ some("else", true, FILES[1]), map })
		end,
		block = function(v)
			local blocks = {
				Blocks.stone,
				Blocks.coloredFloor,
				Blocks.coloredWall,
				Blocks.runeOverlay,
				Blocks.characterOverlayWhite,
				Blocks.duo,
			}
			Vars.editor.drawBlock = blocks[v + 1]
		end,
		landscape = function(v)
			Core.settings:put("landscape", v > 0)
		end,
		flags = function()
			local rules = Vars.state.rules
			rules.objectiveFlags:add("abc")
			rules.editor, rules.allowEditRules = true, true
			local timer = MapObjectives.TimerObjective.new("abc", 60)
			timer.countup = 30
			rules.objectives.all:add(timer)
			Vars.state.stats.enemyUnitsDestroyed = 5
		end,
		flagged = function()
			tell(Num.floatToString(Vars.state.rules.objectives.all:first().countup))
			tell(Vars.state.stats.enemyUnitsDestroyed)
		end,
		unit = function(v)
			Vars.state.rules.disableUnitCap = true
			local unit = UnitTypes.dagger:spawn(Team.sharded, 8 * v, 8)
			unit.spawnedByCore = v > 0
		end,
		mine = function()
			Vars.player:setUnit(Groups.unit:first())
		end,
		core = function()
			Vars.world:tile(4, 3):setBlock(Blocks.coreNucleus, Team.sharded)
		end,
		env = function()
			Vars.state.rules.env = Env.scorching
		end,
		units = function()
			for _, unit in Groups.unit do
				tell(unit.type:toString(), unit.team:toString(), bits(unit.x, unit.y), unit.spawnedByCore)
			end
			local player, rules = Vars.player, Vars.state.rules
			tell(Groups.weather:size(), if player.unit == nil then "none" else player.unit.type:toString())
			tell(bits(player.x, player.y), bits(Core.camera.position.x, Core.camera.position.y))
			tell(flags(rules.limitMapArea, rules.sector == nil, rules.fog, rules.infiniteResources))
		end,
		weather = function()
			local rules = Vars.state.rules
			rules.limitMapArea, rules.fog = true, true
			rules.sector = SectorPresets.groundZero.sector
			Weathers.rain:create(1, 100)
		end,
		team = function(v)
			Vars.editor.drawTeam = Team.get(v)
		end,
		steam = function(v)
			Vars.steam = v > 0
		end,
		works = works,
		-- not filled any more
		empty = function()
			Vars.state.rules.teams:get(Team.sharded).fillItems = false
			Vars.world:tile(7, 4).build.items:clear()
		end,
		player = function(v)
			local player = Vars.player
			if v == 0 then
				player.typing, player.admin = true, true
				player.team = Team.crux
			end
			tell(flags(player.typing, player.admin), player.team:toString())
		end,
		worked = worked,
		scroll = function(v)
			Core.scene:setScrollFocus(if v == 0 then screen.paneField else screen:getView())
		end,
		gone = function()
			for _, listener in screen.paneField:getListeners() do
				if Obj.instanceOf(listener, InputListener) then
					listener:exit(nil, 0, 0, -1, nil)
				end
			end
		end,
		keyboard = function()
			Core.scene:setKeyboardFocus(nil)
		end,
	}
end

local function infoSteps(): { [string]: (number) -> () }
	local rules: any
	return {
		winning = function(v)
			if v == 0 then
				rules = Vars.state.rules
				rules.winWave = 7
			else
				tell(rules.winWave, Vars.state.rules == rules, Vars.state.rules.winWave)
			end
		end,
		show = function()
			info:show()
		end,
		locales = function(v)
			Vars.editor.tags:put("locales", if v == 0 then "{en:{a:b}}" else "[abc")
		end,
		filters = function()
			Vars.editor.tags:put("genfilters", "[{class:NoiseFilter,floor:sand,seed:5}]")
		end,
		objective = function()
			Vars.state.rules.objectives.all:add(MapObjectives.FlagObjective.new())
		end,
		objectives = function()
			tell(Vars.state.rules.objectives.all.size)
		end,
	}
end

-- What only says what it's asked.
local function hosts()
	local ui = Vars.ui
	function ui.showException(_self: any, a: any, b: any)
		if b == nil then
			tell("exception", said(a))
		else
			tell("exception", a, said(b))
		end
	end
	ui.custom = {
		hide = function()
			tell("custom")
		end,
	}
	ui.consolefrag = {
		shown = function()
			return false
		end,
	}

	Vars.platform = {
		publish = function(_self: any, map: any)
			tell("publish", `{map:name()}{map.workshop}`)
		end,
		viewListing = function(_self: any, map: any)
			tell("listing", `{map:name()}{map.workshop}`)
		end,
		viewListingID = function(_self: any, id: string)
			tell("listed", id)
		end,
		updateRPC = function()
			tell("rpc")
		end,
		beginForceLandscape = function()
			tell("landscape")
		end,
		endForceLandscape = function()
			tell("portrait")
		end,
		showFileChooser = function(_self: any, params: any)
			tell("choose", params.openField, params.titleField, params.fileName)
			tell(table.concat(params.extensionsField, ","))
			if file >= 0 then
				params:handleChooseResult({ Fi.new(FILES[file + 1]) })
			end
		end,
	}

	local maps = setmetatable({ maps = Seq.new() }, { __index = Maps }) :: any
	function maps.byName()
		return nil
	end
	function maps.saveMap(_self: any, tags: any, embed: boolean): any
		tell("save", embed)
		tellTags(tags)
		local map = Map.new(Fi.new("saved.msav"), 9, 7, StringMap.new(tags), true)
		if saved == 1 then
			map.spawns = 1
		elseif saved == 2 then
			map.teams:addAll({ 1, 2 })
		end
		map.texture = Texture.new("map", 40, 40)
		return map
	end
	Vars.maps = maps

	local logic = setmetatable({}, { __index = Logic }) :: any
	function logic.reset()
		tell("reset")
	end
	function logic.play()
		tell("play")
	end
	Vars.logic = logic

	local control = setmetatable({}, { __index = Control }) :: any
	function control.playMap(_self: any, map: any, rules: any, playtest: boolean)
		tell("playMap", map:name(), JsonIO.write(rules), playtest)
	end
	Vars.control = control

	local world = World.new()
	Vars.world = world
	function world.endMapLoad()
		tell("loaded", Vars.state.map:name())
		tellTags(Vars.state.map.tags)
		world.tiles:eachTile(function(tile)
			if tile.build ~= nil and CoreBlock.instanceOf(tile:block()) and tile:isCenter() then
				Vars.state.teams:registerCore(tile.build)
			end
		end)
	end

	local function nothing() end
	Vars.renderer = {
		blocks = {
			floor = {
				recacheTile = nothing,
				reload = function(_self: any, ignoreWalls: boolean)
					tell("floor", ignoreWalls)
				end,
			},
			reload = function()
				tell("blocks")
			end,
			updateShadows = function(_self: any, ignoreBuildings: boolean, ignoreTerrain: boolean)
				tell("shadows", flags(ignoreBuildings, ignoreTerrain))
			end,
			invalidateTile = nothing,
			addFloorIndex = nothing,
			removeFloorIndex = nothing,
			recacheWall = nothing,
			updateShadowTile = nothing,
		},
	}

	local pointer = scenes.pointer
	Input.construct(pointer)
	pointer.mods, pointer.tapped = 0, nil
	function pointer.ctrl(): boolean
		return bit32.btest(pointer.mods, 1)
	end
	function pointer.shift(): boolean
		return bit32.btest(pointer.mods, 2)
	end
	function pointer.keyTap(_self: any, key: any): boolean
		return pointer.tapped ~= nil and key == pointer.tapped
	end
end

local function begin()
	file, saved = -1, 0
	Mathf.rand:setSeed(12345)
	for _, tool in EditorTool.all do
		tool.mode = -1
	end
	local editor = MapEditor.new()
	Vars.editor = editor
	editor.renderer.chunks = {}
	local renderer = editor.renderer
	editor.renderer = setmetatable({
		resize = function(_self: any, width: number, height: number)
			tell("size", width, height)
		end,
		draw = function(_self: any, x: number, y: number, width: number, height: number)
			tell("map", bits(x, y, width, height))
		end,
		dispose = function()
			tell("dispose")
		end,
	}, { __index = renderer })
	-- The recorder runs from a build that isn't a release.
	Version.build = -1
	Vars.state.rules = Rules.new()
	Vars.state.map = Map.new(StringMap.new())
	Vars.state:set(GameState.State.menu)
	Vars.state.teams = Teams.new()
	Groups.clear()
	Vars.player = Player.create()
end

local VARS = {
	"platform",
	"control",
	"customMapDirectory",
	"renderer",
	"player",
	"headless",
	"steam",
	"steamPlayerName",
	"locales",
}

-- Plays the case of that name, once before has run. after runs when it's over, with what waits on the timer.
local function play(name: string, before: (() -> ())?, after: (() -> ())?)
	entities.content()
	-- What the content's init, which the recorder's run doesn't have either, gives the dump: the weapons' mounts, and a
	-- planet's sectors.
	for _, unit in Vars.content:units() do
		for _, weapon in unit.weapons do
			if type(weapon.mountType) == "table" then
				weapon.mountType = Weapon.newMount
			end
		end
	end
	local erekir = Planets.erekir
	local sectors, generator = erekir.sectors, erekir.generator
	dialogs.sectors(erekir, 2, Num.f32(Num.f32(Num.f32(2000 * Num.f32(1.07)) * 6) / 5))
	local had: { [any]: any } = {}
	for _, block in Vars.content:blocks() do
		had[block] = { block.mapColor, block.decoration }
	end
	local vars: { [string]: any } = {}
	for _, key in VARS do
		vars[key] = Vars[key]
	end
	-- Its consumers have their classes once it's inited, and nothing to consume here.
	local force = Blocks.forceProjector
	local phase, coolant = force.itemConsumer, force.coolantConsumer
	force.itemConsumer, force.coolantConsumer = nil, nil
	local settings, camera, logger, hasProp = Core.settings, Core.camera, Log.logger, OS.hasProp
	local time, internal, delta = Time.time, Time.getInternalTime(), Time.delta
	local seed0, seed1 = { Mathf.rand:getState(0) }, { Mathf.rand:getState(1) }
	local modes = {}
	for _, tool in EditorTool.all do
		modes[tool] = tool.mode
	end
	local steps = if name == "info" then infoSteps() else screenSteps()
	function steps.tags()
		tellTags(Vars.editor.tags)
	end
	local ok, e = pcall(dialogs.acting, vectors, name, if name == "info" then WRITTEN else TYPED, function()
		Core.settings = Settings.new()
		Core.settings:put("locale", "en")
		Core.camera = { position = Vec2.new() }
		Vars.locales = { Locale.new("de"), Locale.new("en") }
		Vars.headless = true
		Vars.customMapDirectory = Fi.new("maps")
		Log.logger = function() end
		for _, block in Vars.content:blocks() do
			local id = block.id
			block.mapColor = Color.new((id % 256) / 255, (id * 7 % 256) / 255, (id * 31 % 256) / 255, 1)
			if block:isFloor() then
				block.decoration = if id % 11 == 0 then Blocks.boulder else Blocks.air
			end
		end
		Fi.new(FILES[3]):writeString("abc")
		Fi.new(FILES[4]):writePng(Pixmap.new(801, 1))
		Fi.new(FILES[5]):writePng(Pixmap.new(1, 801))
		Fi.new(FILES[6]):writePng(Pixmap.new(800, 1))
		Fi.new(FILES[7]):writePng(Pixmap.new(1, 800))
		hosts()
		if before ~= nil then
			before()
		end
		begin()
		if name == "info" then
			Vars.editor:beginEdit(9, 7)
			screen = MapEditorDialog.new()
			Vars.ui.editor = screen
			screen:build()
			info = MapInfoDialog.new()
		else
			screen = MapEditorDialog.new()
			Vars.ui.editor = screen
		end
		OS.hasProp = hasProp
	end, steps, after)
	Timer.instance():clear()
	Groups.clear()
	Time.clear()
	erekir.sectors, erekir.generator = sectors, generator
	Items.beryllium.shownPlanets:remove(erekir)
	force.itemConsumer, force.coolantConsumer = phase, coolant
	for block, was in had do
		block.mapColor, block.decoration = was[1], was[2]
	end
	for tool, mode in modes do
		tool.mode = mode
	end
	Mathf.rand:setState(seed0[1], seed0[2], seed1[1], seed1[2])
	for _, key in VARS do
		Vars[key] = vars[key]
	end
	Core.settings, Core.camera, Log.logger, OS.hasProp = settings, camera, logger, hasProp
	Time.setInternalTime(internal)
	Time.time, Time.delta = time, delta
	if not ok then
		error(e, 0)
	end
end

return keep({ Core, Vars, Version }, {
	["a map's information is written, and opens its dialogs, as in Java"] = function()
		play("info", nil, function()
			-- The seeds are random, and what's edited is another lane's dialog's, so these are the port's own checks.
			local function press(text: string)
				info:show()
				for _, button in dialogs.all(TextButton) do
					if string.find(button:getText(), text, 1, true) ~= nil then
						button:fireClick()
					end
				end
				for _ = 1, 3 do
					Core.scene:act(1)
				end
			end
			local made = Seq.with(MapObjectives.FlagObjective.new())
			local all = Vars.state.rules.objectives.all
			info.objectives = {
				showObjectives = function(_self: any, shown: any, out: (any) -> ())
					assert.truthy(shown == all)
					out(made)
				end,
			}
			all:clear()
			press("editor.objectives")
			assert.equal(all.size, 1)
			assert.truthy(all:first() == made:first())

			local filters: any = nil
			info.generate = {
				show = function(_self: any, given: any)
					filters = given
				end,
			}
			Vars.editor.tags:put(
				"genfilters",
				"[{class:mindustry.maps.filters.NoiseFilter,seed:0},{class:mindustry.maps.filters.NoiseFilter,seed:0}]"
			)
			press("editor.generation")
			assert.equal(filters.size, 2)
			local one, two = filters:get(0).seed, filters:get(1).seed
			assert.truthy(one ~= 0 and two ~= 0 and one ~= two, "each its own seed")
		end)
	end,
	["the screen's tools, modes, teams and checks are as in Java"] = function()
		play("tools")
	end,
	["the blocks are listed, looked for and configured as in Java"] = function()
		play("blocks", nil, function()
			-- what the list does as it's dragged and left alone
			local pane = screen.paneField
			assert.equal({ pane.fadeScrollBars, pane.overscrollX, pane.overscrollY }, { false, true, false })
		end)
	end,
	["the keys do what they do in Java"] = function()
		play("keys")
	end,
	["the menu imports, exports, resizes and leaves as in Java"] = function()
		play("menu", nil, function()
			-- Java's pictures leave no trace of being freed, so these are the port's own checks.
			local function press(text: string)
				for _, button in dialogs.all(TextButton) do
					if string.find(button:getText(), text, 1, true) ~= nil then
						button:fireClick()
						return
					end
				end
				error(`no button says {text}`)
			end
			local picture: any, freed = nil, true
			local editor = Vars.editor
			function editor.beginEdit(_self: any, pixmap: any)
				picture, freed = pixmap, pixmap:isDisposed()
			end
			file = 1
			screen.menu:show()
			press("editor.import")
			press("editor.importimage")
			assert.equal({ freed, picture:isDisposed() }, { false, true })
			-- what can't be read is logged too
			local logged = 0
			function Log.logger()
				logged += 1
			end
			screen:beginEditMap(Fi.new(FILES[3]))
			assert.equal(logged, 1)
			for _ = 1, 3 do
				Core.scene:act(1)
			end
			file = 2
			screen.menu:show()
			press("editor.import")
			press("editor.importimage")
			assert.equal(logged, 2)
			-- and the one that's written
			for _ = 1, 3 do
				Core.scene:act(1)
			end
			local written: any = nil
			freed = true
			function Vars.platform.showFileChooser(_self: any, params: any)
				params:handleChooseResult({
					{
						writePng = function(_file: any, pixmap: any)
							written, freed = pixmap, pixmap:isDisposed()
						end,
					},
				})
			end
			screen.menu:show()
			press("editor.export")
			press("editor.exportimage")
			assert.equal({ freed, written:isDisposed() }, { false, true })
			-- Dialog's own show and hide, with an action
			screen:hide(nil)
			assert.equal(screen:isShown(), false)
			local acted = 0
			local function action(): any
				return Actions.run(function()
					acted += 1
				end)
			end
			screen:show(Core.scene, action())
			Core.scene:act(1)
			assert.equal({ acted, screen:isShown() }, { 1, true })
			screen:hide(action())
			-- a sequence begins one action a frame
			for _ = 1, 3 do
				Core.scene:act(1)
			end
			assert.equal({ acted, screen:isShown() }, { 2, false })
		end)
	end,
	["a map is saved and playtested as in Java"] = function()
		play("saves")
	end,
	["a map is edited in the game, and again after, as in Java"] = function()
		play("ingame")
	end,
	["a phone's screen is as in Java"] = function()
		play("mobile", function()
			Vars.mobile = true
		end, function()
			-- Java's timer is a thread, so its vectors don't have this: each time it's shown, the screen tells the platform
			-- what the player does ten ticks later.
			local now, asked = Time.nanos() // 1000000, 0
			-- A task is posted to the app that it was made with.
			function scenes.app.post(_self: any, run: () -> ())
				run()
			end
			function Vars.platform.updateRPC()
				asked += 1
			end
			Timer.instance():update(now + 160, 0)
			assert.equal(asked, 0)
			Timer.instance():update(now + 170, 0)
			assert.truthy(asked > 0)
		end)
	end,
	["a map goes to Steam's workshop as in Java"] = function()
		play("steam", function()
			Vars.steam, Vars.steamPlayerName = true, "abc"
		end)
	end,
	["a map is simulated as in Java"] = function()
		play("simulate", function()
			function OS.hasProp(prop: string): boolean
				return prop == "mindustry.editor.simulate.button"
			end
		end)
	end,
})
