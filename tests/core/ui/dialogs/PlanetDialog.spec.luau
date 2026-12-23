--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets' dialog against upstream's: tools/extract/VectorsGamePlanets.java's cases, each played step by step. What the
-- dialog asks the renderer, the game's control and the other screens for is told, as the recorder's stand-ins tell it.
local fs = require("@lune/fs")
local dialogs = require("../../../editordialogs")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local scenes = require("../../../scenes")
local screens = require("../../../screens")
local Blocks = require("../../../../src/core/content/Blocks") :: any
local Camera3D = require("../../../../src/core/arc/graphics/g3d/Camera3D")
local CampaignRules = require("../../../../src/core/game/CampaignRules")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local ElementGestureListener = require("../../../../src/core/arc/scene/event/ElementGestureListener")
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local FileMapGenerator = require("../../../../src/core/maps/generators/FileMapGenerator") :: any
local GameState = require("../../../../src/core/core/GameState")
local ItemSeq = require("../../../../src/core/type/ItemSeq")
local ItemModule = require("../../../../src/core/world/modules/ItemModule")
local Items = require("../../../../src/core/content/Items") :: any
local JsonIO = require("../../../../src/core/io/JsonIO")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Liquids = require("../../../../src/core/content/Liquids") :: any
local Map = require("../../../../src/core/maps/Map") :: any
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local Objectives = require("../../../../src/core/game/Objectives") :: any
local PlanetDialog = require("../../../../src/core/ui/dialogs/PlanetDialog") :: any
local PlanetGrid = require("../../../../src/core/graphics/g3d/PlanetGrid")
local PlanetRenderer = require("../../../../src/core/graphics/g3d/PlanetRenderer")
local Planets = require("../../../../src/core/content/Planets") :: any
local ScrollPane = require("../../../../src/core/arc/scene/ui/ScrollPane")
local Sector = require("../../../../src/core/type/Sector")
local SectorInfo = require("../../../../src/core/game/SectorInfo") :: any
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local Seq = require("../../../../src/core/arc/struct/Seq")
local Settings = require("../../../../src/core/arc/Settings")
local StringMap = require("../../../../src/core/arc/struct/StringMap") :: any
local Team = require("../../../../src/core/game/Team") :: any
local TechTree = require("../../../../src/core/content/TechTree") :: any
local Time = require("../../../../src/core/arc/util/Time") :: any
local Timer = require("../../../../src/core/arc/util/Timer") :: any
local UI = require("../../../../src/core/core/UI") :: any
local UnitTypes = require("../../../../src/core/content/UnitTypes") :: any
local Universe = require("../../../../src/core/game/Universe")
local UnlockableContent = require("../../../../src/core/ctype/UnlockableContent")
local Vars = require("../../../../src/core/Vars")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local Vec3 = require("../../../../src/core/arc/math/geom/Vec3")

local vectors = json.decode(fs.readFile("data/upstream/vectors/planet-dialog.json"))
local vars = Vars :: any
local bits = screens.bits
local f32 = Num.f32

local function tell(...: any)
	for i = 1, select("#", ...) do
		local x = (select(i, ...))
		dialogs.tell(if x == nil then "null" else tostring(x))
	end
end

-- What a case has of its host.
type Host = {
	client: boolean,
	-- Whether what the dialog asks the renderer for is told.
	map: boolean,
	current: any,
	fails: boolean,
	confirm: () -> (),
	held: number,
	touches: number,
}

local host: Host

local function color(c: any): string
	return bits(c.r, c.g, c.b, c.a)
end

-- The milliseconds that a Timer counts, which only a case's steps move.
local clock = 0

local function drew(what: string, ...: any)
	if not host.map then
		return
	end
	tell(what)
	for i = 1, select("#", ...) do
		local x = (select(i, ...))
		tell(if getmetatable(x) == Color then color(x) else x)
	end
end

-- Which of a planet's sectors a tile's center is.
local function at(planet: any, v: any): string
	for _, s in planet.sectors do
		if s.tile.v == v then
			return `{s.id} `
		end
	end
	return "? "
