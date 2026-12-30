--!strict
-- Rodustry: original file (GPL-3.0).
-- The client of a player whose campaign the server plays (docs/API.md, "The campaign"). Upstream's own screens, the tech
-- tree, the planets' map, the rules and the launch pads, show the campaign that the game's content has, and that is the
-- player's own, which they play on their own machine. So while they are on such a server the content has the server's
-- instead: what the server says of it (src/net/CampaignNews.luau) takes the place of theirs in Core.settings. What they
-- decide in those screens goes to the server as an intent. Theirs is back as they leave, and is what a file of the settings
-- has all the while.
--
--   OwnerCampaign.listen(Vars.netClient)      once for each NetClient
--
-- An intent goes through Vars.net as a packet that is none of upstream's: { call = OwnerCampaign.CALL, intent = intent }. The
-- provider sends its intent.
local CampaignContent = require("../net/CampaignContent")
local CampaignNews = require("../net/CampaignNews")
local ContentType = require("../core/ctype/ContentType")
local Core: any = require("../core/arc/Core")
local Events = require("../core/arc/Events")
local EventType = require("../core/game/EventType")
local Long = require("../core/java/Long")
local NextSector = require("./NextSector")
local OwnedCampaign = require("../core/net/OwnedCampaign")
local Settings: any = require("../core/arc/Settings")
local Sounds: any = require("../core/gen/Sounds")
local Strings = require("../core/arc/util/Strings")
local Threads = require("../core/arc/util/Threads")
local Vars: any = require("../core/Vars")

local OwnerCampaign = {}

OwnerCampaign.CALL = "campaignIntent"

-- The settings of a campaign, by key, with what Settings keeps beside a number.
type Kept = { [string]: { value: any, number: number?, long: any } }

-- What the player had when the server's campaign came.
type Mine = { settings: any, kept: Kept, saves: { [any]: any } }

local mine: Mine? = nil

--#region the settings

-- Takes the campaign out of the settings.
local function take(store: any): Kept
	local kept: Kept = {}
	for _, key, value in store.values do
		if CampaignContent.isKey(key) then
			kept[key] = { value = value, number = store.numberTypes[key], long = store.longs[key] }
		end
	end
	for key in kept do
		store.values:remove(key)
		store.numberTypes[key], store.longs[key] = nil, nil
	end
	return kept
end

local function put(store: any, kept: Kept)
	for key, one in kept do
		store.values:put(key, one.value)
		store.numberTypes[key], store.longs[key] = one.number, one.long
	end
end

-- Settings.saveValues while the settings have the server's campaign: the file gets the player's own.
local function saveMine(store: any)
	local theirs = take(store)
	put(store, (mine :: Mine).kept)
	local ok, err = pcall(Settings.saveValues, store)
	take(store)
	put(store, theirs)
	if not ok then
		error(err, 0)
	end
end

-- Settings.clear meanwhile: the player clears all they have, or puts a file's in its place, and then the game closes.
local function clearMine(store: any)
	mine = nil
	store.saveValues, store.clear = nil, nil
	Settings.clear(store)
end

--#endregion
--#region intents

local function amounts(items: any): { [string]: number }
	local out: { [string]: number } = {}
	items:each(function(item: any, amount: number)
		if amount > 0 then
			out[item.name] = amount
		end
	end)
	return out
end

-- A core's name if this is what upstream launches it with, or the whole schematic.
local function loadout(schem: any): any
	local core = schem:findCore()
	if rawequal(Vars.schematics:getDefaultLoadout(core), schem) then
		return core.name
	end
	local SchematicText = (require :: any)("../api/SchematicText")
	return (SchematicText.read(Vars.schematics:writeBase64(schem)))
end

-- The rules that the player has just changed. The settings still have what the server said.
local function changedRules(planet: any): { [string]: any }
	local out: { [string]: any } = { type = "campaignRules", planet = planet.name }
	local before = CampaignContent.rulesOf(planet)
	for name, value in planet.campaignRules do
		if value ~= before[name] then
			out[name] = if name == "difficulty" then value.name else value
		end
	end
	-- They change once the server says so.
	planet.campaignRules = before
	return out
end

-- The intent as the API takes it.
local function plain(intent: OwnedCampaign.Intent): { [string]: any }
	if intent.type == "campaignRules" then
		return changedRules(intent.planet)
	end
	local out: { [string]: any } = table.clone(intent)
	local sector = intent.sector
	if sector ~= nil then
		out.sector = { planet = sector.planet.name, id = sector.id }
	end
	if intent.build ~= nil then
		out.build = { x = intent.build.tile.x, y = intent.build.tile.y }
	end
	if intent.type == "research" then
		out.content = intent.content.name
	elseif intent.type == "playSector" and intent.loadout ~= nil then
		-- What a sector says itself isn't the player's to choose.
		out.loadout = if sector:allowLaunchSchematics() then loadout(intent.loadout) else nil
		out.items = if sector:allowLaunchLoadout() then amounts(intent.items) else nil
	elseif type(intent.icon) == "table" then
		out.icon = { [intent.icon:getContentType().name] = intent.icon.name }
	end
	return out
end

local function ask(intent: OwnedCampaign.Intent)
	if intent.type == "playSector" then
		OwnedCampaign.going = true
	end
	Vars.net:send({ call = OwnerCampaign.CALL, intent = plain(intent) }, true)
end

--#endregion
--#region the content

local function anything(): boolean
	return true
end

-- The tree's nodes are made for a guest, who can't click them, or for who can.
local function remakeTree()
	local research = Vars.ui.research
	if research ~= nil and research.root ~= nil then
		local node = research.root.node
		-- so that it doesn't take it for the one it has
		research.lastNode = nil
		research:switchTree(node)
	end
