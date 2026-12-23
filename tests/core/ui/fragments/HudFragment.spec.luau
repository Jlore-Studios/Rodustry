--!strict
-- Rodustry: original file (GPL-3.0).
-- The HUD of a computer and of a phone, step by step against Java's: the waves, the player's bars and status effects,
-- the core's table, the editor's teams and blocks, and the messages that pass by. The ops and the stand-ins are
-- tools/extract/VectorsUnitsHud.java's.
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local Binding: any = nil
local Blocks = require("../../../../src/core/content/Blocks") :: any
local Button = require("../../../../src/core/arc/scene/ui/Button")
local BuildPayload = require("../../../../src/core/world/blocks/payloads/BuildPayload")
local Camera = require("../../../../src/core/arc/graphics/Camera")
local ContentLoader = require("../../../../src/core/core/ContentLoader")
local Core = require("../../../../src/core/arc/Core") :: any
local Events = require("../../../../src/core/arc/Events")
local Element = require("../../../../src/core/arc/scene/Element")
local EventType = require("../../../../src/core/game/EventType") :: any
local Fonts = require("../../../../src/core/ui/Fonts") :: any
local fragments = require("../../../fragments")
local GameState = require("../../../../src/core/core/GameState") :: any
local HudFragment = require("../../../../src/core/ui/fragments/HudFragment")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local Icon = require("../../../../src/core/gen/Icon") :: any
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local ItemModule = require("../../../../src/core/world/modules/ItemModule") :: any
local keep = require("../../../keep")
local KeyCode = require("../../../../src/core/arc/input/KeyCode") :: any
local Label = require("../../../../src/core/arc/scene/ui/Label")
local MapObjectives = require("../../../../src/core/game/MapObjectives") :: any
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local ObjectSet = require("../../../../src/core/arc/struct/ObjectSet")
local Planets = require("../../../../src/core/content/Planets") :: any
local Player = require("../../../../src/core/entities/Player") :: any
local Scene = require("../../../../src/core/arc/scene/Scene")
local screens = require("../../../screens")
local ScrollPane = require("../../../../src/core/arc/scene/ui/ScrollPane")
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local Settings = require("../../../../src/core/arc/Settings")
local Sounds = require("../../../../src/core/gen/Sounds") :: any
local SpawnGroup = require("../../../../src/core/game/SpawnGroup")
local Stack = require("../../../../src/core/arc/scene/ui/layout/Stack")
local StatusEffects = require("../../../../src/core/content/StatusEffects") :: any
local Team = require("../../../../src/core/game/Team") :: any
local Tex = require("../../../../src/core/gen/Tex") :: any
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local Tile = require("../../../../src/core/world/Tile")
local Tiles = require("../../../../src/core/world/Tiles")
local Time = require("../../../../src/core/arc/util/Time")
local Timer = require("../../../../src/core/arc/util/Timer")
local UI = require("../../../../src/core/core/UI") :: any
local UnitPayload = require("../../../../src/core/world/blocks/payloads/UnitPayload")
local Vars = require("../../../../src/core/Vars") :: any
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local World = require("../../../../src/core/core/World") :: any

local tell, bits, f32 = fragments.tell, fragments.bits, Num.f32
local Type = InputEvent.InputEventType

local vectors: any = nil

local BUTTONS = { "skip", "menu", "flip", "schematics", "pause", "chat" }
local SETTINGS = { "minimap", "position", "mouseposition", "fps", "coreitems", "console", "editor-blocks-shown" }
local SHOWN = {
	"router",
	"duo",
	"titanium-conveyor",
	"copper-wall",
	"ore-copper",
	"stone",
	"sand-water",
	"remove-ore",
	"remove-wall",
	"air",
	"spawn",
	"build1",
	"ore-titanium",
	"stone-wall",
	"beryllium-wall",
	"ore-beryllium",
	"world-processor",
	"boulder",
	"cliff",
	"illuminator",
	"bridge-conveyor",
}
local SEARCHES = { "", "zzz", "  ROUTER ", "remove", "titanium   con", "ore", "m-c" }