end

-- A renderer with the real one's camera, which has the dialog draw what it draws, and says what that asks for.
local Renderer = {}
Renderer.__index = Renderer

function Renderer.render(self: any, params: any)
	local cam = self.cam
	local size = f32(params.planet.radius + params.planet.camRadius)
	cam.up:set(Vec3.Y)
	cam:resize(Core.graphics:getWidth(), Core.graphics:getHeight())
	params.camPos:setLength(f32(f32(size * PlanetRenderer.camLength) + f32(f32(f32(params.zoom - 1) * size) * 2)))
	if params.otherCamPos ~= nil then
		cam.position:set(params.otherCamPos):lerp(params.planet.position, params.otherCamAlpha):add(params.camPos)
	else
		cam.position:set(params.planet.position):add(params.camPos)
	end
	cam:lookAt(params.planet.position)
	cam:update()
	params.camUp:set(cam.up)
	params.camDir:set(cam.direction)
	if host.map then
		params.renderer:renderSectors(params.planet)
		params.renderer:renderOverProjections(params.planet)
		params.renderer:renderProjections(params.planet)
	end
end

function Renderer.drawArcLine(_: any, planet: any, a: any, b: any, from: any, to: any, length: any, ...: any)
	if from == nil then
		drew("line", at(planet, a), at(planet, b))
	else
		local timeScale, points, stroke = ...
		drew("arcline", at(planet, a), at(planet, b), from, to, bits(length, timeScale), points, bits(stroke))
	end
end

function Renderer.drawArc(_: any, planet: any, a: any, b: any, from: any, to: any, length: any, scale: any, points: any)
	drew("arc", at(planet, a), at(planet, b), from, to, bits(length, scale), points)
end

function Renderer.drawBorders(_: any, sector: any, base: any, alpha: number)
	drew("borders", sector.id, base, bits(alpha))
end

function Renderer.drawPlane(_: any, sector: any, run: () -> ())
	drew("plane", sector.id)
	run()
end

function Renderer.fill(_: any, sector: any, c: any, offset: number)
	drew("fill", sector.id, c, bits(offset))
end

function Renderer.drawSelection(_: any, sector: any, c: any, stroke: number, length: number)
	if type(c) == "number" then
		drew("selected", sector.id, bits(c))
	else
		drew("selection", sector.id, c, bits(stroke, length))
	end
end

function Renderer.drawSpecialSelection(_: any, sector: any, c: any, stroke: number, length: number)
	drew("special", sector.id, c, bits(stroke, length))
end

local function slot(timePlayed: number): any
	return {
		meta = { timePlayed = timePlayed },
		getPlayTime = function(self: any): string
			return `{self.meta.timePlayed}a`
		end,
		save = function()
			tell("saves")
			if host.fails then
				error("IllegalStateException: abc", 0)
			end
		end,
	}
end

local function screen(): any
	return setmetatable({
		minimapfrag = {
			hide = function()
				tell("minimap")
			end,
		},
		research = {
			show = function()
				tell("research")
			end,
		},
		campaignRules = {
			showPlanet = function(_: any, planet: any)
				tell("rules", planet.name)
			end,
		},
		showInfo = function(_: any, info: string)
			tell("info", info)
		end,
		showInfoFade = function(_: any, info: string)
			tell("fades", info)
		end,
		announce = function(_: any, text: string, duration: number)
			tell("announces", text, string.format("%.1f", duration))
		end,
		showConfirm = function(_: any, text: string, confirmed: () -> ())
			tell("confirms", text)
			confirmed()
		end,
		showTextInput = function(
			_: any,
			title: string,
			text: string,
			length: number,
			def: string,
			confirmed: (string) -> ()
		)
			tell("asks", title, text, length, def)
			confirmed("cab a")
		end,
		showException = function(_: any, text: string, e: any)
			tell("fails", text, e:getMessage())
		end,
	}, UI)
end

