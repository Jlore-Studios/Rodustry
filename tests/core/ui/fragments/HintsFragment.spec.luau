--!strict
-- Rodustry: original file (GPL-3.0).
-- The hints, against Java's: a game whose parts change one at a time, and after each change which hints are valid, shown
-- and complete, what the fragment shows and which it has left. The ops are tools/extract/VectorsUnitsHints.java's, and
-- so are the stand-ins.
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local BlockPlan = require("../../../../src/core/game/Teams").BlockPlan :: any
local Camera = require("../../../../src/core/arc/graphics/Camera")
local CommandAI = require("../../../../src/core/ai/types/CommandAI")
local ConstructBlock = require("../../../../src/core/world/blocks/ConstructBlock") :: any
local ContentLoader = require("../../../../src/core/core/ContentLoader")
local Core = require("../../../../src/core/arc/Core") :: any
local Env = require("../../../../src/core/world/meta/Env")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local fragments = require("../../../fragments")
local GameState = require("../../../../src/core/core/GameState") :: any
local GroundAI = require("../../../../src/core/ai/types/GroundAI") :: any
local HintsFragment = require("../../../../src/core/ui/fragments/HintsFragment")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local InputHandler = require("../../../../src/core/input/InputHandler") :: any
local keep = require("../../../keep")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local Planets = require("../../../../src/core/content/Planets") :: any
local screens = require("../../../screens")
local SectorInfo = require("../../../../src/core/game/SectorInfo") :: any
local SectorPresets = require("../../../../src/core/content/SectorPresets") :: any
local Seq = require("../../../../src/core/arc/struct/Seq")
local Settings = require("../../../../src/core/arc/Settings")
local Team = require("../../../../src/core/game/Team") :: any
local TextButton = require("../../../../src/core/arc/scene/ui/TextButton")
local Tile = require("../../../../src/core/world/Tile")
local Vars = require("../../../../src/core/Vars") :: any
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local tell, bits = fragments.tell, fragments.bits

local vectors: any = nil

local function plain(planet: any, skip: number): any
	for _, sector in planet.sectors do
		if sector.preset == nil then
			if skip == 0 then
				return sector
			end
			skip -= 1
		end
	end
	error("no such sector")
end

local function truly(of: { [string]: any }, field: string): (number) -> ()
	return function(v)
		of[field] = v > 0
	end
end

local function number(of: { [string]: any }, field: string): (number) -> ()
	return function(v)
		of[field] = v
	end
end

