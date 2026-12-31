--!strict
-- Rodustry: original file (GPL-3.0).
-- The whole client of a place that has a pack of sounds, as tools/sounds writes it: what its screens say of them.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local roblox: any = require("@lune/roblox")
local ScrollPane = require("../../src/core/arc/scene/ui/ScrollPane") :: any
local Vars = require("../../src/core/Vars") :: any

local tests = {
	["the About screen names whose the music and the sounds are, and all of it can be read on a phone"] = clients.playing(
		true,
		function(shown)
			shown.load()
			shown.player.camera.ViewportSize = roblox.Vector2.new(667, 375)
			shown.frame(30)
			local about = Vars.ui.about
			about:show()
			shown.frame(30)
			local label = about.cont:getChildren():first()
			local text = tostring(label:getText())
			for _, part in
				{
					"Copyright (C) Anuke and contributors",
					"Music: 2 tracks of Mindustry's, by Anuke, GPL-3.0.",
					"Sounds: 1 sound of Mindustry's, by Iwan Gabovitch, Public domain.",
					"Sounds: 2 of Rodustry's own, in place of Mindustry's.",
				}
			do
				assert.truthy(string.find(text, part, 1, true), part)
			end
			-- It fits this phone, and no line is cut.
			local function whole(): boolean
				local words = about.cont:getChildren():first()
				return words:getHeight() + 1 >= words:getPrefHeight()
					and about.cont:getHeight() + 1 >= words:getHeight()
			end
			assert.equal(getmetatable(about.cont.parent) == ScrollPane, false)
			assert.truthy(whole())
			-- What a lower screen can't hold is scrolled to (Fitting).
			shown.player.camera.ViewportSize = roblox.Vector2.new(667, 260)
			shown.frame(30)
			assert.truthy(getmetatable(about.cont.parent) == ScrollPane)
			assert.truthy(whole())
		end,
		function(player)
			player.world.replicated.RodustrySounds = {
				value = "music/menu 2 - 70 Anuke, GPL-3.0\nmusic/game1 3 - 94 Anuke, GPL-3.0\n"
					.. "sounds/explosions/blockExplodeExplosive 4 0.25 2.5 Iwan Gabovitch, Public domain\n"
					.. "sounds/block/click 5 0.25 0.1\nsounds/block/door 5 1 0.1\n",
			}
		end
	),
}

return keep({ Core, FileSystem, Vars }, tests)
