--!strict
-- Rodustry: original file (GPL-3.0).
-- The server of the place that plays the states (tools/states/Place.server.luau): it starts, everyone is an owner of its campaign, for only those
-- see the map of the planets, and no wave comes into what is measured.
local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local Groups = require("../../src/core/gen/Groups") :: any
local host = require("./host")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

-- The place's server, started. Returns what it was started with, and what a client asks for a scene with.
local function served(it: any): (any, (name: any) -> any)
	local world, options, ask = it.place.server, nil :: any, {} :: any
	local path = "tools/states/Place.server.luau"
	local services = table.clone(world.services)
	services.ServerScriptService = {
		WaitForChild = function(_self: any, name: string): any
			return if name == "RodustryScenes"
				then { path = "tools/states/Scenes" }
				else world.services.ServerScriptService:WaitForChild(name)
		end,
	}
	world.replicated.RodustryStates = {
		WaitForChild = function(_self: any, name: string): any
			assert.equal(name, "Scene")
			return ask
		end,
	}
	host.run(path, fs.readFile(path), {
		game = {
			GetService = function(_self: any, name: string): any
				return services[name] or world.game:GetService(name)
			end,
		},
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
	return options, function(name: any): any
		return ask.OnServerInvoke(nil, name)
	end
end

local function builds(): number
	local count = 0
	Vars.world.tiles:eachTile(function(tile: any)
		if tile.build ~= nil and tile:isCenter() then
			count += 1
		end
	end)
	return count
end

return keep({ Core, FileSystem, Vars }, {
	["a campaign that is everyone's, without waves"] = campaigns.setup(function(it: any)
		local options = served(it)
		assert.equal(campaigns.sector(it), "groundZero")
		local ana, bo = it.enter("ana"), it.enter("bo")
		assert.truthy(options.campaign.isOwner(ana.player) and options.campaign.isOwner(bo.player))
		local rules, countdown = Vars.state.rules, Vars.state.wavetime
		it.beat(120)
		assert.equal(rules.waveTimer, false)
		assert.equal(Vars.state.wavetime, countdown)
		assert.equal(it.warnings, {})
	end),
	["the scenes that the states need, and the world as it was without them"] = campaigns.setup(function(it: any)
		local _, scene = served(it)
		it.enter("ana")
		it.beat(60)
		local rules, stood, flew = Vars.state.rules, builds(), Groups.unit:size()
		local over, free = rules.canGameOver, rules.infiniteResources
		assert.equal(scene("base"), 2000)
		it.beat(30)
		assert.equal(builds(), stood + 2000)
		scene("clear")
		it.beat(30)
		assert.equal(builds(), stood)

		assert.equal(scene("fight"), 300)
		it.beat(240)
		assert.equal(Groups.unit:size(), flew + 300, "nobody dies")
		assert.truthy(Groups.bullet:size() > 0, "they shoot")
		scene("clear")
		it.beat(30)
		assert.equal(Groups.unit:size(), flew)
		assert.equal({ rules.canGameOver, rules.infiniteResources }, { over, free })

		scene("sector")
		assert.truthy(Vars.state.rules.sector:isCaptured() or Vars.state.rules.winWave == 0)
		assert.truthy(Vars.content:sector("frozenForest"):isUnlocked())
		-- Nobody asks for more than those.
		assert.equal(scene("new"), nil)
		assert.equal(scene({}), nil)
		assert.equal(it.warnings, {})
	end),
})
