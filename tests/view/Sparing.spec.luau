--!strict
-- Rodustry: original file (GPL-3.0).
-- Fewer effects while a client is late (src/view/Load, src/view/Sparing): how fast it comes and goes, that whatever is left out has one like
-- it beside it that still shows, and what is never left out.
local Core: any = require("../../src/core/arc/Core")
local Fx: any = require("../../src/core/content/Fx")
local Load: any = require("../../src/view/Load")
local Rand: any = require("../../src/core/arc/math/Rand")
local Sparing: any = require("../../src/view/Sparing")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

-- With a camera so many units wide, at a level, and a player far from everything.
local function setup(level: number?)
	Load.reset()
	Load.on, Load.forced = true, level
	Load.frame(1 / 60, 1 / 60)
	Sparing.reset()
	Core.camera = { width = 304 }
	Vars.player = { unit = { x = -1000, y = -1000 } }
	Time.time = 1000
end

local function run(fps: number, seconds: number, apart: number?)
	for _ = 1, fps * seconds do
		Load.frame(1 / fps, apart)
	end
end

return keep({ Core, Load, Time, Vars }, {
	["the load comes in some seconds, by steps that are small, and goes away slowly"] = function()
		setup()
		run(60, 5)
		assert.equal(Load.level, 0)
		local before = 0
		for _ = 1, 40 * 6 do
			Load.frame(1 / 40)
			assert.truthy(Load.level >= before and Load.level - before <= 1 / 40 / Load.UP + 1e-9)
			before = Load.level
		end
		assert.equal(Load.level, 1)
		-- It waits first, and then takes DOWN seconds.
		run(60, Load.WAIT)
		assert.equal(Load.level, 1)
		run(60, Load.DOWN / 2)
		assert.truthy(Load.level > 0.4 and Load.level < 0.7, tostring(Load.level))
		run(60, Load.DOWN)
		assert.equal(Load.level, 0)
		-- The screen can be on time while the game isn't.
		run(60, 6, 0.05)
		assert.equal(Load.level, 1)
	end,

	["between late and fine nothing changes, and off it is nothing"] = function()
		setup()
		run(40, 1)
		-- The frames are looked at for a second.
		run(53, 4)
		local level = Load.level
		assert.truthy(level > 0.2 and level < 1, tostring(level))
		run(53, 20)
		assert.equal(Load.level, level)
		Load.on = false
		run(20, 5)
		assert.equal(Load.level, 0)
	end,

	["a client that is late each time that it goes down waits longer each time"] = function()
		setup()
		run(40, 6)
		-- Fast at up to half the load only, as one is whose effects are what makes it late.
		local turns, falls, down = 0, 0, false
		for second = 1, 240 do
			local before = Load.level
			run(if Load.level > 0.5 then 60 else 40, 1)
			if (Load.level < before) ~= down then
				down = not down
				turns += 1
				falls += if second > 120 then 1 else 0
			end
		end
		assert.truthy(turns > 0)
		assert.truthy(falls <= 12, `{falls} turns in the last two minutes`)
	end,

	["all of upstream's effects that may be left out are there"] = function()
		for name in Sparing.KINDS do
			assert.truthy(Fx[name] ~= nil, name)
		end
	end,

	["nothing is left out without load"] = function()
		setup(0)
		for _ = 1, 50 do
			assert.equal(Sparing.spares(Fx.wet, 100, 100), false)
		end
	end,

	["where one is left out, another of its kind or a large explosion shows, at most a part of the screen away"] = function()
		for _, level in { 0.3, 0.5, 1 } do
			setup(level)
			local rand = Rand.new(7)
			local names = { "wet", "hitBulletSmall", "missileTrail", "blastExplosion", "shootSmallSmoke" }
			local made: { { x: number, y: number, at: number, name: string } } = {}
			local left = 0
			for _ = 1, 3000 do
				Time.time += 0.25
				local name = names[rand:randomInt(#names - 1) + 1]
				local x, y = rand:random(304), rand:random(140)
				local effect = Fx[name]
				if not Sparing.spares(effect, x, y) then
					table.insert(made, { x = x, y = y, at = Time.time, name = name })
					continue
				end
				left += 1
				local side = Sparing.side(304)
				-- Twice as wide at the most: a fifth of the screen.
				assert.truthy(side <= 304 / 4)
				local near = false
				for i = #made, 1, -1 do
					local one = made[i]
					local life = Fx[one.name].lifetime
					if
						(one.name == name or Sparing.KINDS[one.name].covers)
						and Time.time - one.at < life * level
						and math.abs(one.x - x) <= side
						and math.abs(one.y - y) <= side
					then
						near = true
						break
					end
				end
				assert.truthy(near, `a {name} at {x}, {y} has none like it`)
			end
			assert.truthy(left > 100, `{left} left out at {level}`)
		end
	end,

	["one that is alone, one near the player and one of another kind are always there"] = function()
		setup(1)
		-- Each in its own part.
		for i = 0, 3 do
			assert.equal(Sparing.spares(Fx.wet, i * 80 + 5, 5), false)
		end
		assert.equal(Sparing.spares(Fx.wet, 6, 5), true)
		-- Once it is over.
		Time.time += Fx.wet.lifetime
		assert.equal(Sparing.spares(Fx.wet, 6, 5), false)
		-- What tells of something, or is as large as what it hurts.
		for _, name in
			{
				"lightning",
				"chainLightning",
				"dynamicExplosion",
				"dynamicSpikes",
				"instTrail",
				"massiveExplosion",
				"placeBlock",
				"pointBeam",
				"railTrail",
				"reactorExplosion",
				"shieldBreak",
				"spawnShockwave",
				"tapBlock",
				"unitDespawn",
				"unitSpawn",
			}
		do
			for _ = 1, 9 do
				assert.equal(Sparing.spares(Fx[name], 6, 5), false, name)
			end
		end
		Vars.player = { unit = { x = 10, y = 10 } }
		for _ = 1, 9 do
			assert.equal(Sparing.spares(Fx.shootSmall, 12, 8), false)
		end
	end,

	["all is there again once the load is gone, or the world is another"] = function()
		setup(1)
		assert.equal(Sparing.spares(Fx.wet, 5, 5), false)
		assert.equal(Sparing.spares(Fx.wet, 5, 5), true)
		-- Another world's clock.
		Time.time = 3
		assert.equal(Sparing.spares(Fx.wet, 5, 5), false)
		assert.equal(Sparing.spares(Fx.wet, 5, 5), true)
		Load.forced = 0
		Load.frame(1 / 60)
		assert.equal(Sparing.spares(Fx.wet, 5, 5), false)
	end,
})
