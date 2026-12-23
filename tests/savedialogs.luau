--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of the dialogs about a game (its saves, its menu, its end): what every case of
-- tools/extract/VectorsArcSaveDialogs.java has, an interface that tells what's asked of it, and saves.
local dialogs = require("./dialogs")
local ClickListener = require("../src/core/arc/scene/event/ClickListener")
local ContentType = require("../src/core/ctype/ContentType")
local Core = require("../src/core/arc/Core") :: any
local Fi = require("../src/core/arc/files/Fi")
local Fonts = require("../src/core/ui/Fonts")
local ImageButton = require("../src/core/arc/scene/ui/ImageButton")
local JsonIO = require("../src/core/io/JsonIO")
local KeyCode = require("../src/core/arc/input/KeyCode")
local Log = require("../src/core/arc/util/Log")
local Map = require("../src/core/maps/Map")
local Obj = require("../src/core/java/Obj")
local Rules = require("../src/core/game/Rules")
local SaveIO = require("../src/core/io/SaveIO") :: any
local SaveMeta = require("../src/core/io/SaveMeta") :: any
local Saves = require("../src/core/game/Saves") :: any
local Seq = require("../src/core/arc/struct/Seq")
local StringMap = require("../src/core/arc/struct/StringMap")
local TextButton = require("../src/core/arc/scene/ui/TextButton")
local Throwable = require("../src/core/java/Throwable")
local Vars = require("../src/core/Vars") :: any
local Sector = require("../src/core/type/Sector")
local World = require("../src/core/core/World") :: any
local entities = require("./entities")
local screens = require("./screens")

local tell = dialogs.tell

local savedialogs = {} :: any

-- The game's content, its sectors ready: the dump's have their class once their planet is.
function savedialogs.content()
	entities.content()
	for _, planet in Vars.content:planets() do
		if planet.sectors.size > 0 and getmetatable(planet.sectors:get(0)) ~= Sector then
			planet:init()
		end
	end
	for _, preset in Vars.content:sectors() do
		if getmetatable(preset.sector) ~= Sector then
			preset:init()
		end
	end
end

-- What the case is about: its saves, whether it's a client's or a server's game, what the last file chooser asked for, what
-- checkPlaytest answers, a save's picture, and whether the score is the highest.
local case: any = {}
savedialogs.case = case

-- A step, whose error is told.
function savedialogs.trying(run: () -> ())
	local ok, thrown = pcall(run)
	if not ok then
		local e: any = Throwable.of(thrown)
		tell(`thrown {Throwable.simpleName(e.className)} {e:getMessage()}`)
	end
end

local function saveException(): any
	return SaveIO.saveException(Throwable.new("java.lang.RuntimeException", "no"))
end

-- A save, whose files nothing reads.
function savedialogs.slot(
	index: number,
	stamp: number,
	played: number,
	map: string?,
	wave: number,
	rules: string,
	...: string
): any
	local saves = case.saves
	local slot: any = Saves.SaveSlot.new(saves, Fi.new(`/tmp/abcSaves/{index}.msav`))
	function slot.load()
		tell(`opens {index}`)
		if wave == 8 then
			error(saveException(), 0)
		elseif wave == 9 then
			error("IllegalStateException: not at all", 0)
		end
	end
	function slot.save()
		tell(`saves {index}`)
		if wave == 8 then
			error(saveException(), 0)
		end
	end
	function slot.previewTexture(): any
		return if index % 2 == 0 then case.picture else nil
	end
	function slot.exportFile(_: any, to: any)
		tell(`exports {index} {to:name()}`)
	end
	function slot.getDate(): string
		return `abc {stamp}`
	end
	function slot.delete()
		tell(`deletes {index}`)
		saves:getSaveSlots():remove(slot, true)
	end
	slot.meta =
		SaveMeta.new(11, stamp, played, 146, map, wave, JsonIO.read(Rules, rules), StringMap.of(table.unpack({ ... })))
	saves:getSaveSlots():add(slot)
	return slot
end

local function newSaves(): any
	local saves: any = Saves.new()
	function saves.addSave(_: any, name: string): any
		tell("adds " .. name)
		local slot = savedialogs.slot(20 + saves:getSaveSlots().size, 9000, 0, nil, 1, "{}")
		slot:setName(name)
		return slot
	end
	function saves.importSave(_: any, file: any): any
		tell("imports " .. file:name())
		if file:name() == "b.msav" then
			error(Throwable.new("java.lang.RuntimeException", "no"), 0)
		end
		return saves:addSave(file:nameWithoutExtension())
	end
	return saves
end

-- A dialog that only tells it was shown.
local function told(what: string): any
	return {
		show = function()
			tell(what)
		end,
	}
end

local names: { [any]: string } = {}

local function rename()
	for _, planet in Vars.content:planets() do
		names[planet] = planet.localizedName
		planet.localizedName = planet.name
	end
	for _, weather in Vars.content:getBy(ContentType.weather) do
		names[weather] = weather.localizedName
		weather.localizedName = weather.name
	end
end

-- Puts back the names of the planets and the weather, which every case has its own of.
function savedialogs.restore()
	for content, name in names do
		content.localizedName = name
	end
	table.clear(names)
end

