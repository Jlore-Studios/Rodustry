--!strict
-- Rodustry: original file (GPL-3.0).
-- Erekir's campaign with a server as its host, from onset to aegis with a client along, and beside Serpulo's.
local Call: any = require("../../src/core/gen/Call")
local ContentType: any = require("../../src/core/ctype/ContentType")
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")

local function has(world: any, content: string): boolean
	return table.find(world:campaign().researched, content) ~= nil
end

local create, stock = hostcampaign.create, hostcampaign.stock

-- To make onset takes longer than all else here, so both tests go on from one that has just begun.
local begun: buffer? = nil

-- A campaign's state on the first sector of its first planet, which has Serpulo beside it.
local function onset(): buffer
	if begun == nil then
		local world = create({ planets = { "erekir", "serpulo" } })
		assert.equal(world:campaign().sector.name, "onset")
		begun = world:saveCampaign()
		world:close()
	end
	return begun :: buffer
end

return keep({ Core, Vars, FileSystem }, {
	["Erekir's campaign goes from onset to aegis, and a client along"] = hostcampaign.closing(function()
		local world = create({ planets = { "erekir" }, campaign = { state = onset() } })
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
		assert.equal(create({ campaign = { state = state }, planets = { "erekir" } }):campaign(), status)
	end),

	["what a state holds of a planet that isn't in the campaign stays in it, and no one is told of it"] = hostcampaign.closing(
		function()
			local both = create({ planets = { "erekir", "serpulo" }, campaign = { state = onset() } })
			assert.equal(both:campaign().sector.name, "onset")
			stock({ beryllium = 100 })
			both:step(2)
			assert.truthy(has(both, "beryllium"))
			local data = both:saveCampaign()
			both:close()

			local world = create({ campaign = { state = data } })
			assert.equal(world:campaign().sector.name, "groundZero")
			assert.equal(has(world, "beryllium"), false)
			assert.equal(#world:campaign().sectors, 1)
			assert.equal({ world:join({ id = "a", name = "Ana", client = true }) }, { true })
			local researched = Vars.state.rules.researched
			assert.truthy(researched.size > 0)
			for _, content in researched do
				assert.truthy(content:isOnPlanet(Vars.content:planet("serpulo")), content.name)
			end
			data = world:saveCampaign()
			world:close()

			local back = create({ campaign = { state = data, sector = "onset" }, planets = { "serpulo", "erekir" } })
			assert.truthy(has(back, "beryllium"))
			assert.equal(#back:campaign().sectors, 2)
			assert.equal(back:campaign().sector.items.beryllium, 100)
		end
	),
})
