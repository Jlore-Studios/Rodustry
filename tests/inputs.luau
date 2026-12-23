--!strict
-- Rodustry: original file (GPL-3.0).
-- The worlds, the units and the stand-ins the specs of mindustry/input play in, as tools/extract/VectorsAiInput.java makes
-- them from the same draws, and the log their steps are compared by.
--
-- The world, the units and the handler are the port's. The player, the pointer, the renderer and the interface are
-- probes, as they are in Java.

local Administration = require("../src/core/net/Administration")
local Binding = require("../src/core/input/Binding")
local TextureAtlas: any = require("../src/core/arc/graphics/g2d/TextureAtlas")
local Texture: any = require("../src/core/arc/graphics/Texture")
local ContentType: any = require("../src/core/ctype/ContentType")
local ConstructBlock: any = require("../src/core/world/blocks/ConstructBlock")
local DrawList: any = require("../src/view/DrawList")
local Liquid: any = require("../src/core/type/Liquid")
local scenes: any = require("./scenes")
local TextureRegionDrawable: any = require("../src/core/arc/scene/style/TextureRegionDrawable")
local TextureRegion: any = require("../src/core/arc/graphics/g2d/TextureRegion")
local Icon: any = require("../src/core/gen/Icon")
local Fonts: any = require("../src/core/ui/Fonts")
local Font: any = require("../src/core/arc/graphics/g2d/Font")
local Build = require("../src/core/world/Build")
local BuildPlan = require("../src/core/entities/units/BuildPlan")
local Camera = require("../src/core/arc/graphics/Camera")
local Core: any = require("../src/core/arc/Core")
local EntityGroup = require("../src/core/entities/EntityGroup")
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local GameState = require("../src/core/core/GameState")
local Groups = require("../src/core/gen/Groups")
local InputHandler: any = require("../src/core/input/InputHandler")
local Mathf = require("../src/core/arc/math/Mathf")
local MockInput = require("../src/core/arc/mock/MockInput")
local Num = require("../src/core/java/Num")
local Planets: any = require("../src/core/content/Planets")
local Point2 = require("../src/core/arc/math/geom/Point2")
local Position = require("../src/core/arc/math/geom/Position")
local Rules = require("../src/core/game/Rules")
local Seq = require("../src/core/arc/struct/Seq")
local Settings = require("../src/core/arc/Settings")
local Team: any = require("../src/core/game/Team")
local Teams = require("../src/core/game/Teams")
local Tile = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local Tmp = require("../src/core/arc/util/Tmp")
local Vars: any = require("../src/core/Vars")
local JavaArray = require("../src/core/java/JavaArray")

local f32 = Num.f32
local State = GameState.State

local OP, RESULT, STATE, PLANS, CALLED, PLAYER, EVENT, LAST, FOUND = 1, 2, 3, 4, 5, 6, 8, 9, 10

local GROUND = {
	"stone",
	"stone",
	"stone",
	"stone",
	"stone",
	"stone",
	"sand-floor",
	"darksand",
	"shallow-water",
	"deep-water",
}
local ORES = { "ore-copper", "ore-lead", "ore-coal", "ore-titanium", "ore-scrap" }
-- stylua: ignore
local BUILT = {
	"conveyor", "conveyor", "titanium-conveyor", "junction", "router", "sorter", "bridge-conveyor", "conduit",
	"copper-wall", "copper-wall-large", "duo", "hail", "mender", "container", "ground-factory", "silicon-smelter", "door",
	"power-node", "battery", "liquid-router", "mechanical-drill", "unloader", "illuminator", "additive-reconstructor",
	"payload-router",
}
-- stylua: ignore
local PLACED = {
	"conveyor", "conveyor", "titanium-conveyor", "junction", "router", "sorter", "bridge-conveyor", "conduit",
	"pulse-conduit", "copper-wall", "copper-wall-large", "thorium-wall-large", "duo", "mender", "power-node",
	"power-node-large", "duct", "duct-bridge", "plastanium-conveyor", "bridge-conduit", "phase-conveyor", "container",
	"ground-factory", "mechanical-drill", "illuminator", "item-source", "tile-logic-display", "beam-node", "surge-tower", "payload-conveyor",
	"armored-conveyor",
}
local UNIT_TYPES = { "dagger", "nova", "mega", "quad", "flare", "poly", "alpha", "horizon", "mace" }
local PLAYER_TYPES = { "alpha", "poly", "mega", "nova", "quad", "dagger", "beta", "gamma", "crawler" }
local DELTAS = { 1, 1, 0.5, 1.75, 3, 5, 40 }