-- The dialog's two pictures, loaded at once.
local function assets(): any
	local last
	return {
		load = function(_: any, name: string, _class: any, parameter: any): any
			tell("loads", name, parameter.minFilter.name, parameter.magFilter.name)
			last = {}
			return last
		end,
		finishLoadingAsset = function(_: any, name: string)
			local region = if string.find(name, "serpulo", 1, true) ~= nil then "sector-groundZero" else "error"
			last.loaded((Core.atlas :: any):find(region).texture)
		end,
	}
end

-- Every content that can be unlocked.
local function unlockable(): { any }
	local found = {}
	for _, all in (Vars.content :: any):getContentMap() do
		for _, content in all do
			if Obj.instanceOf(content, UnlockableContent) then
				table.insert(found, content)
			end
		end
	end
	return found
end

local PRESET_FIELDS = {
	"sector",
	"planet",
	"requireUnlock",
	"showHidden",
	"overrideLaunchDefaults",
	"allowLaunchLoadout",
	"allowLaunchSchematics",
	"generator",
	"addStartingItems",
	"captureWave",
	"shieldSectors",
}

-- Runs with the interface, the planets and the contents as the recorder has them, then puts back what that set.
local function hosted(run: () -> ())
	local undo: { () -> () } = {}
	local function set(object: any, field: string, value: any)
		local was = object[field]
		table.insert(undo, function()
			object[field] = was
		end)
		object[field] = value
	end
	local ok, e = pcall(dialogs.hosted, vectors, function()
		host = {
			client = false,
			map = false,
			current = nil,
			fails = false,
			confirm = function() end,
			held = 0,
			touches = 0,
		}
		local settings: any = Settings.new()
		settings:setJson((JsonIO :: any).json)
		set(Core, "settings", settings)
		set(Planets.erekir, "removed", false)
		set(Planets.erekir, "solarSystem", Planets.sun)
		set(Time, "nanos", function(): number
			return clock * 1000000
		end)
		set(Core, "assets", assets())
		vars.customMapDirectory = {
			child = function() end,
		}
		local written: { [string]: string } = {}
		set(Core, "files", {
			localString = function(_: any, path: string): any
				return {
					exists = function(): boolean
						return written[path] ~= nil
					end,
					readString = function(): string
						return written[path]
					end,
					writeString = function(_: any, text: string)
						written[path] = text
					end,
				}
			end,
		})
		vars.net = {
			server = function(): boolean
				return false
			end,
			client = function(): boolean
				return host.client
			end,
			active = function(): boolean
				return host.client
			end,
		}
		local pointer: any = scenes.pointer
		function pointer.getTouches(_: any): number
			return host.touches
		end
		function pointer.shift(_: any): boolean
			return host.held == 1
		end
		function pointer.ctrl(_: any): boolean
			return host.held == 2
		end
		local keys = { [2] = KeyCode.s, [3] = KeyCode.rightBracket, [4] = KeyCode.leftBracket }
		function pointer.keyDown(_: any, key: any): boolean
			return key == keys[host.held]
		end
		pointer.keyTap = pointer.keyDown

		local cam = Camera3D.new()
		cam.fov, cam.far = 60, 150
		set(vars, "renderer", {
			planets = setmetatable({
				cam = cam,
				batch = {
					flush = function(_: any, kind: number)
						drew("flush", kind)
					end,
				},
			}, Renderer),
			showLaunch = function()
				tell("rises")
			end,
		})
		set(vars, "control", {
			saves = {
				getCurrent = function(): any
					return host.current
				end,
			},
			playSector = function(_: any, a: any, b: any)
				if b == nil then
					tell("plays", a.id)
				else
					tell("plays", if a == nil then "none" else a.id, b.id)
				end
			end,
		})
		set(vars, "indexer", {
			isBlockPresent = function(): boolean
				return false
			end,
		})
		vars.ui = screen()

		for _, content in unlockable() do
			for _, field in
				{ "alwaysUnlocked", "unlocked", "localizedName", "description", "uiIcon", "techNode", "techNodes" }
			do
				set(content, field, content[field])
			end
		end
		for _, kind in Vars.defaultContentIcons do
			for _, content in Vars.content:getBy(kind) do
				if content.uiIcon == nil then
					content.uiIcon = (Core.atlas :: any):find("error")
				end
			end
		end
		for _, preset in Vars.content:sectors() do
			for _, field in PRESET_FIELDS do
				set(preset, field, preset[field])
			end
		end
		for _, planet in Vars.content:planets() do
			set(planet, "localizedName", `ab {planet.id}`)
			set(planet, "position", Vec3.new(planet.id * 10, planet.id % 3, planet.id * 4))
			set(planet, "campaignRules", planet.campaignRules)
		end
		local grids = { [Planets.serpulo] = 3, [Planets.erekir] = 2, [Planets.tantros] = 2 } :: { [any]: number }
		for _, planet in Vars.content:planets() do
			local grid = if grids[planet] ~= nil then PlanetGrid.create(grids[planet]) else nil
			local sectors = Seq.new()
			if grid ~= nil then
				for _, tile in grid.tiles do
					sectors:add(Sector.new(planet, tile))
				end
			elseif planet ~= Planets.sun then
				sectors:add(Sector.new(planet, PlanetGrid.Ptile.empty))
			end
			set(planet, "sectors", sectors)
			set(planet, "grid", grid)
		end
		for _, name in { "hadSerpuloRemaps", "showSectorSubmissions", "mobile" } do
			set(vars, name, vars[name])
		end
		for _, name in { "debugSelect", "debugSectorAttackEdit", "debugShowNumbers" } do
			set(PlanetDialog, name, PlanetDialog[name])
		end
		local nodes = TechTree.all:copy()
		table.insert(undo, function()
			TechTree.all:clear()
			TechTree.all:addAll(nodes)
		end)
		Events.on(EventType.SectorLaunchLoadoutEvent, function(event: any)
			tell("launched", event.sector.id, event.from.id, event.loadout.tiles.size)
		end)
		run()
	end, vectors.bundle)
	for i = #undo, 1, -1 do
		undo[i]()
	end
	if not ok then
		error(e, 0)
	end
