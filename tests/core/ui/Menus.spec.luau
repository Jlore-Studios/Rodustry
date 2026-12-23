--!strict
-- Rodustry: original file (GPL-3.0).
-- What the game says to the player, against upstream's (uimenus.json, from tools/extract/VectorsUiMenus.java): UI's boxes,
-- toasts and popups, Menus and what its answers send, the trees UiTreeBuilder makes of ninety random sources, and the
-- loading and fade in fragments. The recorder's header says what the steps do.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")
local screens = require("../../screens")
local stages = require("../../stages")
local Align = require("../../../src/core/arc/util/Align")
local Button = require("../../../src/core/arc/scene/ui/Button")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core") :: any
local Element = require("../../../src/core/arc/scene/Element")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local FadeInFragment = require("../../../src/core/ui/fragments/FadeInFragment")
local Fonts = require("../../../src/core/ui/Fonts") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local JavaArray = require("../../../src/core/java/JavaArray")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local LoadingFragment = require("../../../src/core/ui/fragments/LoadingFragment")
local MenuResult = require("../../../src/core/ui/builder/MenuResult")
local Menus = require("../../../src/core/ui/Menus")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Slider = require("../../../src/core/arc/scene/ui/Slider")
local Table = require("../../../src/core/arc/scene/ui/layout/Table")
local TextField = require("../../../src/core/arc/scene/ui/TextField")
local Throwable = require("../../../src/core/java/Throwable")
local Tooltip = require("../../../src/core/arc/scene/ui/Tooltip")
local UI = require("../../../src/core/core/UI")
local UiDslParser = require("../../../src/core/ui/builder/UiDslParser")
local UiTreeBuilder = require("../../../src/core/ui/builder/UiTreeBuilder")
local Vars = require("../../../src/core/Vars") :: any
local WorldLabel = require("../../../src/core/entities/WorldLabel")

type Ops = { [string]: (number) -> () }

local vectors = json.decode(fs.readFile("data/upstream/vectors/uimenus.json"))
local f32, bits = Num.f32, screens.bits

local BUNDLE = {
	key = "bca",
	ok = "ok",
	cancel = "a",
	confirm = "b",
	["error.title"] = "c",
	details = "abc",
	loading = "ab",
	linkopen = "a {0} b",
	clipboardcopy = "c {0}",
	back = "ba",
}

local LONG = "a b c ab abc cab a b c aab bbc cba a c b abc abc cab bca a b c ab abc cab a b c aab bbc cba"

local me = stages.me
local tell, shown = stages.tell, stages.shown

local function failure(class: string, message: string?, cause: any): any
	return Throwable.new("java.lang." .. class, message, cause)
end

local function stage(steps: { any }, build: (any) -> (), act: (number) -> (), ops: Ops?)
	stages.play(vectors, BUNDLE, steps, build, act, ops)
end

-- The menus' listeners, which stay for good.
for id = 0, 1 do
	Menus.registerMenu(function(player, option)
		tell("menu", id, shown(player), option)
	end)
	Menus.registerTextInput(function(player, text)
		tell("text", id, shown(player), text)
	end)
	Menus.registerMenuBuilder(function(player, result)
		tell("builder", id, shown(player), shown(result))
	end)
end

local tests = {}

