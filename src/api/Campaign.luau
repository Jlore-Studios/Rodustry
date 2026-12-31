--!strict
-- Rodustry: original file (GPL-3.0).
-- A campaign with the server as its host (docs/API.md, "The campaign"; docs/lanes/campaign.md): what is researched, the
-- sectors, and the one that is played.
--
-- Upstream's dedicated server plays no campaign. The host of one is a player's own game: core/Control goes to a sector,
-- its listeners save and unlock, and the planet's and the research dialogs say what may be done. Here the owner is far
-- away, so this does what the host's game does beyond the server's: with Control's own playSectorReloader, and with the
-- dialogs' own rules, on tables that have their methods and nothing to show.
--
-- What a campaign changes of the content, which outlives the game (what is unlocked and paid for, the sectors' saves and
-- info, the planets' rules and statistics), Campaign.close puts back. Its files are in memory, in a file system of its own.
local CampaignContent = require("../net/CampaignContent")
local ContentType = require("../core/ctype/ContentType")
local Core: any = require("../core/arc/Core")
local CoreBlock: any = require("../core/world/blocks/storage/CoreBlock")
local EventType = require("../core/game/EventType")
local Events = require("../core/arc/Events")
local FileSystem = require("../core/java/FileSystem")
local GameState = require("../core/core/GameState")
local Files = require("./Files")
local ItemSeq = require("../core/type/ItemSeq")
local JsonIO: any = require("../core/io/JsonIO")
local Mathf = require("../core/arc/math/Mathf")
local Num = require("../core/java/Num")
local ObjectSet = require("../core/arc/struct/ObjectSet")
local OwnerNews = require("./OwnerNews")
local OwnedCampaign = require("../core/net/OwnedCampaign")
local Plain = require("./Plain")
local SchematicText = require("./SchematicText")
local SectorPreset: any = require("../core/type/SectorPreset")
local Seq = require("../core/arc/struct/Seq")
local SaveAhead = require("../core/io/SaveAhead")
local State = require("./CampaignState")
local TechTree: any = require("../core/content/TechTree")
local Threads = require("../core/arc/util/Threads")
local Throwable = require("../core/java/Throwable")
local Vars: any = require("../core/Vars")
local Zlib = require("../core/java/Zlib")

local refuse = Plain.refuse

local Campaign = {}

-- A sector, by a preset's name or by its planet and number.
export type At = string | { planet: string, id: number }

export type Options = {
	-- what saveCampaign() gave, or a data export of Mindustry's; a new campaign if nil
	state: buffer?,
	-- where to begin: where the campaign was last if nil
	sector: At?,
}

-- A sector, by its planet and number, and what its owner or the game calls it.
export type Place = { planet: string, id: number, name: string }

-- Items by name.
export type Amounts = { [string]: number }

export type SectorStatus = {
	planet: string,
	id: number,
	-- what its owner or the game calls it
	name: string,
	-- a preset's name
	preset: string?,
	-- whether there is a core
	hasBase: boolean,
	captured: boolean,
	-- whether it was captured before, too, though it may be lost by now
	everCaptured: boolean,
	-- waves or an enemy base are there. Unless it is played, nothing goes on in it then.
	attacked: boolean,
	wave: number,
	-- the wave to survive, if there is one
	winWave: number?,
	items: Amounts,
	-- where its launch pads send to, and what they send each second
	destination: Place?,
	exports: Amounts,
}

-- A planet's campaign rules: upstream's difficulty and the rest of its dialog.
export type CampaignRules = {
	difficulty: string,
	fog: boolean,
	hideSpawns: boolean,
	sectorInvasion: boolean,
	randomWaveAI: boolean,
	rtsAI: boolean,
	clearSectorOnLose: boolean,
	pauseDisabled: boolean,
}

export type Status = {
	planets: { string },
	-- the sector that is played, and whether it is lost: then nothing is left of it but to go elsewhere
	sector: SectorStatus,
	lost: boolean,
	-- every sector that has been played, by planet and number
	sectors: { SectorStatus },
	-- what is unlocked, of what has a place in the tech tree
	researched: { string },
	-- what has been paid for content that isn't
	paid: { [string]: Amounts },
	-- the universe's age in seconds, and its turns: every two minutes the other sectors produce
	seconds: number,
	turn: number,
	-- the rules of each of its planets, by name
	rules: { [string]: CampaignRules },
}

export type Event =
	{ type: "sectorStarted", tick: number, planet: string, id: number, name: string, launched: boolean }
	| { type: "sectorCaptured", tick: number, planet: string, id: number, name: string, first: boolean }
	| { type: "sectorLost", tick: number, planet: string, id: number, name: string, wave: number }
	| { type: "sectorInvaded", tick: number, planet: string, id: number, name: string }
	| { type: "saveBroken", tick: number, planet: string, id: number, name: string }
	| { type: "unlocked", tick: number, content: string }
	| { type: "researched", tick: number, content: string }

type Hooks = {
	-- the world's tick
	now: () -> number,
	push: (event: any) -> (),
	-- runs what makes another world of this one, with the players staying
	travel: (go: () -> ()) -> (),
}

export type Campaign = {
	planets: { any },
	-- the roots of their tech trees
	trees: { [any]: boolean },
	hooks: Hooks,
	-- what its owners' clients are told, once it has started
	news: OwnerNews.OwnerNews?,
	-- core/Control's part of it: its methods, and the saves
	control: any,
	saves: any,
	schematics: any,
	-- the saves of planets that this campaign doesn't have, by file name
	aside: { [string]: buffer },
	-- when each sector was last saved, for the hash
	marks: { [any]: string },
	-- whether the last sector to start did so by a launch
	launched: boolean,
	-- the world's tick when the core fell
	lostAt: number,
	files: FileSystem.FileSystem,
	-- what was in Core and Vars, to put back
	before: { files: FileSystem.FileSystem, core: { [string]: any }, vars: { [string]: any } },
}

local function fail(message: string): never
	error(`World: {message}`, 0)
end

-- What answers every call with nothing.
local function mute(fields: { [string]: any }?): any
	local none = function() end
	return setmetatable(fields or {}, {
		__index = function()
			return none
		end,
	})
end

--#region content

local unlockable = CampaignContent.unlockable

-- Whether one of the campaign's planets has it.
local function has(self: Campaign, content: any): boolean
	if SectorPreset.instanceOf(content) then
		return table.find(self.planets, content.planet) ~= nil
	end
	for _, planet in self.planets do
		if content:isOnPlanet(planet) then
			return true
		end
	end
	return false
end

local function inTree(self: Campaign, node: any): boolean
	return self.trees[node.rootNode or node] == true
end

-- Has the content read Core.settings again, without any sector's save.
local function readContent(allowed: (content: any) -> boolean)
	for _, planet in Vars.content:planets() do
		for _, sector in planet.sectors do
			sector.save = nil
		end
	end
	CampaignContent.read(allowed)
end

-- The planets upstream lets a player begin on: Serpulo first, which its map opens on.
local function campaignPlanets(): { any }
	local out, first = {}, Vars.content:getByName(ContentType.planet, "serpulo")
	for _, planet in Vars.content:planets() do
		if planet.alwaysUnlocked and planet:isLandable() and planet.techTree ~= nil then
			table.insert(out, if planet == first then 1 else #out + 1, planet)
		end
	end
	return out
end

--#endregion
--#region sectors

local function plainSector(sector: any): Place
	return { planet = sector.planet.name, id = sector.id, name = sector:name() }
end

local function amounts(items: any): Amounts
	local out: Amounts = {}
	items:each(function(item: any, amount: number)
		if amount > 0 then
			out[item.name] = amount
		end
	end)
	return table.freeze(out)
end

local function tell(self: Campaign, kind: string, sector: any, more: { [string]: any }?)
	local event: { [string]: any } = plainSector(sector) :: any
	if more ~= nil then
		for name, value in more do
			event[name] = value
		end
	end
	event.type, event.tick = kind, self.hooks.now()
	self.hooks.push(event)
end

local AT = { planet = true, id = true }

local function sectorOf(self: Campaign, value: any): any
	local sector: any
	if type(value) == "string" then
		local preset = Vars.content:getByName(ContentType.sector, value) or refuse(`no sector "{value}"`)
		sector = preset.sector
	else
		local at = Plain.table_("sector", value, AT)
		local planet = Vars.content:getByName(ContentType.planet, Plain.text("sector.planet", at.planet))
			or refuse(`no planet "{at.planet}"`)
		local id = Plain.int("sector.id", at.id)
		if id < 0 or id >= planet.sectors.size then
			refuse(`{planet.name} has no sector {id}`)
		end
		sector = planet.sectors:get(id)
	end
	if table.find(self.planets, sector.planet) == nil then
		refuse(`{sector.planet.name} isn't in this campaign`)
	end
	return sector
end

-- The planets' map as it is after a click on it, for what it says of its sectors.
local function planetDialog(): any
	local PlanetDialog = (require :: any)("../core/ui/dialogs/PlanetDialog")
	return setmetatable({
		mode = PlanetDialog.Mode.look,
		-- As its show() has it: nothing can be launched from a sector that is lost.
		launchSector = if Vars.state.gameOver then nil else Vars.state:getSector(),
	}, { __index = PlanetDialog })
end

-- Goes there now: Control's way, with everyone who is here.
local function go(self: Campaign, origin: any?, sector: any)
	local WorldReloader = (require :: any)("../core/net/WorldReloader")
	local slot = sector.save
	self.launched = false
	self.control:playSectorReloader(origin or sector, sector, WorldReloader.new())
	if slot ~= nil and not rawequal(sector.save, slot) then
		-- Its save couldn't be read. Upstream says so, deletes it and lands there anew.
		tell(self, "saveBroken", sector)
	end
	if sector.save ~= nil then
		-- Upstream only notes a sector that was landed on anew, and its player picks one from the menu. A server has none.
		self.saves.lastSectorSave = sector.save
		Core.settings:put("last-sector-save", sector.save:getName())
	end
	tell(self, "sectorStarted", sector, { launched = self.launched })
end

--#endregion
--#region launches

-- The loadout that a launch brings: a schematic, or a core's own.
local function loadoutOf(self: Campaign, value: any, from: any, core: any): any
	local schem: any
	if value == nil or type(value) == "string" then
		local block = if value == nil then core else Plain.block("loadout", value)
		schem = self.schematics:getDefaultLoadout(block) or refuse(`{block.name} is no core with a loadout`)
	else
		schem = SchematicText.schematic(value)
	end
	local problem = OwnedCampaign.loadoutProblem(self.schematics, schem, core, from)
	if problem ~= nil then
		refuse(problem)
	end
	return schem
end

-- The items to take along (LaunchLoadoutDialog): as many of each as fit if the player doesn't say.
local function resourcesOf(value: any, from: any, to: any, schem: any): any
	local there = from:items()
	local needs = schem:requirements()
	local out = ItemSeq.new()
	local capacity = Num.toInt(Num.f32(from.planet.launchCapacityMultiplier * schem:findCore().itemCapacity))
	if not to:allowLaunchLoadout() then
		if value ~= nil then
			refuse(`what a launch to {to:name()} takes along is the sector's to say`)
		end
		if to.preset ~= nil then
			for _, stack in to.preset.generator.map:rules().loadout do
				if stack.item:isOnPlanet(from.planet) then
					out:add(stack.item, stack.amount)
				end
			end
		end
	elseif value == nil then
		for _, item in Vars.content:items() do
			out:set(item, Mathf.clampInt(there:get(item) - needs:get(item), 0, capacity))
		end
	else
		if type(value) ~= "table" then
			refuse("items is a table of amounts by item")
		end
		local left = table.clone(value)
		for _, item in Vars.content:items() do
			local amount = left[item.name]
			if amount == nil then
				continue
			end
			left[item.name] = nil
			if Plain.int(`{item.name} in items`, amount) < 0 or amount > capacity then
				refuse(`{item.name} in items is 0 to {capacity}`)
			elseif amount > 0 and not OwnedCampaign.takesItem(from, item) then
				refuse(`{item.name} isn't known on {from.planet.name}`)
			end
			out:set(item, amount)
		end
		if next(left) ~= nil then
			refuse("items has something that is no item")
		end
	end
	return out
end

-- What a launch to this sector would come from: nil for the one that is free. Refuses one that can't be reached.
local function launcherOf(sector: any): any?
	local dialog = planetDialog()
	if not dialog:selectable(sector.planet) or not dialog:canSelect(sector) or dialog:isLocked(sector) then
		refuse(`{sector:name()} can't be reached yet`)
	elseif dialog:hasNoCandidate(sector) then
		refuse(`no sector can launch to {sector:name()}`)
	end
	return dialog:findLauncher(sector)
end

-- Refuses a sector whose map isn't among the game's files here. Upstream's are always there.
local function checkMap(sector: any)
	local map = if sector.preset == nil then nil else sector.preset.generator.map
	if map ~= nil and not map.file:exists() then
		refuse(`the game's file {map.file:path()} isn't here: useFiles gives it`)
	end
end

-- PlanetDialog.playSelected(), with what LaunchLoadoutDialog asks.
local function play(self: Campaign, sector: any, loadout: any, items: any)
	if sector:isBeingPlayed() then
		refuse(`{sector:name()} is being played`)
	end
	checkMap(sector)
	if sector:hasBase() then
		if loadout ~= nil or items ~= nil then
			refuse(`{sector:name()} has a base: nothing is launched there`)
		end
		self.hooks.travel(function()
			go(self, nil, sector)
		end)
		return
	end
	local from, universe = launcherOf(sector), Vars.universe
	if from == nil then
		if loadout ~= nil or items ~= nil then
			refuse(`no sector launches to {sector:name()}, so it comes with a core alone`)
		end
		self.hooks.travel(function()
			-- clear loadout information, so only the basic loadout gets used
			universe:clearLoadoutInfo()
			go(self, nil, sector)
		end)
		return
	end

	local best = from.info.bestCoreType
	local core = if sector:allowLaunchSchematics() and CoreBlock.instanceOf(best) then best else from.planet.defaultCore
	if loadout ~= nil and not sector:allowLaunchSchematics() then
		refuse(`a launch to {sector:name()} brings a {core.name}`)
	end
	local schem = loadoutOf(self, loadout, from, core)
	local resources = resourcesOf(items, from, sector, schem)
	local total = schem:requirements():copy()
	resources:each(function(item: any, amount: number)
		total:add(item, amount)
	end)
	if not from:items():has(total) then
		refuse(`{from:name()} hasn't the items for this launch`)
	end
	self.hooks.travel(function()
		universe:updateLaunchResources(resources)
		universe:updateLoadout(core, schem)
		from:removeItems(schem:requirements())
		from:removeItems(resources)
		Events.fire(EventType.SectorLaunchLoadoutEvent.new(sector, from, schem))
		go(self, from, sector)
	end)
end

--#endregion
--#region research

-- The content's place in the tree of the planet that is played, or else in another of the campaign's.
local function nodeOf(self: Campaign, content: any): any
	local current, found = Vars.state:getPlanet(), nil
	for _, node in content.techNodes do
		if inTree(self, node) then
			if node:isNowhere() then
				refuse(`{content.name} isn't in this game`)
			elseif current ~= nil and rawequal(current.techTree, node.rootNode or node) then
				return node
			end
			found = found or node
		end
	end
	return found or refuse(`{content.name} has no place in this campaign's tech tree`)
end

-- Pays for a node what the bases have, and unlocks it once that is all: ResearchDialog's spend, without its tables.
local function research(self: Campaign, content: any)
	local ResearchDialog = (require :: any)("../core/ui/dialogs/ResearchDialog")
	local node = nodeOf(self, content)
	local root = node.rootNode or node
	local current = Vars.state:getPlanet()
	if root.requiresUnlock and root.content:locked() and not (current ~= nil and rawequal(current.techTree, root)) then
		refuse(`the tech tree of {content.name} isn't open yet`)
	elseif content:isUnlocked() then
		refuse(`{content.name} is researched already`)
	end
	local dialog: any = setmetatable({
		lastNode = root,
		rootPlanets = Seq.new(),
		itemDisplay = mute(),
		checkNodes = function() end,
		treeLayout = function() end,
		checkMargin = function() end,
	}, { __index = ResearchDialog })
	dialog:rebuildItems()
	-- The dialog shows a node only below one that is unlocked.
	if (node.parent ~= nil and node.parent.content:locked()) or not dialog:selectable(node) then
		refuse(`{content.name} can't be researched yet`)
	end
	local payable = #node.requirements == 0
	for i, stack in node.requirements do
		payable = payable or (node.finishedRequirements[i].amount < stack.amount and dialog.items:has(stack.item))
	end
	if not payable then
		refuse(`no base has the items that {content.name} still needs`)
	end
	local view = setmetatable({ dialog = dialog, rebuild = function() end }, { __index = ResearchDialog.View })
	local scene = Core.scene
	Core.scene = mute()
	local ok, err = pcall(view.spend, view, node)
	Core.scene = scene
	if not ok then
		error(err, 0)
	end
end

-- Control.checkAutoUnlocks(), for the campaign's planets: unlocks what has no requirements and no locked parents.
local function checkAutoUnlocks(self: Campaign)
	for _, node in TechTree.all do
		if
			not node.content:isUnlocked()
			and inTree(self, node)
			and (node.parent == nil or node.parent.content:isUnlocked())
			and #node.requirements == 0
			and not node.objectives:containsBoolf(function(objective: any): boolean
				return not objective:complete()
			end)
		then
			node.content:unlock()
		end
	end
end

--#endregion
--#region the host's listeners

local function save(self: Campaign)
	local slot = self.saves:getCurrent()
	if slot ~= nil and Vars.state:isGame() then
		slot:save()
	end
end

-- What core/Control listens to on the host's machine.
local function listen(self: Campaign)
	Events.on(EventType.UnlockEvent, function(e: any)
		-- The clients are told of it (Logic.researched), and lose it again with the next rules that all are sent if it isn't in them. A host
		-- upstream has it nevertheless, but here the owner is a client as well.
		Vars.state.rules.researched:add(e.content)
		self.hooks.push({ type = "unlocked", tick = self.hooks.now(), content = e.content.name })
		checkAutoUnlocks(self)
	end)
	Events.on(EventType.ResearchEvent, function(e: any)
		self.hooks.push({ type = "researched", tick = self.hooks.now(), content = e.content.name })
	end)
	Events.on(EventType.SectorCaptureEvent, function(e: any)
		tell(self, "sectorCaptured", e.sector, { first = e.initialCapture })
		Core.app:post(function()
			checkAutoUnlocks(self)
			-- Logic.sectorCapture() does this itself where there is a player.
			if rawequal(Vars.state:getSector(), e.sector) then
				self.saves:saveSector(e.sector)
			end
		end)
	end)
	Events.on(EventType.GameOverEvent, function(e: any)
		local state = Vars.state
		if not state:isCampaign() then
			return
		end
		state.stats.wavesLasted = state.wave
		-- Call.gameOver() also runs here, where there is no player to show it to.
		Vars.net:send({ call = "gameOver", winner = e.winner }, true)
		-- save gameover state immediately
		save(self)
		-- What it had to be done there is over, for whoever is in it and whoever joins.
		state.markers:clear();
		(require :: any)("../core/gen/Call").clearObjectives()
		self.lostAt = self.hooks.now()
		tell(self, "sectorLost", state:getSector(), { wave = state.wave })
	end)
	Events.on(EventType.SectorInvasionEvent, function(e: any)
		tell(self, "sectorInvaded", e.sector)
		if self.news ~= nil then
			self.news:invasion(e.sector)
		end
	end)
	Events.on(EventType.SectorLaunchEvent, function()
		self.launched = true
	end)
	Events.on(EventType.SaveWriteEvent, function()
		local state = Vars.state
		if state:isCampaign() then
			state:getPlanet():saveStats()
			self.marks[state:getSector()] = `{self.hooks.now()} {state.updateId}`
		end
	end)
	Events.run(EventType.Trigger.newGame, function()
		local sector = Vars.state:getSector()
		if sector ~= nil and sector.info.importRateCache ~= nil then
			sector.info:refreshImportRates(sector.planet)
		end
	end)
end

--#endregion

-- Makes the campaign that the world's game will be. Whoever calls this collects its listeners. planets are those whose
-- names were given, or nil for all. Then start() it.
function Campaign.new(planets: { any }?, hooks: Hooks): Campaign
	local all = campaignPlanets()
	for _, planet in planets or {} :: { any } do
		if table.find(all, planet) == nil then
			fail(`{planet.name} has no campaign`)
		end
	end
	-- A new campaign begins on the first of them.
	local chosen: { any } = table.clone(planets or all)
	local trees = {}
	for _, planet in chosen do
		trees[planet.techTree] = true
	end

	local previous = FileSystem.current
	local files = FileSystem.memory()
	files.resource, files.hasResource = previous.resource, previous.hasResource
	local self: Campaign = {
		planets = chosen,
		trees = trees,
		hooks = hooks,
		news = nil,
		control = nil :: any,
		saves = nil :: any,
		schematics = nil :: any,
		aside = {},
		marks = {},
		launched = false,
		lostAt = 0,
		files = files,
		before = {
			files = previous,
			core = { assets = Core.assets },
			vars = { ui = Vars.ui, disableSave = Vars.disableSave },
		},
	}
	FileSystem.current = files
	-- What Control and Saves show and load: a server shows nothing.
	Vars.ui = mute({
		loadAnd = function(_: any, load: () -> ())
			load()
		end,
		planet = mute(),
		-- What the server says to everyone, it says here as well (NetClient.sendMessage).
		chatfrag = mute(),
	})
	Core.assets = mute({
		isLoaded = function(): boolean
			return false
		end,
	})
	-- When to save is the host's to say.
	Vars.disableSave = true

	local saves = (require :: any)("../core/game/Saves").new()
	local schematics = (require :: any)("../core/game/Schematics").new()
	self.saves, self.schematics = saves, schematics
	-- Control without its constructor, which is for the machine of someone who plays: its listeners, its sound, its input.
	self.control = setmetatable({ saves = saves }, { __index = (require :: any)("../core/core/Control") })
	listen(self)
	return self
end

-- Where a campaign goes on: the sector that was played last, another base if that one is lost, or where it all begins.
local function lastSector(self: Campaign): any
	local slot = self.saves:getLastSector()
	local noted = if slot == nil then nil else slot:getSector()
	if noted ~= nil then
		-- In Mindustry's own exports the save is that of the last landing, and the planet knows what was played since.
		local last = noted.planet:getLastSector()
		if last:hasBase() then
			return last
		elseif noted:hasBase() then
			return noted
		end
	end
	for _, planet in self.planets do
		local sector = planet:getLastSector()
		if sector:hasBase() then
			return sector
		end
	end
	for _, planet in self.planets do
		local base = planet.sectors:find(function(sector: any): boolean
			return sector:hasBase()
		end)
		if base ~= nil then
			return base
		end
	end
	return self.planets[1]:getStartSector()
end

-- Reads the state and begins on a sector of it.
function Campaign.start(self: Campaign, options: Options)
	if Vars.bases.parts.size == 0 then
		fail("a campaign needs the game's files, basepartnames, baseparts/ and maps/: give them to useFiles first")
	end
	Vars.saveDirectory:mkdirs()
	if options.state ~= nil then
		self.aside = State.read(options.state, function(name: string): boolean
			local planet = Vars.content:getByName(ContentType.planet, name)
			return planet ~= nil and table.find(self.planets, planet) ~= nil
		end)
	end
	readContent(function(content: any): boolean
		return has(self, content)
	end)
	local universe = Vars.universe
	universe.secondsField, universe.turnField = Core.settings:getInt("utimei"), Core.settings:getInt("turn")
	universe.lastLoadout = nil

	self.saves:load()
	local written = #Vars.saveDirectory:list()
	if self.saves:getSaveSlots().size ~= written then
		fail("a save in the campaign's state can't be read")
	end
	self.schematics:load()
	checkAutoUnlocks(self)

	-- A stranger's save can say that it is of any size. (Campaign.close takes this away again.)
	local world = Vars.world
	local resize = world.resize
	world.resize = function(this: any, width: number, height: number): any
		if width < 1 or height < 1 or width > Files.MAX_SIZE or height > Files.MAX_SIZE then
			fail(`a sector's map is {width} by {height}, and its sides are 1 to {Files.MAX_SIZE}`)
		end
		return resize(this, width, height)
	end

	local ok, err: any = pcall(function()
		local sector = if options.sector == nil then lastSector(self) else sectorOf(self, options.sector)
		play(self, sector, nil, nil)
	end)
	if not ok then
		local why = Plain.refused(err)
		if why ~= nil then
			fail(why)
		end
		error(err, 0)
	end
	self.news = OwnerNews.new(self.planets, function(content: any): boolean
		return has(self, content)
	end, function(node: any): boolean
		return inTree(self, node)
	end)
end

-- Tells its owners' clients what has changed. The world calls it after update().
function Campaign.tell(self: Campaign, connections: { any })
	if self.news ~= nil then
		self.news:update(connections)
	end
end

local LOST_TICKS = 60 * 4

-- What core/Control does each frame on the host's machine. The world calls it after each of the game's.
function Campaign.update(self: Campaign, owners: { any })
	local state = Vars.state
	if not state:isCampaign() then
		return
	end
	if state.gameOver then
		-- Upstream's host stops a sector that is lost as GameOverDialog comes, three seconds after (Control.update).
		-- A client counts them itself, and only while the game goes on: so there is a second more for one that is late.
		if state:isPlaying() and self.hooks.now() - self.lostAt >= LOST_TICKS then
			state:set(GameState.State.paused)
		end
		return
	end
	if not state:isPaused() then
		-- how long it has been played
		self.saves:update()
	end
	-- unlock core items
	local core = state.rules.defaultTeam:core()
	if core ~= nil then
		core.items:each(function(item: any, _: number)
			if item:locked() and has(self, item) then
				item:unlock()
			end
		end)
	end
	-- CoreBlock.playerSpawn() unlocks what the machine's own player comes as.
	for _, player in owners do
		if not player:dead() and player.unit.spawnedByCore and player.unit.type:locked() then
			player.unit.type:unlock()
		end
	end
end

-- Has rules.researched, which every client is sent with the world, leave out what no planet of the campaign has: content
-- can be unlocked from the start.
function Campaign.filter(self: Campaign)
	local researched = Vars.state.rules.researched
	researched.add = function(set: any, content: any): boolean
		return has(self, content) and (ObjectSet :: any).add(set, content)
	end
end

--#region the owner's other choices

-- The player's building of this class. (A block's class and its building's are told apart by the block's.)
local function buildingOf(con: any, value: any, class: any, what: string): any
	local at = Plain.point("build", value)
	local build = Vars.world:build(at.x, at.y)
	if build == nil or not class.instanceOf(build.block) then
		refuse(`build: no {what} is there`)
	elseif build.team ~= con.player.team then
		refuse(`build: this {what} isn't the player's`)
	end
	return build
end

-- LaunchPad's configuration.
local function launchPadDestination(self: Campaign, con: any, build: any, to: any)
	local LaunchPad = (require :: any)("../core/world/blocks/campaign/LaunchPad")
	buildingOf(con, build, LaunchPad, "launch pad")
	local other = sectorOf(self, to)
	local dialog, info = planetDialog(), Vars.state:getSector().info
	dialog.mode, dialog.launchSector =
		(require :: any)("../core/ui/dialogs/PlanetDialog").Mode.select, Vars.state:getSector()
	if not dialog:canSelect(other) then
		refuse(`a launch pad can't send to {other:name()}`)
	end
	local previous = info.destination
	info.destination = other
	Vars.state:getSector():saveInfo()
	if previous ~= nil then
		previous.info:refreshImportRates(Vars.state:getPlanet())
	end
end

-- The button on a landing pad that has every other sector send its item here.
local function redirectExports(_self: Campaign, con: any, value: any)
	local LandingPad = (require :: any)("../core/world/blocks/campaign/LandingPad")
	local build = buildingOf(con, value, LandingPad, "landing pad")
	local here, planet, found = Vars.state:getSector(), Vars.state:getPlanet(), false
	if build.configField == nil then
		refuse("the landing pad has no item set")
	end
	for _, sector in planet.sectors do
		if build:canRedirectExports(sector) then
			sector.info.destination = here
			sector:saveInfo()
			found = true
		end
	end
	if not found then
		refuse(`no other sector sends {build.configField.name} elsewhere`)
	end
	here.info:refreshImportRates(planet)
end

-- Accelerator's configuration, without the time its launch takes to watch.
local function accelerate(self: Campaign, con: any, value: any, to: any)
	local Accelerator = (require :: any)("../core/world/blocks/campaign/Accelerator")
	local build = buildingOf(con, value, Accelerator, "accelerator")
	if not build:canLaunch() then
		refuse("the accelerator isn't ready to launch")
	end
	local from, sector = Vars.state:getSector(), sectorOf(self, to)
	local dialog = planetDialog()
	dialog.mode, dialog.launchSector = (require :: any)("../core/ui/dialogs/PlanetDialog").Mode.planetLaunch, from
	local candidates = build.block.launchCandidates or from.planet.launchCandidates
	dialog.launchCandidates = candidates
	if not dialog:selectable(sector.planet) or not dialog:canSelect(sector) or dialog:isLocked(sector) then
		refuse(`the accelerator can't launch to {sector:name()}`)
	end
	checkMap(sector)
	if candidates.size == 1 then
		-- What the dialog unlocks as it opens.
		local next_ = candidates:first()
		local preset = next_.sectors:get(next_.startSector).preset
		if preset ~= nil then
			preset:unlock()
		end
	end

	build:consume()
	local resources = ItemSeq.new()
	resources:add(build.items)
	build.items:clear()
	build.power.graph:useBatteries(build.block.powerBufferRequirement)
	build.progressField = 0
	Events.fire(EventType.Trigger.acceleratorUse)

	self.hooks.travel(function()
		sector.planet.unlockedOnLand:each(function(content: any)
			content:unlock()
		end)
		local universe = Vars.universe
		universe:clearLoadoutInfo()
		universe:updateLaunchResources(resources)
		universe:updateLoadout(build.block.launchBlock)
		go(self, nil, sector)
	end)
end

-- PlanetDialog.abandonSectorConfirm().
local function abandon(_self: Campaign, sector: any)
	if not sector:hasBase() or (sector:isBeingPlayed() and Vars.state.gameOver) then
		refuse(`{sector:name()} has no base`)
	elseif sector:isBeingPlayed() then
		for _, core in Vars.state.rules.defaultTeam:cores():copy() do
			core:kill()
		end
	else
		sector.info.items:clear()
		sector.info.hasCore = false
		sector.info.production:clear()
		sector:saveInfo()
	end
end

-- The text field of upstream's rename button takes this many letters.
local MAX_NAME = 32

local function rename(sector: any, value: any)
	local name = Plain.text("name", value)
	if (utf8.len(name) :: number) > MAX_NAME or string.find(name, "%S") == nil or string.find(name, "%c") ~= nil then
		refuse(`name is a text of 1 to {MAX_NAME} letters`)
	elseif sector.save == nil then
		refuse(`{sector:name()} was never played`)
	end
	sector:setName(name)
end

-- PlanetDialog's pickIcon: one of upstream's icons for it, or some content's, or none.
local function setIcon(self: Campaign, sector: any, value: any)
	if sector.save == nil then
		refuse(`{sector:name()} was never played`)
	end
	local icon: string?, contentIcon: any = nil, nil
	if type(value) == "string" then
		icon = if table.find(Vars.accessibleIcons, value) ~= nil then value else refuse(`no icon "{value}"`)
	elseif value ~= nil then
		local kinds: { [string]: boolean } = {}
		for _, kind in Vars.defaultContentIcons do
			kinds[kind.name] = true
		end
		local kind, name = next(Plain.table_("icon", value, kinds))
		if kind == nil or next(value, kind) ~= nil then
			refuse("icon is one thing")
		end
		contentIcon = Vars.content:getByName((ContentType :: any)[kind :: string], Plain.text("icon", name))
		if
			contentIcon == nil
			or contentIcon:isHidden()
			or not contentIcon:isUnlocked()
			or not has(self, contentIcon)
		then
			refuse(`icon: {name} isn't known`)
		end
	end
	sector.info.icon, sector.info.contentIcon = icon, contentIcon
	sector:saveInfo()
end

local RULES = { "fog", "hideSpawns", "sectorInvasion", "randomWaveAI", "rtsAI", "clearSectorOnLose", "pauseDisabled" }

local function rulesOf(planet: any): CampaignRules
	local out: any = { difficulty = planet.campaignRules.difficulty.name }
	for _, name in RULES do
		out[name] = planet.campaignRules[name]
	end
	return table.freeze(out)
end

-- CampaignRulesDialog: only what it shows for this planet can be set, and it holds from now on.
local function setCampaignRules(self: Campaign, intent: any)
	local Difficulty = (require :: any)("../core/game/Difficulty")
	local keys = { type = true, planet = true, difficulty = true }
	for _, name in RULES do
		keys[name] = true
	end
	local fields = Plain.table_("campaignRules", intent, keys)
	local planet = Vars.state:getPlanet()
	if fields.planet ~= nil then
		planet = Vars.content:getByName(ContentType.planet, Plain.text("planet", fields.planet))
		if planet == nil or table.find(self.planets, planet) == nil then
			refuse(`{fields.planet} isn't in this campaign`)
		end
	end
	local shown: { [string]: boolean } = {
		sectorInvasion = planet.allowSectorInvasion,
		rtsAI = planet.showRtsAIRule,
		clearSectorOnLose = not planet.clearSectorOnLose,
	}
	local values: { [string]: any } = {}
	if fields.difficulty ~= nil then
		for _, one in Difficulty.all do
			if one.name == fields.difficulty then
				values.difficulty = one
			end
		end
		if values.difficulty == nil then
			refuse("difficulty is none of upstream's")
		end
	end
	for _, name in RULES do
		if fields[name] ~= nil then
			values[name] = Plain.boolean(name, fields[name])
			if not planet.allowCampaignRules or shown[name] == false then
				refuse(`{planet.name} has no rule {name}`)
			end
		end
	end
	if not planet.allowCampaignRules then
		refuse(`{planet.name} has no campaign rules`)
	end
	for name, value in values do
		planet.campaignRules[name] = value
	end
	planet:saveRules()
	if rawequal(Vars.state:getPlanet(), planet) then
		planet.campaignRules:apply(planet, Vars.state.rules);
		(require :: any)("../core/gen/Call").setRules(Vars.state.rules)
	end
end

--#endregion

local SKIP = { type = true }

-- Upstream's host has a button for this, which is there when HudFragment.canSkipWave says so.
local function skipWave(_self: Campaign, intent: any)
	Plain.table_("skipWave", intent, SKIP)
	local state = Vars.state
	if not (state.rules.waves and state.rules.waveSending) then
		refuse("no waves can be called here")
	elseif state.enemies ~= 0 or Vars.spawner:isSpawning() then
		refuse("there are still enemies")
	end
	Vars.logic:skipWave()
end

local RESEARCH = { type = true, content = true }
local PLAY = { type = true, sector = true, loadout = true, items = true }
local PAD = { type = true, build = true, sector = true }
local LANDING = { type = true, build = true }
local ABANDON = { type = true, sector = true }
local RENAME = { type = true, sector = true, name = true }
local ICON = { type = true, sector = true, icon = true }
local LOOK = { type = true }

local INTENTS: { [string]: (self: Campaign, intent: any, con: any) -> () } = {
	launchPadDestination = function(self: Campaign, intent: any, con: any)
		local fields = Plain.table_("launchPadDestination", intent, PAD)
		launchPadDestination(self, con, fields.build, fields.sector)
	end,
	redirectExports = function(self: Campaign, intent: any, con: any)
		redirectExports(self, con, Plain.table_("redirectExports", intent, LANDING).build)
	end,
	accelerate = function(self: Campaign, intent: any, con: any)
		local fields = Plain.table_("accelerate", intent, PAD)
		accelerate(self, con, fields.build, fields.sector)
	end,
	abandonSector = function(self: Campaign, intent: any)
		abandon(self, sectorOf(self, Plain.table_("abandonSector", intent, ABANDON).sector))
	end,
	renameSector = function(self: Campaign, intent: any)
		local fields = Plain.table_("renameSector", intent, RENAME)
		rename(sectorOf(self, fields.sector), fields.name)
	end,
	sectorIcon = function(self: Campaign, intent: any)
		local fields = Plain.table_("sectorIcon", intent, ICON)
		setIcon(self, sectorOf(self, fields.sector), fields.icon)
	end,
	lookAtMap = function(self: Campaign, intent: any, con: any)
		Plain.table_("lookAtMap", intent, LOOK)
		if self.news ~= nil then
			self.news:look(con)
		end
	end,
	skipWave = skipWave,
	campaignRules = setCampaignRules,
	research = function(self: Campaign, intent: any)
		local name = Plain.text("content", Plain.table_("research", intent, RESEARCH).content)
		local found: any
		unlockable(function(content: any)
			if found == nil and content.name == name and content.techNode ~= nil then
				found = content
			end
		end)
		research(self, found or refuse(`no content "{name}" to research`))
	end,
	playSector = function(self: Campaign, intent: any)
		local fields = Plain.table_("playSector", intent, PLAY)
		play(self, sectorOf(self, fields.sector), fields.loadout, fields.items)
	end,
}

-- Whether this is an intent that is the owner's.
function Campaign.takes(kind: any): boolean
	return type(kind) == "string" and INTENTS[kind] ~= nil
end

-- How long the owner's client shows why something was refused, in seconds.
local NOTICE_SECONDS = 5

-- The owner's screen has closed by then, so their client shows them why nothing came of it.
local function tellWhy(con: any, intent: any, thrown: any)
	if intent.type == "renameSector" and intent.name == nil then
		-- A place's server asks this in the owner's name, to have them told what the sector is called.
		return
	end
	local why = Plain.refused(thrown) or "the game failed to do this"
	con:send({ call = "infoToast", message = `The server refused this: {why}.`, duration = NOTICE_SECONDS }, true)
end

-- Does what the owner asks, or refuses it (Plain.refuse), and then their client says why.
function Campaign.apply(self: Campaign, con: any, intent: any)
	if not con.owner then
		refuse("only the campaign's owner can do this")
	end
	local ok, err = (pcall :: any)(INTENTS[intent.type], self, intent, con)
	if self.news ~= nil then
		if ok then
			self.news:soon()
		else
			self.news:again(con)
		end
	end
	if not ok then
		tellWhy(con, intent, err)
		error(err, 0)
	end
end

-- Has run save the sector that is played, and then what State.gather gives. run returns the slot whose file is still the one before, if there is one.
-- Nothing in it rests (Threads.rest): the sector and what is researched would be of two ticks if a host went on with the game in between.
local function gatherNow(self: Campaign, run: (self: Campaign) -> any): (later: { [string]: buffer }?) -> buffer
	local ok, err = (pcall :: any)(function()
		local waits = run(self)
		for _, slot in self.saves:getSaveSlots() do
			if slot ~= waits then
				slot:settle()
			end
		end
	end)
	if not ok then
		-- With what was at the bottom of it: the save's own errors only say which part they were in.
		local thrown = Throwable.of(err :: any)
		local why, cause = thrown:toString(), thrown.cause
		while cause ~= nil do
			why ..= `, caused by {cause:toString()}`
			cause = cause.cause
		end
		fail(`the sector can't be saved: {why}`)
	end
	-- Upstream keeps the clock every ten seconds.
	Core.settings:putInt("utimei", Vars.universe.secondsField)
	Core.settings:putInt("turn", Vars.universe.turnField)
	return State.gather(self.aside)
end

local function gather(self: Campaign, run: (self: Campaign) -> any): (later: { [string]: buffer }?) -> buffer
	return Threads.restingBy(nil, function(): any
		return gatherNow(self, run)
	end)
end

-- What capture() has the less to do for, over some ticks: it rests on the way (Threads.rest), and the world may go on. Returns capture's options.
function Campaign.ahead(self: Campaign): any
	-- What a sector that was left before has yet to have in its file. It is deflated first.
	local slots = {}
	for _, slot in self.saves:getSaveSlots() do
		table.insert(slots, slot)
	end
	for _, slot in slots do
		if slot ~= self.saves:getCurrent() then
			slot:settle()
		end
	end
	return SaveAhead.write()
end

-- The whole campaign as one buffer.
function Campaign.save(self: Campaign): buffer
	return gather(self, save)()
end

-- The same, by the function that this returns, which can be called whenever its caller likes, also when the world has gone on or is gone: it is the
-- campaign as it is now. The sector's file is still the one before, until somebody needs it (SaveSlot.settle) or it is saved again.
-- options: what ahead() gave, or nil.
function Campaign.capture(self: Campaign, options: any?): () -> buffer
	local raw: buffer?, name: string = nil, ""
	local write = gather(self, function(): any
		local slot = self.saves:getCurrent()
		if slot == nil or not Vars.state:isGame() then
			return nil
		end
		raw, name = slot:capture(options), slot.file:name()
		return slot
	end)
	return function(): buffer
		return write(if raw ~= nil then { [name] = Zlib.deflate(raw) } else nil)
	end
end

local function sectorStatus(sector: any): SectorStatus
	local info, played = sector.info, sector:isBeingPlayed()
	local state = Vars.state
	local winWave = if played then state.rules.winWave else info.winWave
	local out: any = plainSector(sector)
	out.preset = if sector.preset == nil then nil else sector.preset.name
	out.hasBase, out.captured, out.attacked = sector:hasBase(), sector:isCaptured(), sector:isAttacked()
	out.everCaptured = out.captured or info.wasCaptured
	out.wave = if played then state.wave else info.wave
	out.winWave = if winWave > 0 then winWave else nil
	out.items = amounts(sector:items())
	out.destination = if info.destination == nil then nil else table.freeze(plainSector(info.destination))
	local exports: Amounts = {}
	for _, item in Vars.content:items() do
		if info:hasExport(item) then
			exports[item.name] = info:getExport(item)
		end
	end
	out.exports = table.freeze(exports)
	return table.freeze(out)
end

function Campaign.status(self: Campaign): Status
	local planets: { string }, sectors: { SectorStatus }, rules = {}, {}, {}
	for i, planet in self.planets do
		planets[i] = planet.name
		rules[planet.name] = rulesOf(planet)
		for _, sector in planet.sectors do
			if sector.save ~= nil then
				table.insert(sectors, sectorStatus(sector))
			end
		end
	end
	local researched: { string }, paid: { [string]: Amounts } = {}, {}
	unlockable(function(content: any)
		if content.techNode == nil or not has(self, content) then
			return
		elseif content:isUnlocked() then
			table.insert(researched, content.name)
			return
		end
		local some: Amounts = {}
		for _, stack in content.techNode.finishedRequirements do
			if stack.amount > 0 then
				some[stack.item.name] = stack.amount
			end
		end
		if next(some) ~= nil then
			paid[content.name] = table.freeze(some)
		end
	end)
	return table.freeze({
		planets = table.freeze(planets),
		sector = sectorStatus(Vars.state:getSector()),
		lost = Vars.state.gameOver,
		sectors = table.freeze(sectors),
		researched = table.freeze(researched),
		paid = table.freeze(paid),
		seconds = Vars.universe.secondsField,
		turn = Vars.universe.turnField,
		rules = table.freeze(rules),
	})
end

-- Writes what the world's hash has of the campaign beside the sector that is played.
function Campaign.write(self: Campaign, out: any)
	local universe = Vars.universe
	out:i(universe.secondsField)
	out:f(universe.secondCounter)
	out:i(universe.turnField)
	out:f(universe.turnCounter)
	unlockable(function(content: any)
		out:bool(content.unlocked)
	end)
	for _, node in TechTree.all do
		for _, stack in node.finishedRequirements do
			out:i(stack.amount)
		end
	end
	for _, planet in self.planets do
		out:str(JsonIO.write(planet.campaignRules))
		out:str(JsonIO.write(planet.campaignStats))
		for _, sector in planet.sectors do
			if sector.save ~= nil then
				out:i(sector.id)
				out:str(self.marks[sector] or "")
				out:str(JsonIO.write(sector.info))
			end
		end
	end
end

-- Puts back all that a campaign changes beyond the game's own state.
function Campaign.close(self: Campaign)
	Vars.world.resize = nil
	Core.settings:clear()
	readContent(function(): boolean
		return true
	end)
	Vars.universe:clearLoadoutInfo()
	Vars.ui, Vars.disableSave = self.before.vars.ui, self.before.vars.disableSave
	Core.assets = self.before.core.assets
	FileSystem.current = self.before.files
end

return table.freeze(Campaign)