type Log = { hash: number, rows: number, kept: { [number]: any }, bad: string? }
local log: Log = nil :: any

local scratch = buffer.create(4)

local function bits(v: any): number
	if type(v) == "boolean" then
		return if v then 1 else 0
	end
	buffer.writef32(scratch, 0, v)
	return if v ~= v then 0x7fc00000 else buffer.readi32(scratch, 0)
end

local function mul32(a: number, b: number): number
	local low = bit32.band(a, 0xffff) * b
	local high = bit32.band(bit32.rshift(a, 16) * bit32.band(b, 0xffff), 0xffff)
	return bit32.band(low + high * 0x10000, 0xffffffff)
end

local function row(...: number)
	local values = { ... }
	local hash = log.hash
	for _, value in values do
		buffer.writei32(scratch, 0, value)
		for b = 0, 3 do
			hash = mul32(bit32.bxor(hash, buffer.readu8(scratch, b)), 0x01000193)
		end
	end
	log.hash = hash
	local want = log.kept[log.rows]
	if want ~= nil and log.bad == nil then
		if table.concat(want[3], ",") ~= table.concat(values, ",") then
			log.bad = `row {log.rows}: expected {table.concat(want[3], ",")}\n      got {table.concat(values, ",")}`
		elseif bit32.band(want[2], 0xffffffff) ~= hash then
			log.bad = `a row before row {log.rows}, after the last one kept`
		end
	end
	log.rows += 1
end

