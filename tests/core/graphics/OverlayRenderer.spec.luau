--!strict
-- Rodustry: original file (GPL-3.0).
-- OverlayRenderer against Java's by overlays.json (tools/extract/VectorsRenderers.java): three worlds, 36 frames each,
-- of cores, turrets, containers, units and players, with everything the player can be doing in every mix. One renderer
-- draws them all, so what it remembers (its fades, what was selected, the borders between cores) runs through them.
local assert = require("../../assert")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local Binding = require("../../../src/core/input/Binding")
local BuildingComp: any = require("../../../src/core/entities/comp/BuildingComp")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local EntityGroup = require("../../../src/core/entities/EntityGroup")
local EventType: any = require("../../../src/core/game/EventType")
local Events: any = require("../../../src/core/arc/Events")
local Fill = require("../../../src/core/arc/graphics/g2d/Fill")
local GameState = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local Icon = require("../../../src/core/gen/Icon")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Lines: any = require("../../../src/core/arc/graphics/g2d/Lines")
local LogicAI: any = require("../../../src/core/ai/types/LogicAI")
local Num = require("../../../src/core/java/Num")
local OverlayRenderer = require("../../../src/core/graphics/OverlayRenderer")
local Position: any = require("../../../src/core/arc/math/geom/Position")
local SpawnGroup: any = require("../../../src/core/game/SpawnGroup")
local Sprites = require("../../../src/view/Sprites")
local Team: any = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local frames = require("../../frames")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")

local f32 = Num.f32

local worlds: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/overlays.json"))

local function told(what: string)
	Core.batch:call({ name = "told", what = what })
end

-- Player, with what the renderer asks of one.
local Player = {}
Player.__index = Player

function Player.new(team: any, x: number, y: number): any
	return setmetatable({ team = team, x = f32(x), y = f32(y), isDead = false, id = EntityGroup.nextId() }, Player)
end

function Player.getX(self: any): number
	return self.x
end

function Player.getY(self: any): number
	return self.y
end

function Player.dead(self: any): boolean
	return self.isDead
end

function Player.isBuilder(self: any): boolean
	return self.unit:canBuild()
end

function Player.remove(self: any)
	Groups.player:remove(self)
end

function Player.removed(_self: any) end

Player.dst = Position.dst
Player.within = Position.within

-- VectorsRenderers.Hands, and what else the renderer asks: what each returns is a field of the frame's.
local function hands(now: any): any
	local input: any = { config = {} }
	for method, field in
		{
			selectedUnit = "unit",
			selectedControlBuild = "building",
			isPlacing = "placing",
			isUsingSchematic = "schematic",
			isDroppingItem = "dropping",
			canDropItem = "canDrop",
			canDepositItem = "canDeposit",
			getMouseX = "mouseX",
			getMouseY = "mouseY",
		}
	do
		input[method] = function()
			return now[field]
		end
	end
	for _, method in
		{ "drawOtherBuildPlans", "drawBuildPlans", "drawBottom", "drawTop", "drawUnitSelection", "drawOverSelect" }
	do
		input[method] = function()
			told(method)
		end
	end
	function input.drawArrow(_self: any, block: any, x: number, y: number, rotation: number, valid: boolean)
		told(`drawArrow {block.name} {x} {y} {rotation} {valid}`)
	end
	function input.config.isShown()
		return now.config ~= nil
	end
	function input.config.getSelected()
		return now.config
	end
	return input
end

local function buildAt(at: any): any
	return if #at == 0 then nil else Vars.world:build(at[1], at[2])
end

