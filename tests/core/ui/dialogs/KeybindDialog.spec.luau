--!strict
-- Rodustry: original file (GPL-3.0).
-- KeybindDialog against upstream's: the "keys" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local Binding = require("../../../../src/core/input/Binding")
local Core = require("../../../../src/core/arc/Core")
local KeyBind = require("../../../../src/core/arc/input/KeyBind")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local KeybindDialog = require("../../../../src/core/ui/dialogs/KeybindDialog")
local TextButton = require("../../../../src/core/arc/scene/ui/TextButton")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

return {
	["it shows the keys, and sets them by the keyboard, the mouse and the wheel"] = function()
		local all = KeyBind.all:copy()
		local values = {}
		for i, bind in all do
			values[i] = bind.value
		end
		local texts = { "", "M", "ab b", "xx", "c", "." }
		local ok, e = pcall(dialogs.play, "keys", function()
			KeyBind.all:clear()
			for _, name in { "moveX", "boost", "rotate", "menu", "chat", "select" } do
				KeyBind.all:add((Binding :: any)[name])
			end
			KeyBind.resetAll()
			dialogs.all = { KeybindDialog.new() }
		end, {
			type = function(v)
				dialogs.type(0, texts[v + 1])
			end,
			button = function(v)
				dialogs.nth(TextButton, v):fireClick()
			end,
			touch = function(v)
				dialogs.tell(tostring(Core.scene:touchDown(v, 300, 0, KeyCode.mouseMiddle)))
				dialogs.tell(tostring(Core.scene:touchUp(v, 300, 0, KeyCode.mouseMiddle)))
			end,
			press = function(v)
				local button = dialogs.nth(TextButton, v)
				local at = Core.scene:stageToScreenCoordinates(
					button:localToStageCoordinates(Vec2.new(button:getWidth() / 2, button:getHeight() / 2))
				)
				local x, y = math.floor(at.x), math.floor(at.y)
				dialogs.tell(tostring(Core.scene:touchDown(x, y, 0, KeyCode.mouseLeft)))
				dialogs.tell(tostring(Core.scene:touchUp(x, y, 0, KeyCode.mouseLeft)))
			end,
			scroll = function(v)
				dialogs.tell(tostring(Core.scene:scrolled(0, v)))
			end,
		})
		KeyBind.all:clear()
		for i, bind in all do
			KeyBind.all:add(bind)
			bind.value = values[i]
		end
		if not ok then
			error(e, 0)
		end
	end,
}
