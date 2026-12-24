--!strict
-- Rodustry: original file (GPL-3.0).
-- A place's server plays attack on one of upstream's maps: its playlist looks at the map before the server starts, and with it
-- come the files of the game, among them what the enemy builds its bases of.
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Api = require("../../src/api") :: any
local assert = require("../assert")
local fs = require("@lune/fs")
local hosted = require("./hosted")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

local baseparts = require("../baseparts")

local MAP = "maps/default/veins.msav"

return keep({ Vars }, {
	["the enemy of an attack map has its bases' parts"] = function()
		local before = FileSystem.current.resource
		-- As in a new server: the game wasn't launched yet, and no files are the game's.
		Api.useFiles(function(): buffer?
			return nil
		end)
		hosted.setup(function(it)
			it.place.server.load("roblox/server/Files").read = function(path: string): buffer?
				return if path == MAP
					then buffer.fromstring(fs.readFile(`upstream/mindustry/core/assets/{MAP}`))
					else baseparts.read(path)
			end
			it.start({ rounds = it.Server.playlist({ mode = "attack", maps = "veins", seed = 1 }) })
			assert.equal(it.server:status().map, "Veins")
		end)
		Api.useFiles(before)
	end,
})
