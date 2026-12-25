--!strict
-- Rodustry: original file (GPL-3.0).
-- When a slow client's game goes in longer steps, and when in short ones again (roblox/client/Longer), and what Pace makes of them.
local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

-- The module on a client that is in a server's game, or isn't, and what runs it: frames that come so often, of which the game has that
-- part, for so many seconds. It says each step that it came to meanwhile. apart: how far apart the game's frames are.
local function setup(
	alone: boolean?
): (any, any, (fps: number, part: number, seconds: number, apart: number?) -> string)
	local world = host.new()
	Vars.net = {
		client = function(): boolean
			return not alone
		end,
	}
	local Longer = world.load("roblox/client/Longer")
	Longer.reset()
	return Longer,
		world,
		function(fps: number, part: number, seconds: number, apart: number?): string
			local steps, last, between = "", Longer.step(), apart or 0.06
			for _ = 1, math.round(fps * seconds) do
				Longer.frame(1 / fps, part * between, between)
				if Longer.step() ~= last then
					last = Longer.step()
					steps ..= last
				end
			end
			return steps
		end
end

return keep({ Vars }, {
	["late frames make the steps longer, one after another, and time to spare makes them short again"] = function()
		local Longer, world, run = setup()
		local Pace = world.load("roblox/client/Pace")
		assert.equal(
			{ run(60, 0.4, 20, 0.03), Longer.limit(), Longer.longest() },
			{ "", Pace.LIMIT, Pace.LONGEST } :: any
		)
		assert.equal(run(22, 0.6, 1.2), "1")
		assert.equal(Longer.limit(), Longer.STEPS[1])
		assert.equal(run(22, 0.6, 10), "23")
		assert.equal({ Longer.limit(), Longer.longest() }, { Longer.STEPS[3], Longer.LONGEST })
		-- Where it does, it stays.
		assert.equal(run(32, 0.5, 120), "")
		assert.equal(run(60, 0.4, 30, 0.03), "210")
		assert.equal({ Longer.limit(), Longer.longest() }, { Pace.LIMIT, Pace.LONGEST })
	end,

	["the first step is for one that misses every other picture, the others for one with fewer than 30"] = function()
		local _, _, run = setup()
		assert.equal(run(45, 0.6, 60), "")
		assert.equal(run(34, 0.6, 1.2), "1")
		assert.equal(run(34, 0.6, 60), "")
		assert.equal(run(52, 0.6, 60), "")
	end,

	["where the game has little of the time its steps stay short"] = function()
		local _, _, run = setup()
		assert.equal(run(15, 0.2, 60), "")
	end,

	["a step that was taken back too soon is tried less often each time"] = function()
		local _, _, run = setup()
		local taken = 0
		for _ = 1, 600 do
			taken += #string.gsub(run(30, 0.6, 1), "%D", "") // 1
			run(60, 0.4, 1)
			run(60, 0.4, 1)
			run(60, 0.4, 1)
			run(60, 0.4, 1)
		end
		assert.truthy(taken < 60, tostring(taken))
	end,

	["a frame may hold more time already where there is none to spare, and never in a world of one's own"] = function()
		local Longer, _, run = setup()
		assert.equal({ run(50, 0.5, 3, 0.06), Longer.longest() }, { "", Longer.LONGEST } :: any)
		local alone, world, slow = setup(true)
		local Pace = world.load("roblox/client/Pace")
		assert.equal({ slow(10, 0.8, 60), alone.limit(), alone.longest() }, { "", Pace.LIMIT, Pace.LONGEST } :: any)
	end,
})
