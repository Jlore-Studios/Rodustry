--!strict
-- Rodustry: original file (GPL-3.0).
-- The server of the place that plays the states (tools/states/Place.server.luau): it starts, everyone is an owner of its campaign, for only those
-- see the map of the planets, and no wave comes into what is measured.
local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local host = require("./host")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

return keep({ Core, FileSystem, Vars }, {
	["a campaign that is everyone's, without waves"] = campaigns.setup(function(it: any)
		local world, options = it.place.server, nil :: any
		local path = "tools/states/Place.server.luau"
		host.run(path, fs.readFile(path), {
			game = world.game,
			require = function(what: any): any
				if string.find(what.path, "roblox/server", 1, true) == nil then
					return world.load(what.path)
				end
				return {
					start = function(given: any): any
						options = given
						return it.start(given)
					end,
				}
			end,
		})
		assert.equal(campaigns.sector(it), "groundZero")
		local ana, bo = it.enter("ana"), it.enter("bo")
		assert.truthy(options.campaign.isOwner(ana.player) and options.campaign.isOwner(bo.player))
		local rules, countdown = Vars.state.rules, Vars.state.wavetime
		it.beat(120)
		assert.equal(rules.waveTimer, false)
		assert.equal(Vars.state.wavetime, countdown)
		assert.equal(it.warnings, {})
	end),
})
