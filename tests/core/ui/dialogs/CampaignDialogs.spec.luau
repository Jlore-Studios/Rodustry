--!strict
-- Rodustry: original file (GPL-3.0).
-- The campaign's dialogs against upstream's: tools/extract/VectorsGameScreens.java's cases, each played step by step.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local dialogs = require("../../../editordialogs")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local scenes = require("../../../scenes")
local screens = require("../../../screens")
local Blocks = require("../../../../src/core/content/Blocks") :: any
local CampaignCompleteDialog = require("../../../../src/core/ui/dialogs/CampaignCompleteDialog")
local CampaignRules = require("../../../../src/core/game/CampaignRules")
local CampaignRulesDialog = require("../../../../src/core/ui/dialogs/CampaignRulesDialog")
local Core = require("../../../../src/core/arc/Core")
local FileMapGenerator = require("../../../../src/core/maps/generators/FileMapGenerator")
local GameState = require("../../../../src/core/core/GameState")
local Groups = require("../../../../src/core/gen/Groups")
local ItemSeq = require("../../../../src/core/type/ItemSeq")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items = require("../../../../src/core/content/Items") :: any
local JsonIO = require("../../../../src/core/io/JsonIO")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local LaunchLoadoutDialog = require("../../../../src/core/ui/dialogs/LaunchLoadoutDialog")
local LoadoutDialog = require("../../../../src/core/ui/dialogs/LoadoutDialog")
local Loadouts = require("../../../../src/core/content/Loadouts") :: any
local Map = require("../../../../src/core/maps/Map")
local Obj = require("../../../../src/core/java/Obj")
local ObjectSet = require("../../../../src/core/arc/struct/ObjectSet")
local PlanetDialog = require("../../../../src/core/ui/dialogs/PlanetDialog") :: any
local PlanetGrid = require("../../../../src/core/graphics/g3d/PlanetGrid")
local Planets = require("../../../../src/core/content/Planets") :: any
local Schematics = require("../../../../src/core/game/Schematics")
local Scene = require("../../../../src/core/arc/scene/Scene")
local Sector = require("../../../../src/core/type/Sector")
local SectorSelectDialog = require("../../../../src/core/ui/dialogs/SectorSelectDialog")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Settings = require("../../../../src/core/arc/Settings")
local StringMap = require("../../../../src/core/arc/struct/StringMap")
local Tex = require("../../../../src/core/gen/Tex")
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local UI = require("../../../../src/core/core/UI") :: any
local Universe = require("../../../../src/core/game/Universe")
local Vars = require("../../../../src/core/Vars")

local STATES = { "paused", "playing", "menu" }

local vectors = json.decode(fs.readFile("data/upstream/vectors/campaign-dialogs.json"))
local vars = Vars :: any

local function tell(...: any)
	for i = 1, select("#", ...) do
		dialogs.tell(tostring((select(i, ...))))
	end
end

-- Runs with the interface and the planets as the recorder has them. The dump's planets have no sectors of the port's.
local function hosted(run: (server: { on: boolean }) -> ())
	local undo: { () -> () } = {}
	local function set(object: any, field: string, value: any)
		local was = object[field]
		table.insert(undo, function()
			object[field] = was
		end)
		object[field] = value
	end
	local ok, e = pcall(dialogs.hosted, vectors, function()
		Groups.init()
		local settings: any = Settings.new()
		settings:setJson((JsonIO :: any).json)
		Core.settings = settings
		vars.customMapDirectory = {
			child = function(_: any, name: string): any
				return { name = name }
			end,
		}
		local net = { on = false }
		vars.net = {
			server = function(): boolean
				return net.on
			end,
			client = function(): boolean
				return false
			end,
			active = function(): boolean
				return net.on
			end,
			send = function(_: any, packet: any, reliable: boolean)
				tell("sends", packet.rules == Vars.state.rules, reliable)
			end,
		}
		vars.ui = setmetatable({
			paused = {
				runExitSave = function()
					tell("exits")
				end,
			},
		}, UI)
		for _, planet in Vars.content:planets() do
			set(planet, "localizedName", planet.name)
		end
		for planet, size in { [Planets.serpulo] = 3, [Planets.erekir] = 2 } :: { [any]: number } do
			local sectors = Seq.new()
			for _, tile in PlanetGrid.create(size).tiles do
				sectors:add(Sector.new(planet, tile))
			end
			set(planet, "sectors", sectors)
			set(planet, "campaignRules", CampaignRules.new())
			set(planet, "allowSectorInvasion", planet.allowSectorInvasion)
			set(planet, "showRtsAIRule", planet.showRtsAIRule)
		end
		for _, item in Vars.content:items() do
			set(item, "alwaysUnlocked", item.id % 2 == 0)
			set(item, "shownPlanets", ObjectSet.new())
		end
		for _, s in Vars.content:sectors() do
			set(s, "localizedName", (if s.id % 3 == 0 then "aBc " else "Mx ") .. s.id)
			set(s, "uiIcon", (Core.atlas :: any):find("sector-" .. s.name))
		end
		Items.beryllium.shownPlanets:add(Planets.erekir)
		set(Items.graphite, "hidden", false)
		run(net)
	end, vectors.bundle)
	for i = #undo, 1, -1 do
		undo[i]()
	end
	PlanetDialog.debugSelect = false
	if not ok then
		error(e, 0)
	end
