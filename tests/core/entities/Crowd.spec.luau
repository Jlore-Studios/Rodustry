--!strict
-- Rodustry: original file (GPL-3.0).
-- A crowd whose soldiers decide in every second update (Ranks.crowd), which a host may turn on: how often each decides, that it goes as
-- fast and aims as well as one that decides always, who isn't counted among them, and that nothing changes below the number.
local AIController: any = require("../../../src/core/entities/units/AIController")
local Groups: any = require("../../../src/core/gen/Groups")
local GroundAI: any = require("../../../src/core/ai/types/GroundAI")
local Ranks: any = require("../../../src/core/entities/Ranks")
local Team: any = require("../../../src/core/game/Team")
local Time: any = require("../../../src/core/arc/util/Time")
local UnitStance: any = require("../../../src/core/ai/UnitStance")
local Vars: any = require("../../../src/core/Vars")
local Vec2: any = require("../../../src/core/arc/math/geom/Vec2")
local World = require("../../../src/api/World")
local assert = require("../../assert")
local keep = require("../../keep")

local MIX = { "dagger", "mace", "nova", "fortress", "atrax", "zenith", "horizon", "flare" }

local function within(width: number, run: (world: any) -> any): any
	local world = World.create({
		map = {
			width = width,
			height = 60,
			blocks = {
				{ block = "core-shard", x = 5, y = 30 },
				{ block = "core-shard", x = width - 6, y = 30, team = "crux" },
			},
		},
		mode = "sandbox",
		seed = 5,
	} :: any)
	Vars.state.rules.canGameOver = false
	local ok, result = pcall(run, world)
	world:close()
	return if ok then result else error(result, 0)
end

local function spawn(kind: string, team: any, x: number, y: number): any
	return Vars.content:unit(kind):spawn(team, x, y)
end

-- Two armies of 40 each, for so many ticks: the world's hash.
local function battle(crowd: number): string
	Ranks.crowd = crowd
	return within(70, function(world): string
		for i = 1, 40 do
			spawn(MIX[i % #MIX + 1], Team.sharded, 180 + i % 5 * 14, 30 + i * 10)
			spawn(MIX[i % #MIX + 1], Team.crux, 380 - i % 5 * 14, 30 + i * 10)
		end
		world:step(150)
		return world:hash()
	end)
end

-- By unit, how often it decided.
local function counted(run: (counts: { [any]: number }) -> ())
	local counts: { [any]: number } = {}
	local usual = AIController.updateTargeting
	AIController.updateTargeting = function(self: any)
		counts[self.unit] = (counts[self.unit] or 0) + 1
		return usual(self)
	end
	run(counts)
	AIController.updateTargeting = usual
end

return keep({ Ranks, Vars, AIController, GroundAI, Time }, {
	["no crowd is one unless a host says so, and below its number the game is the same to the bit"] = function()
		assert.equal(Ranks.crowd, math.huge)
		local java = battle(math.huge)
		assert.equal(battle(10000), java)
		local crowd = battle(20)
		assert.truthy(crowd ~= java)
		-- And it is a game that can be played again.
		assert.equal(battle(20), crowd)
	end,

	["each decides once in two updates, half of them in the one and half in the other, whatever an update's length"] = function()
		for length = 1, 3 do
			Ranks.crowd = 10
			within(100, function(world)
				local units = {}
				for i = 1, 24 do
					units[i] = spawn(MIX[i % 6 + 1], if i % 2 == 0 then Team.sharded else Team.crux, 100 + i * 20, 200)
				end
				-- The first time each of them does.
				world:step(2 * length, length)
				counted(function(counts)
					world:step(length, length)
					local once = 0
					for _, unit in units do
						once += counts[unit] or 0
					end
					assert.equal(once, 12, `updates of {length}`)
					world:step(19 * length, length)
					for _, unit in units do
						assert.equal(counts[unit], 10, `{unit.type.name}, updates of {length}`)
					end
				end)
				return nil
			end)
		end
	end,

	["who builds, has a stance or isn't a soldier decides in each update, and so does one who has just got a controller"] = function()
		Ranks.crowd = 1
		within(100, function(world)
			local poly = spawn("poly", Team.sharded, 200, 200)
			local crawler = spawn("crawler", Team.crux, 300, 100)
			local stands = spawn("dagger", Team.sharded, 200, 300)
			local soldier = spawn("dagger", Team.sharded, 200, 350)
			world:step(4)
			stands:command():setStance(UnitStance.holdFire)
			local asked: { [string]: number } = {}
			for name, unit in
				{ poly = poly, crawler = crawler, stands = stands, soldier = soldier } :: { [string]: any }
			do
				local update = unit.controller.updateUnit
				unit.controller.updateUnit = function(self: any)
					asked[name] = (asked[name] or 0) + 1
					return update(self)
				end
			end
			world:step(20)
			assert.equal(asked, { poly = 20, crawler = 20, stands = 20, soldier = 10 })
			for turn = 1, 2 do
				world:step(turn)
				soldier:setController(GroundAI.new())
				counted(function(counts)
					world:step(1)
					assert.equal(counts[soldier], 1)
				end)
			end
			return nil
		end)
	end,

	["they go as far as those that decide always"] = function()
		-- Each by itself: those who meet push each other out of their ways, which is another way each time.
		local function way(kind: string, crowd: number, length: number): number
			Ranks.crowd = crowd
			return within(120, function(world): number
				local unit = spawn(kind, Team.crux, 800, 240)
				world:step(60, length)
				local from = Vec2.new(unit.x, unit.y)
				world:step(180, length)
				return from:dst(unit.x, unit.y)
			end)
		end
		for length = 1, 2 do
			for i = 1, 6 do
				local java, crowd = way(MIX[i], math.huge, length), way(MIX[i], 1, length)
				assert.truthy(java > 60)
				assert.truthy(math.abs(crowd / java - 1) < 0.01, `{MIX[i]}, updates of {length}: {crowd}, not {java}`)
			end
		end
	end,

	["they lead a target by as much as it moves in a tick"] = function()
		Ranks.crowd = 1
		within(100, function(world)
			local shooter = spawn("dagger", Team.sharded, 300, 240)
			local target = spawn("zenith", Team.crux, 280, 270)
			target.health = 1e6
			local held = 0
			local usual = AIController.updateWeapons
			AIController.updateWeapons = function(self: any)
				usual(self)
				if self.unit == shooter and self.targetField == target then
					assert.equal(Time.delta, 2)
					local mount = shooter.mounts[1]
					local bullet = mount.weapon.bullet
					local vx, vy = target.deltaX - shooter.deltaX, target.deltaY - shooter.deltaY
					-- how long the bullet takes to where it aims, and the target
					local flies = math.sqrt((mount.aimX - shooter.x) ^ 2 + (mount.aimY - shooter.y) ^ 2) / bullet.speed
					local by = math.sqrt((mount.aimX - target.x) ^ 2 + (mount.aimY - target.y) ^ 2)
					local fast = math.sqrt(vx * vx + vy * vy)
					if fast > 0.3 then
						held += 1
						assert.truthy(math.abs(by / fast / flies - 1) < 0.02, `{by / fast} ticks, not {flies}`)
					end
				end
			end
			for _ = 1, 80 do
				target.vel:set(1, 0.2)
				world:step(1)
			end
			AIController.updateWeapons = usual
			assert.equal(Time.delta, 1)
			assert.truthy(held > 10, tostring(held))
			assert.equal(Groups.unit:size(), 2)
			return nil
		end)
	end,
})
