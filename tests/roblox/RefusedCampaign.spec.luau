--!strict
-- Rodustry: original file (GPL-3.0).
-- What the server refuses the owner of a campaign, with the server and the whole client (docs/API.md, "The campaign"):
-- the client shows why, and the loadout screen offers nothing that would be refused.
--
-- The server plays first (serving.luau), and is asked for just what the client is seen to ask for after it.

local Api = require("../../src/api")
local assert = require("../assert")
local baseparts = require("../baseparts")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local keep = require("../keep")
local OwnedCampaign = require("../../src/core/net/OwnedCampaign")
local Schematics = require("../../src/core/game/Schematics") :: any
local SchematicText = require("../../src/api/SchematicText")
local serving = require("./serving")
local Vars = require("../../src/core/Vars") :: any

local ASSETS = "upstream/mindustry/core/assets/"

local function read(path: string): buffer?
	if string.sub(path, 1, 5) == "maps/" and fs.isFile(ASSETS .. path) then
		return buffer.fromstring(fs.readFile(ASSETS .. path))
	end
	return baseparts.read(path)
end

local function rounds(): any
	return { campaign = {}, planets = { "serpulo" }, seed = 1 }
end

-- What the server is sent, and what it answered, by moment.
local asked: { [string]: any } = {}
local moments: { [string]: { { serving.Fired } } }? = nil

-- Ground Zero, captured, with something of Erekir's in its core.
local function serve(): { [string]: { { serving.Fired } } }
	if moments ~= nil then
		return moments
	end
	local before = FileSystem.current.resource
	Api.useFiles(read)
	local ok, out = pcall(serving.play, rounds, function(served: serving.Served): any
		local all: { [string]: { { serving.Fired } } } = {}
		local world, link = served.game.world, served.ana.link
		local function during(name: string, ticks: number)
			local now = { served.take() }
			for _ = 1, ticks do
				table.insert(now, served.tick())
			end
			all[name] = now
		end
		local first = served.take()
		link:send({ type = "connectConfirm" })
		during("joined", 40)
		table.insert(all.joined, 1, first)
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
		world:close()
		return all
	end, { "Ana" })
	Api.useFiles(before)
	if not ok then
		error(out, 0)
	end
	moments = out
	return out
end

-- The owner's client, in Ground Zero.
local function owner(test: (shown: clients.Shown, during: (name: string) -> ()) -> ()): () -> ()
	return function()
		local all = serve()
		clients.playing(false, function(shown: clients.Shown)
			shown.load()
			shown.frame(30)
			Vars.ui.join:connect("roblox", Vars.port)
			shown.frame(5)
			local function during(name: string)
				serving.show(shown.player, shown.frame, all[name])
			end
			during("joined")
			during("captured")
			assert.equal(OwnedCampaign.ask ~= nil, true)
			table.clear(shown.player.sent)
			test(shown, during)
		end, function(player)
			local files = table.clone(player.files)
			files["bundles/bundle.properties"] = fs.readFile(ASSETS .. "bundles/bundle.properties")
			player.files = files
		end)()
	end
end

-- What the client has asked the server for, of this type.
local function sent(shown: clients.Shown, kind: string): { any }
	local out = {}
	for _, intent in shown.player.sent do
		if intent.type == kind then
			table.insert(out, intent)
		end
	end
	table.clear(shown.player.sent)
	return out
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

		local pressed = false
		for _, button in loadouts.buttons:getChildren() do
			if button.getText ~= nil and button:getText() == Core.bundle:get("launch.text") then
				assert.equal(button:isDisabled(), false)
				button:fireClick()
				pressed = true
			end
		end
		assert.equal(pressed, true)
		-- The server took just this.
		assert.equal(sent(shown, "playSector"), { asked.most })
	end),
})
