--!strict
-- Rodustry: original file (GPL-3.0).
-- IconSelectDialog against upstream's: the "icons" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local ContentType = require("../../../../src/core/ctype/ContentType")
local IconSelectDialog = require("../../../../src/core/ui/dialogs/IconSelectDialog")
local Vars = require("../../../../src/core/Vars")

return {
	["it gives the icon that's clicked, and leaves out what is hidden or locked"] = function()
		dialogs.play("icons", function()
			local none = ContentType.error
			Vars.defaultContentIcons = { ContentType.liquid, ContentType.status, none, none, none }
			dialogs.all = { IconSelectDialog.new(), IconSelectDialog.new(false) }
		end, {
			pick = function(v)
				dialogs.all[v + 1]:showIntc(function(i: number)
					dialogs.tell(tostring(i))
				end)
			end,
		})
	end,
}