tests["the boxes, toasts and popups are Java's"] = function()
	local gone = false
	local tipped: any = nil
	local function ok()
		tell("yes")
	end
	local function no()
		tell("no")
	end
	local function text(s: string)
		tell(`[{s}]`)
	end
	local ui: any = nil
	local acts: { () -> () } = {
		function()
			ui:showInfo(LONG)
		end,
		function()
			ui:showInfoOnHidden("abc", ok)
		end,
		function()
			ui:showStartupInfo(LONG)
		end,
		function()
			ui:showErrorMessage(LONG)
		end,
		function()
			ui:showException(failure("IllegalArgumentException", "abc"))
		end,
		function()
			local last = failure("NullPointerException")
			ui:showException("@key", failure("RuntimeException", "a", failure("IllegalStateException", "b", last)))
		end,
		function()
			ui:showException("cab", failure("RuntimeException"))
		end,
		function()
			ui:showText("abc", LONG)
		end,
		function()
			ui:showText("@key", LONG, Align.left)
		end,
		function()
			ui:showInfoText("abc", LONG)
		end,
		function()
			ui:showSmall("abc", "@key")
		end,
		function()
			ui:showConfirm(LONG, ok)
		end,
		function()
			ui:showConfirm("abc", LONG, ok)
		end,
		function()
			ui:showConfirm("abc", "cab", function()
				return gone
			end, ok)
		end,
		function()
			gone = not gone
		end,
		function()
			ui:showCustomConfirm("abc", LONG, "a", "@key", ok, no)
		end,
		function()
			ui:showOkText("abc", LONG, ok)
		end,
		function()
			ui:showInfoFade("abc")
		end,
		function()
			ui:showInfoFade("@key", 2)
		end,
		function()
			ui:showInfoToast("abc", 2)
		end,
		function()
			ui:showInfoPopup("abc", "a", 2, Align.topLeft, 1, 2, 3, 4)
		end,
		function()
			ui:showInfoPopup("@key", "a", 1, Align.bottomRight, 5, 6, 7, 8)
		end,
		function()
			ui:showInfoPopup("cab", nil, 1, Align.center, 0, 10, 0, 0)
		end,
		function()
			ui:showInfoPopup(nil, "a", 1, Align.center, 0, 0, 0, 0)
		end,
		function()
			ui:showInfoPopup("c", "b", 5, Align.left, 0, 0, 0, 0)
		end,
		function()
			ui:announce("abc\n@key")
		end,
		function()
			ui:announce("a", 1)
		end,
		function()
			ui:showTextInput("abc", "cab", "ab", text)
		end,
		function()
			ui:showTextInput("@key", "@key", 3, "", text)
		end,
		function()
			ui:showTextInput("abc", "a", 4, "12", true, text)
		end,
		function()
			ui:showTextInput("abc", "a", 5, "a", false, text, no)
		end,
		function()
			ui:showTextInput("abc", "a", 5, "", false, true, text, no)
		end,
		function()
			ui:addDescTooltip(tipped, nil)
		end,
		function()
			ui:addDescTooltip(tipped, "@key")
		end,
		function()
			for _, t in tipped:getListeners() do
				if Obj.instanceOf(t, Tooltip) then
					t:setContainerPosition(tipped, 3, 4)
					local at = t:getContainer()
					tell(bits(at.x), bits(at.y), bits(at.originX), bits(at.originY), t.allowMobile)
				end
			end
		end,
	}
	stage(vectors.cases.boxes, function(root)
		tipped = root:add("abc"):get()
	end, function(n)
		ui = Vars.ui
		local act = acts[n + 1]
		if act == nil then
			Events.fire(EventType.ResetEvent.new())
		else
			act()
		end
	end)
end

tests["the server's menus show and answer as Java's do"] = function()
	local options =
		{ { "a", "b" }, {}, JavaArray.of("Object", { "c", nil, "@key" } :: { any }, 3), { "abc" } } :: { any }
	local M = Menus
	local a = string.byte("a")
	local acts: { any } = {
		table.pack(M.menu, 0, "abc", LONG, options),
		table.pack(M.menu, 1, nil, nil, nil),
		table.pack(M.menu, 7, "@key", "a", options),
		table.pack(M.followUpMenu, 1, "abc", "cab", options),
		table.pack(M.followUpMenu, 1, "c", nil, { { "a", "b", "c" } }),
		table.pack(M.followUpMenu, -1, nil, "a", nil),
		table.pack(M.hideFollowUpMenu, 1),
		table.pack(M.hideFollowUpMenu, 5),
		table.pack(M.textInput, 1, "abc", "a", 5, "ab", false),
		table.pack(M.textInput, 0, nil, nil, 9, nil, true, true),
		table.pack(M.textInput, 9, "abc", "a", 5, "ab", false),
		table.pack(M.announce, "abc"),
		table.pack(M.announce, nil),
		table.pack(M.infoMessage, "abc"),
		table.pack(M.infoMessage, nil),
		table.pack(M.infoPopup, "abc", "id", 1, Align.top, 1, 2, 3, 4),
		table.pack(M.infoPopup, nil, "id", 1, Align.top, 1, 2, 3, 4),
		table.pack(M.infoPopup, "ab", 1, Align.left, 1, 2, 3, 4),
		table.pack(M.infoPopupReliable, "abc", "id", 1, Align.top, 1, 2, 3, 4),
		table.pack(M.infoPopupReliable, "ab", 1, Align.left, 1, 2, 3, 4),
		table.pack(M.infoToast, "abc", 1),
		table.pack(M.infoToast, nil, 1),
		table.pack(M.warningToast, a, "abc"),
		table.pack(M.warningToast, a + 0x10000, "abc"),
		table.pack(M.warningToast, 0x4e00, "abc"),
		table.pack(M.warningToast, a, nil),
		table.pack(M.openURI, "a.b"),
		table.pack(M.openURI, nil),
		table.pack(M.copyToClipboard, "abc"),
		table.pack(M.copyToClipboard, nil),
		table.pack(M.setHudText, "abc"),
		table.pack(M.setHudText, nil),
		table.pack(M.setHudTextReliable, "cab"),
		table.pack(M.hideHudText),
		table.pack(M.label, "abc", 5, 1, 2, 3, 9),
		table.pack(M.label, "abc", 6, 1, 2, 3),
		table.pack(M.label, "abc", 1, 2, 3),
		table.pack(M.labelReliable, "abc", 5, 1, 2, 3, 9),
		table.pack(M.labelReliable, "abc", 6, 1, 2, 3),
		table.pack(M.labelReliable, nil, 1, 2, 3),
		table.pack(M.menuChoose, nil, 0, 1),
		table.pack(M.textInputResult, nil, 0, "a"),
		table.pack(M.menuBuilderChoose, nil, 0, MenuResult.new("a")),
		table.pack(M.menuBuilderChoose, me, 1, MenuResult.new("a")),
		table.pack(M.menuBuilderChoose, me, 8, MenuResult.new(nil)),
		table.pack(M.menuChoose, me, -1, 2),
		table.pack(M.removeWorldLabel, 3),
	}
	stage(vectors.cases.menus, function() end, function(n)
		local call: any = acts[n + 1]
		call[1](table.unpack(call, 2, call.n))
	end)
