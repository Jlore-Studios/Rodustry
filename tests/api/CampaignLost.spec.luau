--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server does with a sector of a campaign that is lost or given up: the world stands still and asks nothing of anyone any
-- more, only the campaign's owner starts it again, and it begins as a new campaign's does. What the players see of it is in
-- tests/roblox/LostSector.spec.luau.
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local events = hostcampaign.events
local again = { type = "playSector", sector = "groundZero" }

return keep({ Core, Vars, FileSystem }, {
	["a sector that is given up stands still, and its owner starts it again as a new campaign has it"] = hostcampaign.closing(
		function()
			local world = hostcampaign.create()
			world:join({ id = "a", name = "Ana", owner = true })
			world:join({ id = "b", name = "Ben" })
			world:step(2)
			local new = world:campaign().sector.items
			local objectives = Vars.state.rules.objectives.all.size
			assert.truthy(objectives > 0, "Ground Zero teaches the game")
			hostcampaign.stock({ copper = 1000, lead = 700 })
			hostcampaign.put("router", 40, 40)

			assert.equal({ world:apply("a", { type = "abandonSector", sector = "groundZero" }) }, { true })
			world:step(5)
			assert.equal(#events(world, "sectorLost"), 1)
			assert.equal(world:campaign().lost, true)
			assert.equal(Vars.state.rules.objectives:any(), false, "nothing is asked of anyone in it")
			-- What falls is still seen falling, for as long as upstream's dialog takes to come.
			world:step(170)
			assert.equal(Vars.state:isPaused(), false)
			world:step(80)
			assert.equal(Vars.state:isPaused(), true)
			local stopped = Vars.state.tick
			world:step(60)
			assert.equal(Vars.state.tick, stopped)

			-- Who comes now changes nothing about that, and a guest can't choose.
			world:join({ id = "c", name = "Cy" })
			world:step(5)
			assert.equal(Vars.state.tick, stopped)
			assert.equal({ world:apply("b", again) }, { false, "only the campaign's owner can do this" } :: { any })
			assert.equal(world:campaign().lost, true)

			assert.equal({ world:apply("a", again) }, { true })
			world:step(5)
			assert.equal(world:campaign().lost, false)
			assert.equal(Vars.state:isPaused(), false)
			assert.equal(Vars.state.wave, 1)
			assert.equal(world:campaign().sector.items, new)
			assert.equal(Vars.state.rules.objectives.all.size, objectives)
			assert.equal(Vars.world:build(40, 40), nil)
			assert.equal(#world:players(), 3)
		end
	),

	["a campaign that was saved with its only sector lost goes on in a new one of it"] = hostcampaign.closing(
		function()
			local world = hostcampaign.create()
			world:join({ id = "a", name = "Ana", owner = true })
			world:step(2)
			world:apply("a", { type = "abandonSector", sector = "groundZero" })
			world:step(5)
			local data = world:saveCampaign()
			world:close()

			local back = hostcampaign.create({ campaign = { state = data } })
			back:join({ id = "a", name = "Ana", owner = true })
			back:step(5)
			local campaign = back:campaign()
			assert.equal(
				{ campaign.lost, campaign.sector.hasBase, campaign.sector.name },
				{ false, true, "groundZero" } :: { any }
			)
			assert.truthy(hostcampaign.core() ~= nil)
			assert.truthy(Vars.state.rules.objectives:any(), "the first steps are taught again")
		end
	),
})
