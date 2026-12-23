--!strict
-- Rodustry: original file (GPL-3.0).
-- For the dialogs' specs: the replay of what tools/extract/VectorsArcDialogs.java's cases do, step by step, in a scene of
-- the case's own. Its header has the format.
local fs = require("@lune/fs")
local assert = require("./assert")
local entities = require("./entities")
local globals = require("./globals")
local json = require("../tools/json")
local scenes = require("./scenes")
local screens = require("./screens")
local Core = require("../src/core/arc/Core")
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local Fonts = require("../src/core/ui/Fonts")
local GameState = require("../src/core/core/GameState")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local InputEvent = require("../src/core/arc/scene/event/InputEvent")
local KeyCode = require("../src/core/arc/input/KeyCode")
local Locale = require("../src/core/java/Locale")
local Log = require("../src/core/arc/util/Log")
local Num = require("../src/core/java/Num")
local Obj = require("../src/core/java/Obj")
local ObjectMap = require("../src/core/arc/struct/ObjectMap")
local Scene = require("../src/core/arc/scene/Scene")
local Settings = require("../src/core/arc/Settings")
local Sounds = require("../src/core/gen/Sounds")
local Tex = require("../src/core/gen/Tex")
local TextField = require("../src/core/arc/scene/ui/TextField")
local Time = require("../src/core/arc/util/Time")
local Timer = require("../src/core/arc/util/Timer")
local Vars = require("../src/core/Vars")

type Ops = { [string]: (number) -> () }

local dialogs = {} :: any

-- The recorders' files read so far, by path.
local files: { [string]: any } = {}
local told: { string } = {}
local posted: { () -> () } = {}
local typing, online, opens = false, false, false

function dialogs.tell(what: string)
	table.insert(told, what .. " ")
end

-- What was told since the step began, or since the case did.
function dialogs.heard(): string
	return table.concat(told)
end

-- The case's dialogs, from 1. Its build sets them.
dialogs.all = {} :: { any }

local function resize(width: number, height: number)
	scenes.screen.width, scenes.screen.height = width, height
	Core.scene:resize(width, height)
	Events.fire(EventType.ResizeEvent.new())
end

-- The nth element of a class in the last tree, from 0.
function dialogs.nth(class: any, n: number): any
	local i = 0
	while screens.element(i) ~= nil do
		local e = screens.element(i)
		if Obj.instanceOf(e, class) then
			if n == 0 then
				return e
			end
			n -= 1
		end
		i += 1
	end
	error("no such element", 2)
end

-- Writes a text in the nth text field.
function dialogs.type(n: number, text: string)
	local field = dialogs.nth(TextField, n)
	field:setText(text)
	field:change()
	dialogs.tell(`{field:getText()} {field:isValid()}`)
end

-- A tree, where 0 is an element as it was before.
local function whole(was: any, now: any): any
	if now == 0 then
		return was
	end
	if now.children ~= nil then
		for i, child in now.children do
			now.children[i] = whole(was and was.children and was.children[i], child)
		end
	end
	return now
end

local function number(e: any): string
	if e == nil then
		return "-"
	end
	local i = 0
	while screens.element(i) ~= nil do
		if screens.element(i) == e then
			return tostring(i)
		end
		i += 1
	end
	return "?"
end

-- The steps every case has besides screens.play's.
local STEPS: Ops = {
	act = function(v)
		Core.scene:act(v)
	end,
	draw = function()
		Core.scene:draw()
	end,
	click = function(v)
		screens.element(v):fireClick()
	end,
	hover = function(v)
		screens.pointer(screens.element(v), InputEvent.InputEventType.enter)
	end,
	leave = function(v)
		screens.pointer(screens.element(v), InputEvent.InputEventType.exit)
	end,
	key = function(v)
		local key = KeyCode.all[v + 1]
		dialogs.tell(tostring(Core.scene:keyDown(key)))
		Core.scene:keyUp(key)
	end,
	width = function(v)
		resize(v, scenes.screen.height)
	end,
	height = function(v)
		resize(scenes.screen.width, v)
	end,
	state = function(v)
		Vars.state:set(GameState.State[({ "paused", "playing", "menu" })[v + 1]])
	end,
	typing = function(v)
		typing = v > 0
	end,
	online = function(v)
		online = v > 0
	end,
	opens = function(v)
		opens = v > 0
	end,
	run = function(v)
		for _ = 1, v do
			Time.update()
		end
	end,
	timer = function()
		Timer.instance():update(2 ^ 50, 0)
	end,
	kept = function()
		local keys = Core.settings:keys()
		table.sort(keys)
		for _, key in keys do
			dialogs.tell(`{key}={Obj.toString(Core.settings:get(key, nil))}`)
		end
	end,
	show = function(v)
		dialogs.all[v + 1]:show()
	end,
	hide = function(v)
		dialogs.all[v + 1]:hide()
	end,
}

local function play(steps: { any }, build: () -> (), ops: Ops)
	local names = screens.names()
	Core.scene = Scene.new()
	Tex.loadStyles()
	resize(800, 600)
	typing, online, opens = false, false, false
	table.clear(posted)
	table.clear(told)
	build()
	screens.follow(Core.scene.root)
	screens.takeDrawn()
	local want: any = nil
	for i, step in steps do
		local name, n = step[1], Num.intBitsToFloat(Num.int32(tonumber(step[2]) :: number))
		local where = `step {i - 1}, {name} {n}`
		table.clear(told);
		(ops[name] or STEPS[name])(n)
		while #posted > 0 do
			(table.remove(posted, 1) :: () -> ())()
		end
		want = whole(want, step[3])
		screens.compare(names, Core.scene.root, want, where)
		screens.same(screens.takeDrawn(), step[4], `{where}: drawn`)
		assert.equal(table.concat(told), step[5], `{where}: told`)
		local focus = `{number(Core.scene:getKeyboardFocus())} {number(Core.scene:getScrollFocus())}`
		assert.equal(`{Vars.state:getState().name} {focus}`, step[6], `{where}: the game's state and the focuses`)
	end
