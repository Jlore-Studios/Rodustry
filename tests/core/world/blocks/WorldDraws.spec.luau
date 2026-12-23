--!strict
-- Rodustry: original file (GPL-3.0).
-- What the defense blocks (but the turrets), the power blocks and a block under construction draw, against Java's by
-- worlddraws.json (tools/extract/VectorsView.java's worldDraws): ten small worlds of them, where nodes are linked and
-- projectors have targets, each building in a random state, then placing them, and a node's links among plans.
local assert = require("../../../assert")
local BlockIndexer = require("../../../../src/core/ai/BlockIndexer")
local Blocks: any = require("../../../../src/core/content/Blocks")
local BuildPlan: any = require("../../../../src/core/entities/units/BuildPlan")
local Core: any = require("../../../../src/core/arc/Core")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../../drawn")
local GameState: any = require("../../../../src/core/core/GameState")
local Groups: any = require("../../../../src/core/gen/Groups")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local InputHandler = require("../../../../src/core/input/InputHandler")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local Liquid = require("../../../../src/core/type/Liquid")
local listeners = require("../../../../tools/listeners")
local Lod = require("../../../../src/core/graphics/Lod")
local Num = require("../../../../src/core/java/Num")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local Point2 = require("../../../../src/core/arc/math/geom/Point2")
local PowerNode = require("../../../../src/core/world/blocks/power/PowerNode")
local Renderer = require("../../../../src/core/core/Renderer")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Shaders = require("../../../../src/core/graphics/Shaders")
local Sprites = require("../../../../src/view/Sprites")
local Team = require("../../../../src/core/game/Team")
local Time = require("../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../src/core/Vars")
local World = require("../../../../src/core/core/World")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/worlddraws.json"))

local content: any, atlas: any = nil, nil
local loaded: { [any]: boolean } = {}
local function find(name: string): any
	local block = Vars.content:block(name)
	if not loaded[block] then
		loaded[block] = true
		block:loadIcon()
		block:load()
	end
	return block
end

-- Runs a draw that ends with text, which has no font here, as Java's untilText does.
local function untilText(run: () -> ())
	local ok, why = pcall(run)
	if not ok and not string.find(tostring(why), "not yet ported (", 1, true) then
		error(why, 0)
	end
	assert.equal(ok, false, "text needs a font")
	local font = string.find(string.lower(tostring(why)), "font", 1, true)
	assert.truthy(font ~= nil, tostring(why))
end

-- A building's field, by Java's name for it. One that a method of the class has the name of has Field after it.
local function fieldOf(build: any, name: string): string
	return if type(getmetatable(build)[name]) == "function" then name .. "Field" else name
end

local METHODS = { "draw", "drawCached", "drawSelect", "drawConfigure", "drawLight" }

-- Puts the case's state into a building.
local function state(b: any, case: any)
	for name, value in case.fields do
		local field = fieldOf(b, name)
		assert.truthy(b[field] ~= nil, `{case.block} has no {field}`)
		if type(value) == "number" then
			b[field] = f32(value)
			if name == "color" then
				b[field] = value
			end
		elseif type(value) == "table" then
			for i, item in value do
				b[field][i] = f32(item)
			end
		else
			b[field] = value
		end
	end
	b.efficiency, b.health, b.visualLiquid = f32(case.efficiency), f32(case.health), 0
	if case.status ~= nil then
		b.power.status = f32(case.status)
	end
	if case.liquid ~= nil then
		b.liquids:clear()
		b.liquids:add(Vars.content:liquid(case.liquid[1]), f32(case.liquid[2]))
	end
	if case.current ~= nil then
		b.current, b.previous = find(case.current), find(case.previous)
	end
	if case.unit ~= nil then
		-- The dummy's unit, which UnitType can't make yet: what the tether reads of it.
		local unit =
			{ x = f32(case.unit[1]), y = f32(case.unit[2]), elevation = f32(case.unit[3]), type = b.block.unitType }
		b.unit, b.hitsDisplay, b.time = unit, case.hitsDisplay, f32(case.time)
		assert.equal({ b:displayDPS(true), b:displayDPS(false), b:displayTotal(), b:displayHits() }, case.texts)
	end
	Time.delta, Time.time = f32(case.delta), f32(case.now)
	Lod.alpha2, Lod.l2 = f32(case.alpha2), case.l2
	Renderer.laserOpacity = f32(case.opacity)
	Vars.renderer.animateShields = case.animate
	Vars.state:set(if case.paused then GameState.State.paused else GameState.State.playing)
end

local function compare(failures: { string }, list: any, want: any, where: string)
	local why = drawn.difference(list, want)
	if why ~= nil then
		table.insert(failures, `{where}: {why}`)
	end
end

local function begin(list: any)
	list:begin()
	Draw.reset()
	Draw.z(30)
end

local function buildings(list: any, scenario: any, placed: { any }, failures: { string })
	for _, case in scenario.cases do
		local b = placed[case.at + 1]
		state(b, case)
		local k = 0
		for _, name in METHODS do
			local want = case.drawn[name]
			if want == nil then
				continue
			end
			k += 1
			begin(list)
			local function run()
				b[name](b)
			end
			if case.current ~= nil then
				Draw.shader(Shaders.blockbuild)
				run()
				Draw.shader()
			elseif case.unit ~= nil and (name == "draw" or name == "drawCached") then
				untilText(run)
			else
				run()
			end
			drawn.lights()
			list:finish()
			local where = `{case.at} {case.block}.{name}`
			compare(failures, list, want, where)
			if Draw.z() ~= f32(case.layers[k]) then
				table.insert(failures, `{where}: it leaves the layer {Draw.z()}, Java {case.layers[k]}`)
			end
			if case.current ~= nil then
				-- What the shader was told for each region: the region drawn, and how far along the building is.
				local icons = #b.current:getGeneratedIcons()
				for i = math.max(list.count - icons, 0), list.count - 1 do
					local shader: any = list:shader(i)
					assert.equal(shader.region.name, drawn.command(list, i)[2], where)
					assert.equal({ shader.progress, shader.time }, { b.progress, Time.time }, where)
				end
			end
		end
		for name, value in case.after do
			local got = b[fieldOf(b, name)]
			if not drawn.near(got, value) then
				table.insert(failures, `{case.at} {case.block}: {name} is {got} after, Java {value}`)
			end
		end
	end
end

local function places(list: any, scenario: any, failures: { string })
	Lod.alpha2, Lod.l2 = 1, true
	for i, case in scenario.places do
		local block = find(case.block)
		Time.time, Renderer.laserOpacity = f32(case.now), f32(case.opacity)
		begin(list)
		local function run()
			block:drawPlace(case.x, case.y, case.rotation, case.valid)
		end
		if case.block == "thermal-generator" then
			untilText(run)
		else
			run()
		end
		drawn.lights()
		list:finish()
		compare(failures, list, case.drawn, `place {i}, {case.block}`)
	end
end

local function plans(list: any, scenario: any, failures: { string })
	for i, case in scenario.plans do
		local all = Seq.new()
		for _, told in case.plans do
			local plan = BuildPlan.new(told[2], told[3], 0, find(told[1]))
			if PowerNode.instanceOf(plan.block) then
				plan.config = {}
				for j, point in told[4] do
					plan.config[j] = Point2.new(point[1], point[2])
				end
			end
			all:add(plan)
		end
		Time.time, Renderer.laserOpacity = f32(case.now), f32(case.opacity)
		local query = InputHandler.QueryEachable.new(nil, { all })
		begin(list)
		for _, plan in all do
			plan.block:drawPlanConfigTop(plan, query)
		end
		drawn.lights()
		list:finish()
		compare(failures, list, case.drawn, `plans {i}`)
	end
end

local function run(scenario: any)
	local list = drawn.setupRenderer()
	-- One atlas, whose error region is the one the blocks' regions are compared with.
	atlas = atlas or Sprites.atlas()
	Core.atlas = atlas
	Vars.renderer.fluidFrames = {}
	for i, kind in { "liquid", "gas" } do
		Vars.renderer.fluidFrames[i] = {}
		for j = 1, Liquid.animationFrames do
			Vars.renderer.fluidFrames[i][j] = atlas:find(`fluid-{kind}-{j - 1}`)
		end
	end
	Core.bundle = I18NBundle.createEmptyBundle()
	local texts = ObjectMap.new()
	texts:put("bar.dps", "{0} a second")
	texts:put("bar.damagetimetotal", "{0} in {1}")
	texts:put("bar.hits", "{0} hits")
	Core.bundle:setProperties(texts)

	Groups.clear()
	Vars.state = GameState.new()
	Vars.state.rules.lighting = true
	Vars.state.rules.fog = false
	Vars.player = {
		team = function()
			return Team.get(scenario.team)
		end,
	}
	local world: any
	local _, registered = listeners.capture(function()
		Vars.indexer = BlockIndexer.new()
		Vars.world = World.new()
	end)
	world = Vars.world
	listeners.add(registered)
	local ok, err = pcall(function()
		local tiles = world:resize(36, 36)
		world:beginMapLoad()
		tiles:fill()
		tiles:eachTile(function(tile: any)
			tile:setFloor(Blocks.stone:asFloor())
		end)
		world:endMapLoad()
		local placed = {}
		for i, put in scenario.puts do
			world:tile(put[2], put[3]):setBlock(find(put[1]), Team.get(put[4]), put[5])
			placed[i] = world:build(put[2], put[3])
		end
		for _, link in scenario.links do
			world:build(link[1], link[2]):configureAny(link[3])
		end
		for i, b in placed do
			b.id, b.wasVisible = scenario.ids[i][1], scenario.ids[i][2]
			if b.updateDirections ~= nil then
				b:updateDirections()
			elseif b.updateTargets ~= nil then
				b:updateTargets()
			end
			if b.power ~= nil then
				b.power.graph.lastPowerProduced = f32(scenario.graphs[i][1])
				b.power.graph.lastPowerNeeded = f32(scenario.graphs[i][2])
			end
		end
		local failures: { string } = {}
		buildings(list, scenario, placed, failures)
		places(list, scenario, failures)
		plans(list, scenario, failures)
		assert.equal(#failures, 0, `{#failures} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 12))}`)
	end)
	listeners.remove(registered)
	Groups.clear()
	Draw.shader()
	Draw.reset()
	Draw.z(0)
	drawn.teardownRenderer()
	if not ok then
		error(err, 0)
	end
end

local tests: { [string]: () -> () } = {}
for i, scenario in vectors.worlds do
	tests[`world {i}'s buildings, placements and plans draw what Java's do`] = function()
		-- The content is made once, by the first world. keep puts Vars back after each.
		Vars.init()
		Vars.headless = true
		if content == nil then
			Vars.content:createBaseContent()
			Vars.content:init()
			content = Vars.content
		end
		-- The longest range of the nodes placed so far, which Java starts anew for each world too.
		Vars.content, PowerNode.maxRange = content, 0
		run(scenario)
	end
end

tests["every block of the defense and power folders but the turrets is in one of the worlds"] = function()
	local seen: { [string]: boolean } = {}
	for _, scenario in vectors.worlds do
		for _, case in scenario.cases do
			seen[case.block] = true
		end
	end
	local count = 0
	for _ in seen do
		count += 1
	end
	assert.truthy(count >= 71, `{count} blocks`)
end

return keep({ Core, Vars, Lod, Time, Renderer, PowerNode }, tests)
