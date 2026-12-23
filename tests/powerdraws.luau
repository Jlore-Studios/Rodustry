--!strict
-- Rodustry: original file (GPL-3.0).
-- What the power blocks draw, against Java: replays the worlds of data/upstream/vectors/powerdraws.json, which
-- tools/extract/VectorsPower.java's Draws writes (its comments say what each op holds). They run as powerreplay's do,
-- held to Java's bit for bit, and what they draw is held to Java's by tests/drawn.luau: every sprite the same one, in
-- the same order, on the same layer and in the same color to the bit, and in the same place within what drawn.near
-- allows. Every method here is the harness's, under its name.
--
-- Two things a block asks are other lanes' and not ported yet, so while a world runs they are what upstream's answer
-- here: Block.findPlan looks through the plans in order (InputHandler.QueryEachable without a tree), and drawPlaceText
-- notes its text, which needs a font.

local fs = require("@lune/fs")
local json = require("../tools/json")

local Block: any = require("../src/core/world/Block")
local BuildPlan: any = require("../src/core/entities/units/BuildPlan")
local Core: any = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local DrawFlame = require("../src/core/world/draw/DrawFlame")
local DrawList = require("../src/view/DrawList")
local GameState = require("../src/core/core/GameState")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Layer = require("../src/core/graphics/Layer")
local LightRenderer = require("../src/core/graphics/LightRenderer")
local Lod = require("../src/core/graphics/Lod")
local Num = require("../src/core/java/Num")
local Point2 = require("../src/core/arc/math/geom/Point2")
local Renderer = require("../src/core/core/Renderer")
local Seq = require("../src/core/arc/struct/Seq")
local Sprites = require("../src/view/Sprites")
local Team = require("../src/core/game/Team")
local Tile: any = require("../src/core/world/Tile")
local Time = require("../src/core/arc/util/Time")
local Vars: any = require("../src/core/Vars")
local drawn = require("./drawn")
local powerreplay = require("./powerreplay")

local float = Num.intBitsToFloat
local block, buildAt = powerreplay.block, powerreplay.buildAt

local powerdraws = {}

-- What null decodes to, since a hole would shorten its array.
local NULL = powerreplay.NULL

function powerdraws.scenarios(): { any }
	return json.decode(fs.readFile("data/upstream/vectors/powerdraws.json"), { null = NULL }).scenarios
end

-- Whether a block is one of this lane's: its class, or one it extends, is a module of world/blocks/power.
local POWER: { [any]: boolean } = {}
for _, name in
	string.split("Battery BeamNode LightBlock PowerBlock PowerDiode PowerDistributor PowerGenerator PowerNode", " ")
do
	POWER[(require :: any)(`../src/core/world/blocks/power/{name}`)] = true
end

local function powers(of: any): boolean
	local class = getmetatable(of)
	while class ~= nil do
		if POWER[class] then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

