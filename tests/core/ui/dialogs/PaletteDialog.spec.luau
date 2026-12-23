--!strict
-- Rodustry: original file (GPL-3.0).
-- PaletteDialog against upstream's: the "palette" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local PaletteDialog = require("../../../../src/core/ui/dialogs/PaletteDialog")

return {
	["it gives the color of the button that's clicked"] = function()
		dialogs.play("palette", function()
			dialogs.all = { PaletteDialog.new() }
		end, {
			pick = function()
				dialogs.all[1]:showCons(function(to: any)
					dialogs.tell(to:toString())
				end)
			end,
		})
	end,
}