end

local function rulesOf(rules: any)
	tell(rules.difficulty.name, rules.fog, rules.hideSpawns, rules.sectorInvasion, rules.randomWaveAI)
	tell(rules.rtsAI, rules.clearSectorOnLose, rules.pauseDisabled)
end

local function preset(loadout: boolean, description: string?, rules: string): any
	local out: any = {
		localizedName = "abc",
		requireUnlock = true,
		overrideLaunchDefaults = true,
		allowLaunchLoadout = loadout,
		allowLaunchSchematics = false,
		description = description,
	}
	out.generator = FileMapGenerator.new(Map.new(StringMap.of("rules", rules)), out)
	return out
end

return keep({ Core, Vars }, {
	["what to take is picked as Java does"] = function()
		hosted(function()
			Items.graphite.hidden = true
			local stacks = Seq.new()
			local d: any
			local function resets()
				tell("resets")
			end
			local function updates()
				tell("updates")
			end
			local typed = { "0", "4000", "4001", "17", "", "99999999999" }
			dialogs.play(vectors.cases.loadout, typed, function()
				d = LoadoutDialog.new()
			end, {
				stacks = function(v)
					stacks:clear()
					if v == 2 then
						stacks:add(ItemStack.new(Items.copper, 1000))
						stacks:add(ItemStack.new(Items.lead, 2000))
						stacks:add(ItemStack.new(Items.metaglass, 5000))
						stacks:add(ItemStack.new(Items.sand, 1))
					elseif v == 1 then
						stacks:add(ItemStack.new(Items.metaglass, 1950))
						stacks:add(ItemStack.new(Items.copper, 950))
						stacks:add(ItemStack.new(Items.lead, 0))
						stacks:add(ItemStack.new(Items.titanium, 150))
					end
				end,
				total = function(v)
					local total = nil
					if v ~= 0 then
						total = ItemSeq.new(ItemStack.list(Items.copper, 9000, Items.lead, 170))
						total:remove(Items.metaglass, 5)
					end
					d:showStacks(
						4000,
						total,
						stacks,
						function(i: any): boolean
							return i.id < 5
						end,
						function()
							resets()
							stacks:clear()
							stacks:add(ItemStack.new(Items.sand, 40))
						end,
						updates,
						function()
							tell("hides")
						end
					)
				end,
				plain = function(v)
					d:showStacks(v, stacks, function(i: any): boolean
						return i.id < 2
					end, resets, updates, nil)
				end,
				again = function()
					d:show()
				end,
				tell = function()
					for _, s in stacks do
						tell(s.item.name, s.amount)
					end
				end,
				char = function(v)
					tell(Core.scene:keyTyped(v))
				end,
				key = function(v)
					tell(Core.scene:keyDown(if v > 0 then KeyCode.escape else KeyCode.a))
				end,
				mobile = function(v)
					vars.mobile = v > 0
				end,
			})
		end)
	end,

	["a planet's rules are picked, kept and sent as Java does"] = function()
		hosted(function(net)
			local planets = { Planets.serpulo, Planets.erekir }
			local d: any
			dialogs.play(vectors.cases.rules, {}, function()
				d = CampaignRulesDialog.new()
			end, {
				show = function(v)
					d:showPlanet(planets[v + 1])
				end,
				hidden = function()
					d:show()
					d:hide()
				end,
				tall = function(v)
					Core.scene:resize(scenes.screen.width, v)
				end,
				invasion = function(v)
					Planets.erekir.allowSectorInvasion = v > 0
				end,
				rts = function(v)
					Planets.erekir.showRtsAIRule = v > 0
				end,
				server = function(v)
					net.on = v > 0
				end,
				game = function(v)
					vars.state = GameState.new()
					Vars.state.rules.attackMode = true
					if v < 2 then
						Vars.state.rules.sector = planets[v + 1].sectors:get(0)
					elseif v == 2 then
						Vars.state.rules.planet = Planets.serpulo
					end
					if v ~= 3 then
						Vars.state:set(GameState.State.playing)
					end
				end,
				tell = function(v)
					local planet = planets[v + 1]
					rulesOf(planet.campaignRules)
					local rules = Vars.state.rules
					local team = rules.teams:get(rules.waveTeam)
					tell(rules.fog, rules.staticFog, rules.hideSpawns, rules.randomWaveAI, rules.pauseDisabled)
					tell(
						team.rtsAi,
						screens.bits(
							rules.objectiveTimerMultiplier,
							team.blockHealthMultiplier,
							team.unitCostMultiplier
						)
					)
					local had = planet.campaignRules
					planet.campaignRules = CampaignRules.new()
					planet:loadRules()
					rulesOf(planet.campaignRules)
					planet.campaignRules = had
				end,
			})
		end)
	end,

	["a campaign's end is told as Java does"] = function()
		hosted(function()
			local d: any
			dialogs.play(vectors.cases.complete, {}, function()
				d = CampaignCompleteDialog.new()
			end, {
				saves = function(v)
					for i, played in { 123456789, 98765, 4000000123, 59999 } do
						Planets.erekir.sectors:get((i - 1) * 3).save = if i <= v
							then { meta = { timePlayed = played } }
							else nil
					end
				end,
				show = function(v)
					d:showPlanet(if v > 0 then Planets.erekir else Planets.serpulo)
				end,
				state = function(v)
					Vars.state:set(GameState.State[STATES[v + 1]])
				end,
				tell = function()
					tell(Vars.state:getState().name)
				end,
			})
		end)
	end,

	["a sector is found by its name as Java does"] = function()
		hosted(function()
			local d: any
			local typed = { "", "aB", "12", "MX", "zz", "GROUNDZ", "MX 6", "sector-", "." }
			dialogs.play(vectors.cases.sectors, typed, function()
				d = SectorSelectDialog.new()
			end, {
				plain = function()
					d:show()
				end,
				show = function(v)
					d:showPlanet(if v > 0 then Planets.erekir else Planets.serpulo, function(s: any)
						tell(s.name)
					end)
				end,
				focus = function()
					tell(Obj.instanceOf(Core.scene:getKeyboardFocus(), TextField))
				end,
				enter = function()
					tell(Core.scene:keyDown(KeyCode.enter))
				end,
			})
		end)
	end,

	["what to launch with is picked as Java does"] = function()
		hosted(function()
			local d: any
			local from = { Planets.serpulo.sectors:get(20), Planets.erekir.sectors:get(7) }
			local to, far = Planets.serpulo.sectors:get(21), Planets.erekir.sectors:get(8)
			local presets = {
				preset(true, string.rep("abc cab bca ", 12), "{}"),
				preset(
					false,
					nil,
					"{loadout:[{item:copper,amount:200},{item:beryllium,amount:5},{item:lead,amount:70}]}"
				),
				preset(false, "cab", "{loadout:[]}"),
				preset(true, nil, "{}"),
			}
			local cores = { Blocks.coreShard, Blocks.coreNucleus, Blocks.coreBastion }
			dialogs.play(vectors.cases.launch, { "150", "99999" }, function()
				Core.settings:clear()
				vars.universe = Universe.new()
				vars.schematics = Schematics.new()
				d = LaunchLoadoutDialog.new()
			end, {
				loadouts = function()
					vars.schematics.loadouts:put(cores[1], Seq.with(Loadouts.basicShard))
					vars.schematics.loadouts:put(cores[3], Seq.with(Loadouts.basicBastion))
				end,
				show = function(v)
					local at = v % 10
					if at < 4 then
						to.preset = presets[at + 1]
					end
					local where = if at < 4 then to else far
					d:showCoreBlock(cores[v // 100 + 1], from[v // 10 % 10 + 1], where, function()
						tell("launches")
					end)
				end,
				has = function(v)
					for _, s in from do
						s.info.items:clear()
						for _, item in Vars.content:items() do
							if v > 0 and item.id < 6 then
								s.info.items:add(item, v * (item.id * 7 % 5 + 1))
							end
						end
					end
				end,
				launch = function(v)
					for _, item in Vars.content:items() do
						if item.id < 4 or item == Items.beryllium then
							local seq = vars.universe:getLaunchResources()
							seq:set(item, v)
							vars.universe:updateLaunchResources(seq)
						end
					end
				end,
				debug = function(v)
					PlanetDialog.debugSelect = v > 0
				end,
				mobile = function(v)
					vars.mobile = v > 0
				end,
				tell = function()
					for _, s in vars.universe:getLaunchResources() do
						tell(s.item.name, s.amount)
					end
					tell(Core.settings:getBool("maxresources", true))
					for _, core in cores do
						tell(Core.settings:getString("lastloadout-" .. core.name, "-"))
					end
				end,
			})
		end)
	end,

	["where a player picks a schematic, launching isn't ported yet"] = function()
		hosted(function()
			local core = Core :: any
			core.scene = Scene.new()
			Tex.loadStyles()
			vars.universe = Universe.new()
			vars.schematics = Schematics.new()
			vars.schematics.loadouts:put(Blocks.coreShard, Seq.with(Loadouts.basicShard))
			local d = LaunchLoadoutDialog.new()
			local sectors = Planets.serpulo.sectors
			assert.errors(function()
				d:showCoreBlock(Blocks.coreShard, sectors:get(20), sectors:get(21), function() end)
			end, "not yet ported (SchematicsDialog.SchematicImage)")
		end)
	end,
})
