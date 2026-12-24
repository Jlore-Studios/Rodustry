--!strict
-- Rodustry: original file (GPL-3.0).
-- The whole interface that UI.init makes, on a computer and on a phone, in the menu and in a game, against Java's. The
-- steps and the stand-ins are tools/extract/VectorsUiInit.java's.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local scenes = require("../../scenes")
local stages = require("../../stages")
local Administration = require("../../../src/core/net/Administration") :: any
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local Camera = require("../../../src/core/arc/graphics/Camera")
local Class = require("../../../src/core/java/Class")
local ContentLoader = require("../../../src/core/core/ContentLoader")
local Core = require("../../../src/core/arc/Core") :: any
local Events = require("../../../src/core/arc/Events")
local FileSystem = require("../../../src/core/java/FileSystem") :: any
local Http = require("../../../src/core/arc/util/Http") :: any
local ImageButton = require("../../../src/core/arc/scene/ui/ImageButton") :: any
local InputHandler = require("../../../src/core/input/InputHandler") :: any
local InputMultiplexer = require("../../../src/core/arc/input/InputMultiplexer") :: any
local KeyboardDevice = require("../../../src/core/arc/input/KeyboardDevice")
local Maps = require("../../../src/core/maps/Maps") :: any
local MenuRenderer = require("../../../src/core/graphics/MenuRenderer") :: any
local Obj = require("../../../src/core/java/Obj")
local Player = require("../../../src/core/entities/Player") :: any
local Schematics = require("../../../src/core/game/Schematics") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Table = require("../../../src/core/arc/scene/ui/layout/Table") :: any
local Team = require("../../../src/core/game/Team") :: any
local Tiles = require("../../../src/core/world/Tiles")
local Time = require("../../../src/core/arc/util/Time")
local UI = require("../../../src/core/core/UI") :: any
local UnlockableContent = require("../../../src/core/ctype/UnlockableContent")
local Vars = require("../../../src/core/Vars") :: any
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Version = require("../../../src/core/core/Version") :: any
local World = require("../../../src/core/core/World") :: any

local tell = stages.tell

-- VectorsUiInit.java's FRAMES
local FRAMES = 30

local BUNDLE = { ["unit.billions"] = "b", ["unit.millions"] = "mm", ["unit.thousands"] = "kk" }

-- The dialog that init has only a stand-in for: a link that Roblox doesn't allow.
local LEFT_OUT = {
	discord = "DiscordDialog",
}
-- The parts that aren't elements, whose class is their module.
local PARTS = {
	menufrag = "MenuFragment",
	hudfrag = "HudFragment",
	hints = "HintsFragment",
	minimapfrag = "MinimapFragment",
	listfrag = "PlayerListFragment",
	loadfrag = "LoadingFragment",
	perffrag = "PerformanceFragment",
}

-- Runs what makes or shows EffectsDialog, which measures every effect on a batch of its own, and leaves that if one can't
-- be drawn, as here.
local function keepBatch(run: () -> ())
	local batch = Core.batch
	run()
	Core.batch = batch
end

local function no(): boolean
	return false
end

local function zero(): number
	return 0
end

-- What an element is, and all in it.
local function described(e: any, out: { string }): { string }
	local region = if e.getDrawable ~= nil and e:getDrawable() ~= nil then e:getDrawable().region else nil
	table.insert(
		out,
		`{(Class.of(e) :: any):getName()} {e.name} {e.x} {e.y} {e.width} {e.height} {if region then region.name else ""}`
	)
	if e.children ~= nil then
		for _, child in e.children do
			described(child, out)
		end
	end
	return out
end

local function buttons(of: any): number
	local count = 0
	of:forEach(function(e: any)
		count += if Obj.instanceOf(e, ImageButton) then 1 else 0
	end)
	return count
end

