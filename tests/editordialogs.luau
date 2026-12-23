--!strict
-- Rodustry: original file (GPL-3.0).
-- For the editor's dialogs' specs: plays the cases of tools/extract/VectorsEditorDialogs.java, on tests/screens.luau.
local assert = require("./assert")
local entities = require("./entities")
local scenes = require("./scenes")
local screens = require("./screens")
local Button = require("../src/core/arc/scene/ui/Button")
local Core = require("../src/core/arc/Core")
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local Fonts = require("../src/core/ui/Fonts")
local GameState = require("../src/core/core/GameState")
local Icon = require("../src/core/gen/Icon")
local KeyCode = require("../src/core/arc/input/KeyCode")
local Obj = require("../src/core/java/Obj")
local TextButton = require("../src/core/arc/scene/ui/TextButton")
local TextField = require("../src/core/arc/scene/ui/TextField")
local Vars = require("../src/core/Vars")

local dialogs = {} :: any

-- What the current case told, a string at a time.
local told: { string } = {}

function dialogs.tell(...: any)
	for i = 1, select("#", ...) do
		table.insert(told, `{(select(i, ...))} `)
	end
end

-- The nth element of a class in the scene, from 0.
function dialogs.nth(class: any, n: number): any
	local found: { any } = {}
	Core.scene.root:forEach(function(e)
		if Obj.instanceOf(e, class) then
			table.insert(found, e)
		end
	end)
	return found[n + 1]
end

-- The interface, which gives an icon, and says what else it's asked for and does it at once.
local UI = {}
UI.__index = UI
function UI.getIcon(_self: any, name: string): any
	return (Icon :: any).icons:get(name) or (Core.atlas :: any):getDrawable("error")
end

function UI.loadAnd(_self: any, call: () -> ())
	dialogs.tell("loading")
	call()
end

-- Runs as the recorder's cases do, then puts back what that set. texts: the bundle's, none if none are given.
function dialogs.hosted(vectors: any, run: () -> (), texts: { [string]: string }?)
	local vars = Vars :: any
	entities.content()
	local before = {}
	for _, name in { "state", "ui", "maps", "editor", "world", "logic" } do
		before[name] = vars[name]
	end
	local remove
	local ok, e = pcall(screens.hosted, vectors, function()
		for _, font in { (Fonts :: any).def, (Fonts :: any).outline } do
			local data = font:getData()
			for ch = 33, 126 do
				if string.find("abcxMFE", string.char(ch), 1, true) == nil then
					data:setGlyph(ch, data:getGlyph(string.byte(if ch % 2 == 0 then "b" else "a")))
				end
			end
		end
		vars.state = GameState.new()
		vars.ui = setmetatable({}, UI)
		remove = Events.collect(run)
	end, texts or {})
	if remove ~= nil then
		remove()
	end
	for _, name in { "state", "ui", "maps", "editor", "world", "logic" } do
		vars[name] = before[name]
	end
	if not ok then
		error(e, 0)
	end
end

-- Plays a case. typed: its texts. ops: the steps of its own.
function dialogs.play(case: any, typed: { string }, build: () -> (), ops: { [string]: (number) -> () })
	assert.truthy(case)
	local all: { [string]: (number) -> () } = table.clone(ops)
	all.press = function(v)
		dialogs.nth(Button, v):fireClick()
	end
	all.type = function(v)
		local field = dialogs.nth(TextField, v // 100)
		field:setProgrammaticChangeEvents(true)
		field:setText(typed[v % 100 + 1])
		dialogs.tell(field:isValid())
	end
	all.size = function(v)
		scenes.screen.width = v
		Core.scene:resize(v, 600)
		Events.fire(EventType.ResizeEvent.new())
	end
	all.text = function(v)
		dialogs.nth(TextButton, v):fireClick()
	end
	all.back = function()
		dialogs.tell(Core.scene:keyDown(KeyCode.back))
		Core.scene:keyUp(KeyCode.back)
	end
	screens.play(case, build, all, told, true)
end

return dialogs