end

-- The recorder's vectors, or another's.
function dialogs.vectors(file: string?): any
	local path = `data/upstream/vectors/{file or "dialogs"}.json`
	files[path] = files[path] or json.decode(fs.readFile(path))
	return files[path]
end

-- What a player picks icons from: liquids, some of which are locked, and status effects, some of which are hidden.
local function contents(set: (any, string, any) -> ())
	for _, liquid in Vars.content:liquids() do
		set(liquid, "uiIcon", Core.atlas:find("liquid-" .. liquid.name))
		Fonts.registerIcon(liquid.name, liquid.name, 0xf000 + liquid.id, liquid.uiIcon)
		if liquid.id % 3 == 0 then
			set(liquid, "alwaysUnlocked", true)
		end
	end
	for _, effect in Vars.content:statusEffects() do
		set(effect, "uiIcon", Core.atlas:find("status-" .. effect.name))
		set(effect, "localizedName", if effect.id % 4 == 0 then "abc" else effect.name)
	end
end

local FIELDS = {
	"ui",
	"player",
	"state",
	"net",
	"locales",
	"ios",
	"steam",
	"mobile",
	"headless",
	"defaultContentIcons",
	"control",
	"renderer",
	"universe",
	"platform",
	"dataDirectory",
	"customMapDirectory",
	"saveDirectory",
	"modDirectory",
	"schematicDirectory",
	"assetCacheDirectory",
	"tmpDirectory",
	"mapPreviewDirectory",
}

-- Plays a case of dialogs.json, as its recorder does, or of another recorder's: its file's name, or its vectors, decoded.
-- build makes the case's dialogs and sets dialogs.all, and ops are its own steps. Puts back what it set.
function dialogs.play(case: string, build: () -> (), ops: Ops?, others: any?)
	local from = if type(others) == "table" then others else dialogs.vectors(others)
	entities.content()
	local core = Core :: any
	local undo: { () -> () } = {}
	local function set(object: any, field: string, value: any)
		local was = object[field]
		table.insert(undo, function()
			object[field] = was
		end)
		object[field] = value
	end
	for _, field in FIELDS do
		set(Vars, field, (Vars :: any)[field])
	end
	set(core, "bundle", core.bundle)
	set(core, "settings", core.settings)
	set(core, "files", core.files)
	local runs, locale = Time.getRuns(), Locale.getDefault()
	local hidden = globals.snapshot()
	local ok, e = pcall(screens.hosted, from, function()
		core.bundle = I18NBundle.createEmptyBundle()
		local map = ObjectMap.new()
		for key, text in from.bundle do
			map:put(key, text)
		end
		core.bundle:setProperties(map)
		core.settings = Settings.new()
		function scenes.app.post(_: any, run: () -> ())
			table.insert(posted, run)
		end
		function scenes.app.openURI(_: any, uri: string): boolean
			dialogs.tell("opens " .. uri)
			return opens
		end
		function scenes.app.setClipboardText(_: any, text: string)
			dialogs.tell("copies " .. text)
		end
		function scenes.app.openFolder(_: any, file: string): boolean
			dialogs.tell("folder " .. file)
			return true
		end
		function scenes.app.exit(_: any)
			dialogs.tell("exits")
		end
		function scenes.screen.setVSync(_: any, on: boolean)
			dialogs.tell(`vsync {on}`)
		end
		function scenes.screen.setFullscreen(_: any, on: boolean): boolean
			dialogs.tell(`fullscreen {on}`)
			return true
		end
		function scenes.screen.setPreferredFPS(_: any, fps: number)
			dialogs.tell(`fps {fps}`)
		end
		function scenes.pointer.isShowingTextInput(_: any): boolean
			return typing
		end
		local draw = core.batch.drawVertices
		function core.batch.drawVertices(self: any, texture: any, v: { number }, offset: number, count: number)
			draw(self, texture, v, offset, count)
			if count == 24 and v[offset + 3] ~= v[offset + 15] then
				dialogs.tell(screens.bits(v[offset + 15]))
			end
		end
		Log.logger = function(level: any, text: string)
			dialogs.tell(`{level.name} {text}`)
		end
		local letter = Fonts.def:getData():getGlyph(string.byte("a"))
		for _, ch in { string.byte("0123456789def", 1, -1) } do
			Fonts.def:getData():setGlyph(ch, letter)
		end
		contents(set)
		Vars.ui = {
			showInfo = function(_: any, info: string)
				dialogs.tell("info " .. info)
			end,
			showErrorMessage = function(_: any, text: string)
				dialogs.tell("error " .. text)
			end,
		} :: any
		Vars.player = { color = Vars.playerColors[6]:cpy(), locale = "en" } :: any
		Vars.state = GameState.new()
		Vars.net = {
			active = function()
				return online
			end,
			client = function()
				return false
			end,
		} :: any
		Time.setRuns({})
		set(Sounds, "uiBack", {
			play = function()
				dialogs.tell("uiBack")
				return -1
			end,
		})
		local played, raised = pcall(play, from.cases[case], build, ops or {})
		Timer.instance():clear()
		if not played then
			error(raised, 0)
		end
	end)
	for i = #undo, 1, -1 do
		undo[i]()
	end
	Time.setRuns(runs)
	Locale.setDefault(locale)
	table.clear(dialogs.all)
	globals.restoreHidden(hidden)
	if not ok then
		error(e, 0)
	end
end

return dialogs
