--!strict
-- Rodustry: original file (GPL-3.0).
-- BaseBuilderAI (src/core/ai/BaseBuilderAI.luau) against Java's: hundreds of ticks in three worlds, the way it finds from
-- the spawn to the enemy's core and every part it plans, with every other part built (pathbases.json).

local assert = require("../../assert")
local baseparts = require("../../baseparts")
local pathworlds = require("../../pathworlds")
local BaseBuilderAI: any = require("../../../src/core/ai/BaseBuilderAI")
local BaseRegistry = require("../../../src/core/ai/BaseRegistry")
local Fx: any = require("../../../src/core/content/Fx")
local GameState = require("../../../src/core/core/GameState")
local Mathf = require("../../../src/core/arc/math/Mathf")
local PathClock = require("../../../src/core/ai/PathClock")
local Pathfinder = require("../../../src/core/ai/Pathfinder")
local Seq = require("../../../src/core/arc/struct/Seq")
local SpawnGroup = require("../../../src/core/game/SpawnGroup")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local Vars: any = require("../../../src/core/Vars")

local worlds = baseparts.vectors.worlds
local team = Team.crux

-- Loads a world with a builder for team, whose field is ready.
local function load(w: any): (any, any)
	pathworlds.load(w)
	Vars.pathfinder = Pathfinder.new()
	pathworlds.loaded()
	Vars.state.state = GameState.State.playing
	local rules = Vars.state.rules
	rules.spawns = Seq.with(SpawnGroup.new(UnitTypes.dagger))
	rules.teams:get(team).aiCoreSpawn = false
	rules.teams:get(team).buildAiTier = w.tier
	Vars.pathfinder:getField(team, Pathfinder.costGround, Pathfinder.fieldCore)
	PathClock.maxSteps = -1
	Vars.pathfinder:run()
	local data = Vars.state.teams:get(team)
	return BaseBuilderAI.new(data), data
end

local function name(config: any): any
	return if config == nil then "" else config.name
end

local function run(w: any)
	local ai, data = load(w)
	local world = Vars.world
	Mathf.rand:setSeed(39 + (table.find(worlds, w) :: number))
	local found = 0
	for t, want in w.ticks do
		local tick = t - 1
		Time.delta = if tick == 200 then 10800 else 1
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
		if data.plans:isEmpty() then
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
		end
		data.plans:clear()
		Mathf.rand:setSeed(1000 + tick)
	end
	assert.equal(found, #w.finds)
	assert.equal(Mathf.rand:nextInt(), w.rand, `{w.name}: the random numbers drawn`)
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

	["its cores make their units, two for each core"] = function()
		withBases(function()
			local ai, data = load(worlds[3])
			local type_ = data:core().block.unitType
			local rules = Vars.state.rules.teams:get(team)
			rules.aiCoreSpawn = true
			local made, shown = {}, 0
			local create, spawn = rawget(type_, "create"), Fx.spawn
			type_.create = function(_self: any, unitTeam: any): any
				return {
					set = function(self: any, at: any)
						self.at = at
					end,
					add = function(self: any)
						table.insert(made, { unitTeam, self.at })
						data:updateCount(type_, 1)
					end,
				}
			end
			Fx.spawn = {
				at = function()
					shown += 1
				end,
			}
			local ok, err = pcall(function()
				for tick = 1, 2000 do
					Time.delta = 1
					Time.update()
					ai:update()
					data.plans:clear()
					-- Every 6 seconds, to two units.
					if tick == 500 then
						assert.equal(#made, 1)
					end
				end
			end)
			type_.create, Fx.spawn = create, spawn
			if not ok then
				error(err, 0)
			end
			assert.equal({ #made, shown }, { 2, 2 })
			assert.equal(made[1][1], team)
			assert.equal(made[1][2] == data:core(), true)
		end)
	end,
})