-- What has hundreds of buttons that few ever see isn't made before someone does, and then it is what it would have been.
local function waiting(ui: any)
	assert.equal(ui.controls.bindsTable.children.size, 0, "the controls' rows")
	assert.equal(ui.paused.processors.iconSelect == nil, true, "the icons")
	assert.equal(ui.editor.infoDialog.processors.iconSelect == nil, true, "the icons")
	assert.equal(buttons(Core.scene:find("waves/editor")) < 30, true, "the editor's blocks")

	local hud = ui.hudfrag
	assert.equal(hud.blocksWait, true)
	local function list(waits: boolean): (any, number)
		hud.blocksWait = waits
		local at: any = Table.new()
		hud:addBlockSelection(at)
		local made = buttons(at)
		at:act(0)
		at:setSize(300, 400)
		at:validate()
		return at, made
	end
	local early, all = list(false)
	local late, none = list(true)
	assert.equal(none, 0)
	assert.equal(all > 100, true, `{all} blocks`)
	assert.equal(described(late, {}), described(early, {}))
end

local vectors: any = nil

local function play(case: string, mobile: boolean)
	if vectors == nil then
		vectors = json.decode(fs.readFile("data/upstream/vectors/uiinit.json"))
	end
	-- what upstream's init made, in the order of its fields
	local parts = {}
	for field, class in string.gmatch(vectors.cases[case][1][5], "(%w+) (%u%w+) ") do
		table.insert(parts, { field, class })
	end
	assert.equal(#parts, 37)

	local function resize(width: number, height: number)
		scenes.screen.width, scenes.screen.height = width, height
		Vars.ui:resize(width, height)
	end
	local acts: { () -> () } = {
		function()
			local ui = Vars.ui
			for _, part in parts do
				local field, class = part[1], part[2]
				local value = ui[field]
				if LEFT_OUT[field] ~= nil then
					assert.equal(LEFT_OUT[field], class)
					assert.equal(value:isShown(), false)
					assert.errors(function()
						value:show()
					end, `left out ({class}.show)`)
					assert.errors(function()
						value.titleTable = nil
					end, `left out ({class}.titleTable)`)
				elseif PARTS[field] ~= nil then
					local module = require(`../../../src/core/ui/fragments/{PARTS[field]}`) :: any
					assert.equal(getmetatable(value) == module, true, field)
					assert.equal(PARTS[field], class)
				else
					assert.equal(string.match((Class.of(value) :: any):getName(), "[^.$]+$"), class, field)
				end
				tell(field, class)
			end
		end,
		function()
			tell(UI.billions, UI.millions, UI.thousands)
		end,
		function()
			resize(500, 700)
		end,
		function()
			resize(900, 450)
		end,
		function()
			for _ = 1, FRAMES do
				Core.scene:act(0.1)
			end
		end,
		function()
			keepBatch(function()
				Vars.ui.effects:show()
			end)
		end,
		function()
			Vars.ui.custom:show()
		end,
		function()
			Vars.ui.database:show()
		end,
		function()
			Vars.ui.maps:show()
		end,
		function()
			Vars.ui.content:show(Vars.content:item("copper"))
		end,
		function()
			Vars.ui.mods:show()
		end,
		function()
			Core.scene:getDialog():hide(nil)
		end,
		function()
			Vars.ui.join:show()
		end,
		function()
			Vars.ui.host:show()
		end,
		function()
			Vars.ui.bans:show()
		end,
		function()
			Vars.ui.admins:show()
		end,
		function()
			local info = Administration.TraceInfo.new("a", "b", "c", true, false, 2, 1, { "a", "b" }, { "c" })
			Vars.ui.traces:show(Vars.player, info)
		end,
		function()
			Vars.ui.load:show()
		end,
		function()
			Vars.ui.paused:show()
		end,
		function()
			Vars.ui.restart:show(Team.sharded)
		end,
		function()
			Vars.ui.schematics:show()
		end,
	}

	local new, version, system = MenuRenderer.new, table.clone(Version), FileSystem.current
	local transport = Http.transport
	-- the mods' dialog asks for the list of them all
	function Http.transport()
		tell("web")
	end
	-- It has its own vectors, and makes a world.
	function MenuRenderer.new(): any
		return {
			render = function()
				tell("render")
			end,
		}
	end
	Version.build, Version.revision, Version.modifier, Version.type = 160, 8, "abc", "official"
	local iconless: { any } = {}
	local billions, millions, thousands = UI.billions, UI.millions, UI.thousands
	local ok, thrown = pcall(stages.play, vectors, BUNDLE, vectors.cases[case], function(_root: any)
		Events.clear()
		FileSystem.current = FileSystem.memory()
		Vars.mobile = mobile
		-- its own, since an earlier spec's may have been through init
		Vars.content = ContentLoader.new()
		Vars.content:createBaseContent()
		Time.clear()
		-- what isn't a time starts it from 0
		local delta = Time.delta
		Time.delta = math.huge
		Time.update()
		Time.delta = delta
		for _ = 1, 20 do
			Time.update()
		end
		local pointer = scenes.pointer
		pointer.x, pointer.y = 0, 0
		pointer.keyboard = KeyboardDevice.new()
		pointer.mouseReturn = Vec2.new()
		pointer.inputMultiplexer = InputMultiplexer.new()
		scenes.screen.getFramesPerSecond = zero
		local settings = Settings.new()
		for name, value in
			{
				chatopacity = 60,
				console = false,
				showperformance = false,
				macnotch = false,
				locale = "en",
				communityservers = false,
				joininfo = true,
				hostinfo = true,
			} :: { [string]: any }
		do
			settings:put(name, value)
		end
		Core.settings = settings
		Core.camera = Camera.new()
		-- the planets' textures, which never come
		Core.assets = {
			load = function(): any
				return {}
			end,
			finishLoadingAsset = function() end,
		}
		Vars.locales = {}
		Vars.player = Player.create()
		Vars.world = setmetatable({ tiles = Tiles.new(20, 10) }, World)
		local mods, maps: any = Seq.new(), setmetatable({ maps = Seq.new() }, Maps)
		local function noMods(): any
			return mods
		end
		Vars.mods = { hasContentErrors = no, requiresReload = no, list = noMods, getMods = noMods }
		Vars.maps = maps
		Vars.schematics = Schematics.new()
		Vars.logic = { isWaitingWave = no }
		Vars.spawner = { playerNear = no, isSpawning = no }
		Vars.netServer = { isWaitingForPlayers = no, admins = Administration.new() }
		Vars.net = setmetatable({
			canHost = function(): boolean
				return true
			end,
			discoverServers = function()
				tell("discoverServers")
			end,
		}, { __index = Vars.net })
		local input: any = setmetatable({}, InputHandler)
		InputHandler.construct(input)
		Vars.netClient = { getPing = zero }
		local slots = Seq.new()
		local saves = {
			isSaving = no,
			getTotalPlaytime = zero,
			getCurrent = function(): any
				return nil
			end,
			getSaveSlots = function(): any
				return slots
			end,
		}
		Vars.control = { saves = saves, input = input, isHighScore = no }
		Vars.indexer = BlockIndexer.new()
		Vars.renderer = { isCutscene = no, minimap = {
			getRegion = function(): any
				return nil
			end,
		} }
		-- as screens.hosted has the items of the content that was here
		for _, item in Vars.content:items() do
			item.uiIcon = Core.atlas:find("item-" .. item.name)
			item.localizedName = item.name
		end
		-- the dialogs and the hints list content by its icon
		Vars.content:each(function(content: any)
			if Obj.instanceOf(content, UnlockableContent) and content.uiIcon == nil then
				content.uiIcon = Core.atlas:find("icon")
				table.insert(iconless, content)
			end
		end)
		UI.billions, UI.millions, UI.thousands = nil, nil, nil
		keepBatch(function()
			Vars.ui:init()
		end)
		waiting(Vars.ui)
		-- the editor's blocks are in the HUD's own vectors
		Core.scene:find("waves/editor"):getChildren():each(function(e: any)
			if e.clearChildren ~= nil and e.name == "editor" then
				e:clearChildren()
			end
		end)
	end, function(n)
		acts[n + 1]()
	end, {}, {})
	MenuRenderer.new, Http.transport = new, transport
	for _, content in iconless do
		content.uiIcon = nil
	end
	for name, value in version do
		Version[name] = value
	end
	FileSystem.current = system
	UI.billions, UI.millions, UI.thousands = billions, millions, thousands
	if not ok then
		error(thrown, 0)
	end
end

local tests = {}

tests["a computer's interface is Java's"] = function()
	play("computer", false)
end

tests["a phone's interface is Java's"] = function()
	play("phone", true)
end

return keep({ Vars, Core }, tests)