end

local function enter()
	local store, saves = Core.settings, {}
	for _, planet in Vars.content:planets() do
		for _, sector in planet.sectors do
			saves[sector], sector.save = sector.save, nil
		end
	end
	mine = { settings = store, kept = take(store), saves = saves }
	store.saveValues, store.clear = saveMine, clearMine
	OwnedCampaign.ask = ask
	remakeTree()
end

local function leave()
	local before = mine :: Mine
	local store = before.settings
	mine = nil
	store.saveValues, store.clear = nil, nil
	OwnedCampaign.ask, OwnedCampaign.planets, OwnedCampaign.going = nil, nil, false
	take(store)
	put(store, before.kept)
	CampaignContent.read(anything)
	for _, planet in Vars.content:planets() do
		for _, sector in planet.sectors do
			sector.save = before.saves[sector]
		end
	end
	remakeTree()
end

-- What the screens ask of a save that is on the server.
local function saveOf(played: number): any
	return {
		meta = { timePlayed = played },
		getPlayTime = function(): string
			return Strings.formatMillis(Long.fromNumber(played))
		end,
	}
end

-- The screens that are open show it.
local function refresh(unlocked: boolean, looked: any, paid: { any }?)
	local research, planet = Vars.ui.research, Vars.ui.planet
	if research ~= nil and research:isShown() then
		-- As ResearchDialog's spend and unlock do.
		research:rebuildItems()
		local shine: { boolean }? = nil
		if unlocked then
			research.view.hoverNode = nil
			Sounds.uiUnlock:play()
		elseif looked ~= nil and paid ~= nil then
			local flash = {}
			for i, stack in looked.finishedRequirements do
				flash[i] = stack.amount ~= paid[i].amount
			end
			shine = flash
		end
		research:checkNodes(research.root)
		research:treeLayout()
		research.view:rebuild(shine)
	end
	if planet ~= nil and planet:isShown() then
		planet:updateSelected()
		planet:rebuildList()
	end
	if Vars.ui.restart ~= nil then
		-- Where to go on from a sector that is lost.
		Vars.ui.restart:refresh()
	end
	NextSector.refresh()
end

local function hear(news: CampaignNews.News)
	if mine == nil then
		if not news.whole then
			-- The rest of what was said before the player left.
			return
		end
		enter()
	elseif news.whole then
		take(Core.settings)
	end
	local store, changed = Core.settings, {} :: { [string]: boolean }
	for _, key in news.removed do
		store.values:remove(key)
		store.numberTypes[key], store.longs[key] = nil, nil
		changed[key] = true
	end
	for _, one in news.settings do
		put(store, { [one.key] = { value = one.value, number = one.number, long = nil } })
		changed[one.key] = true
	end

	-- What the tree shows, for what is new in it.
	local hovered = if Vars.ui.research ~= nil then Vars.ui.research.view.hoverNode else nil
	local looked = if hovered == nil then nil else hovered.userObject
	local paid = if looked == nil then nil else looked.finishedRequirements
	local locked = {}
	CampaignContent.unlockable(function(content: any)
		if not content.unlocked then
			table.insert(locked, content)
		end
	end)

	-- Which sectors the map has pointed out as new is only known here.
	local shown = {}
	for _, preset in Vars.content:sectors() do
		shown[preset.sector] = not news.whole and preset.sector.info.shown
	end
	if news.whole then
		Threads.rest(true)
	end
	CampaignContent.read(anything, if news.whole then nil else changed)
	if news.whole then
		Threads.rest()
	end
	for sector, was in shown do
		sector.info.shown = sector.info.shown or was
	end

	local planets: { [any]: boolean } = {}
	for _, name in news.planets do
		local planet = Vars.content:getByName(ContentType.planet, name)
		planets[planet] = true
		for _, sector in planet.sectors do
			sector.save = nil
		end
	end
	OwnedCampaign.planets = planets
	for _, save in news.saves do
		local planet = Vars.content:getByName(ContentType.planet, save.planet)
		planet.sectors:get(save.id).save = saveOf(save.played)
	end
	local unlocked = false
	for _, content in locked do
		unlocked = unlocked or content.unlocked
	end
	refresh(unlocked, looked, paid)
	-- What Universe says to upstream's host.
	for _, place in news.invaded or {} :: { CampaignNews.Place } do
		local planet = Vars.content:getByName(ContentType.planet, place.planet)
		Events.fire(EventType.SectorInvasionEvent.new(planet.sectors:get(place.id)))
	end
end

--#endregion

-- Whether the player is on a server that plays their campaign.
function OwnerCampaign.isOwner(): boolean
	return mine ~= nil
end

-- Hears what the server of this NetClient says of its campaign, if it is this player's.
function OwnerCampaign.listen(netClient: any)
	OwnedCampaign.served = netClient
	NextSector.listen()
	local read = CampaignNews.reader()
	netClient:addBinaryPacketHandler(CampaignNews.TYPE, function(contents: buffer)
		local news = read(contents)
		if news ~= nil then
			hear(news)
		end
	end)
	local function left()
		read = CampaignNews.reader()
		if mine ~= nil then
			leave()
		end
	end
	Events.on(EventType.ResetEvent, function()
		if not Vars.net:client() then
			left()
			return
		end
		-- The owner goes from one sector to the next, and NetClient waits for the world, or the connection is lost: as in
		-- upstream, net.client() still holds then.
		Core.app:post(function()
			if mine ~= nil and Vars.state:isMenu() and not netClient:isConnecting() then
				left()
			end
		end)
	end)
end

return OwnerCampaign