local function show(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local out = {}
	for i, item in value do
		out[i] = show(item)
	end
	return `[{table.concat(out, ", ")}]`
end

local lights: any = nil
local texts: { any } = {}

-- The renderer is only there while something draws, so that the worlds run as a server's do.
local function start()
	local frames = { {}, {} }
	for i = 1, 100 do
		frames[1][i], frames[2][i] = Core.atlas:find("white"), Core.atlas:find("circle")
	end
	Vars.renderer = { lights = lights, drawLight = true, fluidFrames = frames }
	table.clear(texts)
	Draw.reset()
	Draw.blend()
	Draw.z(Layer.block)
	Core.batch:begin()
end

-- What was drawn since start(), and the lights it added, against Java's five entries from the one at `from`.
local function take(want: { any }, from: number, where: string)
	local function same(what: string, commands: any)
		local difference = drawn.difference(Core.batch, commands)
		if difference ~= nil then
			error(`{where}{what}: {difference}`, 0)
		end
	end
	same("", want[from])
	local color, z = Num.floatToRawIntBits(Draw.getColorPacked()) % 4294967296, Draw.z()
	if color ~= want[from + 1] or z ~= Num.f32(want[from + 2]) then
		error(`{where}: leaves the color {color} and the layer {z}, not {want[from + 1]} and {want[from + 2]}`, 0)
	end
	local blending = drawn.blendName(Draw.getBlend())
	if blending ~= want[from + 3] then
		error(`{where}: leaves the blending {blending}, not {want[from + 3]}`, 0)
	end
	Core.batch:begin()
	drawn.lights()
	same(", its lights", want[from + 4])
	Vars.renderer = nil
end

local ops: { [string]: (o: any, scenario: any, where: string) -> () } = {}

function ops.look(o)
	local laser, alpha1, alpha2, now, delta =
		float(o.out[1]), float(o.out[2]), float(o.out[3]), float(o.out[4]), float(o.out[5])
	Renderer.laserOpacity = laser
	Lod.alpha1, Lod.alpha2 = alpha1, alpha2
	Lod.l1, Lod.l2 = alpha1 >= Num.f32(1 / 255), alpha2 >= Num.f32(1 / 255)
	Time.time, Time.globalTime = now, now
	Time.delta = delta
end

function ops.flame(o)
	local of = block(o.block)
	of.drawer = DrawFlame.new()
end

function ops.paused(o)
	Vars.state:set(if o.value then GameState.State.paused else GameState.State.playing)
end

function ops.seen(o)
	buildAt(o.x, o.y).wasVisible = o.value
end

function ops.draw(o, _, where)
	local at = 0
	local all = powerreplay.buildings()
	-- The harness's number: the ids count from 1, in the order the buildings were made.
	local made, ids = table.clone(all), {}
	table.sort(made, function(a, b)
		return a.id < b.id
	end)
	for i, b in made do
		ids[i] = b.id
		b.id = i
	end
	for _, b in all do
		if not powers(b.block) then
			continue
		end
		at += 1
		local want, label = o.out[at], `{where}, {b.block.name} at {b.tile.x}, {b.tile.y}, {o.method}`
		if want == nil or b:pos() ~= want[1] then
			error(`{label}: Java draws another building`, 0)
		end
		start()
		b[o.method](b)
		take(want, 2, label)
	end
	for i, b in made do
		b.id = ids[i]
	end
	if at ~= #o.out then
		error(`{where}: drew {at} buildings, Java {#o.out}`, 0)
	end
end

function ops.shape(o, _, where)
	local b = buildAt(o.x, o.y)
	local tile = b.tile
	b.tile = Vars.emptyTile
	start()
	b:draw()
	b.tile = tile
	take(o.out, 1, where)
end

function ops.place(o, _, where)
	powerreplay.sortAll()
	start()
	block(o.block):drawPlace(o.x, o.y, o.rot, o.valid)
	local label = `{where}, {o.block} at {o.x}, {o.y}`
	take(o.out, 1, label)
	local got, want = show(texts), show(o.texts)
	if got ~= want then
		error(`{label}: shows {got}, Java {want}`, 0)
	end
end

function ops.potentialLinks(o, _, where)
	powerreplay.sortAll()
	start()
	block(o.block):drawPotentialLinks(o.x, o.y)
	take(o.out, 1, `{where}, {o.block} at {o.x}, {o.y}`)
end

function ops.path(o, _, where)
	local points = Seq.new()
	for i = 0, o.count - 1 do
		points:add(Point2.new(o.x + o.dx * i, o.y + o.dy * i))
	end
	block(o.block):changePlacementPath(points, o.rot, o.diagonal)
	local got = {}
	for _, p in points do
		table.insert(got, { p.x, p.y })
	end
	local kept, want = show(got), show(o.out)
	if kept ~= want then
		error(`{where}, {o.block}: keeps {kept}, Java {want}`, 0)
	end
end

function ops.plans(o, _, where)
	local list = Seq.new()
	for _, p in o.plans do
		local config = p[5]
		if config == NULL then
			config = nil
		elseif type(config) == "table" then
			local points = {}
			for i, point in config do
				points[i] = Point2.new(point[1], point[2])
			end
			config = points
		end
		list:add(BuildPlan.new(p[2], p[3], p[4], if p[1] == NULL then nil else block(p[1]), config))
	end
	for i, plan in list do
		local want, label = o.out[i + 1], `{where}, plan {i}`
		if want == NULL then
			continue
		end
		start()
		plan.block:drawPlanRegion(plan, list)
		take(want[1], 1, `{label}, region`)
		start()
		plan.block:drawPlanConfigTop(plan, list)
		take(want[2], 1, `{label}, links`)
	end
end

local atlas: any = nil

-- Runs a world with upstream's sprites, the power blocks loaded, a player and Java's settings, all undone afterwards:
-- the content is shared with the other specs, which run without a view.
function powerdraws.run(scenario: any)
	atlas = atlas or Sprites.atlas()
	atlas:setErrorRegion("error")
	lights = LightRenderer.new()
	local saved: { { any } } = {}
	local function set(at: any, name: string, value: any)
		table.insert(saved, { at, name, rawget(at, name) })
		at[name] = value
	end
	set(Core, "atlas", atlas)
	set(Core, "batch", DrawList.new())
	set(Core, "bundle", I18NBundle.createEmptyBundle())
	Core.bundle:getProperties():put("bar.efficiency", "efficiency {0}")
	set(Draw, "sclField", 0.25)
	set(Vars, "renderer", nil)
	set(Vars, "player", {
		team = function()
			return Team.sharded
		end,
	})
	set(Vars, "emptyTile", Vars.emptyTile or Tile.new(32767 - 20, 32767 - 20))
	set(Block, "findPlan", function(list: any, _x: number, _y: number, predicate: (any) -> boolean): any
		return list:find(predicate)
	end)
	set(Block, "drawPlaceText", function(_: any, text: string, x: number, y: number, valid: boolean): number
		table.insert(texts, { text, x, y, valid } :: { any })
		return 0
	end)
	set(Renderer, "laserOpacity", 0.5)
	for _, name in { "l1", "l2", "alpha1", "alpha2" } do
		set(Lod, name, (Lod :: any)[name])
	end
	for _, name in { "time", "globalTime", "delta" } do
		set(Time, name, (Time :: any)[name])
	end
	for name, op in ops do
		set(powerreplay.ops, name, op)
	end

	-- Loading fills a block, its drawer and that one's drawers.
	local loaded: { [any]: any } = {}
	local function keep(of: any)
		if type(of) == "table" and loaded[of] == nil then
			loaded[of] = table.clone(of)
			keep(of.drawer)
			for _, drawer in of.drawers or {} do
				keep(drawer)
			end
		end
	end
	local ok, err = pcall(function()
		local headless = Vars.headless
		Vars.headless = false
		for _, one in Vars.content:blocks() do
			if powers(one) then
				keep(one)
				one:loadIcon()
				one:load()
			end
		end
		Vars.headless = headless
		powerreplay.run(scenario)
	end)
	for of, before in loaded do
		for field in table.clone(of) do
			if before[field] == nil then
				of[field] = nil
			end
		end
		for field, value in before do
			of[field] = value
		end
	end
	Vars.state.rules.lighting, Vars.state.rules.editor = false, false
	for i = #saved, 1, -1 do
		local s = saved[i]
		s[1][s[2]] = s[3]
	end
	if not ok then
		error(err, 0)
	end
end

return powerdraws
