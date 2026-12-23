--!strict
-- Rodustry: original file (GPL-3.0).
-- ColorPicker against upstream's: the "color" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local Color = require("../../../../src/core/arc/graphics/Color")
local ColorPicker = require("../../../../src/core/ui/dialogs/ColorPicker")
local Slider = require("../../../../src/core/arc/scene/ui/Slider")

return {
	["the sliders and the hex set the color that Java's do"] = function()
		local colors =
			{ Color.valueOf("ffa108"), Color.valueOf("2cabfe80"), Color.valueOf("404040"), Color.valueOf("00000000") }
		local texts = { "ff0000", "", "00ff0040", "12345", "zz", "336699ff", "#abcdef", "abcdefff" }
		local function cons(to: any)
			dialogs.tell(to:toString())
		end
		local function slide(n: number): (number) -> ()
			return function(v)
				dialogs.tell(tostring(dialogs.nth(Slider, n):setValue(v)))
			end
		end
		dialogs.play("color", function()
			dialogs.all = { ColorPicker.new() }
		end, {
			pick = function(v)
				dialogs.all[1]:showColor(colors[v + 1], cons)
			end,
			opaque = function(v)
				dialogs.all[1]:showColor(colors[v + 1], false, cons)
			end,
			type = function(v)
				dialogs.type(0, texts[v + 1])
			end,
			hue = slide(0),
			saturation = slide(1),
			value = slide(2),
			alpha = slide(3),
		})
	end,
}
