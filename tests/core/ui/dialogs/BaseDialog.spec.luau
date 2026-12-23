--!strict
-- Rodustry: original file (GPL-3.0).
-- BaseDialog against upstream's: the "base" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local BaseDialog = require("../../../../src/core/ui/dialogs/BaseDialog")
local Color = require("../../../../src/core/arc/graphics/Color")
local Styles = require("../../../../src/core/ui/Styles")
local Table = require("../../../../src/core/arc/scene/ui/layout/Table")

return {
	["it pauses the game, hears resizes and closes as Java's does"] = function()
		dialogs.play("base", function()
			local first = BaseDialog.new("abc")
			first.shouldPause = true
			first.cont:add("cab")
			first:addCloseButton()
			first:onResize(function()
				dialogs.tell("resized")
			end)

			local second = BaseDialog.new("@back", Styles.fullDialog)
			local inner = Table.new()
			for _ = 1, 10 do
				inner:add("a b c"):pad(30):row()
			end
			second.cont:pane(inner):growX()
			second:addCloseButton(130)
			second.buttons:button("abc", function()
				dialogs.tell("abc")
			end)
			second:onResize(function()
				dialogs.tell("again")
			end)

			local third = BaseDialog.new("ccc")
			third:addCloseListener()
			dialogs.all = { first, second, third }
		end, {
			overlay = function()
				dialogs.all[2]:makeButtonOverlay()
			end,
			red = function(v)
				dialogs.all[v + 1]:setTitleColor(Color.scarlet)
			end,
		})
	end,
}
