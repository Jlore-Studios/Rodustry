--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client keeps of its plans (src/core/input/KeptPlans.luau) against asking of each in every picture, as upstream does: the same
-- in the picture after a plan came, went, moved or turned, and soon after anything else changed.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local Block: any = require("../../../src/core/world/Block")
local Build: any = require("../../../src/core/world/Build")
local BuildPlan: any = require("../../../src/core/entities/units/BuildPlan")
local Core: any = require("../../../src/core/arc/Core")
local DrawList: any = require("../../../src/view/DrawList")
local Groups: any = require("../../../src/core/gen/Groups")
local InputHandler: any = require("../../../src/core/input/InputHandler")
local KeptPlans: any = require("../../../src/core/input/KeptPlans")
local QuadTree: any = require("../../../src/core/arc/math/geom/QuadTree")
local Queue: any = require("../../../src/core/arc/struct/Queue")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Rect: any = require("../../../src/core/arc/math/geom/Rect")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local Team: any = require("../../../src/core/game/Team")
local Time: any = require("../../../src/core/arc/util/Time")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local Vars: any = require("../../../src/core/Vars")

local NAMES =
	{ "conveyor", "conveyor", "conveyor", "titanium-conveyor", "conduit", "router", "duo", "mechanical-drill" }

type Game = {
	handler: any,
	plans: any,
	-- A picture, some ticks after the last one: how many plans were asked about in it, and what was drawn otherwise than upstream does.
	picture: (ticks: number?) -> (number, { string }),
	add: (name: string, x: number, y: number, rotation: number?) -> any,
}

-- What decides how a plan is drawn: whether it can be placed, and how it bends.
local function shown(valid: boolean, bits: { number }?): string
	return `{valid} {if bits == nil then "-" else table.concat(bits, " ", 1, 3)}`
end

local function within(body: (game: Game, world: any) -> (), offline: boolean?): () -> ()
	return function()
		local world = Api.createWorld({
			map = {
				width = 60,
				height = 60,
				floor = "sand-floor",
				blocks = { { block = "core-shard", x = 50, y = 50, team = "sharded" } },
			} :: any,
			mode = "sandbox",
			seed = 5,
		})
		local drawPlan, valid = Block.drawPlan, Build.validPlaceIgnoreUnits
		local frame, net, player = 1, Vars.net, Vars.player
		local graphics, batch, camera = Core.graphics, Core.batch, Core.camera
		Core.graphics = setmetatable({
			getFrameId = function(): number
				return frame
			end,
		}, { __index = Core.graphics })
		Core.batch = DrawList.new()
		Core.camera = {
			bounds = function(_self: any, rect: any): any
				return rect:set(0, 0, 480, 480)
			end,
		}
		Vars.net = setmetatable({
			client = function(): boolean
				return not offline
			end,
		}, { __index = Vars.net })
		local plans = Queue.new()
		local unit = { plans = plans, buildPlan = function() end }
		Vars.player = {
			team = Team.sharded,
			unit = unit,
			dead = function(): boolean
				return false
			end,
			isBuilder = function(): boolean
				return true
			end,
		}
		local handler = setmetatable({
			linePlans = Seq.new(),
			selectPlans = Seq.new(),
			plansOut = Seq.new(),
			playerPlanTree = QuadTree.new(Rect.new(0, 0, 480, 480)),
			selectPlanTree = QuadTree.new(Rect.new(0, 0, 480, 480)),
		}, InputHandler) :: any
		handler.keptPlans = KeptPlans.new(handler)
		handler:createPlanLists()
		Vars.control = { input = handler }

		local asked = 0
		Build.validPlaceIgnoreUnits = function(...: any): boolean
			asked += 1
			return valid(...)
		end
		-- Of each plan that was drawn, what it was drawn as.
		local drew: { [any]: string } = {}
		Block.drawPlan = function(self: any, plan: any, list: any, ok: boolean)
			drew[plan] = shown(ok, if self.getTiling ~= nil then self:getTiling(plan, list) else nil)
		end
		local all = { plans, handler.selectPlans, handler.linePlans }
		local function picture(ticks: number?): (number, { string })
			frame += 1
			Time.globalTime += ticks or 2
			handler:updatePlanTree()
			handler:updateSelectQuadtree()
			table.clear(drew)
			asked = 0
			handler:drawBuildPlans()
			for n = 2, 3 do
				for _, plan in all[n] do
					handler:drawPlan(plan)
				end
			end
			local count, wrong = asked, {}
			-- the list, without what is kept
			local list = InputHandler.QueryEachable.new(handler.playerPlanTree, { handler.linePlans }) :: any
			list.handler = handler
			for n, some in all do
				for _, plan in some do
					local block = plan.block
					local ok = if n == 1
						then Build.validPlace(block, Team.sharded, plan.x, plan.y, plan.rotation) or handler:planMatches(
							plan
						)
						else handler:validPlace(plan.x, plan.y, block, plan.rotation)
					local should = shown(ok, if block.getTiling ~= nil then block:getTiling(plan, list) else nil)
					if drew[plan] ~= should then
						table.insert(wrong, `{block.name} at {plan.x}, {plan.y}: {drew[plan]}, not {should}`)
					end
				end
			end
			return count, wrong
		end
		local function add(name: string, x: number, y: number, rotation: number?): any
			local plan = BuildPlan.new(x, y, rotation or 0, Vars.content:block(name))
			plans:addLast(plan)
			return plan
		end
		local ok, err = pcall(
			body,
			{
				handler = handler,
				plans = plans,
				picture = picture,
				add = add,
			} :: any,
			world
		)
		Block.drawPlan, Build.validPlaceIgnoreUnits = drawPlan, valid
		Vars.net, Vars.player = net, player
		-- What a world leaves in Core when it closes, the next one finds there (Host.leave), in any spec of this process.
		Core.graphics, Core.batch, Core.camera = graphics, batch, camera
		world:close()
		assert.truthy(ok, err)
	end