local function at(e: any, kind: any, key: any)
	local event = InputEvent.new()
	event.type = kind
	event.keyCode = key
	local to = e:localToStageCoordinates(Vec2.new(2, 3))
	event.stageX, event.stageY = to.x, to.y
	e:fire(event)
end

-- A sound that tells it was played.
local function tone(name: string): any
	return {
		play = function(_self: any, volume: number?, pitch: number?, pan: number?)
			if volume == nil then
				tell(name)
			else
				tell(name, bits(volume), bits(pitch :: number), bits(pan :: number))
			end
		end,
	}
end

local function play(name: string)
	local content = Vars.content
	local screen = {
		waiting = false,
		chat = false,
		near = false,
		spawning = false,
		saving = false,
		waitingWave = false,
		portrait = false,
		server = false,
		schematic = false,
		cancel = false,
	}
	local function says(field: string): () -> boolean
		return function()
			return (screen :: any)[field]
		end
	end
	local function tells(...: any): () -> ()
		local words = { ... }
		return function()
			tell(table.unpack(words))
		end
	end
	-- What stands for another fragment: where it's built is told by its place.
	local function named(of: string): (any, any) -> ()
		return function(_, parent)
			local e = Element.new()
			e.name = of
			parent:addChild(e)
		end
	end
	local mobile = string.sub(name, 1, 5) == "phone"
	Vars.mobile, Vars.android = mobile, name == "phone"
	fragments.client = false
	local tapped: any = nil
	Time.delta, Time.time = 1, 0
	-- the fragment makes elements as it's made: play has a scene of its own
	Core.scene = Scene.new()
	Tex.loadStyles()
	Events.clear()
	Core.settings = Settings.new()
	Core.settings:put("locale", "en")
	Core.settings:put("macnotch", name == "random2")
	if name == "editor" then
		Core.settings:putJson("editor-block-favorites", "string", ObjectSet.with("router", "gone"))
	end

	local state = GameState.new()
	Vars.state = state
	state:set(GameState.State.playing)
	local rules = state.rules
	rules.planet = Planets.serpulo
	Vars.world = setmetatable({ tiles = Tiles.new(20, 20) }, World)

	local function place(of: string, team: any, x: number, y: number): any
		local block = content:block(of)
		local build = block:newBuilding():create(block, team)
		local tile: any = Tile.new(x, y)
		build.tile = tile
		tile.build = build
		build:set(x * 8 + block.offset, y * 8 + block.offset)
		return build
	end

	local player = Player.create()
	Vars.player = player
	player:setTeam(Team.sharded)
	player:set(37, 90)
	local core = place("core-shard", Team.sharded, 17, 17)
	core.items = ItemModule.new()
	local cores = Team.sharded:data().cores
	cores:add(core)
	Team.crux:data().cores:add(place("core-shard", Team.crux, 3, 3))

	-- a plain unit, one that carries, two with shields, and a turret's
	local units: { any } = {}
	for i, of in { "alpha", "mega", "quasar", "tecta", "block" } do
		units[i] = content:unit(of):create(Team.sharded)
	end
	local mega, gunner = units[2], units[5]
	gunner:setTile(place("duo", Team.sharded, 5, 5))
	for _, unit in units do
		unit.added = true
	end

	Vars.net = {
		active = function(): boolean
			return fragments.client or screen.server
		end,
		client = function(): boolean
			return fragments.client
		end,
		server = says("server"),
		send = function(_self: any, packet: any, reliable: boolean)
			if packet.call == "adminRequest" then
				tell("adminRequest", packet.action.name, packet.params, reliable)
			elseif packet.call == "setPlayerTeamEditor" then
				tell("setPlayerTeamEditor", packet.team.name, reliable)
			else
				tell(string.upper(string.sub(packet.call, 1, 1)) .. string.sub(packet.call, 2), reliable)
			end
		end,
	}
	Binding = Binding or require("../../../../src/core/input/Binding")
	local pointer = Core.input
	local mouseX, mouseY = 142, 379
	pointer.mouseX = function(): number
		return mouseX
	end
	pointer.mouseY = function(): number
		return mouseY
	end
	pointer.keyTap = function(_self: any, key: any): boolean
		return tapped ~= nil and tapped == key
	end
	Core.graphics.isPortrait = says("portrait")
	Core.graphics.getFramesPerSecond = function(): number
		return 57
	end
	Core.app.getJavaHeap = function(): number
		return 123731968
	end
	Core.app.getNativeHeap = function(): number
		return 987758592
	end
	Vars.logic = { skipWave = tells("skip"), isWaitingWave = says("waitingWave") }
	Vars.spawner = { playerNear = says("near"), isSpawning = says("spawning") }
	Vars.netServer = { isWaitingForPlayers = says("waiting") }
	Vars.netClient = {
		getPing = function(): number
			return 42
		end,
	}
	Vars.renderer = { minimap = {
		getRegion = function(): any
			return nil
		end,
	} }
	local input: any = {
		logicHideHud = false,
		block = nil,
		panCamera = function(_self: any, to: any)
			tell("pan", bits(to.x), bits(to.y))
		end,
	}
	if mobile then
		input.hasSchematic, input.showCancel = says("schematic"), says("cancel")
	end
	Vars.control = { input = input, saves = { isSaving = says("saving") } }
	local ui: any = {
		hints = { build = named("hints") },
		chatfrag = { shown = says("chat"), hide = tells("chat hide"), toggle = tells("chat toggle") },
		consolefrag = { toggleMobile = tells("console") },
		listfrag = { toggle = tells("players") },
		paused = { show = tells("paused") },
		schematics = { show = tells("schematics") },
		research = { show = tells("research") },
		database = { show = tells("database") },
		announce = function(_self: any, text: string, duration: number?)
			tell("announce", text, bits(duration or 3))
		end,
	}
	Vars.ui = ui

	player:setUnit(units[1])

	local f = HudFragment.new()
	ui.hudfrag = f
	f.blockfrag = { build = named("blocks") }
	local root: any = nil
	local other: any = TextField.new("abc")
	-- a block with a table of its own in the editor
	local signs = {
		name = "signs",
		uiIcon = Blocks.router.uiIcon,
		editorConfigurable = true,
		buildEditorConfig = function(_self: any, to: any)
			to:add("abc"):left():pad(3)
		end,
	}
	local fresh = 0

	-- The nth block of the editor's, if it's open.
	local function blockAt(n: number): any
		local field = root:find("editor/search")
		if field == nil or field:getScene() == nil then
			return nil
		end
		local out = {}
		root:find("teams"):forEach(function(e: any)
			if Obj.instanceOf(e, ImageButton) and Obj.instanceOf(e.parent, Stack) then
				table.insert(out, e)
			end
		end)
		return out[n + 1]
	end
	-- What the settings keep of the favorites, in order.
	local function favorites(): string
		local all = {}
		for _, of in Core.settings:getJson("editor-block-favorites", ObjectSet, "string", ObjectSet.new) do
			table.insert(all, of)
		end
		table.sort(all)
		return table.concat(all, ",")
	end
	-- The pane the editor's blocks are in.
	local function pane(): any
		local out: any = nil
		root:find("teams"):forEach(function(e: any)
			if Obj.instanceOf(e, ScrollPane) then
				out = e
			end
		end)
		return out
	end
	local function truly(of: any, field: string): (number) -> ()
		return function(v)
			of[field] = v > 0
		end
	end
	local function number(of: any, field: string): (number) -> ()
		return function(v)
			of[field] = v
		end
	end

	fragments.playSteps(vectors[name], function(to)
		root = to
		f:build(to)
		to:addChild(other)
	end, {
		button = function(v)
			local b = root:find(BUTTONS[v + 1])
			if b ~= nil then
				b:fireClick()
			end
		end,
		setting = function(v)
			Core.settings:put(SETTINGS[v // 2 + 1], v % 2 == 1)
		end,
		key = function(v)
			tapped = if v == 0 then nil elseif v == 1 then Binding.toggleMenus else Binding.skipWave
		end,
		focus = function(v)
			Core.scene:setKeyboardFocus(if v > 0 then other else nil)
		end,
		chat = truly(screen, "chat"),
		hide = truly(input, "logicHideHud"),
		margins = function(v)
			local scene = Core.scene
			scene.marginLeft, scene.marginRight, scene.marginTop = v % 10, v // 10 % 10, v // 100
		end,
		portrait = truly(screen, "portrait"),
		carry = function(v)
			screen.schematic, screen.cancel = v == 1, v == 2
		end,
		client = truly(fragments, "client"),
		server = truly(screen, "server"),
		admin = truly(player, "admin"),
		waiting = truly(screen, "waiting"),
		near = truly(screen, "near"),
		saving = truly(screen, "saving"),
		spawning = truly(screen, "spawning"),
		waitingWave = truly(screen, "waitingWave"),
		state = function(v)
			local State = GameState.State
			state:set(({ State.menu, State.paused, State.playing })[v + 1])
		end,
		over = truly(state, "gameOver"),
		afterOver = truly(state, "afterGameOver"),
		campaign = function(v)
			rules.sector = if v > 0 then SectorPresets.groundZero.sector else nil
		end,
		editor = truly(rules, "editor"),
		locked = truly(rules, "pauseDisabled"),
		unpausable = function()
			f:showPauseDisabled()
		end,
		time = number(Time, "time"),
		tps = number(state, "serverTps"),

		-- what the waves say
		waves = truly(rules, "waves"),
		sending = truly(rules, "waveSending"),
		timer = truly(rules, "waveTimer"),
		attack = truly(rules, "attackMode"),
		wave = number(state, "wave"),
		winWave = number(rules, "winWave"),
		wavetime = number(state, "wavetime"),
		enemies = number(state, "enemies"),
		mission = function(v)
			rules.mission = if v == 0 then nil elseif v == 1 then "" else "Tap abc"
		end,
		factories = number(rules, "unitFactoryActivationDelay"),
		tick = number(state, "tick"),
		present = function(v)
			state.teams.present:clear()
			for i = 1, v do
				state.teams.present:add(({ Team.sharded, Team.crux, Team.blue })[i]:data())
			end
			Team.blue:data().cores:clear()
			Team.blue:data().cores:add(place("core-shard", Team.blue, 9, 9))
		end,
		objectives = function(v)
			rules.objectives:clear()
			for i = 1, v do
				local text = ({ "abc", false, "", "@guardian", "cab :alpha:", "hidden" } :: { any })[i]
				local of = MapObjectives.FlagObjective.new("flag", text or nil)
				of.hidden = i == 6
				rules.objectives:add({ of })
			end
		end,
		completed = function(v)
			rules.objectives.all:get(v).completed = true
		end,
		bosswave = function(v)
			rules.spawns:clear()
			rules.spawns:add(SpawnGroup.new(content:unit("flare")))
			if v < 0 then
				return
			end
			local boss: any = SpawnGroup.new(content:unit("dagger"))
			boss.effect = StatusEffects.boss
			boss.begin, boss["end"] = v, v
			rules.spawns:add(boss)
		end,
		warn = function()
			Events.fire(EventType.WaveEvent.new())
		end,
		bosses = function(v)
			state.teams.bosses:clear()
			for i = 0, v - 1 do
				local boss = content:unit(if i % 2 == 0 then "dagger" else "fortress"):create(Team.crux)
				boss.health = f32(f32(boss.maxHealth * (i + 1)) / 9)
				state.teams.bosses:add(boss)
			end
		end,
		sector = function(v)
			local sector = SectorPresets.groundZero.sector
			if v == 0 then
				Events.fire(EventType.SectorCaptureEvent.new(sector, true))
			elseif v == 1 then
				Events.fire(EventType.SectorLoseEvent.new(sector))
			else
				Events.fire(EventType.SectorInvasionEvent.new(sector))
			end
		end,
		reset = function()
			Events.fire(EventType.ResetEvent.new())
		end,

		-- the player and what it is in
		unit = function(v)
			player:setUnit(if v < 0 then nil else units[v + 1])
		end,
		team = function(v)
			player:setTeam(if v > 0 then Team.crux else Team.sharded)
		end,
		health = function(v)
			for _, unit in units do
				unit.health = f32(unit.maxHealth * v)
			end
		end,
		shield = function(v)
			units[3].shield = v
			for _, ability in units[4].abilities do
				ability.data = v
			end
		end,
		ammo = number(gunner, "ammo"),
		load = function(v)
			if v == 0 then
				mega.payloads:clear()
			elseif v == 1 then
				mega.payloads:add(BuildPayload.new(content:block("router"), Team.sharded))
			else
				mega.payloads:add(UnitPayload.new(units[1]))
			end
		end,
		status = function(v)
			local effect = ({ StatusEffects.burning, StatusEffects.boss, StatusEffects.wet })[v // 1000 + 1]
			for _, unit in units do
				unit:apply(effect, v % 1000)
			end
		end,
		unstatus = function()
			for _, unit in units do
				unit:clearStatuses()
			end
		end,
		clear = function()
			if not fragments.client then
				return
			end
			input.recentRespawnTimer = 0
			input.controlledType = content:unit("dagger")
			input.droppingItem = true
			root:find("status"):getChildren():first():getChildren():get(1):fireClick()
			tell(bits(input.recentRespawnTimer), input.controlledType == nil, input.droppingItem)
		end,
		cores = function(v)
			cores:clear()
			if v > 0 then
				cores:add(core)
			end
		end,
		attacked = function()
			Events.fire(EventType.Trigger.teamCoreDamage)
		end,
		stock = function(v)
			core.items:set(content:item("copper"), v)
		end,
		damaged = function(v)
			Vars.control.lastDamagedCore = if v > 0 then core else nil
		end,
		see = function()
			root:forEach(function(e: any)
				if Obj.instanceOf(e, Label) and e:getText() == "Tap core" then
					at(e, Type.touchDown, KeyCode.mouseLeft)
				end
			end)
		end,
		shown = truly(f, "shownField"),
		-- units of no health at all: 0 of 0, and 5 of 0
		broken = function(v)
			for _, unit in units do
				unit.maxHealth = if v == 2 then unit.type.health else 0
				unit.health = if v == 0 then 0 elseif v == 1 then 5 else unit.maxHealth
			end
		end,
		capacity = number(mega.type, "payloadCapacity"),
		-- over the nth of the status effects
		tip = function(v)
			local icons = root:find("infotable"):getChildren():get(1):getChildren()
			if v < icons.size then
				screens.pointer(icons:get(v), Type.enter)
			end
		end,

		-- the editor
		teams = function(v)
			local teams = root:find("teams")
			if teams ~= nil then
				local b = teams:getChildren():first():getChildren():get(v)
				if Obj.instanceOf(b, Button) then
					b:fireClick()
				end
			end
		end,
		search = function(v)
			local field = root:find("editor/search")
			if field ~= nil then
				-- setText would drop the characters the font lacks
				field.text = SEARCHES[v + 1]
				field:change()
			end
		end,
		block = function(v)
			input.block = if v < 0
				then nil
				else ({
					Blocks.router,
					Blocks.stone,
					Blocks.sandWater,
					signs,
				})[v + 1]
		end,
		pick = function(v)
			local b = blockAt(v % 100)
			if b ~= nil then
				local key = if v >= 100 then KeyCode.mouseRight else KeyCode.mouseLeft
				at(b, Type.touchDown, key)
				at(b, Type.touchUp, key)
			end
		end,
		-- the tools that remove, without an icon, aren't in the list: then it can be empty
		bare = function(v)
			for _, block in { Blocks.removeOre, Blocks.removeWall } do
				block.uiIcon = Core.atlas:find(if v > 0 then "error" else block.name .. "-shown")
			end
		end,
		planet = function(v)
			rules.planet = if v > 0 then Planets.erekir else Planets.serpulo
		end,
		chosen = function()
			tell(
				if input.block == nil then "none" else input.block.name,
				Core.settings:getBool("editor-blocks-shown"),
				player.team.name,
				favorites()
			)
		end,
		mouse = function(v)
			mouseX, mouseY = v // 1000, v % 1000
		end,
		wheel = function()
			Core.scene:setScrollFocus(pane())
		end,
		wheeled = function()
			tell(Core.scene:getScrollFocus() == pane())
		end,
		typed = function()
			tell(root:find("editor/search").maxLength)
		end,

		-- the messages. last: when the last one came, long ago or a moment
		last = function(v)
			fresh = if v > 0 then 0 else Time.millis() - 3300
			f.lastToast = fresh
		end,
		toast = function(v)
			if v == 0 then
				f:showToast("abc")
			elseif v == 1 then
				f:showToast(Icon.warning, "Tap abc abc cab abc abc abc cab")
			else
				f:showToast(Icon.play, 20, "cab")
			end
		end,
		unlocks = function(v)
			f:showUnlock(content:item(v))
		end,
		told = function()
			local last = f.lastToast
			tell(
				if last == fresh then "none" elseif last == fresh + 3500 then "later" else "now",
				f:hasToast(),
				f.lastUnlockTable ~= nil,
				f.shownField
			)
		end,
		wait = function()
			Timer.instance():update(Time.nanos() // Time.nanosPerMilli + 400, 0)
		end,
		text = function(v)
			f:setHudText(if v == 0 then "" else "Tap cab")
		end,
		untext = function(v)
			f:toggleHudText(v > 0)
		end,
	}, true)
end

local function played(names: { string }): () -> ()
	return function()
		if vectors == nil then
			vectors = json.decode(fs.readFile("data/upstream/vectors/units-hud.json"))
		end
		-- the statics of the content classes are those of the content loaded last
		local content = ContentLoader.new()
		local billions, millions, thousands = UI.billions, UI.millions, UI.thousands
		local clock = Time.millis()
		local getUnicodeStr, uiFavorite, uiNotify = Fonts.getUnicodeStr, Sounds.uiFavorite, Sounds.uiNotify
		local ok, e = pcall(screens.hosted, vectors, function()
			Events.clear()
			Core.bundle = I18NBundle.createEmptyBundle()
			local map = ObjectMap.new()
			for key, text in vectors.bundle do
				map:put(key, text)
			end
			Core.bundle:setProperties(map)
			UI.loadUnits()
			Time.setMillis(1000000000000)
			Core.input.mouseReturn = Vec2.new()
			Core.camera = Camera.new()
			Core.camera.position:set(80.5, 60.25)
			Core.camera:resize(200, 150)
			Core.camera:update()
			Vars.content = content
			content:createBaseContent()
			content:init()
			for _, all in { content:items(), content:units(), content:statusEffects() } do
				for _, of in all do
					of.uiIcon = Core.atlas:find(of.name .. "-shown")
					of.localizedName = of.name
				end
			end
			-- a block without an icon isn't in the editor's list, which is long
			for _, block in content:blocks() do
				block.uiIcon = Core.atlas:find("error")
				block.localizedName = block.name
			end
			for _, of in SHOWN do
				content:block(of).uiIcon = Core.atlas:find(of .. "-shown")
			end
			-- what a payload shows
			for _, of in { content:block("router"), content:unit("alpha") } :: { any } do
				of.fullIcon = of.uiIcon
			end
			Fonts.getUnicodeStr = function(of: string): string
				return ({ dagger = "a", fortress = "b" } :: { [string]: string })[of] or ""
			end
			Sounds.uiFavorite, Sounds.uiNotify = tone("favorite"), tone("notify")
			for _, name in names do
				play(name)
			end
		end)
		Time.setMillis(clock)
		UI.billions, UI.millions, UI.thousands = billions, millions, thousands
		Fonts.getUnicodeStr, Sounds.uiFavorite, Sounds.uiNotify = getUnicodeStr, uiFavorite, uiNotify
		if not ok then
			error(e, 0)
		end
	end
end

local tests: { [string]: () -> () } = {
	["what shows, and what the waves say"] = played({ "waves", "skip" }),
	["the player's bars and effects, and the core's table"] = played({ "unit", "core" }),
	["the messages that pass by"] = played({ "toasts", "unlocks" }),
	["the editor's teams and blocks"] = played({ "editor" }),
	["a phone's buttons and its editor"] = played({ "phone", "phoneEditor" }),
	["and through random steps"] = played({ "random1", "random2", "phone1", "phone2", "phone3" }),
}

return keep({ Core, Vars }, tests)