local function play(name: string)
	local content = Vars.content
	local function block(of: string): any
		return content:block(of)
	end
	local has = {
		active = false,
		connected = false,
		cutscene = false,
		planet = false,
		content = false,
		zone = false,
		axis = 0,
		tap = 0,
		release = 0,
		down = 0,
		played = 9000,
		flags = 0,
	}
	local function says(field: string): () -> any
		return function()
			return has[field]
		end
	end

	Vars.mobile = false
	local state = GameState.new()
	Vars.state = state
	state:set(GameState.State.playing)
	Core.settings = Settings.new()
	for _, hint in HintsFragment.defaultHints do
		hint.cached, hint.finishedField, hint.textField = false, false, nil
	end
	local locks = { block("wave"), block("salvo"), block("core-foundation") }
	for _, lock in locks do
		lock.unlocked = false
	end

	local Binding = require("../../../../src/core/input/Binding") :: any
	local function nth(field: string, ...: any): (any, any) -> boolean
		local of = { ... }
		return function(_self, key)
			return has[field] > 0 and of[has[field]] == key
		end
	end
	local moves = nth("axis", Binding.moveX, Binding.moveY, KeyCode.scroll)
	local input = Core.input
	input.axis = function(self: any, key: any): number
		return if moves(self, key) then (if key == KeyCode.scroll then 1 else -1) else 0
	end
	input.keyTap = nth("tap", Binding.pause, Binding.pick)
	input.keyRelease = nth("release", Binding.schematicSelect, Binding.diagonalPlacement)
	input.keyDown = nth("down", Binding.boost, Binding.rebuildSelect)
	input.mouse = function(): any
		return Vec2.new(20, 30)
	end

	local units = {}
	for i, unitType in { "alpha", "nova", "mega" } do
		units[i] = content:unit(unitType):create(Team.sharded)
		units[i].spawnedByCore = true
	end
	local player: any = { team = Team.sharded, unit = units[1], shooting = false }
	function player.dead(_self: any): boolean
		return player.unit.dead
	end
	Vars.player = player
	Vars.net = {
		active = says("active"),
		client = says("connected"),
		server = function()
			return false
		end,
	}
	Vars.renderer = { isCutscene = says("cutscene") }
	local handler = {
		selectedUnits = Seq.new(),
		commandMode = false,
		logicHideHud = false,
		block = nil,
		isRebuildSelecting = InputHandler.isRebuildSelecting,
	}
	Vars.control = { input = handler, saves = { getTotalPlaytime = says("played") } }
	local hud = { shownField = true }
	function hud.shown(self: any): boolean
		return self.shownField and not handler.logicHideHud
	end
	local moused: any = nil
	Vars.world = {
		buildWorld = function(_self: any, x: number, y: number): any
			tell("buildWorld", bits(x), bits(y))
			return moused
		end,
	}
	Vars.indexer = {
		getFlagged = function(_self: any, team: any, flag: any): any
			return { size = if team == Team.sharded and flag.name == "extinguisher" then has.flags else 0 }
		end,
		isBlockPresent = function(_self: any, of: any): boolean
			return has.zone and of == block("core-zone")
		end,
	}

	local sectors: { any } = {}
	for i, preset in { "groundZero", "onset", "fungalPass", "frozenForest", "tarFields" } do
		sectors[i] = SectorPresets[preset].sector
	end
	table.insert(sectors, plain(Planets.serpulo, 0))
	table.insert(sectors, plain(Planets.serpulo, 1))
	table.insert(sectors, plain(Planets.erekir, 0))
	for _, sector in sectors do
		sector.save = nil
		sector.info = SectorInfo.new()
	end
	sectors[6].threat = Num.f32(0.49)
	sectors[7].threat = 0.5
	local data = Team.sharded:data()
	local cores = {}
	for i, core in { block("core-shard"), block("core-foundation") } do
		cores[i] = core:newBuilding():create(core, Team.sharded)
		cores[i].storageCapacity = 5000
	end

	local f = HintsFragment.new()
	Vars.ui = {
		hints = f,
		hudfrag = hud,
		planet = { isShown = says("planet") },
		content = { isShown = says("content") },
	}
	local root: any = nil
	local rules = state.rules
	fragments.playSteps(vectors[name], function(to)
		root = to
		f:build(to)
	end, {
		sector = function(v)
			rules.sector = sectors[v]
		end,
		save = function(v)
			local sector = sectors[v // 8]
			sector.save = if v % 2 == 1 then {} else nil
			sector.info.waves = bit32.btest(v, 2)
			sector.info.attack = bit32.btest(v, 4)
		end,
		env = function(v)
			rules.env = if v > 0 then bit32.bor(Env.scorching, Env.terrestrial) else Env.terrestrial
		end,
		waves = truly(rules, "waves"),
		attack = truly(rules, "attackMode"),
		team = function(v)
			rules.defaultTeam = if v > 0 then Team.blue else Team.sharded
		end,
		state = function(v)
			state:set(({ GameState.State.paused, GameState.State.playing, GameState.State.menu })[v + 1])
		end,
		over = truly(state, "gameOver"),
		enemies = number(state, "enemies"),
		wave = number(state, "wave"),
		destroyed = function(v)
			local counts = state.stats.destroyedBlockCount
			if v < 0 then
				counts:clear()
			else
				counts:increment(block(({ "core-shard", "core-foundation", "core-nucleus", "wave" })[v + 1]))
			end
		end,
		unit = function(v)
			player.unit = units[v + 1]
		end,
		dead = function(v)
			player.unit.dead = v > 0
		end,
		item = function(v)
			if v > 0 then
				player.unit.stack:set(content:item("copper"), v)
			else
				player.unit:clearItem()
			end
		end,
		core = function(v)
			player.unit.spawnedByCore = v > 0
		end,
		payload = function(v)
			units[3].payloads:clear()
			if v > 0 then
				units[3].payloads:add({})
			end
		end,
		shoot = truly(player, "shooting"),
		active = truly(has, "active"),
		client = truly(has, "connected"),
		axis = number(has, "axis"),
		tap = number(has, "tap"),
		release = number(has, "release"),
		down = number(has, "down"),
		has = function(v)
			local of = data:getBuildings(block(({ "conveyor", "tank-fabricator", "ground-factory" })[v // 10 + 1]))
			of:clear()
			for _ = 1, v % 10 do
				of:add({})
			end
		end,
		units = function(v)
			data.units:clear()
			for _ = 1, v do
				data.units:add(units[1])
			end
		end,
		plans = function(v)
			data.plans:clear()
			for i = 1, v do
				data.plans:add(BlockPlan.new(i - 1, 0, 0, block("router"), nil))
			end
		end,
		cores = function(v)
			data.cores:clear()
			for i, core in cores do
				if bit32.btest(v, i) then
					data.cores:add(core)
				end
			end
		end,
		items = function(v)
			for _, core in cores do
				for _, item in content:items() do
					core.items:set(item, v)
				end
			end
		end,
		commanding = truly(handler, "commandMode"),
		selected = function(v)
			handler.selectedUnits:clear()
			if v == 0 then
				return
			end
			local unit = content:unit("dagger"):create(Team.sharded)
			unit.controller = if v == 3 then GroundAI.new() else CommandAI.new()
			if v == 2 then
				unit.controller.targetPos = Vec2.new(1, 2)
			end
			handler.selectedUnits:add(unit)
		end,
		block = function(v)
			handler.block = ({ block("titanium-conveyor"), block("graphite-press"), block("router") })[v]
		end,
		swap = function(v)
			Core.settings:put("swapdiagonal", v > 0)
		end,
		mobile = truly(Vars, "mobile"),
		planet = truly(has, "planet"),
		content = truly(has, "content"),
		hud = truly(hud, "shownField"),
		logic = truly(handler, "logicHideHud"),
		setting = function(v)
			Core.settings:put("hints", v > 0)
		end,
		boss = function(v)
			state.teams.bosses:clear()
			if v == 0 then
				return
			end
			local boss = content:unit("dagger"):create(Team.crux)
			boss.armor = if v == 3 then Num.f32(3.9) else 4
			boss.elevation = if v == 2 then 1 else 0
			state.teams.bosses:add(boss)
		end,
		unlock = function(v)
			locks[v // 2 + 1].unlocked = v % 2 == 1
		end,
		cannot = function()
			Events.fire(EventType.Trigger.cannotUpgrade)
		end,
		fire = function()
			Events.fire(EventType.Trigger.fireCreate)
		end,
		built = function(v)
			local of = block(({ "router", "duct-router", "core-foundation", "copper-wall" })[v // 4 + 1])
			local tile = {
				block = function(): any
					return of
				end,
			}
			Events.fire(
				EventType.BlockBuildEndEvent.new(
					tile,
					if bit32.btest(v, 2) then player.unit else nil,
					Team.sharded,
					v % 2 == 1,
					nil
				)
			)
		end,
		factory = function(v)
			local of = block(if v > 0 then "ground-factory" else "router")
			Events.fire(EventType.BuildingCommandEvent.new(player, of:newBuilding(), Vec2.new()))
		end,
		begin = function(v)
			local tile: any = Tile.new(0, 0)
			local old = block("router"):newBuilding()
			old.team = if v % 4 == 3 then Team.sharded else Team.derelict
			if v % 4 == 0 then
				tile.build = old
			else
				tile.build = ConstructBlock.get(1):newBuilding()
				tile.build.prevBuild = if v % 4 == 1 then nil else Seq.with(old)
			end
			Events.fire(
				EventType.BlockBuildBeginEvent.new(tile, Team.sharded, if v >= 4 then nil else player.unit, false)
			)
		end,
		mouse = function(v)
			moused = nil
			if v > 0 then
				moused = block("router"):newBuilding()
				moused.team = if v > 1 then Team.derelict else Team.sharded
			end
		end,
		cutscene = truly(has, "cutscene"),
		played = number(has, "played"),
		flags = number(has, "flags"),
		zone = truly(has, "zone"),
		reset = function()
			Events.fire(EventType.ResetEvent.new())
		end,
		skip = function()
			local function find(e: any): any
				if Obj.instanceOf(e, TextButton) then
					return e
				end
				for _, child in if e.getChildren ~= nil then e:getChildren() else Seq.new() do
					local found = find(child)
					if found ~= nil then
						return found
					end
				end
				return nil
			end
			local button = find(root)
			if button ~= nil then
				button:fireClick()
			end
		end,
		again = function(v)
			local hint = HintsFragment.defaultHints[v + 1]
			if not f.hints:contains(hint) then
				f.hints:add(hint)
			end
		end,
		forget = function()
			for _, hint in HintsFragment.defaultHints do
				Core.settings:remove(hint:name() .. "-hint-done")
			end
		end,
		texts = function()
			for _, hint in HintsFragment.defaultHints do
				tell(hint:text())
			end
		end,
		tell = function()
			local all = {}
			for i, hint in HintsFragment.defaultHints do
				local finished = Core.settings:getBool(hint:name() .. "-hint-done", false)
				all[i] = string.format(
					"%x",
					(if hint:valid() then 1 else 0)
						+ (if hint:show() then 2 else 0)
						+ (if hint:complete() then 4 else 0)
						+ (if finished then 8 else 0)
				)
			end
			local current = f.current
			tell(table.concat(all), f:shown(), if current == nil then nil else current:name(), f.hints:toString("+"))
		end,
	})
end

local function played(from: number, to: number): () -> ()
	return function()
		if vectors == nil then
			vectors = json.decode(fs.readFile("data/upstream/vectors/units-hints.json"))
		end
		local content = ContentLoader.new()
		screens.hosted(vectors, function()
			Events.clear()
			Core.bundle = I18NBundle.createEmptyBundle()
			local map = ObjectMap.new()
			for key, text in vectors.bundle do
				map:put(key, text)
			end
			Core.bundle:setProperties(map)
			Core.input.mouseReturn = Vec2.new()
			Core.camera = Camera.new()
			Core.camera.position:set(80.5, 60.25)
			Core.camera:resize(200, 150)
			Core.camera:update()
			Vars.content = content
			content:createBaseContent()
			content:init()
			for i = from, to do
				play(`hints{i}`)
			end
		end)
	end
end

return keep({ Core, Vars }, {
	["each hint comes, is completed and goes as Java's"] = played(0, 0),
	["and through random games"] = played(1, 4),
})
