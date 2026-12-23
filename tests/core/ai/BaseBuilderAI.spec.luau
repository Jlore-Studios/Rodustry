--!strict
-- Rodustry: original file (GPL-3.0).
-- BaseBuilderAI (src/core/ai/BaseBuilderAI.luau) against Java's: hundreds of ticks in six worlds, the way it finds from
-- the spawn to the enemy's core and every part it plans, with every other part built, then
-- the units its cores make (pathbases.json).

local assert = require("../../assert")
local baseparts = require("../../baseparts")
local pathworlds = require("../../pathworlds")
local BaseBuilderAI: any = require("../../../src/core/ai/BaseBuilderAI")
local BaseRegistry = require("../../../src/core/ai/BaseRegistry")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local Fx: any = require("../../../src/core/content/Fx")
local GameState = require("../../../src/core/core/GameState")
local Mathf = require("../../../src/core/arc/math/Mathf")
local PathClock = require("../../../src/core/ai/PathClock")
local Num = require("../../../src/core/java/Num")
local Pathfinder = require("../../../src/core/ai/Pathfinder")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Seq = require("../../../src/core/arc/struct/Seq")
local SpawnGroup = require("../../../src/core/game/SpawnGroup")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local Vars: any = require("../../../src/core/Vars")

local worlds = baseparts.vectors.worlds
local teams = { endless = Team.sharded, nowhere = Team.green } :: { [string]: any }

-- Loads a world with a builder, whose field is ready, but in the endless world.
local function load(w: any): (any, any)
	local team = teams[w.name] or Team.crux
	pathworlds.load(w)
	Vars.pathfinder = Pathfinder.new()
	pathworlds.loaded()
	Vars.state.state = GameState.State.playing
	local rules = Vars.state.rules
	rules.spawns = if w.name == "sealed" then Seq.new() else Seq.with(SpawnGroup.new(UnitTypes.dagger))
	rules.teams:get(team).aiCoreSpawn = false
	rules.teams:get(team).buildAiTier = w.tier
	if w.name ~= "endless" then
		Vars.pathfinder:getField(team, Pathfinder.costGround, Pathfinder.fieldCore)
	end
	PathClock.maxSteps = -1
	Vars.pathfinder:run()
	local data = Vars.state.teams:get(team)
	return BaseBuilderAI.new(data), data
end

local function name(config: any): any
	return if config == nil then "" else config.name
end

-- The units its cores make. A unit here is a stand-in, for UnitType.create isn't ported: it
-- draws as many random numbers as Java's does.
local function runUnits(w: any, ai: any, data: any)
	local team = data.team
	Vars.state.rules.teams:get(team).aiCoreSpawn = true
	local got: { any } = {}
	local shown, made, ticks = 0, 0, 0
	local spawn = Fx.spawn
	local type_ = if data:hasCore() then data:core().block.unitType else UnitTypes.alpha
	local create = rawget(type_, "create")
	type_.create = function(_self: any, unitTeam: any): any
		assert.equal(unitTeam, team)
		for _ = 1, w.draws do
			Mathf.rand:nextLong()
		end
		return {
			set = function(self: any, at: any)
				self.x, self.y = at.x, at.y
			end,
			add = function(self: any)
				made += 1
				data:updateCount(type_, 1)
				table.insert(got, { type_.name, Num.floatToIntBits(self.x), Num.floatToIntBits(self.y) })
			end,
		}
	end
	Fx.spawn = {
		at = function(_self: any, unit: any)
			assert.truthy(unit.x)
			shown += 1
		end,
	}
	Mathf.rand:setSeed(59 + (table.find(worlds, w) :: number))
	for _ = 1, w.draws do
		Mathf.rand:nextLong()
	end
	local ok, err = pcall(function()
		while #got < #w.units do
			-- The editor's cores make none.
			Vars.state.rules.editor = w.name == "sealed" and ticks < 10
			ticks += 1
			Time.update()
			ai:update()
			data.plans:clear()
			table.insert(got, data:countType(UnitTypes.alpha))
		end
	end)
	type_.create, Fx.spawn = create, spawn
	if not ok then
		error(err, 0)
	end
	assert.equal(got, w.units, `{w.name}: the units made`)
	assert.equal(shown, made)
