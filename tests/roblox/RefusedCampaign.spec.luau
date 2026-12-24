--!strict
-- Rodustry: original file (GPL-3.0).
-- What the server refuses the owner of a campaign, with the server and the whole client (docs/API.md, "The campaign"):
-- the client shows why, and the loadout screen offers nothing that would be refused.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local OwnedCampaign = require("../../src/core/net/OwnedCampaign")
local owning = require("./owning")
local Schematics = require("../../src/core/game/Schematics") :: any
local SchematicText = require("../../src/api/SchematicText")
local serving = require("./serving")
local Vars = require("../../src/core/Vars") :: any

local sent = owning.sent

-- What the server is sent, and what it answered, by moment.
local asked: { [string]: any } = {}
local moments: owning.Moments? = nil

-- Ground Zero, captured, with something of Erekir's in its core.
local function serve(): owning.Moments
	if moments ~= nil then
		return moments
	end
	local out = owning.serve(function(served: serving.Served, during, enter)
		local world, link = served.game.world, served.ana.link
		enter("joined")
		local items = Vars.state.rules.defaultTeam:core().items
		for name, amount in { copper = 3000, lead = 2500, beryllium = 700 } do
			items:set(Vars.content:item(name), amount)
		end
		(require("../../src/core/gen/Call") :: any).sectorCapture()
		local frozen = Vars.content:sector("frozenForest")
		frozen:unlock()
		during("captured", 40)
		local copper, lead = items:get(Vars.content:item("copper")), items:get(Vars.content:item("lead"))
		local to = { planet = "serpulo", id = frozen.sector.id }
		asked = {
			research = { type = "research", content = "router" },
			unknown = {
				type = "playSector",
				sector = to,
				loadout = "core-shard",
				items = { copper = 10, beryllium = 700 },
			},
			-- what the core has, but for what the new one costs
			most = {
				type = "playSector",
				sector = to,
				loadout = "core-shard",
				items = { copper = copper - 1000, lead = lead - 800 },
			},
		}
		for _, name in { "research", "unknown" } do
			link:send(asked[name])
			during(name, 5)
		end
		assert.equal(world:campaign().sector.name, "groundZero")
		link:send(asked.most)
		served.tick()
		assert.equal(world:campaign().sector.name, "frozenForest")
		assert.equal(world:campaign().sector.items, asked.most.items)
	end)
	moments = out
	return out
end

-- The owner's client, in Ground Zero.
local function owner(test: (shown: clients.Shown, during: (name: string) -> ()) -> ()): () -> ()
	return function()
		owning.client(serve(), function(shown, during)
			during("captured")
			table.clear(shown.player.sent)
			test(shown, during)
		end)
	end
end

-- The texts in an element of the screen.
local function texts(element: any): { string }
	local out = {}
	local function look(at: any)
		if at.getText ~= nil then
			table.insert(out, tostring(at:getText()))
		end
		if at.getChildren ~= nil then
			for _, child in at:getChildren() do
				look(child)
			end
		end
	end
	look(element)
	return out
end

return keep({ Core, Vars, FileSystem }, {
	["the owner's client shows why the server refused something"] = owner(function(shown, during)
		local function notice(): { string }
			assert.equal(Vars.ui:hasAnnouncement(), true)
			return texts(Vars.ui.lastAnnouncement)
		end
		local content, ask = Vars.content, OwnedCampaign.ask :: any
		-- The one of the captured sector.
		if Vars.ui:hasAnnouncement() then
			Vars.ui.lastAnnouncement:remove()
		end
		ask({ type = "research", content = content:block("router") })
		assert.equal(sent(shown, "research"), { asked.research })
		during("research")
		assert.equal(notice(), { "The server refused this: router can't be researched yet." })
		Vars.ui.lastAnnouncement:remove()

		-- A client that offers it all the same.
		local ItemSeq = require("../../src/core/type/ItemSeq") :: any
		local items = ItemSeq.new()
		items:add(content:item("copper"), 10)
		items:add(content:item("beryllium"), 700)
		ask({
			type = "playSector",
			sector = content:sector("frozenForest").sector,
			loadout = Vars.schematics:getDefaultLoadout(content:block("core-shard")),
			items = items,
		})
		assert.equal(sent(shown, "playSector"), { asked.unknown })
		during("unknown")
		assert.equal(notice(), { "The server refused this: beryllium isn't known on serpulo." })
		shown.frame(6 * 60)
		assert.equal(Vars.ui:hasAnnouncement(), false)
	end),

	["the loadout screen of an owner offers only what the server takes"] = owner(function(shown)
		local content, universe = Vars.content, Vars.universe
		local shard = content:block("core-shard")
		-- A loadout from their own campaign, where they have the duo, which they launched with last.
		local text = SchematicText.write({
			labels = {},
			tags = {},
			width = 4,
			height = 3,
			blocks = {
				{ block = "core-shard", x = 1, y = 1, rotation = 0 },
				{ block = "duo", x = 3, y = 1, rotation = 1 },
			},
		} :: any) :: string
		local mine = Schematics.readBase64(text)
		Vars.schematics:getLoadouts():get(shard):insert(0, mine)
		assert.equal(rawequal(universe:getLoadout(shard), mine), true)
		assert.equal(content:block("duo"):isUnlocked(), false)

		local planet = Vars.ui.planet
		planet:show()
		shown.frame(10)
		planet:selectSector(content:sector("frozenForest").sector)
		shown.frame(5)
		planet:playSelected()
		shown.frame(10)
		local loadouts = planet.loadouts
		assert.equal({ loadouts:isShown(), loadouts:getMax(), loadouts.valid }, { true, true, true })
		assert.equal(rawequal(loadouts.selected, Vars.schematics:getDefaultLoadout(shard)), true)
		assert.equal(loadouts.total:get(content:item("beryllium")), 0)
		assert.equal(Vars.player.team:core().items:get(content:item("beryllium")), 700)
		local offered = 0
		local function count(at: any)
			if at.schematic ~= nil then
				offered += 1
				assert.equal(rawequal(at.schematic, mine), false)
			end
			if at.getChildren ~= nil then
				for _, child in at:getChildren() do
					count(child)
				end
			end
		end
		count(loadouts.cont)
		assert.equal(offered, Vars.schematics:getLoadouts():get(shard).size - 1)

		owning.press(loadouts, "launch.text")
		-- The server took just this.
		assert.equal(sent(shown, "playSector"), { asked.most })
	end),
})