end

local function right(game: Game, what: string, ticks: number?): number
	local count, wrong = game.picture(ticks)
	assert.equal(wrong, {}, what)
	return count
end

-- Pictures until all are right again, at most so many ticks.
local function soon(game: Game, what: string, most: number)
	local wrong
	for _ = 1, most // 2 do
		_, wrong = game.picture()
	end
	assert.equal(wrong, {}, what)
end

return keep({ Block, Build, Core, Time, Vars }, {
	["plans that stand still are seldom asked about, and not all at once"] = within(function(game)
		for x = 5, 24 do
			game.add("conveyor", x, 10)
		end
		assert.equal(right(game, "new"), 20)
		local all, most = 0, 0
		for _ = 1, 20 do
			local count = right(game, "later")
			all, most = all + count, math.max(most, count)
		end
		assert.truthy(all >= 20 and all <= 60 and most <= 6, `{all} in 20 pictures, at most {most}`)
	end),

	["a plan that comes, goes, moves or turns is drawn right in the next picture, and so are those beside it"] = within(
		function(game)
			local rand = Rand.new(3)
			local handler, plans = game.handler, game.plans
			-- No two of a set are in the same place, as in the game: which of them a belt bends to isn't said.
			local function free(set: any, one: any): boolean
				local mine, its = Rect.new(), Rect.new()
				one.block:bounds(one.x, one.y, mine)
				for _, plan in set do
					if plan ~= one and plan.block:bounds(plan.x, plan.y, its):overlaps(mine) then
						return false
					end
				end
				return true
			end
			local function spot(): (number, number)
				return 5 + rand:randomInt(9), 5 + rand:randomInt(9)
			end
			local function new(): any
				local x, y = spot()
				return BuildPlan.new(x, y, rand:randomInt(3), Vars.content:block(NAMES[1 + rand:randomInt(#NAMES - 1)]))
			end
			local spared = 0
			for step = 1, 500 do
				local op, set = rand:randomInt(7), if rand:randomInt(2) == 0 then handler.selectPlans else plans
				local some = if set.size > 0 then set:get(rand:randomInt(set.size - 1)) else nil
				if op <= 1 or some == nil then
					local plan = new()
					if set.size < 25 and free(set, plan) then
						(if set == plans then set.addLast else set.add)(set, plan)
					end
				elseif op == 2 then
					set:remove(some)
				elseif op == 3 then
					local x, y = some.x, some.y
					some.x, some.y = spot()
					if not free(set, some) then
						some.x, some.y = x, y
					end
				elseif op == 4 then
					some.rotation = (some.rotation + 1) % 4
				elseif op == 5 then
					local block = some.block
					some.block = new().block
					if not free(set, some) then
						some.block = block
					end
				elseif op == 6 then
					handler.linePlans:clear()
					for x = 1, rand:randomInt(8) do
						handler.linePlans:add(BuildPlan.new(4 + x, 9, 0, Vars.content:block("conveyor")))
					end
				elseif plans.size > 1 then
					-- as a unit does that can't build the first one now
					plans:addLast(plans:removeFirst())
				end
				local count = right(game, `step {step}, operation {op}`)
				spared += plans.size + handler.selectPlans.size + handler.linePlans.size - count
			end
			assert.truthy(spared > 5000, `{spared} were spared`)
		end
	),

	["a building that comes or goes shows soon"] = within(function(game)
		for x = 5, 14 do
			game.add("conveyor", x, 10)
		end
		right(game, "new")
		local sharded, conveyor = Team.sharded, Vars.content:block("conveyor")
		Vars.world:tile(8, 9):setBlock(conveyor, sharded, 1)
		Vars.world:tile(10, 10):setBlock(Vars.content:block("copper-wall"), sharded, 0)
		assert.truthy(#select(2, game.picture()) > 0, "a client may be behind")
		soon(game, "built", 40)
		Vars.world:tile(10, 10):setAir()
		Vars.world:tile(8, 9):setAir()
		soon(game, "gone", 40)
	end),

	["a building that turns shows soon"] = within(function(game)
		game.add("conveyor", 8, 10)
		-- A belt to be bends to a building if the tile is its team's, which as upstream has it is nobody's.
		Vars.world:tile(8, 9):setBlock(Vars.content:block("conveyor"), Team.derelict, 1)
		right(game, "new")
		Vars.world:build(8, 9).rotation = 0
		assert.equal(#select(2, game.picture()), 1)
		soon(game, "turned", 80)
	end),

	["a unit in the way shows soon, and that it left"] = within(function(game)
		game.add("duo", 10, 10)
		right(game, "new")
		local unit = UnitTypes.dagger:spawn(Team.sharded, 80, 80)
		Groups.unit:updatePhysics()
		assert.equal(#select(2, game.picture()), 1)
		soon(game, "in the way", 24)
		unit:set(400, 400)
		Groups.unit:updatePhysics()
		soon(game, "gone", 24)
	end),

	["of very many that move at once, none waits for long"] = within(function(game)
		local hand = game.handler.selectPlans
		for y = 0, 9 do
			for x = 0, 19 do
				hand:add(BuildPlan.new(5 + x, 5 + y, 0, Vars.content:block("conveyor")))
			end
		end
		right(game, "new")
		-- a wall that some of them are over as they go up, a tile in each picture
		for x = 5, 24 do
			Vars.world:tile(x, 20):setBlock(Vars.content:block("copper-wall-large"), Team.sharded, 0)
		end
		local most = 0
		for _ = 1, 8 do
			for _, plan in hand do
				plan.y += 1
			end
			most = math.max(most, (game.picture()))
		end
		assert.truthy(most < 120, `{most} were asked about in a picture`)
		soon(game, "it stopped", 16)
	end),

	["a world of its own is asked in every picture, as upstream does"] = within(function(game)
		for x = 5, 14 do
			game.add("conveyor", x, 10)
		end
		assert.equal(right(game, "new"), 10)
		assert.equal(right(game, "again"), 10)
		Vars.world:tile(8, 9):setBlock(Vars.content:block("conveyor"), Team.sharded, 1)
		right(game, "at once")
	end, true),
})