end

-- The sector that is this many steps from the first one, each to the neighbor of that number.
local function by(planet: any, ...: number): any
	local s = planet.sectors:get(if planet == Planets.erekir then 10 else 15)
	for _, step in { ... } do
		s = planet.sectors:get(s.tile.tiles[step + 1].id)
	end
	return s
end

local function presetAt(p: any, s: any, name: string, unlocked: boolean, node: any): any
	p.sector = s
	s.preset = p
	p.planet = s.planet
	p.localizedName = name
	p.uiIcon = (Core.atlas :: any):find("sector-" .. p.name)
	p.requireUnlock = true
	if unlocked then
		p:quietUnlock()
	end
	p.techNode = node
	return p
end

local function node(parent: any, content: any, ...: any): any
	local out = TechTree.TechNode.new(parent, content, {})
	for _, objective in { ... } do
		out.objectives:add(objective)
	end
	return out
end

local function base(s: any, played: number, attacked: boolean, ...: any)
	s.save = slot(played)
	s.info.waves = attacked
	local items = { ... }
	for i = 1, #items, 2 do
		s.info.items:set(items[i], items[i + 1])
	end
end

local function stats(map: any, ...: any)
	local given = { ... }
	for i = 1, #given, 2 do
		local out = SectorInfo.ExportStat.new()
		out.mean = given[i + 1]
		map:put(given[i], out)
	end
end

