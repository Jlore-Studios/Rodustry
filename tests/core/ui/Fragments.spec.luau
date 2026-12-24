--!strict
-- Rodustry: original file (GPL-3.0).
-- The chat, console, player list, performance and main menu fragments, FileChooser, UiHotReload and what UI does each
-- frame, against upstream's (uifragments.json, from tools/extract/VectorsUiFragments.java, whose header says what the steps
-- do).
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local assert = require("../../assert")
local keep = require("../../keep")
local scenes = require("../../scenes")
local screens = require("../../screens")
local stages = require("../../stages")
local ChatFragment = require("../../../src/core/ui/fragments/ChatFragment")
local Color = require("../../../src/core/arc/graphics/Color")
local Colors = require("../../../src/core/arc/graphics/Colors")
local ConsoleFragment = require("../../../src/core/ui/fragments/ConsoleFragment")
local Core = require("../../../src/core/arc/Core") :: any
local Dialog = require("../../../src/core/arc/scene/ui/Dialog")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw") :: any
local DrawList = require("../../../src/view/DrawList") :: any
local Element = require("../../../src/core/arc/scene/Element")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local Fi = require("../../../src/core/arc/files/Fi")
local FileChooser = require("../../../src/core/ui/FileChooser")
local FileChooserDialog = require("../../../src/core/ui/dialogs/FileChooserDialog")
local Groups = require("../../../src/core/gen/Groups") :: any
local Icon = require("../../../src/core/gen/Icon") :: any
local InputEvent = require("../../../src/core/arc/scene/event/InputEvent")
local JavaString = require("../../../src/core/java/JavaString")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local KeyboardDevice = require("../../../src/core/arc/input/KeyboardDevice")
local Label = require("../../../src/core/arc/scene/ui/Label")
local LoadingFragment = require("../../../src/core/ui/fragments/LoadingFragment")
local MenuFragment = require("../../../src/core/ui/fragments/MenuFragment")
local MenuRenderer = require("../../../src/core/graphics/MenuRenderer") :: any
local Menus = require("../../../src/core/ui/Menus")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local PerfCounter = require("../../../src/core/core/PerfCounter") :: any
local PerformanceFragment = require("../../../src/core/ui/fragments/PerformanceFragment")
local PlayerListFragment = require("../../../src/core/ui/fragments/PlayerListFragment")
local Settings = require("../../../src/core/arc/Settings")
local Team = require("../../../src/core/game/Team")
local TextField = require("../../../src/core/arc/scene/ui/TextField")
local Throwable = require("../../../src/core/java/Throwable")
local Tiles = require("../../../src/core/world/Tiles")
local Time = require("../../../src/core/arc/util/Time")
local Timer = require("../../../src/core/arc/util/Timer")
local UI = require("../../../src/core/core/UI")
local UiHotReload = require("../../../src/core/ui/builder/UiHotReload")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Vars = require("../../../src/core/Vars") :: any
local Version = require("../../../src/core/core/Version") :: any

type Ops = stages.Ops

local vectors = json.decode(fs.readFile("data/upstream/vectors/uifragments.json"))
local f32 = Num.f32
local tell = stages.tell

local BUNDLE = {
	key = "bca",
	open = "ab",
	save = "ba",
	ok = "ok",
	cancel = "a",
	confirm = "b",
	["error.title"] = "c",
	details = "abc",
	players = "a {0}",
	["players.single"] = "b {0}",
	["players.search"] = "c",
	["players.notfound"] = "ab a",
	viewplayer = "a {0}",
	confirmban = "a {0} b",
	confirmkick = "b {0} a",
	confirmadmin = "c {0}",
	confirmunadmin = "cc {0}",
	["votekick.reason"] = "ac",
	["votekick.reason.message"] = "ab {0}",
	["player.team"] = "ca",
	back = "bac",
}

local TEXTS = {
	"abc",
	"",
	"  a b ",
	"/t ab",
	"/t",
	"5,6 bac",
	"12, 3 a b",
	"99,1 c",
	"4,x a",
	"clear",
	"a[red]b",
	"/a",
	"3,4",
	"   ",
	"a:ok:b",
	":a:",
	"-1,2 b",
	"é5,6 c",
	"5 ,6 b",
	"1,2,3 a",
}

