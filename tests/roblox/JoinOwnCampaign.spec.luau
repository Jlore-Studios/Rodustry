--!strict
-- Rodustry: original file (GPL-3.0).
-- The owner of a campaign that the server hosts, with the whole client (docs/API.md, "The campaign"): upstream's screens
-- show it as they do on the machine of whoever hosts, and what is decided in them goes to the server. The campaign that the
-- player has on their own machine is back once they leave.
--
-- The server plays first (serving.luau), and is asked for just what the client is seen to ask for after it.

local Api = require("../../src/api")
local assert = require("../assert")
local baseparts = require("../baseparts")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local JsonIO = require("../../src/core/io/JsonIO") :: any
local keep = require("../keep")
local OwnedCampaign = require("../../src/core/net/OwnedCampaign")
local OwnerCampaign = require("../../src/view/OwnerCampaign")
local serving = require("./serving")
local Settings = require("../../src/core/arc/Settings") :: any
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

local function preset(name: string): any
	return { planet = "serpulo", id = Vars.content:sector(name).sector.id }
end

-- What the owner asks for, in order.
local ASKED: { [string]: any } = {}
local function toAsk(): { [string]: any }
	return {
		conveyor = { type = "research", content = "conveyor" },
		junction = { type = "research", content = "junction" },
		rules = { type = "campaignRules", planet = "serpulo", difficulty = "hard", fog = true },
		name = { type = "renameSector", sector = preset("groundZero"), name = "Home" },
		icon = { type = "sectorIcon", sector = preset("groundZero"), icon = { block = "conveyor" } },
		launch = {
			type = "playSector",
			sector = preset("frozenForest"),
			loadout = "core-shard",
			items = { copper = 1000 },
		},
		back = { type = "playSector", sector = preset("groundZero") },
		abandon = { type = "abandonSector", sector = preset("frozenForest") },
	}
end

type Moments = { [string]: { { serving.Fired } } }

local function serve(): Moments
	local before = FileSystem.current.resource
	Api.useFiles(read)
	local ok, out = pcall(serving.play, rounds, function(served: serving.Served): any
		ASKED = toAsk()
		local world, moments = served.game.world, {} :: Moments
		local link = served.ana.link
		local function during(name: string, ticks: number, first: { serving.Fired }?)
			local all = { first or served.take() }
			for _ = 1, ticks do
				table.insert(all, served.tick())
			end
			moments[name] = all
		end
		local function enter(name: string, first: { serving.Fired }?)
			local world_ = first or served.take()
			link:send({ type = "connectConfirm" })
			during(name, 40, world_)
		end
		-- What an intent changes is told at once.
		local function ask(name: string)
			link:send(ASKED[name])
			during(name, 5)
		end
		local function core(): any
			return Vars.state.rules.defaultTeam:core()
		end

		enter("joined")
		core().items:set(Vars.content:item("copper"), 4000)
		during("paid", 40)
		ask("conveyor")
		-- Not all that a junction needs.
		core().items:set(Vars.content:item("copper"), 1)
		during("poor", 40)
		ask("junction")
		ask("rules")
		core().items:set(Vars.content:item("copper"), 4000)
		core().items:set(Vars.content:item("lead"), 4000);
		(require("../../src/core/gen/Call") :: any).sectorCapture()
		Vars.content:sector("frozenForest"):unlock()
		during("captured", 40)
		ask("name")
		ask("icon")
		link:send(ASKED.launch)
		local moved = served.tick()
		assert.equal(world:campaign().sector.name, "frozenForest")
		assert.equal(world:campaign().sector.items, { copper = 1000 })
		enter("launched", moved)
		link:send(ASKED.back)
		moved = served.tick()
		assert.equal(world:campaign().sector.name, "Home")
		enter("back", moved)
		ask("abandon")
		assert.equal(world:campaign().rules.serpulo.difficulty, "hard")
		world:close()
		return moments
	end, { "Ana" })
	Api.useFiles(before)
	if not ok then
		error(out, 0)
	end
	return out
end

-- The settings, but for those that aren't a campaign's.
local function campaignOf(store: any): { [string]: any }
	local CampaignContent = require("../../src/net/CampaignContent")
	local out: { [string]: any } = {}
	for _, key, value in store.values do
		if CampaignContent.isKey(key) then
			out[key] = if type(value) == "buffer" then buffer.tostring(value) else value
		end
	end
	return out
