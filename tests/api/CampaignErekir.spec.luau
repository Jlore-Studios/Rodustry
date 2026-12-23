--!strict
-- Rodustry: original file (GPL-3.0).
-- Erekir's campaign with a server as its host, from onset to aegis with a client along.
local Call: any = require("../../src/core/gen/Call")
local ContentType: any = require("../../src/core/ctype/ContentType")
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local stock = hostcampaign.stock

return keep({ Core, Vars, FileSystem }, {
	["Erekir's campaign goes from onset to aegis, and a client along"] = hostcampaign.closing(function()
		local world = hostcampaign.create({ planets = { "erekir" } })
		assert.equal(world:campaign().sector.name, "onset")
		world:join({ id = "a", name = "Ana", owner = true })
		world:join({ id = "b", name = "Ben", client = true })
		world:apply("b", { type = "connectConfirm" })
		local moments: { any } = {}
		local function moment()
			world:step(30)
			local before = Vars.netServer.snapshotSyncTime
			repeat
				world:step(1)
			until Vars.netServer.snapshotSyncTime ~= before
			local sector, researched = Vars.state:getSector().id, world:campaign().researched
			table.insert(moments, {
				sent = world:packets("b"),
				game = gameclient.seen(),
				look = function()
					local rules = Vars.state.rules
					assert.equal({ rules.sector.planet.name, rules.sector.id }, { "erekir", sector } :: { any })
					local known = {}
					for _, content in rules.researched do
						known[content.name] = true
						assert.truthy(content:isOnPlanet(rules.sector.planet), content.name)
					end
					for _, name in researched do
						assert.truthy(known[name], name)
					end
				end,
			})
		end
		moment()
		assert.equal(
			{ world:apply("a", { type = "campaignRules", clearSectorOnLose = true }) },
			{ false, "erekir has no rule clearSectorOnLose" } :: { any }
		)
		Call.sectorCapture()
		world:step(2)
		assert.equal((world:apply("a", { type = "playSector", sector = "aegis" })), false)
		-- All that can be researched, as often as something new can be.
		local again = true
		while again do
			again = false
			stock({ beryllium = 2000, graphite = 2000, silicon = 2000, oxide = 2000, tungsten = 2000 })
			world:step(1)
			for _, kind in { "block", "unit", "item", "liquid" } do
				for _, content in Vars.content:getBy(ContentType[kind]) do
					if
						content.techNode ~= nil
						and content.unlocked == false
						and content:isOnPlanet(Vars.content:planet("erekir"))
					then
						stock({ beryllium = 2000, graphite = 2000, silicon = 2000, oxide = 2000, tungsten = 2000 })
						local ok = world:apply("a", { type = "research", content = content.name })
						again = again or (ok and content:isUnlocked())
					end
				end
			end
		end
		assert.truthy(table.find(world:campaign().researched, "aegis") ~= nil, "aegis is open")
		stock({ beryllium = 4000, graphite = 4000, silicon = 4000 })
		moment()
		assert.equal({ world:apply("a", { type = "playSector", sector = "aegis" }) }, { true })
		world:apply("b", { type = "connectConfirm" })
		moment()
		assert.equal(world:campaign().sector.name, "aegis")
		local state, status = world:saveCampaign(), world:campaign()
		world:close()
		gameclient.play(moments, function(loads)
			assert.equal(loads, 2)
		end)
		assert.equal(hostcampaign.create({ campaign = { state = state }, planets = { "erekir" } }):campaign(), status)
	end),
})