local function run(overlay: any, now: any, tell: any, w: any, name: string, failures: { string })
	local rules, world = Vars.state.rules, Vars.world
	Groups.clear()
	rules.fog = false
	Vars.state.teams = Teams.new()
	local tiles = world:resize(w.width, w.height)
	world:beginMapLoad()
	tiles:fill()
	for _, tile in tiles do
		tile:setFloor(Vars.content:block("stone"):asFloor())
	end
	world:endMapLoad()
	local builds: { any } = {}
	local function put(entry: any)
		local block = if entry[4] == "told" then tell else Vars.content:block(entry[4])
		world:tile(entry[2], entry[3]):setBlock(block, Team.get(entry[5]), entry[6])
		return world:build(entry[2], entry[3])
	end
	for _, entry in w.puts do
		table.insert(builds, put(entry))
	end
	local spawns: { any } = {}
	for i, at in w.spawns do
		spawns[i] = world:tile(at[1], at[2])
	end
	Vars.spawner = {
		getSpawns = function(): { any }
			return spawns
		end,
	}
	local player = Player.new(Team.sharded, 0, 0)
	Vars.player = player
	Groups.player:add(player)
	for _, other in w.players do
		Groups.player:add(Player.new(Team.get(other[1]), other[2], other[3]))
	end
	local units: { any } = {}
	for i, entry in w.units do
		local unit = Vars.content:unit(entry[1]):create(Team.get(entry[2]))
		unit:set(f32(entry[3]), f32(entry[4]))
		unit:add()
		if #entry[5] > 0 then
			local ai = LogicAI.new()
			if entry[5][1] >= 0 then
				ai.controller = buildAt(entry[5])
			end
			unit:setController(ai)
		end
		units[i] = unit
	end
	local own = units[w.own + 1]
	player.unit = own
	own.controller = player

	local list = Core.batch
	local frame = frames.new(list)
	for f, want in w.frames do
		local where = `{name}, frame {f - 1}`
		local flags = want.flags
		player.isDead = want.dead
		player.team = Team.get(want.team)
		player.x, player.y = f32(want["then"][1]), f32(want["then"][2])
		Time.time, Time.delta = f32(want.time), f32(want.delta)
		local camera = Core.camera
		camera.position:set(f32(want.camera[1]), f32(want.camera[2]))
		camera:resize(f32(want.camera[3]), f32(want.camera[4]))
		camera:update()

		Vars.ui.hudfrag.isShown = flags[1]
		now.settings = { playerindicators = flags[2], indicators = flags[3] }
		rules.possessionAllowed = want.possession
		now.keys = { [Binding.control] = want.control, [Binding.rotatePlaced] = flags[4] } :: any
		now.placing, now.schematic = want.placing, want.schematic
		now.over = flags[7]
		Vars.control.input.block = if flags[8] then tell else nil
		rules.editor, rules.waves = flags[9], flags[10]
		rules.onlyDepositCore = want.onlyCore
		now.dropping = flags[12]
		Vars.renderer.showOtherBuildPlans = flags[13]
		rules.polygonCoreProtection = flags[14]
		now.canDrop, now.canDeposit = flags[17], flags[18]
		rules.dropZoneRadius, rules.enemyCoreBuildRadius = f32(want.zone), f32(want.radius)
		for i, team in { Team.sharded, Team.crux, Team.malis, Team.derelict } do
			rules.teams:get(team).protectCores = want.protects[i]
		end
		if #want.core > 0 then
			put(want.core)
		end
		if want.changed then
			Events.fire(EventType.CoreChangeEvent.new(Vars.state.teams.active:first().cores:first()))
		end

		if #want.gone > 0 then
			world:tile(want.gone[1], want.gone[2]):setBlock(Vars.content:block("air"))
		end

		now.unit, now.building = nil, nil
		if want.select[1] == "unit" then
			now.unit = units[want.select[2] + 1]
		elseif want.select[1] == "build" then
			now.building = world:build(want.select[2], want.select[3])
		elseif want.select[1] == "block" then
			now.unit = world:build(want.select[2], want.select[3]):unit()
		end
		now.config = buildAt(want.config)
		now.mouseX, now.mouseY = f32(want.mouse[1]), f32(want.mouse[2])
		for _, build in builds do
			build.enabled = build.block ~= tell or flags[15]
		end
		tell.drawDisabled = want.drawDisabled
		own.stack.item = Vars.content:item(if flags[19] then "copper" else "lead")
		own.stack.amount = want.amount
		now.hover = if want.over == -2 then nil elseif want.over == -1 then builds[1] else units[want.over + 1]
		rules.fog = want.fog

		list:begin()
		Draw.reset()
		Draw.z(0)
		Draw.proj(camera)
		overlay:drawBottom()
		overlay:drawTop()
		-- How it leaves the batch.
		Fill.rect(10, 20, 30, 40)
		Lines.line(0, 0, 9, 9)
		list:finish()
		table.insert(failures, frames.difference(where, frames.events(frame), want.drawn))

		for i, mix in want.mixes do
			Core.batch:setPackedMixColor(Num.intBitsToFloat(mix[2]))
			overlay:checkApplySelection(if mix[1] == -1 then now.unit else units[mix[1] + 1])
			local got = Num.floatToRawIntBits(Draw.getMixColorPacked()) % 4294967296
			if got ~= mix[3] then
				table.insert(failures, `{where}, mix {i}: got {got}, Java {mix[3]}`)
			end
		end
		Draw.reset()
	end
	Groups.clear()
end