local function pick(rand: any, from: { any }): any
	return from[rand:randomInt(#from - 1) + 1]
end

local function one(rand: any, odds: number): boolean
	return rand:randomInt(odds) == 0
end

local function item(rand: any): any
	return Vars.content:item(rand:randomInt(5))
end

local function blockOf(rand: any, from: { string }): any
	return Vars.content:block(pick(rand, from))
end

-- The case at hand.
local W, H = 26, 20
local FIRST = 10000000
local handler: any, player: any, pointer: any, config: any
local units: { any } = {}
local builds: any = Seq.new()
-- What the scene, the renderer, the chat and the network say.
local flags: { [string]: any } = {}

local function code(v: any): number
	if v == nil then
		return -1
	elseif getmetatable(v) == Tile then
		return v:pos()
	elseif getmetatable(v) == BuildPlan then
		return Point2.pack(v.x, v.y)
	elseif v.block ~= nil then
		return v:pos()
	end
	-- The units a case makes have ids of its own. One the game makes, a turret's or a core's, goes by its type.
	return if v.id >= FIRST then v.id else -10 - v.type.id
end

local function id(content: any): number
	return if content == nil then -1 else content.id
end

local function int32(x: number): number
	return Num.int32(x)
end

-- What a plan's config is, as a number.
local function setting(v: any): number
	if v == nil then
		return -1
	elseif type(v) == "number" then
		return v
	elseif type(v) == "boolean" then
		return if v then -3 else -2
	elseif getmetatable(v) == Point2 then
		return int32(bit32.bxor(Point2.pack(v.x, v.y) % 0x100000000, 0x5000000))
	elseif JavaArray.kind(v) == "Point2" then
		local hash = 7
		for _, p in v do
			hash = int32(hash * 31 + Point2.pack(p.x, p.y))
		end
		return hash
	elseif v.getContentType ~= nil then
		return 100000 * (v:getContentType().ordinal + 1) + v.id
	end
	return 7777
end

local function plannedConfig(rand: any): any
	local function point(): any
		local x = rand:randomInt(-4, 4)
		return Point2.new(x, rand:randomInt(-4, 4))
	end
	local kind = rand:randomInt(5)
	if kind == 0 then
		return point()
	elseif kind == 1 then
		local first = point()
		return { first, point() }
	elseif kind == 2 then
		return item(rand)
	end
	return nil
end

local PlayerProbe: any = { components = { PlayerComp = true } }
PlayerProbe.__index = PlayerProbe
for name, method in Position :: any do
	if type(method) == "function" then
		PlayerProbe[name] = method
	end
end
function PlayerProbe.getX(self: any): number
	return self.x
end
function PlayerProbe.getY(self: any): number
	return self.y
end
function PlayerProbe.set(self: any, x: any, y: number?)
	if y == nil then
		x, y = x:getX(), x:getY()
	end
	self.x, self.y = x, y
end
function PlayerProbe.dead(self: any): boolean
	return self.gone
end
function PlayerProbe.isBuilder(self: any): boolean
	return not self.gone and self.unit:canBuild()
end
function PlayerProbe.getPreviewPlans(self: any): any
	return self.previews
end
function PlayerProbe.isLocal(_self: any): boolean
	return true
end
function PlayerProbe.setUnit(self: any, unit: any)
	if self.unit == unit then
		return
	end
	row(CALLED, 1, code(unit))
	self.unit = unit
end
-- UnitController's, which does nothing
function PlayerProbe.removed(_self: any, _unit: any) end
function PlayerProbe.clearUnit(_self: any)
	row(CALLED, 2)
end
function PlayerProbe.checkSpawn(_self: any)
	row(CALLED, 3)
end
function PlayerProbe.bestCore(self: any): any
	return self.team:core()
end
function PlayerProbe.coloredName(_self: any): string
	return "player"
end

local Pointer: any = setmetatable({}, { __index = MockInput })
Pointer.__index = Pointer
function Pointer.mouseX(self: any): number
	return self.x
end
function Pointer.mouseY(self: any): number
	return self.y
end
function Pointer.keyDown(self: any, key: any): boolean
	if key == Binding.diagonalPlacement then
		return self.diagonal
	end
	return key == Binding.rebuildSelect and self.rebuild
end

local inventory: any = {
	showFor = function(_self: any, b: any)
		row(CALLED, 10, code(b))
	end,
	hide = function()
		row(CALLED, 11)
	end,
}

local planConfig: any = {
	hide = function()
		row(CALLED, 15)
	end,
	showConfig = function(_self: any, plan: any)
		row(CALLED, 19, code(plan))
	end,
}

local Config: any = {}
Config.__index = Config
function Config.forceHide(self: any)
	row(CALLED, 12)
	self.shown, self.on = false, nil
end
function Config.isShown(self: any): boolean
	return self.shown
end
function Config.getSelected(self: any): any
	return self.on
end
function Config.showConfig(self: any, b: any)
	row(CALLED, 13, code(b))
	self.shown, self.on = true, b
end
function Config.hasConfigMouse(self: any): boolean
	return self.mouse
end
function Config.hideConfig(self: any)
	row(CALLED, 14)
	self.shown = false
end

local Handler: any = setmetatable({}, { __index = InputHandler })
Handler.__index = Handler
function Handler.useSchematic() end
function Handler.multiUnitSelect(self: any): boolean
	return self.multi
end

local function teamOf(rand: any): any
	local n = rand:randomInt(5)
	return if n < 4 then Team.sharded elseif n == 4 then Team.crux else Team.derelict
end

local function fits(block: any, x: number, y: number): boolean
	local off = block.sizeOffset
	for dx = 0, block.size - 1 do
		for dy = 0, block.size - 1 do
			local tile = Vars.world:tile(x + dx + off, y + dy + off)
			if tile == nil or tile.build ~= nil then
				return false
			end
		end
	end
	return true
end

local BELT = 8
local beltX, beltY = 0, 0
local function belt(i: number): (number, number)
	return beltX + math.min(i, 4), beltY + math.max(i - 4, 0)
end

local function updateTeams()
	Vars.state.teams:updateTeamStats()
	Groups.unit:updatePhysics()
end

local function makeCase(rand: any)
	Groups.clear()
	Vars.state:set(State.playing)
	Vars.state.teams = Teams.new()
	Vars.state.rules = Rules.new()
	local rules = Vars.state.rules
	rules.placeRangeCheck = one(rand, 4)
	rules.itemDepositCooldown = rand:random(2)
	rules.derelictRepair = not one(rand, 5)
	rules.editor = one(rand, 12)
	-- a small world, which the default radius of a core would close to the other team
	rules.enemyCoreBuildRadius = rand:random(80)
	if one(rand, 1) then
		rules.planet = Planets.sun -- where every planet's blocks can be built
	end
	rules.possessionAllowed = not one(rand, 5)
	Vars.world:loadGenerator(W, H, function(tiles: any)
		for y = 0, H - 1 do
			for x = 0, W - 1 do
				local floor = blockOf(rand, GROUND)
				local ore = if one(rand, 5) then blockOf(rand, ORES) else Vars.content:block("air")
				local wall = Vars.content:block(if one(rand, 14) then "stone-wall" else "air")
				tiles:set(x, y, Tile.new(x, y, floor, ore, wall))
			end
		end
	end)
	for i = 0, 29 do
		local block = if i < 2
			then Vars.content:block("core-shard")
			elseif i < 5 then Vars.content:block("ground-factory")
			else blockOf(rand, BUILT)
		local team = if i == 0 or (i > 1 and i < 5) then Team.sharded elseif i == 1 then Team.crux else teamOf(rand)
		local x, y = rand:randomInt(W - 1), nil :: any
		y = rand:randomInt(H - 1)
		local rotation = rand:randomInt(3)
		if i < 2 then
			x, y = 4 + i * 16, 4 + i * 10
		end
		if not fits(block, x, y) then
			continue
		end
		if i >= 26 then
			-- a site, not yet built
			if Build.validPlace(block, team, x, y, rotation) then
				Build.beginPlace(nil, block, team, x, y, rotation)
			end
			continue
		end
		Vars.world:tile(x, y):setBlock(block, team, rotation)
		local b = Vars.world:build(x, y)
		if b.items ~= nil and one(rand, 1) then
			local what = item(rand)
			b.items:set(what, rand:randomInt(1, 20))
		end
	end
	-- a belt that turns
	beltX = rand:randomInt(1, W - 8)
	beltY = rand:randomInt(1, H - 5)
	for i = 0, BELT - 1 do
		local x, y = belt(i)
		local conveyor = Vars.content:block("conveyor")
		if fits(conveyor, x, y) then
			Vars.world:tile(x, y):setBlock(conveyor, Team.sharded, if i < 4 then 0 else 1)
		end
	end
	builds:clear()
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile.build.tile == tile then
			builds:add(tile.build)
		end
	end

	table.clear(units)
	for i = 0, 8 do
		local type = Vars.content:unit(
			if i == 1
				then (if one(rand, 1) then "mega" else "quad")
				else pick(rand, if i == 0 then PLAYER_TYPES else UNIT_TYPES)
		)
		local unit = type:create(if i < 6 then Team.sharded else Team.crux)
		unit.id = FIRST + i
		local x = rand:random(W * 8)
		unit:set(x, rand:random(H * 8))
		unit.rotation = rand:random(360)
		if type.canBoost then
			unit.elevation = rand:randomInt(1)
		end
		unit:add()
		units[i + 1] = unit
	end
	player.team = Team.sharded
	player.unit = units[1]
	player.gone = false
	player:set(units[1].x, units[1].y)
	units[1]:setController(player)
	updateTeams()
end

local function clearHandler(rand: any)
	handler:reset()
	handler.block = nil
	handler.overrideLineRotation = false
	handler.rotation = rand:randomInt(3)
	handler.droppingItem = false
	handler.isBuilding = true
	handler.controlledType = nil
	handler.recentRespawnTimer = 0
	handler.controlInterval:clear()
	handler.spectating = nil
	handler.commandMode, handler.commandRect, handler.tappedOne = false, false, false
	handler.linePlans:clear()
	handler.selectPlans:clear()
	handler:updateSelectQuadtree()
	config.shown, config.mouse = false, false
	config.on = nil
	handler.wasShooting = false
	handler.line.rotation = 0
	handler.logicCutsceneZoom = -1
	player.justSwitchFrom = nil
	player.typing = false
	player.selectedBlock = nil
	player.selectedRotation = 0
	table.clear(flags)
	handler.multi = false
	Tmp.v1:setZero() -- canDropPayload goes by what it last held
	for _, block in Vars.content:blocks() do
		block.lastConfig = nil
	end
	Vars.state:set(State.playing)
end

-- Puts the mouse on something, or anywhere.
local function aim(rand: any)
	pointer.x = rand:randomInt(800)
	pointer.y = rand:randomInt(600)
	local x = rand:random(W * 8)
	local y = rand:random(H * 8)
	local at = rand:randomInt(4)
	if at <= 2 then
		pointer.x, pointer.y = 400, 300
		local on = if at == 0
			then units[rand:randomInt(#units - 1) + 1]
			else builds:get(rand:randomInt(builds.size - 1))
		x = f32(on.x + rand:range(5))
		y = f32(on.y + rand:range(5))
	end
	Core.camera.position:set(x, y)
	Core.camera:update()
end

local function plans(which: number, all: any)
	for _, p in all do
		row(PLANS, which, p.x, p.y, p.rotation, id(p.block), bits(p.breaking), setting(p.config), bits(p.animScale))
	end
end

local function state()
	local _, low = Mathf.rand:getState(0)
	local position = Core.camera.position
	row(
		STATE,
		id(handler.block),
		handler.rotation,
		bits(handler.overrideLineRotation),
		bits(handler.droppingItem),
		bits(handler.itemDepositCooldown),
		bits(handler.commandMode),
		bits(handler.commandRect),
		id(handler.controlledType),
		bits(handler.logicHideHud),
		bits(handler.recentRespawnTimer),
		bits(handler.logicCutscene),
		bits(handler.logicCutsceneZoom),
		bits(handler.wasShooting),
		bits(handler.isBuilding),
		code(handler.lastUnit),
		code(handler.spectating),
		bits(handler:isUsingSchematic()),
		bits(position.x),
		bits(position.y)
	)
	plans(1, handler.linePlans)
	plans(2, handler.selectPlans)
	plans(3, player.unit.plans)
	plans(4, handler.lastPlans)
	for _, u in handler.selectedUnits do
		row(FOUND, 1, code(u))
	end
	for _, b in handler.commandBuildings do
		row(FOUND, 2, b:pos())
	end
	row(
		PLAYER,
		bits(player.gone),
		code(player.unit),
		code(player.unit.mineTile),
		player.unit.stack.amount,
		bits(player.unit.updateBuilding),
		bits(player.typing),
		id(player.selectedBlock),
		player.selectedRotation,
		bits(player.shooting),
		Vars.state.teams:get(Team.sharded).plans.size,
		int32(low)
	)
end

-- A tile's x and y, or one off the map's edge.
local function spot(rand: any): (number, number)
	local x = rand:randomInt(-1, W)
	return x, rand:randomInt(-1, H)
end

local function delta(rand: any)
	local by = pick(rand, DELTAS)
	Time.setDeltaProvider(function(): number
		return by
	end)
	Time.update()
end

local function startLog(want: any)
	log = { hash = 0x811c9dc5, rows = 0, kept = {}, bad = nil }
	for _, kept in want.kept do
		log.kept[kept[1]] = kept
	end
end

-- Java's Atlas: a region for every name, but for some that end in "-full". Its size is the name's.
local function drawAtlas(): any
	local atlas: any = TextureAtlas.new()
	local asked: { [string]: boolean } = {}
	function atlas.find(self: any, name: string, ...: any): any
		if name ~= "" and not asked[name] then
			asked[name] = true
			local hash = 0
			for _, c in { string.byte(name, 1, -1) } do
				hash = (hash * 31 + c) % 0x10000
			end
			if string.sub(name, -5) ~= "-full" or hash % 3 == 0 then
				local w = 5 + hash % 36
				local h = w + 1 + hash % 9
				self:addRegion(name, Texture.new(name, w, h), 0, 0, w, h)
			end
		end
		return TextureAtlas.find(self, name, ...)
	end
	function atlas.has(_self: any, name: string): boolean
		return name == "error"
	end
	atlas:find("error")
	atlas:setErrorRegion("error")
	return atlas
end

-- Of what matches exactly, the names and the colors: a place matches within a tolerance.
local function hashOf(list: any): number
	local hash = 0x811c9dc5
	local function byte(value: number)
		hash = bit32.band(hash, 0xffffffff)
		hash = bit32.bxor(hash, value)
		-- times 0x01000193, which a double can't hold in one step
		hash = (hash * 0x193 + bit32.lshift(hash, 24)) % 0x100000000
	end
	local function color(packed: number)
		for i = 0, 3 do
			byte(bit32.band(bit32.rshift(packed, i * 8), 255))
		end
	end
	for i = 0, list.count - 1 do
		for _, c in { string.byte(list:source(i).name, 1, -1) } do
			byte(c)
		end
		if list:kind(i) == DrawList.SPRITE then
			color(list:color(i))
			color(list:mixColor(i))
		else
			color(list:mixColor(i))
			for n = 0, 3 do
				local _, _, corner = list:corner(i, n)
				color(corner)
			end
		end
	end
	return int32(hash)
end

-- How the places and sizes of all commands, added up, differ from Java's: x and y, then width and height. want holds them
-- from 4.
local function sumsDiffer(list: any, want: any): string?
	local sums = { 0, 0, 0, 0 }
	for i = 0, list.count - 1 do
		if list:kind(i) == DrawList.SPRITE then
			local x, y, _, _, w, h = list:sprite(i)
			sums[1] += x
			sums[2] += y
			sums[3] += w
			sums[4] += h
		else
			for n = 0, 3 do
				local x, y = list:corner(i, n)
				sums[1] += x
				sums[2] += y
			end
		end
	end
	for i, sum in sums do
		-- a command's float is off by less than a thousandth, and Java's sums are written as floats
		if sum ~= sum and want[i + 3] == "NaN" then
			-- Upstream draws some things nowhere: an arrow from a place to itself.
			continue
		end
		if
			want[i + 3] == "NaN"
			or not (math.abs(sum - want[i + 3]) <= 0.01 + list.count * 0.001 + math.abs(sum) * 1e-6)
		then
			return `the places add up to {table.concat(sums, " ")}, Java's to {table.concat(want, " ", 4)}`
		end
	end
	return nil
end

local function endLog(want: any): string?
	if log.bad == nil and (log.rows ~= want.rows or log.hash ~= bit32.band(want.hash, 0xffffffff)) then
		return `{log.rows} rows of {want.rows}, and the hash differs after the last one kept`
	end
	return log.bad
end

local function withGame(fn: (handler: any, player: any, pointer: any, config: any) -> ())
	local realNet = Vars.net
	-- The game's entities have ids from 0, below FIRST, whatever ran before: past the last int, the next starts over.
	EntityGroup.checkNextId(2147483647 - 1)
	Vars.headless = true
	Core.settings = Settings.new()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.initWorld()
	Core.graphics = {
		getWidth = function(): number
			return 800
		end,
		getHeight = function(): number
			return 600
		end,
	}
	pointer = setmetatable(MockInput.new(), Pointer)
	pointer.x, pointer.y, pointer.diagonal, pointer.rebuild = 0, 0, false, false
	Core.input = pointer
	Core.scene = {
		hasMouse = function(): boolean
			return flags.over == true
		end,
	}
	Core.camera = Camera.new()
	Core.camera.width, Core.camera.height = 160, 120
	Vars.renderer = {
		isCutscene = function(): boolean
			return flags.cutscene == true
		end,
	}
	Vars.ui = {
		chatfrag = {
			shown = function(): boolean
				return flags.chatting == true
			end,
		},
	}
	player =
		setmetatable({ id = 300, x = 0, y = 0, typing = false, selectedRotation = 0, shooting = false }, PlayerProbe)
	player.previews = Seq.new()
	Vars.player = player
	Vars.control = { sound = {} }
	Vars.net = setmetatable({
		server = function(): boolean
			return flags.host == true
		end,
		active = function(): boolean
			return flags.host == true or flags.client == true
		end,
		client = function(): boolean
			return flags.client == true
		end,
	}, { __index = realNet })
	local admins: any = Administration.new()
	admins.actionFilters:clear()
	admins:addActionFilter(function(a: any): boolean
		local hash = -1
		if a.plans ~= nil then
			hash = 1
			for _, p in a.plans do
				hash = int32(int32(hash * 31) + p)
			end
		end
		row(EVENT, 1, a.type.ordinal, hash)
		return true
	end)
	Vars.netServer = { admins = admins }
	-- A player's team is a field, as TeamComp's is, and other lanes call player:team(): a team that is called is itself.
	Team.__call = function(self: any): any
		return self
	end

	local function changed()
		row(EVENT, 2)
	end
	local function controlled(e: any)
		row(EVENT, 3, code(e.unit))
	end
	local ok, problem = pcall(function()
		handler = setmetatable({}, Handler)
		InputHandler.construct(handler)
		config = setmetatable({}, Config)
		handler.inv, handler.config, handler.planConfig = inventory, config, planConfig
		Vars.control.input = handler
		Events.run(EventType.Trigger.unitCommandChange, changed)
		Events.on(EventType.UnitControlEvent, controlled)
		fn(handler, player, pointer, config)
	end)

	Team.__call = nil
	table.clear(flags)
	table.clear(units)
	builds:clear()
	Groups.clear() -- while the world the units leave is still there
	Time.clear()
	if not ok then
		error(problem, 0)
	end
end

-- Draws on a list, with every sprite there is and a font.
local function drawing(font: string): any
	local list = DrawList.new()
	Core.batch = list
	Core.atlas = drawAtlas()
	-- Renderer.getFluidFrames
	local frames: { { any } } = { {}, {} }
	for i, kind in { "liquid", "gas" } do
		for j = 0, Liquid.animationFrames - 1 do
			frames[i][j + 1] = Core.atlas:find(`fluid-{kind}-{j}`)
		end
	end
	Vars.renderer.getFluidFrames = function(): { { any } }
		return frames
	end
	Vars.content:block("ore-copper").playerUnmineable = true
	for _, names in { GROUND, ORES, BUILT, PLACED, { "core-shard", "air", "stone-wall" } } do
		for _, name in names do
			local block = Vars.content:block(name)
			block:load()
			block:loadIcon()
		end
	end
	for _, type in { ContentType.item, ContentType.liquid, ContentType.unit } do
		for _, content in Vars.content:getBy(type) do
			content:loadIcon()
		end
	end
	for _, block in Vars.content:blocks() do
		-- a plan to break something has the block that stands there
		if ConstructBlock.instanceOf(block) then
			block:load()
			block:loadIcon()
		end
	end
	-- drawSelection's text, and the icons of loopPayloadCommand
	local page: any = Texture.new("font", 256, 256)
	page.name = "font"
	local text_ = Font.FontData.new(scenes.fontFile(font), false)
	Fonts.outline = Font.new(text_, TextureRegion.new(page), true)
	Icon.download = TextureRegionDrawable.new(Core.atlas:find("icon-download"))
	Icon.upload = TextureRegionDrawable.new(Core.atlas:find("icon-upload"))
	return list
end

-- Plays on with another handler, pointer and config fragment.
local function use(...: any)
	handler, pointer, config = ...
end

-- What the log has said wrong so far.
local function bad(): string?
	return log.bad
end

return {
	OP = OP,
	RESULT = RESULT,
	STATE = STATE,
	PLANS = PLANS,
	CALLED = CALLED,
	PLAYER = PLAYER,
	EVENT = EVENT,
	LAST = LAST,
	FOUND = FOUND,
	GROUND = GROUND,
	ORES = ORES,
	BUILT = BUILT,
	PLACED = PLACED,
	UNIT_TYPES = UNIT_TYPES,
	FIRST = FIRST,
	W = W,
	H = H,
	BELT = BELT,
	bits = bits,
	row = row,
	pick = pick,
	one = one,
	item = item,
	blockOf = blockOf,
	int32 = int32,
	setting = setting,
	plannedConfig = plannedConfig,
	code = code,
	id = id,
	teamOf = teamOf,
	fits = fits,
	belt = belt,
	updateTeams = updateTeams,
	makeCase = makeCase,
	clearHandler = clearHandler,
	aim = aim,
	plans = plans,
	state = state,
	spot = spot,
	delta = delta,
	startLog = startLog,
	endLog = endLog,
	drawAtlas = drawAtlas,
	hashOf = hashOf,
	sumsDiffer = sumsDiffer,
	units = units,
	builds = builds,
	flags = flags,
	drawing = drawing,
	withGame = withGame,
	PlayerProbe = PlayerProbe,
	Config = Config,
	inventory = inventory,
	planConfig = planConfig,
	use = use,
	bad = bad,
}
