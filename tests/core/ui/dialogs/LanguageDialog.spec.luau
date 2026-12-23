--!strict
-- Rodustry: original file (GPL-3.0).
-- LanguageDialog against upstream's: the "language" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local Core = require("../../../../src/core/arc/Core")
local LanguageDialog = require("../../../../src/core/ui/dialogs/LanguageDialog")
local Locale = require("../../../../src/core/java/Locale")
local Vars = require("../../../../src/core/Vars")

return {
	["it finds the player's language, and changes it"] = function()
		local locales = {
			Locale.ENGLISH,
			Locale.new("pt", "PT"),
			Locale.new("pt"),
			Locale.new("en", "GB"),
			Locale.new("zh", "CN"),
			Locale.new("in", "ID"),
		}
		dialogs.play("language", function()
			Core.settings:defaults({ "locale", "default" })
			Vars.locales = {
				Locale.new("in", "ID"),
				Locale.new("pt", "BR"),
				Locale.new("pt", "PT"),
				Locale.new("en"),
				Locale.new("xx"),
				Locale.new("router"),
			}
			dialogs.all = { LanguageDialog.new() }
		end, {
			default = function(v)
				Locale.setDefault(locales[v + 1])
			end,
			forget = function()
				Core.settings:remove("locale")
			end,
			locale = function()
				dialogs.tell(`{dialogs.all[1]:getLocale():toString()} {Vars.player.locale}`)
			end,
		})
	end,
}
