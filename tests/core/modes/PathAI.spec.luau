--!strict
-- Rodustry: original file (GPL-3.0).
-- PathAI walks as AIController's moveTo and faceMovement would have it, though it works that out in place, and it keeps which run
-- of the path a unit is on. Here units of all kinds walk a path both ways: they are the same in every tick.
local AIController: any = require("../../../src/core/entities/units/AIController")
local Api = require("../../../src/api")
local Num = require("../../../src/core/java/Num")
local PathAI: any = require("../../../src/core/modes/PathAI")
local Rand = require("../../../src/core/arc/math/Rand")
local Squares: any = require("../../../src/core/entities/Squares")
local Team: any = require("../../../src/core/game/Team")
local Teams: any = require("../../../src/core/game/Teams")
local Time = require("../../../src/core/arc/util/Time")
local TowerConfig: any = require("../../../src/core/modes/TowerConfig")
local TowerPath = require("../../../src/core/modes/TowerPath")
local UnitComp: any = require("../../../src/core/entities/comp/UnitComp")
local Vars: any = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local assert = require("../../assert")
local keep = require("../../keep")

local f32 = Num.f32

local CORNERS = { { 5, 5 }, { 25, 5 }, { 25, 14 }, { 12, 14 }, { 9, 22 }, { 30, 25 }, { 30, 33 }, { 5, 33 } }

-- updateMovement with nothing in place.
local function plainly(self: any)
	local unit, path, config = self.unit, self.path, self.config
	self.along = math.max(self.along, (path:nearest(unit.x, unit.y, self.along, self.along + config.lookAhead)))
	if self.along - self.mark >= config.stuckDistance then
		self.mark = self.along
		self.stuck = 0
	else
		self.stuck += Time.delta
		if self.stuck >= config.stuckTicks then
			self.stuck = 0
			unit:set(path:point(self.along))
		end
	end
	local endX, endY = path:point(path.length)
	local reach = self.margin + unit.hitSize / 2
	if self.along + reach >= path.length and unit:within(endX, endY, reach) then
		self.reached(unit)
		return
	end
	AIController.moveTo(self, Vec2.new(path:point(self.along + config.lookAhead)), 0)
	AIController.faceMovement(self)
end

local KINDS = {
	"dagger",
	"fortress",
	"nova",
	"crawler",
	"atrax",
	"arkyid",
	"flare",
	"horizon",
	"stell",
	"locus",
	"elude",
	"merui",
	"mono",
}

