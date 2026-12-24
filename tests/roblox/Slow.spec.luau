--!strict
-- Rodustry: original file (GPL-3.0).
-- When a slow client draws its world less often, and when as often as ever again (roblox/client/Slow). That Stage does so is
-- WorldView.spec's.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local host = require("./host")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

-- The module, and what runs it: frames that come so often, of which the game has that part, for so many seconds. It says each step that it
-- came to meanwhile.
local function setup(): (any, (fps: number, part: number, seconds: number) -> string)
	local Slow = host.new().load("roblox/client/Slow")
	Slow.reset()
	return Slow,
		function(fps: number, part: number, seconds: number): string
			local steps, last = "", Slow.step()
			for _ = 1, math.round(fps * seconds) do
				Slow.frame(1 / fps, part)
				if Slow.step() ~= last then
					last = Slow.step()
					steps ..= last
				end
			end
			return steps
		end
end

return keep({ Core, Vars }, {
	["late frames have the world wait, by steps, and it is drawn as ever once there is time"] = function()
		local Slow, run = setup()
		assert.equal({ run(60, 0.4, 20), Slow.waits() }, { "", 0 } :: { any })
		-- As fast as a laptop in a large fight.
		assert.equal(run(41, 0.4, 20), "")
		Slow.reset()
		-- One step at a time, each after it has been seen what the last one did.
		assert.equal({ run(20, 0.6, 1.2), Slow.waits() }, { "1", 9 } :: { any })
		assert.equal({ run(20, 0.6, 1), Slow.waits() }, { "2", 13 } :: { any })
		assert.equal(run(20, 0.6, 20), "")
		assert.equal(run(60, 0.4, 2), "")
		assert.equal({ run(60, 0.4, 8), Slow.waits() }, { "10", 0 } :: { any })
	end,

	["a step that helps stays, though frames are no longer late"] = function()
		local _, run = setup()
		assert.equal(run(20, 0.6, 1.2), "1")
		assert.equal(run(32, 0.5, 120), "")
		assert.equal(run(44, 0.4, 120), "")
	end,

	["where the game has little of the time, the world is drawn as ever"] = function()
		local _, run = setup()
		-- Roblox itself is late.
		assert.equal(run(20, 0.3, 60), "")
		-- A screen that shows no more than 30 frames a second, on which there is time again.
		assert.equal(run(20, 0.6, 5), "12")
		assert.equal(run(30, 0.4, 60), "")
		assert.equal(run(30, 0.2, 10), "10")
	end,

	["a client that is late without a step and has time with it doesn't go back and forth"] = function()
		local Slow, run = setup()
		-- 25 frames a second as ever, and 50 with a step.
		local changes, last = 0, 0
		local late, seconds = 0, 0
		for _ = 1, 600 do
			local slow = Slow.step() == 0
			run(if slow then 25 else 50, 0.5, 1)
			seconds += 1
			late += if slow then 1 else 0
			if Slow.step() ~= last then
				last = Slow.step()
				changes += 1
			end
		end
		-- Ten minutes: at first it tries again after some seconds, and in the end once a minute.
		assert.truthy(changes <= 32, `{changes} changes`)
		assert.truthy(late <= 40, `late for {late} seconds`)
	end,

	["a single long frame, as when a world loads, changes nothing"] = function()
		local Slow, run = setup()
		Slow.frame(9, 1)
		assert.equal(run(60, 0.9, 5), "")
	end,

	["who has something in hand has the world drawn as ever"] = function()
		local Slow, run = setup()
		assert.equal(run(20, 0.6, 5), "12")
		local PlaceMode = require("../../src/core/input/PlaceMode") :: any
		local function input(): any
			return {
				block = nil,
				mode = PlaceMode.none,
				commandRect = false,
				selectPlans = { size = 0 },
				linePlans = { size = 0 },
			}
		end
		Vars.control = { input = input() }
		assert.equal(Slow.waits(), 13)
		-- DesktopInput has none until it needs one.
		Vars.control.input.mode = nil
		assert.equal(Slow.waits(), 13)
		for name, value in
			{
				block = {},
				mode = PlaceMode.breaking,
				commandRect = true,
				selectPlans = { size = 1 },
				linePlans = { size = 1 },
			} :: { [string]: any }
		do
			Vars.control.input = input()
			Vars.control.input[name] = value
			assert.equal(Slow.waits(), 0, name)
		end
	end,
})
