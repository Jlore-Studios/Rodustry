--!strict
-- Rodustry: original file (GPL-3.0).
-- AboutDialog against upstream's: the "about" case of tools/extract/VectorsArcDialogs.java.
local dialogs = require("../../../dialogs")
local AboutDialog = require("../../../../src/core/ui/dialogs/AboutDialog")
local Core = require("../../../../src/core/arc/Core")
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local Fi = require("../../../../src/core/arc/files/Fi")
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local MockFiles = require("../../../../src/core/arc/mock/MockFiles")
local TextButton = require("../../../../src/core/arc/scene/ui/TextButton")
local Vars = require("../../../../src/core/Vars")

return {
	["the links open, and the credits name who contributed"] = function()
		local people = { "abc\ncab cab cab cab cab cab\n\nbca\naa\n\n", "", "a\nb\nc\ncc" }
		local read = 1
		dialogs.play("about", function()
			local files: any = MockFiles.new()
			function files.get(_: any, name: string, kind: any): any
				local file: any = Fi.new(name, kind)
				function file.readString(_: any, charset: string): string
					dialogs.tell(`{name} {kind.name} {charset}`)
					return people[read]
				end
				return file
			end
			local core = Core :: any
			core.files = files
			Events.run(EventType.Trigger.openWiki, function()
				dialogs.tell("wiki")
			end)
			dialogs.all = { AboutDialog.new() }
		end, {
			people = function(v)
				read = v + 1
			end,
			ios = function(v)
				Vars.ios = v > 0
			end,
			steam = function(v)
				Vars.steam = v > 0
			end,
			done = function() end,
			button = function(v)
				dialogs.nth(TextButton, v):fireClick()
			end,
			credits = function()
				dialogs.all[1]:showCredits()
			end,
			link = function(v)
				dialogs.nth(ImageButton, v):fireClick()
			end,
		})
	end,
}
