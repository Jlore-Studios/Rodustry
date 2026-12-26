--!strict
-- Rodustry: original file (GPL-3.0).
-- When the interface takes its time (roblox/client/Ease): only while the client has much to do, a step at a time, and never to and fro.
local assert = require("../assert")
local host = require("./host")

-- How far apart the game's frames are, in seconds.
local APART = 0.04

-- The module as the client has it, and what runs it: frames that come so often, of which the game has that part, for so many seconds. It
-- says each step that it came to meanwhile.
local function setup(): (any, (fps: number, part: number, seconds: number) -> string)
	local Ease = host.new().load("roblox/client/Ease")
	Ease.reset()
	Ease.MOST = 2
	return Ease,
		function(fps: number, part: number, seconds: number): string
			local steps, last = "", Ease.level()
			for _ = 1, math.round(fps * seconds) do
				Ease.frame(1 / fps, part * APART, APART)
				if Ease.level() ~= last then
					last = Ease.level()
					steps ..= last
				end
			end
			return steps
		end
end

return {
	["a client with time has all of it exact, and one with much to do takes a step a second"] = function()
		local Ease, run = setup()
		-- The usual fight on a laptop, a phone that shows 30 frames at most, and a client that Roblox itself keeps.
		assert.equal({ run(60, 0.39, 60), run(30, 0.15, 60), run(25, 0.25, 60) }, { "", "", "" })
		assert.equal(Ease.level(), 0)
		-- A crowd on a laptop.
		assert.equal(run(53, 0.8, 1.1), "1")
		assert.equal(run(53, 0.8, 1.1), "2")
		assert.equal(run(53, 0.8, 60), "")
		-- Room for a moment isn't enough.
		assert.equal(run(60, 0.2, 2), "")
		assert.equal(run(53, 0.8, 1.1), "")
		assert.equal(run(60, 0.2, 10), "10")
	end,

	["what it spares doesn't bring it back"] = function()
		for _, load in { { 60, 0.5 }, { 49, 0.31 }, { 30, 0.46 }, { 12, 0.9 } } do
			local _, run = setup()
			assert.equal(run(load[1], load[2], 5), "12", `{load[1]} frames`)
			-- It spares some 6 in 100 of the frame, a tenth at most, and as many more frames come.
			assert.equal(run(load[1] * 1.1, load[2] * 0.9, 120), "", `{load[1]} frames, with less to do`)
		end
	end,

	["it is off unless a host turns it on, and can be turned off and on as the game runs"] = function()
		local Ease = host.new().load("roblox/client/Ease")
		Ease.reset()
		for _ = 1, 300 do
			Ease.frame(1 / 20, 0.04, 0.05)
		end
		assert.equal(Ease.level(), 0)
		local _, run = setup()
		assert.equal(run(20, 0.9, 5), "12")
		Ease.MOST = 2
		for _ = 1, 60 do
			Ease.frame(1 / 20, 0.04, 0.05)
		end
		assert.equal(Ease.level(), 2)
		Ease.MOST = 0
		assert.equal(Ease.level(), 0)
		Ease.MOST, Ease.LEAST = 2, 2
		assert.equal(Ease.level(), 2)
	end,
}