local function walk(way: any): { string }
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	-- in the way of some
	for _, at in { { 18, 5 }, { 25, 10 }, { 20, 23 } } do
		table.insert(blocks, { block = "copper-wall", x = at[1], y = at[2], team = "sharded" })
	end
	local world =
		Api.createWorld({ map = { width = 50, height = 50, blocks = blocks } :: any, mode = "sandbox", seed = 4 })
	local lines = {}
	local ok, err = pcall(function()
		local path, reached = TowerPath.new(CORNERS), 0
		local units = {}
		for i, kind in KINDS do
			local unit = Vars.content:unit(kind):spawn(Team.crux, 5 * 8 + i, 5 * 8 - i)
			unit.health = 1e6
			local ai = PathAI.new(path, TowerConfig.with(), 0, function()
				reached += 1
			end)
			ai.updateMovement = way
			unit:setController(ai)
			table.insert(units, unit)
		end
		for tick = 1, 1500 do
			if tick == 200 then
				-- pushed off the path, and put back along it
				units[1]:impulse(3000, 9000)
				units[2].controller.along, units[2].controller.mark = 20, 20
				units[2]:set(60, 40)
			elseif tick == 300 then
				units[3].controller.along = 900
				units[3]:set(path:point(900))
			end
			if tick == 350 then
				units[2]:apply(Vars.content:statusEffect("unmoving"), 60)
			elseif tick > 500 and tick < 700 then
				-- a nova flies over what is in its way
				units[3].elevation = 0.8
			end
			world:step(1 + tick // 400 % 3, 1 + tick // 400 % 3)
			local line = { tostring(reached) }
			for _, unit in units do
				local ai = unit.controller
				table.insert(
					line,
					`{unit.type.name} {unit.x} {unit.y} {unit.rotation} {unit.vel.x} {unit.vel.y} {unit.walked} {ai.along} {ai.stuck}`
				)
			end
			lines[tick] = table.concat(line, "\n")
		end
		assert.truthy(reached > 0, "some come to its end")
	end)
	world:close()
	assert.truthy(ok, err)
	return lines
end

return keep({ Time, Vars }, {
	["units of all kinds walk as AIController has them"] = function()
		local long = walk(plainly)
		for tick, line in walk(PathAI.updateMovement) do
			assert.equal(line, long[tick], `after {tick} updates`)
		end
	end,

	-- With many teams a server notes in each tick where units are, and a look asks only near those (src/core/entities/Squares).
	["one that is stuck and put on the path is found there in the same tick"] = function()
		local world = Api.createWorld({
			map = { width = 60, height = 60, blocks = { { block = "core-shard", x = 50, y = 50, team = "sharded" } } } :: any,
			mode = "sandbox",
			seed = 4,
		})
		local many = Teams.MANY
		local ok, err = pcall(function()
			Teams.MANY = 0
			local config = TowerConfig.with()
			local unit = Vars.content:unit("dagger"):spawn(Team.crux, 400, 80)
			local ai = PathAI.new(TowerPath.new(CORNERS), config, 0, function() end)
			unit:setController(ai)
			Vars.state.teams:updateTeamStats()
			ai.mark, ai.stuck = config.lookAhead, config.stuckTicks
			ai:updateMovement()
			assert.truthy(unit.x < 80, "it was put on the path")
			assert.equal(Squares.owned(), Vars.state.teams.number, "units are noted")
			assert.truthy(
				(Squares.anyUnit(Squares.owned(), Team.sharded, unit.x, unit.y, unit.x, unit.y)),
				"it is found"
			)
		end)
		Teams.MANY = many
		world:close()
		assert.truthy(ok, err)
	end,

	["where a path is asked from the run that a distance is on, it says what it does without"] = function()
		local path = TowerPath.new(CORNERS)
		local rand, run = Rand.new(7), 1
		for i = 1, 3000 do
			-- mostly a little farther, now and then anywhere, and at the corners
			local along = if i % 50 == 0 then rand:random(-10, path.length + 10) else (i * 0.7) % path.length
			if i % 77 == 0 then
				along = path.at[i % #path.at + 1]
			end
			run = path:run(along, run)
			local x, y = rand:random(0, 400), rand:random(0, 400)
			assert.equal({ path:nearest(x, y, along, along + 24, run) }, { path:nearest(x, y, along, along + 24) })
			assert.equal({ path:point(along + 24, run) }, { path:point(along + 24) })
			assert.truthy(run == 1 or path.at[run] < along, "it is no later run")
			assert.truthy(run == #path.at - 1 or path.at[run + 1] >= along, "it is no earlier run")
		end
	end,

	["a unit speeds up as its vectors would have it"] = function()
		local rand = Rand.new(9)
		for i = 1, 500 do
			Time.delta = 1 + i % 3
			local vel = Vec2.new(rand:random(-3, 3), rand:random(-3, 3))
			local to = if i % 20 == 0 then vel:cpy() else Vec2.new(rand:random(-3, 3), rand:random(-3, 3))
			local accel = rand:random(0, 1)
			local entity = { vel = vel:cpy(), type = { accel = accel } }
			UnitComp.moveAt(entity, to, if i % 2 == 0 then accel else nil)
			vel:add(to:cpy():sub(vel):limit(f32(f32(accel * to:len()) * Time.delta)))
			assert.equal({ entity.vel.x, entity.vel.y }, { vel.x, vel.y })
		end
	end,
})