-- Whether the hud, the minimap, the console, the chat and the map editor say they're shown, and what the mods say.
local flags: { [number]: boolean } = {}
local HUD, MINIMAP, CONSOLE, CHAT, EDITOR, ERRORS, UPDATE = 0, 1, 2, 3, 4, 5, 6
local SETTINGS = { "console", "showperformance", "macnotch" }

local chosen: any = nil
local insets = { 0, 0, 0, 0 }

-- A float's text in Java, for one that has a whole number's value.
local function float(x: number): string
	return string.format("%.1f", x)
end

local function elements(kind: any, within: any): { any }
	local found = {}
	for i = 0, screens.count() - 1 do
		local e = screens.element(i)
		if Obj.instanceOf(e, kind) and (within == nil or e:isDescendantOf(within)) then
			table.insert(found, e)
		end
	end
	return found
end

local function field(): any
	return elements(TextField, nil)[1]
end

local function pressed(key: any, amount: number)
	local keyboard = Core.input.keyboard
	if key ~= nil then
		keyboard:keyDown(key)
	else
		keyboard:scrolled(0, amount)
	end
	Core.scene:act(f32(0.1))
	if key ~= nil then
		keyboard:keyUp(key)
	end
	keyboard:postUpdate()
end

local function shows(flag: number, more: { [string]: any }?): any
	local fragment: { [string]: any } = more or {}
	function fragment.shown(_: any): boolean
		return flags[flag] == true
	end
	return fragment
end

