--!strict
-- Rodustry: original file (GPL-3.0).
-- FullTextDialog against upstream's: the "text" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local FullTextDialog = require("../../../../src/core/ui/dialogs/FullTextDialog")

return {
	["it shows a text, and then another"] = function()
		local texts = { "abc", "a b c abc cab bca a b c abc cab bca a b c abc cab bca abc cab", "@back" }
		dialogs.play("text", function()
			dialogs.all = { FullTextDialog.new() }
		end, {
			text = function(v)
				dialogs.all[1]:showText(texts[v + 1], texts[(v + 1) % 3 + 1])
			end,
		})
	end,
}