end

-- The recorder's SOURCES and PARTS.
local SOURCES = {
	'defaults { color: red pad: 2 } label: "abc" { id: a pad: 4 } row button: "ok" { clicked: done size: 100 } field: "ab" { id: f enter: typed } row check: "c" { id: k checked: true }',
	'table { id: part background: button label: "a" } button: "b" { clicked: other }',
	'pane { id: part label: "a" row label: "b" } image: net-cat { id: i } imageButton { icon: net-cat clicked: icon }',
}
local PARTS = {
	'label: "new" { id: n } button: "cc" { clicked: inner id: b style: togglet }',
	"image: net-dog slider { id: s min: 1 max: 5 step: 1 defaultValue: 3 }",
}

tests["the server's screens are built, changed and answered as Java's are"] = function()
	stage(vectors.cases.builders, function() end, function(n)
		local kind, i = n // 10, n % 10
		local source, part = SOURCES[i + 1], PARTS[i + 1]
		if kind == 0 then
			Menus.menuBuilder(0, { 1, 2 }, "abc", true, true, true, UiDslParser.parse(source))
		elseif kind == 1 then
			Menus.menuBuilder(1, { 0, 7 }, nil, false, true, false, UiDslParser.parse(source))
		elseif kind == 2 then
			Menus.menuBuilder(1, { 0, 8 }, "@key", false, false, true, UiDslParser.parse(source))
		elseif kind <= 5 then
			local id, name = if kind == 5 then 9 else 1, if kind == 4 then "i" else "part"
			Menus.menuBuilderUpdate(id, name, UiDslParser.parse(part))
		elseif kind == 6 then
			Menus.hideMenuBuilder(i)
		else
			local name = if i == 0 then "net-cat" else "net-dog"
			stages.absent[name] = nil
			Events.fire(EventType.TextureStreamEvent.new(name))
		end
	end)
end