-- The recorder's sectors, and the ones that the cases name by number.
local function sectors(): { any }
	local serpulo, erekir = Planets.serpulo, Planets.erekir
	for _, p in Vars.content:sectors() do
		p.sector = p.planet.sectors:first()
		p.alwaysUnlocked, p.requireUnlock, p.showHidden = false, false, false
		p.overrideLaunchDefaults, p.addStartingItems = false, false
		p.allowLaunchLoadout, p.allowLaunchSchematics = false, false
		local tags = StringMap.of("rules", "{loadout:[{item:copper,amount:100}]}")
		p.generator = FileMapGenerator.new(Map.new(tags), p)
		p.captureWave = 0
		p.description = nil
		p.techNode = nil
		p.techNodes = Seq.new()
		p.shieldSectors = Seq.new()
	end
	for _, planet in { serpulo, erekir } do
		for _, s in planet.sectors do
			s.preset, s.save, s.shieldTarget = nil, nil, nil
			s.info = SectorInfo.new()
			s.generateEnemyBase = planet == serpulo and s.id % 23 == 4
			s.threat = s.id % 7 / 6
		end
	end
	local first, attacked, enemy = by(serpulo), by(serpulo, 0), by(serpulo, 1)
	local locked, open, hidden = by(serpulo, 2), by(serpulo, 3), by(serpulo, 4)
	local shielded, numbered, far = by(serpulo, 0, 3), by(serpulo, 3, 3), serpulo.sectors:get(200)
	local theirs, other, lone = by(erekir), by(erekir, 0), by(serpulo, 4, 4)
	local all = { first, attacked, enemy, locked, open, hidden, shielded, numbered, far, theirs, other, lone }

	local root = node(nil, Items.copper)
	local p = presetAt(SectorPresets.groundZero, first, "abc", true, nil)
	p.alwaysUnlocked, p.addStartingItems = true, true
	p.description = string.rep("abc bca cab ", 8)
	p.captureWave = 15
	-- stylua: ignore
	base(first, 5000, false, Items.copper, 4000, Items.lead, 12345, Items.sand, 1, Items.coal, 70, Items.titanium, 900)
	first.info.resources:add(Items.copper)
	first.info.resources:add(Items.lead)
	first.info.resources:add(Liquids.water)
	first.info.attempts = 3
	first.info.destination = attacked
	stats(first.info.production, Items.copper, 2.5, Items.lead, 0.02, Items.sand, 100, Items.coal, 0.5)
	stats(first.info.production, Items.titanium, 7)
	stats(first.info.export, Items.copper, 1.5)
	first.info.bestCoreType = Blocks.coreFoundation

	base(attacked, 90000, true, Items.copper, 10)
	attacked.info.wave = 12
	attacked.info.icon = "star"
	attacked.info.destination = first
	stats(attacked.info.export, Items.lead, 3)
	stats(first.info.imports, Items.lead, 3)
	stats(attacked.info.production, Items.lead, 0.001)

	enemy.generateEnemyBase = true
	locked.info.contentIcon = Items.lead
	local frozenForest, frontier = SectorPresets.frozenForest, SectorPresets.frontier
	local Research = Objectives.Research
	local needs = { Research.new(Items.copper), Research.new(Items.thorium), Research.new(Items.plastanium) }
	presetAt(frozenForest, locked, "bca cab", false, node(root, frozenForest, table.unpack(needs)))
	p = presetAt(frontier, open, "cab", true, node(root, frontier))
	p.overrideLaunchDefaults, p.allowLaunchSchematics = true, true
	p.captureWave = 10
	p = presetAt(SectorPresets.ruinousShores, hidden, "bb", false, nil)
	p.requireUnlock, p.showHidden = false, true
	p.captureWave = 30
	local islands = SectorPresets.windsweptIslands
	p = presetAt(islands, shielded, "cc a", true, node(root, islands))
	p.shieldSectors:add(enemy)
	enemy.shieldTarget = shielded
	base(far, 100, false)
	far.info.name = "aca"
	far.info.contentIcon = Blocks.duo
	local biomass = SectorPresets.biomassFacility
	local captured = Objectives.SectorComplete.new(frontier)
	presetAt(biomass, lone, "ab ab", false, node(frontier.techNode, biomass, captured))

	presetAt(SectorPresets.onset, theirs, "acab", true, nil).captureWave = 5
	return all
end

local function nameOf(content: any): string?
	return if content == nil then nil else content.name
end

