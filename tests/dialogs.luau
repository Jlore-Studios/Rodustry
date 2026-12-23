--!strict
-- Rodustry: original file (GPL-3.0).
-- For the dialogs' specs: the replay of what tools/extract/VectorsArcDialogs.java's cases do, step by step, in a scene of
-- the case's own. Its header has the format.
local fs = require("@lune/fs")
local assert = require("./assert")
local globals = require("./globals")
local json = require("../tools/json")
local scenes = require("./scenes")
local screens = require("./screens")
local Core = require("../src/core/arc/Core")
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local GameState = require("../src/core/core/GameState")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local InputEvent = require("../src/core/arc/scene/event/InputEvent")
local KeyCode = require("../src/core/arc/input/KeyCode")
local Num = require("../src/core/java/Num")
local ObjectMap = require("../src/core/arc/struct/ObjectMap")
local Scene = require("../src/core/arc/scene/Scene")
local Sounds = require("../src/core/gen/Sounds")
local Tex = require("../src/core/gen/Tex")
local Vars = require("../src/core/Vars")

type Ops = { [string]: (number) -> () }

local dialogs = {} :: any

local BUNDLE = { back = "bac" }

-- The recorders' files read so far, by path.
local files: { [string]: any } = {}
local told: { string } = {}
local posted: { () -> () } = {}
local typing, online = false, false

function dialogs.tell(what: string)
	table.insert(told, what .. " ")
end

-- The case's dialogs, from 1. Its build sets them.
dialogs.all = {} :: { any }

local function resize(width: number, height: number)
	scenes.screen.width, scenes.screen.height = width, height
	Core.scene:resize(width, height)
	Events.fire(EventType.ResizeEvent.new())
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
	typing, online = false, false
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
		if step[3] ~= 0 then
			want = step[3]
		end
		screens.compare(names, Core.scene.root, want, where)
		screens.same(screens.takeDrawn(), step[4], `{where}: drawn`)
		assert.equal(table.concat(told), step[5], `{where}: told`)
		local focus = `{number(Core.scene:getKeyboardFocus())} {number(Core.scene:getScrollFocus())}`
		assert.equal(`{Vars.state:getState().name} {focus}`, step[6], `{where}: the game's state and the focuses`)
	end
end

-- Plays a case of dialogs.json, as its recorder does. build makes the case's dialogs and sets dialogs.all, and ops are its
-- own steps. file: another recorder's, whose cases go through the same steps. Puts back what it set.
function dialogs.play(case: string, build: () -> (), ops: Ops?, file: string?)
	local path = `data/upstream/vectors/{file or "dialogs"}.json`
	files[path] = files[path] or json.decode(fs.readFile(path))
	local vectors = files[path]
	local core = Core :: any
	local bundle, state, net, uiBack = core.bundle, Vars.state, Vars.net, Sounds.uiBack
	local hidden = globals.snapshot()
	local ok, e = pcall(screens.hosted, vectors, function()
		core.bundle = I18NBundle.createEmptyBundle()
		local map = ObjectMap.new()
		for key, text in BUNDLE do
			map:put(key, text)
		end
		core.bundle:setProperties(map)
		function scenes.app.post(_: any, run: () -> ())
			table.insert(posted, run)
		end
		function scenes.pointer.isShowingTextInput(_: any): boolean
			return typing
		end
		Vars.state = GameState.new()
		Vars.net = {
			active = function()
				return online
			end,
		} :: any
		Sounds.uiBack = {
			play = function()
				dialogs.tell("uiBack")
				return -1
			end,
		}
		play(vectors.cases[case], build, ops or {})
	end)
	core.bundle, Vars.state, Vars.net, Sounds.uiBack = bundle, state, net, uiBack
	table.clear(dialogs.all)
	globals.restoreHidden(hidden)
	if not ok then
		error(e, 0)
	end
end

return dialogs