tests["random sources make Java's trees"] = function()
	for number, case in vectors.trees do
		local source, listens, steps = table.unpack(case, 1, 3)
		local built: any = nil
		local ok, e = pcall(stage, steps, function(root)
			root:row()
			local at = Table.new()
			root:add(at):grow()
			local node = UiDslParser.parse(source)
			built = if listens
				then UiTreeBuilder.build(at, node, function(result)
					tell(shown(result))
				end)
				else UiTreeBuilder.build(at, node)
		end, function()
			local at: { [any]: number } = {}
			for i = 0, screens.count() - 1 do
				at[screens.element(i)] = i
			end
			for _, entry in built.idElements do
				tell(entry.key, if entry.value == nil then "none" else at[entry.value] or -1)
			end
			for _, entry in built.images do
				tell(entry.key, entry.value.size, at[entry.value:first()] or -1)
			end
		end, {
			press = function(n)
				stages.press(nil, n)
			end,
			enter = function()
				for i = 0, screens.count() - 1 do
					local field = screens.element(i)
					if Obj.instanceOf(field, TextField) and field:getListeners().size > 1 then
						Core.scene:setKeyboardFocus(field)
						local fine, got = pcall(Core.scene.keyDown, Core.scene, KeyCode.enter)
						tell(if fine then got else "no listener")
						return
					end
				end
			end,
			slide = function(n)
				for i = 0, screens.count() - 1 do
					local slider = screens.element(i)
					if Obj.instanceOf(slider, Slider) then
						slider:setValue(n)
					end
				end
				Core.scene:act(f32(0.1))
			end,
		})
		if not ok then
			error(`source {number}: {e}\n{source}`, 0)
		end
	end
end

tests["the loading screen is Java's"] = function()
	local progress = 0.25
	local load: any = LoadingFragment.new()
	local acts: { () -> () } = {
		function()
			load:show()
		end,
		function()
			load:show("abc")
		end,
		function()
			load:setProgress(function()
				return progress
			end)
		end,
		function()
			load:setProgress(f32(0.555))
		end,
		function()
			load:setProgress(f32(0.999))
		end,
		function()
			load:showProgressBar()
		end,
		function()
			load:snapProgress()
		end,
		function()
			load:setButton(function()
				tell("cancelled")
			end)
		end,
		function()
			load:setText("cab")
		end,
		function()
			load:setText("@key", Color.scarlet)
		end,
		function()
			load:hide()
		end,
		function()
			load:toFront()
		end,
		function()
			progress = 0.75
		end,
		function()
			Core.scene:add(Element.new())
		end,
	}
	stage(vectors.cases.loading, function()
		load:build(Core.scene.root)
	end, function(n)
		acts[n + 1]()
		tell(load:shown(), load:showingProgress(), Core.scene:getKeyboardFocus() ~= nil)
	end, {
		press = function()
			for i = 0, screens.count() - 1 do
				if Obj.instanceOf(screens.element(i), Button) then
					screens.element(i):fireClick()
				end
			end
		end,
	})
end

tests["the labels in the world are Java's"] = function()
	local MAX = 3.4028234663852886e38
	local LABELS: { { any } } = {
		{ "abc", -1, 0.05, 1.5, 2, 3 },
		{ "a", 5, 0.05, 3, -4, 0 },
		{ "b", 5, 0.1, 7, 8, 255 },
		{ "c", 6, MAX, 0, 1, 132 },
		{ "ab", 6, 0.05, 0, 1, 127 },
		{ nil, 5, 1, 0, 0, 0 } :: { any },
		{ nil, 6, 1, 0, 0, 0 } :: { any },
		{ "cab", -1, -1, 0, 1, 300 },
		{ "", 0, 0, 0, 1, 8 },
		{},
		{},
		{ "bc", 5, MAX, 7, 8, 16 },
	}
	stage(vectors.cases.labels, function()
		local loadFonts = Fonts.loadFonts
		Fonts.loadFonts = function() end
		Vars.ui = UI.new()
		Vars.netClient = {
			addRemovedEntity = function(_: any, id: number)
				tell("removed", id)
			end,
		}
		Fonts.loadFonts = loadFonts
		Groups.clear()
	end, function(n)
		if n == 9 then
			Groups.all:update()
		elseif n == 10 then
			Events.fire(EventType.ResetEvent.new())
		else
			local text, id, duration, x, y, flags = table.unpack(LABELS[n + 1], 1, 6)
			Vars.ui:showLabel(text, id, f32(duration), x, y, flags)
		end
		for _, w in Groups.all do
			if Obj.instanceOf(w, WorldLabel) then
				tell("[", w.id, bits(w.x), bits(w.y), w.text, w.flags, bits(w.duration), bits(w.fontSize), bits(w.z))
				tell(w:isAdded(), w.expired ~= nil, "]")
			end
		end
	end)
	Groups.clear()
end

tests["the black that a game fades in from is Java's"] = function()
	stage(vectors.cases.fadeIn, function()
		FadeInFragment.new():build(Core.scene.root)
	end, function(n)
		for _ = 1, n do
			Core.scene:act(f32(0.1))
		end
	end)
end

return keep({ Vars, Core }, tests)