-- Plays a case with stand-ins for the fragments it isn't about, as the recorder's scene() does.
local function scene(case: string, build: (any) -> (), act: (number) -> (), more: Ops?)
	local ops: Ops = {
		press = function(n)
			pressed(KeyCode.all[n + 1], 0)
		end,
		scroll = function(n)
			pressed(nil, n)
		end,
		time = function(n)
			for _ = 1, n do
				Time.update()
			end
		end,
		later = function()
			Timer.instance():update(Time.nanos() // Time.nanosPerMilli + 100000, 100000)
		end,
		write = function(n)
			field():setText(TEXTS[n + 1])
			field():setCursorPosition(JavaString.length(TEXTS[n + 1]))
		end,
		cursor = function()
			tell(field():getCursorPosition())
		end,
		any = function(n)
			field():setOnlyFontChars(n == 0)
		end,
		nth = function(n)
			stages.press(nil, n)
		end,
		mouse = function(n)
			scenes.pointer.x, scenes.pointer.y = n // 1000, n % 1000
		end,
		on = function(n)
			flags[n] = not flags[n]
		end,
		setting = function(n)
			Core.settings:put(SETTINGS[n + 1], not Core.settings:getBool(SETTINGS[n + 1]))
		end,
		wait = function(n)
			Time.setMillis(Time.millis() + n)
		end,
	}
	for name, op in more or {} :: Ops do
		ops[name] = op
	end
	local steps = vectors.cases[case]
	stages.play(vectors, BUNDLE, steps, function(root)
		flags = { [HUD] = true }
		insets = { 0, 0, 0, 0 }
		Time.clear()
		-- What isn't a time starts it from 0.
		local delta = Time.delta
		Time.delta = math.huge
		Time.update()
		Time.delta = delta
		for _ = 1, 20 do
			Time.update()
		end
		scenes.pointer.x, scenes.pointer.y = 0, 0
		scenes.pointer.keyboard = KeyboardDevice.new()
		scenes.pointer.mouseReturn = Vec2.new()
		function scenes.pointer.getTextInput(_: any, i: any)
			tell("getTextInput", i.title, i.message, i.text, i.numeric, i.maxLength, i.allowEmpty, i.multiline)
			i.accepted("ab c")
			i.canceled()
		end
		function scenes.pointer.setOnscreenKeyboardVisible(_: any, visible: boolean)
			tell("keyboard", visible)
		end
		function scenes.screen.getSafeInsets(_: any): { number }
			return insets
		end
		local settings = Settings.new()
		settings:put("chatopacity", 60)
		Core.settings = settings
		Vars.world = { tiles = Tiles.new(20, 10) }
		Vars.mods = {
			getScripts = function()
				return {
					runConsole = function(_: any, text: string): string
						tell("run", text)
						if text == "bad" then
							error("IllegalStateException: c", 0)
						end
						return "[a] b"
					end,
				}
			end,
			hasContentErrors = function(): boolean
				return flags[ERRORS] == true
			end,
		}
		Vars.platform = {
			openWorkshop = function()
				tell("openWorkshop")
			end,
			shareFile = function(_: any, file: any)
				tell("shareFile", file:name())
			end,
			showFileChooser = function(_: any, p: any)
				tell("showFileChooser", p.openField, p.allowMultiple, p.titleField, p.fileName)
				tell(table.concat(p.extensionsField, "|"), p.handler ~= nil, p.multipleHandler ~= nil)
				chosen = p
			end,
		}
		local ui = Vars.ui
		ui.hudfrag = shows(HUD, { shownField = true })
		ui.minimapfrag = shows(MINIMAP)
		ui.consolefrag = shows(CONSOLE, {
			toggleMobile = function()
				tell("toggleMobile")
			end,
		})
		ui.chatfrag = shows(CHAT)
		build(root)
	end, act, ops, {})
end

local tests: { [string]: () -> () } = {}

-- made: what is done with the chat once there is one.
local function chats(case: string, mobile: boolean, made: ((chat: any) -> ())?)
	local chat: any = nil
	local player: any = nil
	local says = {
		"abc",
		"a b c ab abc cab a b c aab bbc cba a c b abc abc cab bca a b c ab abc cab",
		"a[red]b[]c",
		nil :: any,
		"cc",
	}
	local acts: { [number]: () -> () } = {
		[5] = function()
			chat:clearMessages()
		end,
		[6] = function()
			chat:toggle()
		end,
		[7] = function()
			chat:hide()
		end,
		[8] = function()
			player.admin = not player.admin
		end,
		[9] = function()
			tell(chat:shown())
		end,
		[10] = function()
			chat:nextMode()
		end,
		[11] = function()
			Core.scene:setKeyboardFocus(Element.new())
		end,
		[12] = function()
			Core.scene:setKeyboardFocus(TextField.new("a"))
		end,
		[13] = function()
			Core.scene:setKeyboardFocus(nil)
		end,
		[14] = function()
			Core.scene.marginBottom = 7
		end,
		[15] = function()
			Time.delta = 90
		end,
		[16] = function()
			Time.delta = 1.5
		end,
	}
	scene(case, function()
		Vars.mobile = mobile
		player = stages.me
		player.admin = false
		chat = ChatFragment.new()
		Vars.ui.chatfrag = chat
		chat:build(nil)
		if made ~= nil then
			made(chat)
		end
	end, function(n)
		if n < 5 then
			chat:addMessage(says[n + 1])
		else
			acts[n]()
		end
	end)
end

for case, mobile in { chat = false, ["chat mobile"] = true } do
	tests[`the {case} is Java's`] = function()
		chats(case, mobile)
	end
end

-- What the port keeps of a line of the chat from one frame to the next.
tests["the chat draws the same from what it kept as laid out anew, with its font at another scale too"] = function()
	local chat: any = nil
	local seen, letters = 0, 0
	-- The bytes of a record, DrawList's STRIDE.
	local RECORD = 92
	-- All that a frame of it draws, on a list of its own, and as if there had been none.
	local function drawn(anew: boolean): string
		local batch, fadetime = Core.batch, chat.fadetime
		local list = DrawList.new() :: any
		Core.batch = list
		if anew then
			chat.lines = {}
		end
		ChatFragment.draw(chat)
		Draw.flush()
		list:finish()
		Core.batch, chat.fadetime = batch, fadetime
		letters += list.count
		return buffer.readstring(list.data, 0, list.count * RECORD)
	end
	chats("chat", false, function(made: any)
		chat = made
		rawset(chat, "draw", function(self: any)
			-- First its own, which hides or shows its field once it has drawn it.
			ChatFragment.draw(self)
			local data, lines = self.font:getData(), self.lines
			local scaleX, scaleY = data.scaleX, data.scaleY
			local kept = drawn(false)
			assert.truthy(kept == drawn(true), "in the same frame again")
			local before = chat.lines
			data:setScale(scaleX * 2, scaleY * 2)
			local larger = drawn(false)
			assert.truthy(larger == drawn(true), "at another scale")
			data:setScale(scaleX, scaleY)
			chat.lines = before
			assert.truthy(kept == drawn(false), "and back")
			chat.lines = lines
			seen += 1
		end)
	end)
	assert.truthy(seen > 5 and letters > 100, `{seen} frames, {letters} records`)
end

tests["the chat's messages are beside a phone's notch, not under it"] = function()
	local chat: any = nil
	local seen = 0
	-- Where a frame of it puts its boxes and its lines, from the left.
	local function places(): { number }
		local out: { number } = {}
		local batch, fadetime, lines, rect = Core.batch, chat.fadetime, chat.lines, Draw.rect
		Core.batch, chat.lines = DrawList.new(), {}
		Draw.rect = function(_name: string, x: number, _y: number, w: number)
			table.insert(out, x - w / 2)
		end
		local ok, why = pcall(ChatFragment.draw, chat)
		Draw.flush()
		local laid = chat.lines
		Core.batch, chat.fadetime, chat.lines, Draw.rect = batch, fadetime, lines, rect
		assert.truthy(ok, tostring(why))
		for _, line in ipairs(laid) do
			table.insert(out, line.x)
		end
		return out
	end
	chats("chat", false, function(made: any)
		chat = made
		rawset(chat, "draw", function(self: any)
			ChatFragment.draw(self)
			local stage = Core.scene
			local margin = stage.marginLeft
			stage.marginLeft = 0
			local plain = places()
			stage.marginLeft = 47
			local moved = places()
			stage.marginLeft = margin
			-- It was laid out beside the notch as well.
			self:invalidate()
			self:validate()
			assert.equal(#moved, #plain)
			for i, x in plain do
				assert.near(moved[i], x + 47, 1e-3)
				seen += 1
			end
		end)
	end)
	assert.truthy(seen > 20, `{seen} places`)
end

-- A file whose text and time are the case's.
local Source: any = setmetatable({}, Fi :: any)
Source.__index = Source

local function source(name: string, text: string?): any
	local file: any = setmetatable(Fi.new(name) :: any, Source)
	file.text = text
	file.at = 5
	return file
end

function Source.lastModified(self: any): number
	return self.at
end

function Source.readString(self: any): string
	if self.text == nil then
		error(Throwable.new("arc.util.ArcRuntimeException", "abc"))
	end
	return self.text
end

-- Plays the console's case. made: what is to be done with the console first.
local function consoles(case: string, mobile: boolean, made: ((any) -> ())?)
	local frag: any = nil
	local says = {
		"abc",
		"a b c ab abc cab a b c aab bbc cba a c b abc abc cab bca a b c ab abc cab a b c aab bbc cba a c b abc abc",
		"a[red]b",
	}
	local acts: { [number]: () -> () } = {
		[3] = function()
			frag:clearMessages()
		end,
		[4] = function()
			frag:toggle()
		end,
		[5] = function()
			frag:hide()
		end,
		[6] = function()
			frag:close()
		end,
		[7] = function()
			frag:toggleMobile()
		end,
		[8] = function()
			tell(frag:open(), frag:shown())
		end,
		[9] = function()
			Core.scene:setKeyboardFocus(TextField.new("a"))
		end,
		[10] = function()
			Core.scene:setKeyboardFocus(Element.new())
		end,
		[11] = function()
			Core.scene:setKeyboardFocus(nil)
		end,
		[12] = function()
			Core.scene.marginBottom = 7
		end,
		[13] = function()
			Core.scene.root:addChild(Element.new())
		end,
		[14] = function()
			chosen:handleChooseResult({ source("a.js", "good") })
		end,
		[15] = function()
			chosen:handleChooseResult({ source("a.js", "bad") })
		end,
		[16] = function()
			local focus = Core.scene:getKeyboardFocus()
			tell(focus == nil, focus == field())
		end,
	}
	scene(case, function()
		Vars.mobile = mobile
		frag = ConsoleFragment.new()
		Vars.ui.consolefrag = frag
		frag:build(nil)
		if made ~= nil then
			made(frag)
		end
	end, function(n)
		if n < 3 then
			frag:addMessage(says[n + 1])
		else
			acts[n]()
		end
	end)
end

for case, mobile in { console = false, ["console mobile"] = true } do
	tests[`the {case} is Java's`] = function()
		consoles(case, mobile)
	end
end

tests["the console's messages are beside a phone's notch, not under it"] = function()
	local seen = 0
	-- Where a frame of it puts its boxes, from the left, and how wide they are.
	local function places(console: any): { { x: number, width: number } }
		local out = {}
		local batch, rect = Core.batch, Draw.rect
		Core.batch = DrawList.new()
		Draw.rect = function(region: any, x: number, _y: number, w: number)
			-- The rest is its buttons', which the layout puts beside the notch.
			if region == "whiteui" then
				table.insert(out, { x = x - w / 2, width = w })
			end
		end
		local ok, why = pcall(ConsoleFragment.draw, console)
		Draw.flush()
		Core.batch, Draw.rect = batch, rect
		assert.truthy(ok, tostring(why))
		return out
	end
	consoles("console mobile", true, function(console: any)
		rawset(console, "draw", function(self: any)
			ConsoleFragment.draw(self)
			local stage = Core.scene
			local left, right = stage.marginLeft, stage.marginRight
			stage.marginLeft, stage.marginRight = 0, 0
			local plain = places(self)
			stage.marginLeft, stage.marginRight = 47, 31
			local moved = places(self)
			stage.marginLeft, stage.marginRight = left, right
			-- It was laid out beside the notch as well.
			self:invalidate()
			self:validate()
			assert.equal(#moved, #plain)
			for i, one in plain do
				assert.near(moved[i].x, one.x + 47, 1e-3)
				assert.near(moved[i].width, one.width - 78, 1e-3)
				seen += 1
			end
		end)
	end)
	assert.truthy(seen > 5, `{seen} boxes`)
end

local function touch(name: string, kind: any)
	local e = Core.scene:find(name)
	if e ~= nil then
		local event = InputEvent.new()
		event.type = kind
		event.pointer = -1
		e:fire(event)
	end
end

local function showing(name: string): any
	return {
		show = function()
			tell(name)
		end,
	}
end

for case, mobile in { players = false, ["players mobile"] = true } do
	tests[`the {case}' list is Java's`] = function()
		local list: any = nil
		local all: { any } = {}
		local admins: { [string]: string } = {}

		local function player(name: string, team: any, admin: boolean, color: number): any
			local self
			self = {
				id = 70 + #all,
				name = name,
				team = team,
				admin = admin,
				color = Color.new():setInt(color),
				con = {} :: any,
				remove = function()
					Groups.player:remove(self)
				end,
				isLocal = function(): boolean
					return self == Vars.player
				end,
				dead = function(): boolean
					return self.unit == nil
				end,
				icon = function(): any
					return Core.atlas:find(if self.unit == nil then "unit-alpha-ui" else "unit-dagger-ui")
				end,
				coloredName = function(): string
					return `[#{string.upper(self.color:toString())}]{name}`
				end,
				uuid = function(): string
					return "id of " .. name
				end,
				usid = function(): string
					return "us of " .. name
				end,
			} :: any
			table.insert(all, self)
			return self
		end

		local acts: { () -> () } = {
			function()
				list:toggle()
			end,
			function()
				Vars.state.rules.pvp = not Vars.state.rules.pvp
			end,
			function()
				Vars.state.rules.infiniteResources = not Vars.state.rules.infiniteResources
			end,
			function()
				Vars.state.rules.fog = not Vars.state.rules.fog
			end,
			function()
				Vars.state.rules.sector = if Vars.state.rules.sector == nil then {} else nil
			end,
			function()
				all[1].admin = not all[1].admin
			end,
			function()
				for _, p in all do
					Groups.player:add(p)
				end
			end,
			function()
				Groups.player:clear()
			end,
			function()
				Groups.player:add(all[1])
			end,
			function()
				all[5].con = nil
			end,
			function()
				for _, p in all do
					touch(p.name, InputEvent.InputEventType.touchDown)
				end
			end,
			function()
				for _, p in all do
					touch(p.name, InputEvent.InputEventType.enter)
				end
			end,
			function()
				tell(all[2].admin, all[3].admin, all[4].admin, admins["id of ab"] == "us of ab")
			end,
			function()
				Core.scene:setKeyboardFocus(Core.scene:find("search"))
			end,
			function()
				all[4].team = Team.sharded
			end,
		}
		scene(case, function()
			Vars.mobile = mobile
			Groups.player:clear()
			all = {}
			local me = player("a b", Team.sharded, false, 0)
			me.con = nil
			Vars.player = me
			player("ab", Team.crux, true, 0x11223344)
			player("b[red]C", Team.sharded, false, Num.int32(0xff8000ff)).unit = {}
			player("cab", Team.crux, false, 0x000000ff)
			player("abc", Team.sharded, true, -1)
			Vars.netServer = {
				admins = {
					adminPlayer = function(_: any, id: string, usid: string)
						admins[id] = usid
					end,
					unAdminPlayer = function(_: any, id: string)
						admins[id] = nil
					end,
				},
			}
			Vars.control = {
				input = {
					spectate = function(_: any, unit: any)
						tell("spectate", unit == all[3].unit)
					end,
				},
			}
			Vars.ui.bans, Vars.ui.admins = showing("bans"), showing("admins")
			list = PlayerListFragment.new()
			list:build(Core.scene.root)
		end, function(n)
			acts[n + 1]()
		end, {
			-- Keeps the list, and takes away the boxes over it.
			clear = function()
				local children = Core.scene.root:getChildren()
				for _, e in children:copy() do
					if children:indexOf(e) > 1 then
						e:remove()
					end
				end
			end,
		})
		Groups.player:clear()
	end
end

tests["the performance bar is Java's"] = function()
	local had = {}
	for _, counter in PerfCounter.all do
		had[counter] = table.clone(counter)
		-- An earlier spec may have timed something, and a refresh in the middle would show it.
		counter.refreshValue, counter.valueRefreshTime = 0, Time.millis() + 1000000
	end
	scene("performance", function()
		PerformanceFragment.new():build(Core.scene.root)
	end, function(n)
		for _, counter in PerfCounter.all do
			counter.refreshValue = if n == 0 then 0 else f32(f32(counter.ordinal * f32(1.37)) + n)
			counter.valueRefreshTime = Time.millis() + 1000000
		end
	end)
	for counter, fields in had do
		counter.refreshValue, counter.valueRefreshTime = fields.refreshValue, fields.valueRefreshTime
	end
end

-- Without what only the first line of Java's stack traces has in common with the port's.
local function untraced(e: any)
	if Obj.instanceOf(e, Label) then
		local text = Obj.toString(e:getText())
		if string.find(text, "Error reading file!", 1, true) then
			local lines = string.split(text, "\n")
			e:setText(`{lines[1]}\n{lines[2]}`)
		end
	end
	if e.getChildren ~= nil then
		for _, child in e:getChildren():copy() do
			untraced(child)
		end
	end
end

tests["choosing a file and showing a menu's source are Java's"] = function()
	local file = source("a/b.msui", nil)
	local sources = {
		'label: "abc" button: "b" { clicked: ab }',
		'label: "abc"\n  a b\nrow',
		"a",
		"label:\n\n",
		'table {\n label: "b"\n }}\nrow\nrow',
	}
	local function write(f: any)
		tell("write", f:name())
	end
	local function fail()
		error(Throwable.new("java.io.IOException", "abc"))
	end
	local function one(f: any)
		tell("one", f:name())
	end
	local function many(f: { any })
		tell("many", #f)
	end
	local function attempt(run: () -> ())
		local ok, e = pcall(run)
		if not ok then
			tell(`java.lang.{e}`)
		end
	end
	local Params = FileChooser.FileChooserParams
	local acts: { () -> () } = {
		function()
			FileChooser.export("ab", "msav", write)
		end,
		function()
			FileChooser.export("ab.msav", "msav", write)
		end,
		function()
			FileChooser.export("a/b?c", "msav", fail)
		end,
		function()
			FileChooser.open({ "a", "b" }):submit(one)
		end,
		function()
			FileChooser.open({ "a" }):title("abc"):name("d"):submitMulti(many)
		end,
		function()
			FileChooser.save({ "a", "c" }):title("@key"):submit(one)
		end,
		function()
			attempt(function()
				FileChooser.save({ "a" }):submitMulti(many)
			end)
		end,
		function()
			attempt(function()
				FileChooser.open({}):submit(one)
			end)
		end,
		function()
			attempt(function()
				Params.new():submit(one)
			end)
		end,
		function()
			chosen:handleChooseResult({})
		end,
		function()
			chosen:handleChooseResult({ Fi.new("a/one.a") })
		end,
		function()
			chosen:handleChooseResult({ Fi.new("a/one.a"), Fi.new("a/two.a") })
		end,
		function()
			Params.new():handleChooseResult({ Fi.new("a") })
		end,
		function()
			Vars.ios = not Vars.ios
		end,
		function()
			UiHotReload.show()
		end,
		function()
			chosen:handleChooseResult({ file })
			untraced(Core.scene.root)
			for _, e in Core.scene.root:getChildren() do
				if Obj.instanceOf(e, Dialog) then
					e:validate()
				end
			end
		end,
		function()
			file.at += 1
		end,
	}
	scene("files", function()
		Core.files = {
			localString = function(_: any, path: string): any
				return Fi.new(path)
			end,
		}
		Vars.ui.loadfrag = {
			show = function(_: any, text: string)
				tell("loading", text)
			end,
			hide = function()
				tell("hide")
			end,
		}
	end, function(n)
		if n >= 20 then
			file.text = sources[n - 19]
		else
			acts[n + 1]()
		end
	end)

	-- What the game's own chooser is made with, and what it gives back. MapAssetsDialog.spec plays the dialog itself.
	local new = FileChooserDialog.new
	local made: any, opened, got = nil, 0, nil :: any
	FileChooserDialog.new = function(...: any): any
		made = { ... }
		return {
			show = function()
				opened += 1
			end,
		}
	end
	local ok, err = pcall(function()
		for _, opens in { true, false } do
			local params = (if opens then FileChooser.open else FileChooser.save)({ "a", "c" }):title("abc")
			params.handler = function(picked: any)
				got = picked
			end
			FileChooser.showFallbackFileChooser(params)
			assert.equal(made[1], "abc")
			assert.equal(made[2](Fi.new("x.a")), true)
			assert.equal(made[2](Fi.new("x.c")), true)
			assert.equal(made[2](Fi.new("x.d")), false)
			assert.equal(made[3], opens)
			made[4](Fi.new("dir/x.c"))
			assert.equal(got:path(), if opens then "dir/x.c" else "dir/x.a")
		end
	end)
	FileChooserDialog.new = new
	assert.truthy(ok, err)
	assert.equal(opened, 2)
end

tests["what the interface does each frame is Java's"] = function()
	local ui: any = nil
	local function resize(width: number, height: number)
		scenes.screen.width, scenes.screen.height = width, height
		ui:resize(width, height)
	end
	local function nothing() end
	local function apart(register: (any) -> number)
		local first = register(nothing)
		tell(first - register(nothing))
	end
	local acts: { () -> () } = {
		function()
			UI.loadColors()
			for _, name in { "accent", "unlaunched", "highlight", "stat", "negstat" } do
				tell((Colors.get(name) :: any):toString())
			end
			-- They're the game's to set, and a spec after this one would find them.
			Colors.reset()
		end,
		function()
			insets = { 1, 2, 3, 4 }
		end,
		function()
			Core.settings:put("uiEdgePadding", 11)
		end,
		function()
			ui:updateMargins()
		end,
		function()
			resize(500, 700)
		end,
		function()
			resize(900, 450)
		end,
		function()
			ui:update()
		end,
		function()
			Vars.disableUI = not Vars.disableUI
		end,
		function()
			local keyboard = Core.input.keyboard
			keyboard:keyDown(KeyCode.mouseLeft)
			ui:update()
			keyboard:keyUp(KeyCode.mouseLeft)
			keyboard:postUpdate()
		end,
		function()
			Core.scene:setKeyboardFocus(field())
		end,
		function()
			tell(ui:getIcon("play") == Icon.play, ui:getIcon("nope", "add") == Icon.add)
			tell(ui:getIcon("play", "add") == Icon.play)
			tell(ui:getIcon("nope"):getRegion() == Core.atlas:find("error"))
		end,
		function()
			ui:loadAnd("abc", function()
				tell("loaded")
			end)
		end,
		function()
			ui:loadAnd(function()
				tell("loaded")
			end)
		end,
		function()
			apart(Menus.registerMenu)
			apart(Menus.registerTextInput)
			apart(Menus.registerMenuBuilder)
			-- They'd move the ids of the ones that Menus.spec registers.
			for _, list in { Menus.menuListeners, Menus.textInputListeners, Menus.menuBuilderListeners } do
				list:truncate(list.size - 2)
			end
		end,
		function()
			ui.loadfrag:showProgressBar()
		end,
		function()
			ui.loadfrag:setButton(nothing)
		end,
		function()
			ui.loadfrag:show()
		end,
	}
	scene("frames", function(root)
		ui = Vars.ui
		Events.run(EventType.Trigger.uiDrawBegin, function()
			tell("begin")
		end)
		Events.run(EventType.Trigger.uiDrawEnd, function()
			tell("end")
		end)
		Events.on(EventType.ResizeEvent, function()
			tell("resized", float(Core.scene:getWidth()), float(Core.scene:getHeight()))
		end)
		root:field("abc", nothing):size(100, 40)
		ui.loadfrag = LoadingFragment.new()
		ui.loadfrag:build(Core.scene.root)
	end, function(n)
		acts[n + 1]()
		local s = Core.scene
		tell(float(s.marginLeft), float(s.marginRight), float(s.marginTop), float(s.marginBottom))
		tell(s:getKeyboardFocus() ~= nil)
	end)
end

type Kind = { mobile: boolean, ios: boolean, steam: boolean, customs: number }
local menus: { [string]: Kind } = {
	menu = { mobile = false, ios = false, steam = false, customs = 0 },
	["menu steam"] = { mobile = false, ios = false, steam = true, customs = 4 },
	["menu mobile"] = { mobile = true, ios = false, steam = false, customs = 0 },
	["menu ios"] = { mobile = true, ios = true, steam = false, customs = 5 },
}
local DIALOGS = {
	"planet",
	"join",
	"custom",
	"load",
	"schematics",
	"database",
	"about",
	"maps",
	"mods",
	"settings",
	"discord",
}

for case, kind in menus do
	tests[`the main {case} is Java's`] = function()
		local function resize(width: number, height: number)
			scenes.screen.width, scenes.screen.height = width, height
			Core.scene:resize(width, height)
			Events.fire(EventType.ResizeEvent.new())
		end
		local acts: { () -> () } = {
			function()
				Core.scene.marginLeft = 11
			end,
			function()
				Core.scene.marginRight = 12
			end,
			function()
				Core.scene.marginBottom = 13
			end,
			function()
				Core.scene.marginTop = 14
			end,
			function()
				resize(500, 700)
			end,
			function()
				resize(900, 450)
			end,
			function()
				resize(60, 450)
			end,
		}
		local new = MenuRenderer.new
		local version = table.clone(Version)
		Version.build, Version.revision = if kind.steam then 160 else -1, if kind.steam then 8 else 0
		Version.modifier, Version.type = "abc", "official"
		-- It has its own vectors, and makes a world.
		function MenuRenderer.new(): any
			return {
				render = function()
					tell("render")
				end,
			}
		end
		local ok, e = pcall(
			scene,
			case,
			function()
				Vars.mobile, Vars.ios, Vars.steam = kind.mobile, kind.ios, kind.steam
				function scenes.app.exit(_: any)
					tell("exit")
				end
				for _, name in DIALOGS do
					Vars.ui[name] = showing(name)
				end
				Vars.ui.editor = {
					isShown = function(): boolean
						return flags[EDITOR] == true
					end,
				}
				Vars.ui.loadfrag.show = function()
					tell("loading")
				end
				Vars.becontrol = {
					active = function(): boolean
						return kind.steam
					end,
					isUpdateAvailable = function(): boolean
						return flags[UPDATE] == true
					end,
					checkUpdate = function(_: any, done: (boolean) -> ())
						tell("checkUpdate")
						done(flags[UPDATE] == true)
					end,
				}
				local frag: any = MenuFragment.new()
				local MenuButton = MenuFragment.MenuButton
				for i = 0, kind.customs - 1 do
					local function custom()
						tell("custom", i)
					end
					if i % 4 == 0 then
						frag:addButton("a", Icon.cancel, custom)
					elseif i % 4 == 1 then
						frag:addButton("b", custom)
					elseif i % 4 == 2 then
						local sub = MenuButton.new("d", Icon.ok, function()
							tell("sub", i)
						end)
						frag:addButton(MenuButton.new("c", Icon.ok, custom, { sub }))
					else
						frag:addButton(MenuButton.new("ab", Icon.ok, custom, {}))
					end
				end
				frag:build(Core.scene.root)
			end,
			function(n)
				acts[n + 1]()
			end,
			{
				check = function()
					Core.scene:find("becheck"):fireClick()
				end,
				clear = function()
					for _, child in Core.scene.root:getChildren():copy() do
						if Obj.instanceOf(child, Dialog) then
							child:remove()
						end
					end
				end,
			} :: Ops
		)
		MenuRenderer.new = new
		for _, name in { "build", "revision", "modifier", "type" } do
			Version[name] = version[name]
		end
		if not ok then
			error(e, 0)
		end
	end
end

return keep({ Vars, Core }, tests)