end

-- tryPlace itself, thousands of times: every part, all over the world and about the way.
local function runTries(w: any, ai: any, data: any)
	local bases, random = Vars.bases, Mathf.randomInt
	local all = Seq.new():addAll(bases.cores):addAll(bases.parts)
	for _, list in { Vars.content:items(), Vars.content:liquids() } do
		for _, content in list do
			all:addAll(bases:forResource(content))
		end
	end
	local cores = bases.cores.size
	local at = 1
	local spread = if w.name == "base" then 8 else 14
	for i = 0, (if w.name == "base" then 2500 else 700) - 1 do
		Mathf.rand:setSeed(5000 + i)
		local part = all:get(if i % 5 == 0 then random(all.size - 1) else cores + random(all.size - 1 - cores))
		local pos = if w.name == "base" then w.way[random(#w.way - 1) + 1] else Point2.pack(24, 24)
		local x, y
		if i % 2 == 0 then
			x = random(w.w - 1)
			y = random(w.h - 1)
		else
			x = Point2.x(pos) + random(-spread, spread)
			y = Point2.y(pos) + random(-spread, spread)
		end
		local placed = ai:tryPlace(part, x, y)
		assert.equal(if placed then data.plans.size else 0, w.tries[at], `try {i}, {part.schematic.name} at {x}, {y}`)
		at += 1
		if placed then
			local first = data.plans:first()
			assert.equal({ first.x, first.y }, { w.tries[at], w.tries[at + 1] }, `try {i}: where`)
			at += 2
		end
		data.plans:clear()
	end
	assert.equal(at - 1, #w.tries)
end

-- Parts of one block, for what no real part shows: a payload block's neighbours, and centers of any kind.
local function runMade(w: any, ai: any, data: any)
	local kinds = { "payload-conveyor", "payload-router", "ground-factory", "additive-reconstructor", "duo" }
	local made: { any } = w.made
	assert.equal(#made, 500 * 11)
	for i = 0, #made / 11 - 1 do
		local kind, width, height, x, y, rotation, centerX, centerY, wantX, wantY, wantRotation =
			table.unpack(made, i * 11 + 1, i * 11 + 11)
		local part = BaseRegistry.BasePart.new({
			width = width,
			height = height,
			tiles = Seq.with({ block = Vars.content:block(kinds[kind + 1]), x = x, y = y, rotation = rotation }),
		})
		part.centerX, part.centerY = centerX, centerY
		Mathf.rand:setSeed(9000 + i)
		local placed = ai:tryPlace(part, 32, 32)
		assert.equal(placed, wantX ~= false, `made part {i}: placed`)
		if placed then
			local plan = data.plans:first()
			assert.equal({ plan.x, plan.y, plan.rotation }, { wantX, wantY, wantRotation }, `made part {i}`)
		end
		data.plans:clear()
	end
end

local function run(w: any)
	local ai, data = load(w)
	local world, team = Vars.world, data.team
	Mathf.rand:setSeed(39 + (table.find(worlds, w) :: number))
	local found, held = 0, -1
	for t, want in w.ticks do
		local tick = t - 1
		Time.delta = if tick == 198 then 7300 elseif tick == 204 then 3500 else 1
		if tick == 10 then
			Vars.state.rules.spawns = Seq.with(SpawnGroup.new(UnitTypes.dagger))
		end
		-- A wall across the way, by when it is looked for again.
		if w.name == "base" and tick == 190 then
			for x = 0, 31 do
				if world:tile(x, 55).build == nil then
					world:tile(x, 55):setBlock(Vars.content:block("stone-wall"))
				end
			end
		end
		if tick == 192 then
			Vars.pathfinder.lastRefreshTime = -math.huge
			Events.fire(EventType.Trigger.afterGameUpdate)
		end
		-- A part that isn't built stays planned a while, which keeps the next from being planned.
		if tick == held then
			data.plans:clear()
		end
		Time.update()
		ai:update()
		if tick == 0 and data:hasCore() then
			local items = {}
			for _, item in Vars.content:items() do
				table.insert(items, data:core().items:get(item))
			end
			assert.equal(items, w.core)
		end
		if tick % 2 == 0 then
			Vars.pathfinder:run()
		end
		local got = { ai.calculating, ai.calcCount, ai.totalCalcs, ai.path.size, ai.calcPath.size, ai.foundPath }
		assert.equal(got, want, `{w.name}, tick {tick}`)

		local find = w.finds[found + 1]
		if data.plans:isEmpty() or tick < held then
			assert.truthy(find == nil or find[1] ~= tick, `{w.name}, tick {tick}: Java plans a part`)
			continue
		end
		found += 1
		assert.equal(find and find[1], tick, `{w.name}: when part {found} is planned`)
		local plans: { any } = find[3]
		assert.equal(data.plans.size, #plans / 5, `{w.name}, tick {tick}: how many plans`)
		for i = 0, data.plans.size - 1 do
			local plan = data.plans:get(i)
			local at = i * 5
			local where = `{w.name}, tick {tick}, plan {i}`
			assert.equal(
				{ plan.block.name, plan.x, plan.y, plan.rotation },
				{ plans[at + 1], plans[at + 2], plans[at + 3], plans[at + 4] },
				where
			)
			-- false: a config that isn't content, which the parts here leave out.
			if plans[at + 5] ~= false then
				assert.equal(name(plan.config), plans[at + 5], where)
			end
		end
		if find[2] then
			for _, plan in data.plans do
				world:tile(plan.x, plan.y):setBlock(plan.block, team, plan.rotation)
			end
			data.plans:clear()
		else
			held = tick + 40
		end
		Mathf.rand:setSeed(1000 + tick)
	end
	assert.equal(found, #w.finds)
	assert.equal(Mathf.rand:nextInt(), w.rand, `{w.name}: the random numbers drawn`)
	data.plans:clear()
	local way = {}
	for _, pos in ai.path:iterator():toArray():toArray() do
		table.insert(way, pos)
	end
	table.sort(way)
	assert.equal(way, w.way, `{w.name}: the way`)
	if #w.tries > 0 then
		runTries(w, ai, data)
	end
	if #w.made > 0 then
		runMade(w, ai, data)
	end
	Time.delta = 1
	runUnits(w, ai, data)
end

-- Runs body with the registry loaded, leaving the clock as it was.
local function withBases(body: () -> ())
	baseparts.use(function()
		local delta, maxSteps = Time.delta, PathClock.maxSteps
		Time.clear()
		Vars.bases = BaseRegistry.new()
		Vars.bases:load()
		local ok, err = pcall(body)
		Time.delta, PathClock.maxSteps = delta, maxSteps
		Time.clear()
		if not ok then
			error(err, 0)
		end
	end)
end

return pathworlds.tests({
	["it builds about its cores, off the way of its units, as Java's does"] = function()
		withBases(function()
			run(worlds[1])
		end)
	end,

	["without a core, the wave team builds about its spawns"] = function()
		withBases(function()
			run(worlds[2])
		end)
	end,

	["a way that isn't there is given up, and looked for again"] = function()
		withBases(function()
			run(worlds[3])
		end)
	end,

	["a way without an end is given up"] = function()
		withBases(function()
			run(worlds[4])
		end)
	end,

	["a team with neither a core nor the waves builds nothing"] = function()
		withBases(function()
			run(worlds[5])
		end)
	end,

	["any part has room in an open world"] = function()
		withBases(function()
			run(worlds[6])
		end)
	end,

	["without Schematics, placing isn't ported yet"] = function()
		assert.errors(function()
			BaseBuilderAI.new(nil):tryPlace(nil, 0, 0)
		end, "BaseBuilderAI: not yet ported (Schematics)")
	end,
})