end

-- What the content has of the player's own.
local function own(): any
	local out: { [string]: any } = {}
	for _, sector in Vars.content:planet("serpulo").sectors do
		out[`{sector.id}`] = JsonIO.write(sector.info)
		out[`{sector.id} save`] = sector.save
	end
	for _, block in Vars.content:blocks() do
		out[block.name] = block.unlocked
	end
	out.rules = JsonIO.write(Vars.content:planet("serpulo").campaignRules)
	return out
end

local tests = {}

tests["a campaign's owner has upstream's screens for it, and their own campaign again once they leave"] = function()
	local moments = serve()
	clients.playing(false, function(shown: clients.Shown)
		local player = shown.player
		shown.load()
		shown.frame(30)
		local content, serpulo = Vars.content, Vars.content:planet("serpulo")
		local ground, frozen = content:sector("groundZero").sector, content:sector("frozenForest").sector
		-- A campaign of their own: another block, a rule and a sector with another name.
		content:block("duo"):unlock()
		serpulo.campaignRules.randomWaveAI = true
		serpulo:saveRules()
		frozen:setName("Mine")
		local mine, kept = own(), campaignOf(Core.settings)

		local function during(name: string)
			serving.show(player, shown.frame, moments[name])
		end
		-- What the client has asked the server for since, of what is the owner's to ask.
		local function asked(): { any }
			local out = {}
			for _, intent in player.sent do
				for _, one in ASKED do
					if intent.type == one.type then
						table.insert(out, intent)
						break
					end
				end
			end
			table.clear(player.sent)
			return out
		end

		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		during("joined")
		assert.equal(Vars.net:client(), true)
		assert.equal(OwnerCampaign.isOwner(), true)
		assert.equal(content:block("duo").unlocked, false)
		assert.equal(serpulo.campaignRules.randomWaveAI, false)
		assert.equal(
			{ ground:hasBase(), ground:isBeingPlayed(), frozen:name() },
			{ true, true, "Frozen Forest" } :: { any }
		)

		-- The tree, with what the bases have.
		local research = Vars.ui.research
		local function press(name: string)
			for _, button in research.view:getChildren() do
				if button.userObject == content:block(name).techNode then
					button:fireClick()
					return
				end
			end
			error(`no {name}`)
		end
		local function locked(name: string): boolean
			return research:locked(content:block(name).techNode)
		end
		during("paid")
		research:show()
		shown.frame(10)
		assert.equal(research.itemDisplay.visibleField, true)
		assert.equal(research.items:get(content:item("copper")), 4000)
		assert.equal({ locked("conveyor"), locked("duo") }, { true, true })
		press("conveyor")
		assert.equal(asked(), { ASKED.conveyor })
		assert.equal(locked("conveyor"), true)
		during("conveyor")
		assert.equal(locked("conveyor"), false)
		during("poor")
		research:hide()
		shown.frame(30)
		research:show()
		shown.frame(10)
		press("junction")
		assert.equal(asked(), { ASKED.junction })
		during("junction")
		assert.equal(locked("junction"), true)
		assert.equal(content:block("junction").techNode.finishedRequirements[1].amount, 1)
		research:hide()
		shown.frame(30)

		-- The rules.
		Vars.ui.campaignRules:showPlanet(serpulo)
		shown.frame(10)
		serpulo.campaignRules.fog = true
		serpulo.campaignRules.difficulty = (require("../../src/core/game/Difficulty") :: any).hard
		Vars.ui.campaignRules:hide()
		shown.frame(30)
		assert.equal(asked(), { ASKED.rules })
		during("rules")
		assert.equal({ serpulo.campaignRules.fog, serpulo.campaignRules.difficulty.name }, { true, "hard" } :: { any })
		assert.equal(Vars.state.rules.fog, true)
		-- All the rules came anew, and what may be built goes by them: it is still among it.
		assert.equal(content:block("conveyor"):unlockedNowHost(), true)

		-- The planets.
		during("captured")
		local planet = Vars.ui.planet
		planet:show()
		shown.frame(10)
		assert.equal(planet:isShown(), true)
		assert.equal({ planet:selectable(serpulo), planet:selectable(content:planet("erekir")) }, { true, false })
		assert.equal(ground.info.wasCaptured, true)
		local ask = OwnedCampaign.ask :: any
		ask({ type = "renameSector", sector = ground, name = "Home" })
		assert.equal(asked(), { ASKED.name })
		during("name")
		assert.equal(ground:name(), "Home")
		ask({ type = "sectorIcon", sector = ground, icon = content:block("conveyor") })
		assert.equal(asked(), { ASKED.icon })
		during("icon")
		assert.equal(ground.info.contentIcon == content:block("conveyor"), true)

		-- A launch: the core, and what goes with it.
		planet:selectSector(frozen)
		shown.frame(5)
		assert.equal(planet:canPlaySector(frozen), true)
		planet:playSelected()
		shown.frame(10)
		assert.equal(planet.loadouts:isShown(), true)
		local ItemSeq = require("../../src/core/type/ItemSeq") :: any
		local take = ItemSeq.new()
		take:add(content:item("copper"), 1000)
		Vars.universe:updateLaunchResources(take)
		-- The map behind it has a button of that name too.
		local pressed = false
		for _, button in planet.loadouts.buttons:getChildren() do
			if button.getText ~= nil and button:getText() == Core.bundle:get("launch.text") then
				assert.equal(button:isDisabled(), false)
				button:fireClick()
				pressed = true
			end
		end
		assert.equal(pressed, true)
		shown.frame(30)
		assert.equal(asked(), { ASKED.launch })
		assert.equal(planet:isShown(), false)
		during("launched")
		assert.equal(Vars.state.rules.sector == frozen, true)
		assert.equal({ frozen:isBeingPlayed(), ground:isBeingPlayed(), ground:hasBase() }, { true, false, true })
		assert.equal(OwnerCampaign.isOwner(), true)

		-- Back to one that has a base, whose save is on the server.
		planet:show()
		planet:selectSector(ground)
		planet:showStats(ground)
		shown.frame(10)
		planet:playSelected()
		assert.equal(asked(), { ASKED.back })
		during("back")
		assert.equal(Vars.state.rules.sector == ground, true)
		assert.equal(frozen:hasBase(), true)

		planet:abandonSectorConfirm(frozen)
		shown.frame(10)
		shown.click("OK")
		assert.equal(asked(), { ASKED.abandon })
		during("abandon")
		assert.equal(frozen:hasBase(), false)

		-- To a sector that nothing launches to, as another planet's first one, it is free. The map closes there too.
		planet:show()
		planet.findLauncher = function(): any
			return nil
		end
		planet:selectSector(frozen)
		planet:playSelected()
		planet.findLauncher = nil
		assert.equal(asked(), { { type = "playSector", sector = ASKED.launch.sector } })
		shown.frame(30)
		assert.equal(planet:isShown(), false)

		-- What is written meanwhile is their own campaign.
		Core.settings:forceSave()
		local file = Settings.new()
		file:setDataDirectory(Core.settings:getDataDirectory())
		file:loadValues(Core.settings:getSettingsFile())
		assert.equal(campaignOf(file), kept)
		assert.equal(serpulo.campaignRules.difficulty.name, "hard")

		Vars.ui.paused:runExitSave()
		shown.frame(30)
		assert.equal(Vars.state:isMenu(), true)
		assert.equal(OwnerCampaign.isOwner(), false)
		assert.equal(campaignOf(Core.settings), kept)
		assert.equal(own(), mine)

		-- A connection that is lost. It is the third session: to leave ended the first and began another.
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		serving.show(player, shown.frame, moments.joined, 3)
		assert.equal({ OwnerCampaign.isOwner(), Vars.state:isGame() }, { true, true })
		assert.equal(content:block("duo").unlocked, false)
		Vars.net.provider:lost("timeout")
		shown.frame(30)
		assert.equal({ OwnerCampaign.isOwner(), Vars.state:isMenu() }, { false, true })
		assert.equal(campaignOf(Core.settings), kept)
		assert.equal(own(), mine)
	end, function(player)
		local files = table.clone(player.files)
		files["bundles/bundle.properties"] = fs.readFile(ASSETS .. "bundles/bundle.properties")
		player.files = files
	end)()
end

return keep({ Core, Vars, FileSystem }, tests)