local function play(name: string, typed: { string }?)
	hosted(function()
		local d: any
		local all: { any }
		local pointer = scenes.pointer
		local serpulo, erekir = Planets.serpulo, Planets.erekir
		local function button(v: number): any
			return if v >= 10 then KeyCode.mouseRight else KeyCode.mouseLeft
		end
		local function game(state: any)
			vars.state = GameState.new()
			vars.state.rules.sector = state
		end
		local function make()
			d = PlanetDialog.new()
			vars.ui.planet = d
			d.loadouts = {
				showCoreBlock = function(_: any, core: any, from: any, to: any, confirm: () -> ())
					tell("loadout", core.name, from.id, to.id)
					host.confirm = confirm
				end,
			}
		end
		function scenes.app.openURI(_: any, uri: string): boolean
			tell("opens", uri)
			return true
		end
		dialogs.play(vectors.cases[name], typed or {}, function()
			Core.settings:clear()
			pointer.x, pointer.y = -100, -100
			pointer.now = 1000000000
			game(nil)
			vars.universe = Universe.new()
			vars.player = { team = Team.sharded }
			Time.clear()
			Timer.instance():clear()
			Time.delta, Time.time, Time.globalTime = 1.5, 20, 30
			for _, content in unlockable() do
				content.alwaysUnlocked, content.unlocked = false, false
			end
			for _, content in { Items.copper, Items.lead, Items.sand, Blocks.duo, UnitTypes.dagger } do
				content:quietUnlock()
			end
			all = sectors()
			for _, planet in Vars.content:planets() do
				planet.campaignRules = CampaignRules.new()
			end
			make()
		end, {
			show = function()
				tell(d:show() == d)
			end,
			setup = function()
				d:setup()
			end,
			select = function(v)
				d:showSelect(all[v + 1], function(s: any)
					tell("chosen", s.id)
				end)
			end,
			launchto = function(v)
				local to = if v < 100 then nil elseif v < 200 then Seq.with(erekir) else Seq.with(erekir, serpulo)
				d:showPlanetLaunch(all[v % 100 + 1], to, function(s: any)
					tell("sent", s.id)
				end)
			end,
			overview = function()
				d:showOverview()
			end,
			sector = function(v)
				d:selectSector(if v < 0 then nil else all[v + 1])
			end,
			view = function(v)
				d:viewPlanet(if v % 10 == 1 then erekir elseif v % 10 == 2 then Planets.sun else serpulo, v >= 10)
			end,
			look = function(v)
				d:lookAt(all[v + 1])
			end,
			campaign = function(v)
				Core.settings:put("campaignselect", v > 0)
			end,
			remaps = function(v)
				vars.hadSerpuloRemaps = v > 0
			end,
			client = function(v)
				host.client = v > 0
			end,
			mobile = function(v)
				vars.mobile = v > 0
			end,
			map = function(v)
				host.map = v > 0
			end,
			debug = function(v)
				PlanetDialog.debugSelect = v > 0
			end,
			numbers = function(v)
				PlanetDialog.debugShowNumbers = v > 0
			end,
			edit = function(v)
				PlanetDialog.debugSectorAttackEdit = v > 0
			end,
			links = function(v)
				vars.showSectorSubmissions = v > 0
			end,
			launching = function(v)
				d.launching = v > 0
			end,
			submitted = function(v)
				local s = serpulo.sectors:get(v)
				s.generateEnemyBase = true
				d:selectSector(s)
			end,
			invasion = function(v)
				serpulo.campaignRules.sectorInvasion = v > 0
			end,
			tall = function(v)
				scenes.screen.height = v
				Core.scene:resize(scenes.screen.width, v)
				Events.fire(EventType.ResizeEvent.new())
			end,
			shown = function(v)
				all[v + 1].info.shown = true
			end,
			best = function(v)
				all[1].info.bestCoreType = if v > 0 then Blocks.duo else Blocks.coreFoundation
			end,
			schematics = function(v)
				SectorPresets.frontier.allowLaunchSchematics = v > 0
			end,
			based = function(v)
				if v >= 0 then
					base(all[v + 1], 7, false)
					return
				end
				for _, planet in { serpulo, erekir } do
					for _, s in planet.sectors do
						s.save = nil
					end
				end
			end,
			unlock = function(v)
				if v >= 0 then
					all[v + 1].preset:quietUnlock()
					return
				end
				for _, item in Vars.content:items() do
					item:quietUnlock()
				end
			end,
			game = function(v)
				game(if v < 0 then nil else all[v % 100 + 1])
				Vars.state.rules.waves = v >= 100
				Vars.state:set(if v == -2 then GameState.State.menu else GameState.State.playing)
			end,
			over = function(v)
				Vars.state.gameOver = v > 0
			end,
			core = function(v)
				if v > 0 then
					local items = ItemModule.new()
					items:set(Items.copper, 5000)
					Vars.state.teams:get(Team.sharded).cores:add({
						items = items,
						storageCapacity = 6000,
						launchDuration = function(): number
							return 20
						end,
						kill = function()
							tell("kills")
						end,
					})
				end
			end,
			skip = function(v)
				Core.settings:put("skipcoreanimation", v > 0)
			end,
			saving = function(v)
				host.current = if v < 0 then nil else slot(0)
				host.fails = v > 0
			end,
			confirm = function()
				host.confirm()
			end,
			resources = function(v)
				local seq = ItemSeq.new()
				seq:add(Items.copper, v)
				vars.universe:updateLaunchResources(seq)
			end,
			later = function(v)
				clock += v
				Timer.instance():update(clock, 0)
			end,
			delta = function(v)
				Time.delta = v
			end,
			toward = function(v)
				local other = if v == 1 then erekir elseif v == 2 then serpulo else Planets.sun
				d.state.camPos:set(d.state.planet.position):sub(other.position):rotate(Vec3.Y, 20)
			end,
			clock = function(v)
				vars.universe:setSeconds(v)
			end,
			mouse = function(v)
				local to: any = if v < 0
					then Vec3.new(-v, 100, 0)
					else all[v + 1].planet:project(all[v + 1], d.planets.cam, Vec3.new())
				pointer.x, pointer.y = math.modf(to.x), (math.modf(to.y))
			end,
			planet = function(v)
				local planet = if v == 1 then erekir elseif v == 2 then Planets.sun else serpulo
				local to = d.planets.cam:project(Vec3.new():set(planet.position))
				pointer.x, pointer.y = math.modf(to.x), (math.modf(to.y))
			end,
			list = function(v)
				Core.scene:setScrollFocus(nil)
				local pane: any
				Core.scene.root:forEach(function(e: any)
					if Obj.instanceOf(e, ScrollPane) then
						pane = e
					end
				end)
				local to = pane:localToStageCoordinates(Vec2.new(pane:getWidth() / 2, pane:getHeight() / 2))
				Core.scene:mouseMoved(if v > 0 then 300 else to.x // 1, if v > 0 then 100 else to.y // 1)
			end,
			slide = function(v)
				pointer.x += v
				pointer.y += (math.modf(v / 2))
			end,
			down = function(v)
				host.touches += 1
				Core.scene:touchDown(pointer.x, pointer.y, v % 10, button(v))
			end,
			drag = function(v)
				Core.scene:touchDragged(pointer.x, pointer.y, v)
			end,
			up = function(v)
				host.touches -= 1
				Core.scene:touchUp(pointer.x, pointer.y, v % 10, button(v))
			end,
			wait = function()
				for _, l in d.mainView:getListeners() do
					if Obj.instanceOf(l, ElementGestureListener) then
						local detector = l:getGestureDetector()
						detector.lastTapButton = nil
						detector:setTapCountInterval(1000000)
					end
				end
			end,
			scroll = function(v)
				tell(Core.scene:getScrollFocus() == d, Core.scene:scrolled(0, v))
			end,
			key = function(v)
				local key = if v == 0 then KeyCode.escape elseif v == 1 then KeyCode.n else KeyCode.z
				tell(Core.scene:keyDown(key))
			end,
			held = function(v)
				host.held = v
			end,
			tell = function()
				local state = d.state
				local function id(s: any): any
					return if s == nil then "none" else s.id
				end
				tell(d.mode.name, id(d.selected), id(d.hoveredField), id(d.launchSector), state.planet.name)
				local pos = state.camPos
				-- stylua: ignore
				tell(bits(d.zoom, state.zoom, state.uiAlpha, pos.x, pos.y, pos.z, state.otherCamAlpha, d.presetShow))
				tell(state.otherCamPos == nil, d.showed, d.sectorsShown, d.searchText, "[")
				for _, s in d.newPresets do
					tell(id(s))
				end
				tell("]", Core.settings:getString("lastplanet", "-"), Core.settings:getBool("campaignselect"))
				tell(Vars.state:getState().name, bits(vars.universe:secondsf()))
				for _, s in all do
					local info = s.info
					tell(info.name, info.icon, nameOf(info.contentIcon), info.items.total, info.hasCore, info.shown)
					tell(info.production.size, s.generateEnemyBase, nameOf(s.preset))
					tell(Core.settings:has(`{s.planet.name}-s-{s.id}-info`))
				end
			end,
			remake = function(v)
				Core.settings:put("lastplanet", if v == 1 then "erekir" elseif v == 2 then "abc" else "serpulo")
				make()
			end,
			lock = function(v)
				all[v + 1].preset:clearUnlock()
			end,
			unlocked = function()
				for _, s in all do
					if s.preset ~= nil then
						tell(s.preset.name, s.preset:isUnlocked())
					end
				end
			end,
			shield = function(v)
				all[v // 100 + 1].shieldTarget = all[v % 100 + 1]
			end,
			removed = function(v)
				erekir.removed = v > 0
			end,
			star = function(v)
				erekir.solarSystem = if v > 0 then erekir else Planets.sun
			end,
			play = function()
				d:playSelected()
				tell(vars.universe:getLaunchResources().total)
			end,
			played = function(v)
				all[2].save.meta.timePlayed = v
			end,
			behind = function(v)
				local other = if v == 1 then erekir elseif v == 2 then serpulo else Planets.sun
				d.state.camPos:set(d.state.planet.position):sub(other.position):setLength(4)
			end,
			saved = function()
				local file = (Core :: any).files:localString("planets/serpulo.json")
				tell(if file:exists() then file:readString() else "none")
			end,
		})
	end)
end

return keep({ Core, Vars }, {
	["a player's first campaign is asked for as Java does"] = function()
		play("campaigns")
		play("erekir")
	end,

	["a sector is shown as Java does"] = function()
		play("look")
	end,

	["what's told of a base, and leaving it, are Java's"] = function()
		play("stats")
	end,

	["the bases are listed and searched as Java does"] = function()
		play("list", { "ac", "ABC", "zz", "" })
	end,

	["a sector is renamed and given an icon as Java does"] = function()
		play("icons")
	end,

	["a sector is launched to as Java does"] = function()
		play("launch")
		play("free")
	end,

	["a sector is picked as Java does"] = function()
		play("select")
	end,

	["another planet is launched to, and looked at, as Java does"] = function()
		play("planets")
		play("views")
	end,

	["the pointer moves the map as Java does"] = function()
		play("pointer")
		play("over")
		play("drag")
		play("tap")
	end,

	["a dialog that is opened again is Java's"] = function()
		play("again")
	end,

	["what can't be played isn't, and a base that is left is forgotten, as in Java"] = function()
		play("asked", { "ac" })
		play("left")
		play("played")
	end,

	["planets are looked at one after another as in Java"] = function()
		play("roam")
	end,

	["a sector's submission is linked to, and a preset moved, as Java does"] = function()
		play("links")
		play("presets")
		play("asides")
	end,

	["the camera flies to another planet as Java does"] = function()
		play("flight")
		play("pinch")
	end,

	["shields, launches and planets that are gone are drawn as Java does"] = function()
		play("arcs")
		play("gone")
	end,

	["new sectors are shown as Java does"] = function()
		play("news")
	end,

	["the map is edited as Java does"] = function()
		play("edit")
		play("invaded")
	end,

	["a tall screen's dialog is Java's"] = function()
		play("tall")
		play("client")
	end,
})