-- Starts a case: its build calls it first.
function savedialogs.game()
	table.clear(case)
	case.client, case.server, case.online, case.tests, case.high = false, false, false, false, false
	-- what a game came to is told in numbers
	local outline = Fonts.outline:getData()
	local letter = outline:getGlyph(string.byte("a"))
	for _, ch in { string.byte("0123456789", 1, -1) } do
		outline:setGlyph(ch, letter)
	end
	-- as UI.loadSync leaves them
	Fonts.def:getData().markupEnabled = true
	outline.markupEnabled = true
	Vars.net = {
		canHost = function(): boolean
			return true
		end,
		active = function(): boolean
			return case.online
		end,
		client = function(): boolean
			return case.client
		end,
		server = function(): boolean
			return case.server
		end,
		reset = function()
			tell("disconnects")
		end,
		send = function(_: any, packet: any)
			-- Java names a packet for its call: setRules' is SetRulesCallPacket.
			tell(`sends {string.upper(string.sub(packet.call, 1, 1))}{string.sub(packet.call, 2)}CallPacket`)
		end,
	}
	Log.logger = function(level: any, text: string)
		tell(`{level.name} {string.split(text, "\n")[1]}`)
	end
	local ui = dialogs.asking()
	Vars.ui = ui
	function ui.loadAnd(_: any, a: any, b: (() -> ())?)
		tell(if b == nil then "loads" else `loads {a}`);
		(b or a)()
	end
	ui.loadfrag = {
		show = function(_: any, text: string)
			tell("loading " .. text)
		end,
		hide = function()
			tell("loaded")
		end,
	}
	ui.paused = {
		hide = function()
			tell("resumes")
		end,
		checkPlaytest = function(): boolean
			tell("checks")
			return case.tests
		end,
	}
	ui.planet = told("planet")
	function ui.planet.abandonSectorConfirm(_: any, sector: any, run: () -> ())
		tell(`abandons {if sector == nil then "-" else sector.id}`)
		run()
	end
	ui.campaignRules = {
		showPlanet = function(_: any, planet: any)
			tell("rules of " .. planet.name)
		end,
	}
	ui.settings = told("settings")
	ui.host = told("host")
	ui.database = told("database")
	ui.research = told("research")
	ui.fullText = {
		showText = function(_: any, title: string, text: string)
			tell(`text {title} {text}`)
		end,
	}
	ui.editor = {
		resumeEditing = function()
			tell("edits")
		end,
		resumeAfterPlaytest = function(_: any, map: any)
			tell("tested " .. map:name())
		end,
	}
	ui.hudfrag = {}
	-- a world without a tile, so none has a zone for cores
	Vars.world = World.new()
	Vars.indexer = {
		isBlockPresent = function(): boolean
			return false
		end,
	}
	Vars.logic = {
		reset = function()
			tell("resets")
		end,
	}
	Vars.netClient = {
		disconnectQuietly = function()
			tell("leaves")
		end,
	}
	local maps = Seq.with(Map.new(Fi.new("/tmp/abcMaps/abc.msav"), 5, 6, StringMap.of("name", "abc"), true))
	Vars.maps = {
		all = function(): any
			return maps
		end,
	}
	Vars.mods = {
		getModStrings = function(): any
			return Seq.new()
		end,
	}
	Core.assets = {
		setLoader = function() end,
	}
	case.saves = newSaves()
	Vars.control = {
		saves = case.saves,
		isHighScore = function(): boolean
			return case.high
		end,
	}
	dialogs.items()
	rename()
	Vars.confirmExit, Vars.disableSave, Vars.steam, Vars.mobile = true, false, false, false
	Vars.platform = {
		showFileChooser = function(_: any, params: any)
			tell(`asks {params.openField} {params.fileName} {table.concat(params.extensionsField, ",")}`)
			case.asked = params
		end,
		updateLobby = function()
			tell("lobby")
		end,
		inviteFriends = function()
			tell("invites")
		end,
	}
end

-- The click listeners of the nth image button.
local function listeners(v: number, run: (any) -> ())
	for _, l in dialogs.nth(ImageButton, v):getListeners() do
		if Obj.instanceOf(l, ClickListener) then
			run(l)
		end
	end
end

local OPS: { [string]: (number) -> () } = {
	client = function(v)
		case.client, case.online = v > 0, v > 0
	end,
	server = function(v)
		case.server, case.online = v > 0, v > 0
	end,
	online = function(v)
		case.online = v > 0
	end,
	steam = function(v)
		Vars.steam = v > 0
	end,
	current = function(v)
		case.saves.current = if v < 0 then nil else case.saves:getSaveSlots():get(v)
	end,
	over = function(v)
		Vars.state.gameOver = v > 0
	end,
	editor = function(v)
		Vars.state.rules.editor = v > 0
	end,
	slot = function(v)
		savedialogs.trying(function()
			for i = 0, screens.count() - 1 do
				local e = screens.element(i)
				if Obj.instanceOf(e, TextButton) and e:getText() == "" then
					if v == 0 then
						e:fireClick()
					end
					v -= 1
				end
			end
		end)
	end,
	hold = function(v)
		listeners(v, function(l)
			l:touchDown(nil, 0, 0, 0, KeyCode.mouseLeft)
		end)
	end,
	release = function(v)
		listeners(v, function(l)
			l:cancel()
		end)
	end,
}

-- Plays a case of savedialogs.json, or of another recorder's with its steps. build is called once there's a game.
function savedialogs.play(name: string, build: () -> (), ops: { [string]: (number) -> () }, others: string?)
	local all = table.clone(OPS)
	for op, run in ops do
		all[op] = run
	end
	local ok, thrown = pcall(dialogs.playMaps, name, function()
		savedialogs.game()
		build()
	end, all, others or "savedialogs")
	savedialogs.restore()
	table.clear(case)
	if not ok then
		error(thrown, 0)
	end
end

return savedialogs