local function setup(body: (overlay: any, now: any, tell: any) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.state = GameState.new()
	Vars.state.rules.spawns:clear():add(SpawnGroup.new(Vars.content:unit("dagger")))
	local now: any = { keys = {}, settings = {} }
	drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	local scl = Draw.sclField
	Draw.sclField = 1 / Core.atlas:find("scale_marker").width
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.settings = {
		getBool = function(_self: any, name: string): boolean
			return now.settings[name]
		end,
	}
	-- A unit too many goes in the next frame, which never comes.
	Core.app = { post = function() end }
	Core.input = {
		keyDown = function(_self: any, key: any): boolean
			return now.keys[key] == true
		end,
		mouseWorld = function(_self: any, x: number, y: number): any
			return Vec2.new(x, y)
		end,
	}
	Core.scene = {
		hasMouse = function(): boolean
			return now.over
		end,
	}
	Vars.control = { input = hands(now) }
	Vars.ui = {
		hudfrag = {
			shown = function(self: any): boolean
				return self.isShown
			end,
			blockfrag = {
				hover = function(): any
					return now.hover
				end,
			},
		},
	}
	-- VectorsRenderers.Told: a container that says what it can't write or draw yet.
	local tell = Vars.content:block("container")
	tell.health, tell.itemCapacity = 200, 300
	function tell.drawPlaceText(_self: any, text: string, x: number, y: number, valid: boolean)
		told(`drawPlaceText {text} {x} {y} {valid}`)
	end
	local class = tell.buildType
	assert.equal(type(class), "function")
	tell.buildType = function(...: any): any
		local build = class(...)
		build.drawDisabled = function()
			told("drawDisabled")
		end
		return build
	end
	for _, name in { "duo", "conveyor" } do
		Vars.content:block(name).fullIcon = Core.atlas:find(name)
	end
	for _, name in { "copper", "lead" } do
		Vars.content:item(name).fullIcon = Core.atlas:find(`item-{name}`)
	end

	local overlay: any
	local _, registered = listeners.capture(function()
		Vars.indexer = BlockIndexer.new()
		Vars.world = World.new()
		overlay = OverlayRenderer.new()
	end)
	listeners.add(registered)
	local ok, err = xpcall(body, debug.traceback, overlay, now, tell)
	listeners.remove(registered)
	Draw.sclField = scl
	Groups.clear()
	drawn.teardownRenderer()
	assert.equal(ok, true, tostring(err))
end

return keep({ Core, Vars, Time }, {
	["the overlay is drawn as Java draws it"] = function()
		setup(function(overlay, now, tell)
			local failures: { string } = {}
			for i, w in worlds do
				run(overlay, now, tell, w, `world {i - 1}`, failures)
			end
			assert.equal(failures, {})
		end)
	end,

	["a client may have one indicator for all enemies of a team that are the same way"] = function()
		setup(function(overlay, now, tell)
			local tiles = Vars.world:resize(50, 50)
			Vars.world:beginMapLoad()
			tiles:fill()
			Vars.world:endMapLoad()
			Vars.state.rules.fog = false
			local player = Player.new(Team.sharded, 200, 200)
			local own = Vars.content:unit("dagger"):create(Team.sharded)
			player.unit, Vars.player = own, player
			Vars.ui.hudfrag.isShown = true
			local _ = tell
			Core.camera.position:set(200, 200)
			Core.camera:resize(100, 100)
			Core.camera:update()
			local function put(team: any, angle: number, far: number)
				local unit = Vars.content:unit("dagger"):create(team)
				unit.x = 200 + math.cos(math.rad(angle)) * far
				unit.y = 200 + math.sin(math.rad(angle)) * far
				Groups.unit:add(unit)
			end
			-- Nine in a crowd one way, one apart from them, and one of another team among them.
			for i = 0, 8 do
				put(Team.crux, 10.1 + i * 0.2, 300 + i * 20)
			end
			put(Team.crux, 200, 300)
			put(Team.malis, 11, 300)
			-- One on the screen has none, and one's own side neither.
			put(Team.crux, 11, 20)
			put(Team.sharded, 90, 300)
			local list = Core.batch
			local function count(): number
				list:begin()
				Draw.reset()
				overlay:drawTop()
				list:finish()
				return list.count
			end
			local before = OverlayRenderer.apart
			assert.equal(before, nil)
			now.settings.indicators = false
			local others = count()
			now.settings.indicators = true
			assert.equal(count() - others, 11)
			OverlayRenderer.apart = 2
			local first, again = count(), count()
			OverlayRenderer.apart = before
			assert.equal(first - others, 3)
			-- What one frame had is no frame's after it.
			assert.equal(again - others, 3)
		end)
	end,

	["a disabled building's mark is the interface's icon"] = function()
		-- Fonts.spec holds its place and color to Java's.
		local list = drawn.setupRenderer()
		local region = Core.atlas:find("white")
		local cancel = Icon.cancel
		Icon.cancel = {
			getRegion = function(): any
				return region
			end,
		}
		list:begin()
		local ok, err = pcall(BuildingComp.drawDisabled, { x = 10, y = 20 })
		list:finish()
		Icon.cancel = cancel
		local count, source = list.count, list:source(0)
		drawn.teardownRenderer()
		assert.equal(ok, true, tostring(err))
		assert.equal(count, 1)
		assert.equal(source, region.texture)
	end,
})
