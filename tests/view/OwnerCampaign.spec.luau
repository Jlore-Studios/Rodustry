--!strict
-- Rodustry: original file (GPL-3.0).
-- What JoinOwnCampaign.spec, with the whole client, doesn't come to: news that comes late, the settings cleared meanwhile,
-- and the intents that the screens' own objects become.
local assert = require("../assert")
local CampaignNews = require("../../src/net/CampaignNews")
local Core: any = require("../../src/core/arc/Core")
local Events = require("../../src/core/arc/Events")
local EventType = require("../../src/core/game/EventType")
local FileSystem = require("../../src/core/java/FileSystem")
local hostcampaign = require("../hostcampaign")
local ItemSeq: any = require("../../src/core/type/ItemSeq")
local keep = require("../keep")
local OwnedCampaign: any = require("../../src/core/net/OwnedCampaign")
local OwnerCampaign = require("../../src/view/OwnerCampaign")
local Schematics: any = require("../../src/core/game/Schematics")
local SchematicText = require("../../src/api/SchematicText")
local Threads = require("../../src/core/arc/util/Threads")
local Vars: any = require("../../src/core/Vars")

type Client = {
	sent: { any },
	hear: (news: any) -> (),
	leave: () -> (),
}

-- A game's content and settings, with this end of a connection to a server.
local function client(test: (it: Client) -> ()): () -> ()
	return hostcampaign.closing(function()
		hostcampaign.create({ planets = { "serpulo", "erekir" } })
		local handler: any = nil
		local on, sent = true, {}
		local net, ui = Vars.net, Vars.ui
		Vars.ui = {}
		Vars.net = {
			client = function(): boolean
				return on
			end,
			send = function(_: any, packet: any)
				assert.equal(packet.call, OwnerCampaign.CALL)
				table.insert(sent, packet.intent)
			end,
		}
		OwnerCampaign.listen({
			addBinaryPacketHandler = function(_: any, type_: string, given: any)
				assert.equal(type_, CampaignNews.TYPE)
				handler = given
			end,
		})
		local function leave()
			on = false
			Events.fire(EventType.ResetEvent.new())
			on = true
		end
		local ok, err = pcall(test, {
			sent = sent,
			leave = leave,
			hear = function(news: any)
				local all =
					{ whole = false, planets = { "serpulo" }, saves = {}, settings = {}, removed = {} } :: { [string]: any }
				for key, value in news do
					all[key] = value
				end
				for _, packet in CampaignNews.write(all :: any) do
					handler(packet)
				end
			end,
		})
		leave()
		-- for the world to close
		Vars.net, Vars.ui = net, ui
		if not ok then
			error(err, 0)
		end
	end)
end

return keep({ Core, Vars, FileSystem }, {
	["enemies that come to a sector are the client's event, as they are the host's"] = client(function(it)
		it.hear({ whole = true })
		local came: { any } = {}
		local stop = Events.collect(function()
			Events.on(EventType.SectorInvasionEvent, function(e: any)
				table.insert(came, { e.sector.planet.name, e.sector.id })
			end)
		end)
		it.hear({ invaded = { { planet = "serpulo", id = 15 } } })
		it.hear({ settings = { { key = "duo-unlocked", value = true } } })
		stop()
		assert.equal(came, { { "serpulo", 15 } } :: { any })
	end),

	["all of a campaign at once has a frame of its own before the content reads it, and a change has none"] = client(
		function(it)
			local rests: { any } = {}
			Threads.setRest(function(long: boolean?)
				table.insert(rests, long == true)
			end)
			local ok, why = pcall(function()
				it.hear({ whole = true })
				assert.equal(rests, { true, false })
				it.hear({})
				assert.equal(#rests, 2)
			end)
			Threads.setRest(nil)
			assert.truthy(ok, why)
		end
	),

	["what a server said last comes to nothing once the player has left"] = client(function(it)
		it.hear({ settings = { { key = "duo-unlocked", value = true } } })
		assert.equal(OwnerCampaign.isOwner(), false)
		assert.equal(Vars.content:block("duo").unlocked, false)
		it.hear({ whole = true, settings = { { key = "duo-unlocked", value = true } } })
		assert.equal(OwnerCampaign.isOwner(), true)
		assert.equal(OwnedCampaign.isGuest(), false)
		assert.equal(Vars.content:block("duo").unlocked, true)
		it.hear({ removed = { "duo-unlocked" } })
		assert.equal(Vars.content:block("duo").unlocked, false)
		it.leave()
		assert.equal(OwnerCampaign.isOwner(), false)
		assert.equal(OwnedCampaign.isGuest(), true)
	end),

	["who clears their settings meanwhile has cleared their own"] = client(function(it)
		Core.settings:put("duo-unlocked", true)
		it.hear({ whole = true, settings = { { key = "conveyor-unlocked", value = true } } })
		assert.equal({ Core.settings:has("duo-unlocked"), Core.settings:has("conveyor-unlocked") }, { false, true })
		Core.settings:clear()
		assert.equal({ OwnerCampaign.isOwner(), rawget(Core.settings, "saveValues") ~= nil }, { false, false })
		it.leave()
		assert.equal({ Core.settings:has("duo-unlocked"), Core.settings:has("conveyor-unlocked") }, { false, false })
	end),

	["what the screens decide is an intent of plain data"] = client(function(it)
		it.hear({ whole = true })
		local serpulo = Vars.content:planet("serpulo")
		assert.equal({ OwnedCampaign.hasPlanet(serpulo), OwnedCampaign.hasPlanet(Vars.content:planet("erekir")) }, {
			true,
			false,
		})
		local frozen = Vars.content:sector("frozenForest").sector
		local place = { planet = "serpulo", id = frozen.id }
		local function asked(intent: any): any
			OwnedCampaign.ask(intent)
			return table.remove(it.sent)
		end
		local build = { tile = { x = 4, y = 7 } }
		assert.equal(
			asked({ type = "launchPadDestination", build = build, sector = frozen }),
			{ type = "launchPadDestination", build = { x = 4, y = 7 }, sector = place }
		)
		assert.equal(
			asked({ type = "sectorIcon", sector = frozen, icon = "star" }),
			{ type = "sectorIcon", sector = place, icon = "star" }
		)
		-- A schematic of the player's own goes whole.
		Vars.schematics = Schematics.new()
		Vars.schematics:load()
		local text = SchematicText.write({
			labels = {},
			tags = {},
			width = 4,
			height = 3,
			blocks = {
				{ block = "core-shard", x = 1, y = 1, rotation = 0 },
				{ block = "conveyor", x = 3, y = 1, rotation = 1 },
			},
		} :: any) :: string
		local items = ItemSeq.new()
		items:add(Vars.content:item("lead"), 20)
		local launch = asked({
			type = "playSector",
			sector = frozen,
			loadout = Schematics.readBase64(text),
			items = items,
		})
		assert.equal({ launch.items, #launch.loadout.blocks, launch.loadout.width }, { { lead = 20 }, 2, 4 } :: { any })
		serpulo.campaignRules.fog = not serpulo.campaignRules.fog
		assert.equal(
			asked({ type = "campaignRules", planet = serpulo }),
			{ type = "campaignRules", planet = "serpulo", fog = true }
		)
		assert.equal(serpulo.campaignRules.fog, false)
	end),
})
