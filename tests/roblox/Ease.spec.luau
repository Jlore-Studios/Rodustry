--!strict
-- Rodustry: original file (GPL-3.0).
-- When the interface takes its time (roblox/client/Ease): only while the client has much to do, a step at a time, and never to and fro.
local assert = require("../assert")
local host = require("./host")

-- The module as the client has it, and what runs it: for so many seconds so many frames of the screen's and of the game's in each, of which one costs
-- so many ms. It says each step that it came to meanwhile.
type Run = (fps: number, own: number, cost: number, seconds: number) -> string
local function setup(): (any, Run)
	local Ease = host.new().load("roblox/client/Ease")
	Ease.reset()
	Ease.MOST = 2
	return Ease,
		function(fps: number, own: number, cost: number, seconds: number): string
			local steps, last = "", Ease.level()
			for _ = 1, math.round(fps * seconds) do
				Ease.frame(1 / fps, cost / 1000, 1 / own)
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
		-- The usual fight on a laptop, a fast screen, a phone that shows 30 frames at most, and a client that Roblox itself keeps.
		assert.equal({ run(60, 60, 6.5, 60), run(144, 144, 6, 60) }, { "", "" })
		assert.equal({ run(30, 30, 5, 60), run(25, 25, 10, 60) }, { "", "" })
		assert.equal(Ease.level(), 0)
		-- A crowd on a laptop, whose game goes in slices.
		assert.equal(run(55, 28, 14, 1.1), "1")
		assert.equal(run(55, 28, 14, 1.1), "2")
		assert.equal(run(55, 28, 14, 60), "")
		-- Room for a moment isn't enough.
		assert.equal(run(60, 60, 5, 2), "")
		assert.equal(run(55, 28, 14, 1.1), "")
		assert.equal(run(60, 60, 5, 10), "10")
	end,

	["what it spares doesn't bring it back"] = function()
		for _, load in { { 60, 60, 10.1 }, { 60, 45.9, 6.6 }, { 60, 30, 10.1 }, { 30, 17, 40 }, { 12, 12, 75 } } do
			local fps, own, cost = load[1], load[2], load[3]
			local _, run = setup()
			assert.equal(run(fps, own, cost, 5), "12", `{own} frames of {cost} ms`)
			-- It spares some 6 to 9 in 100 of the game's frame, and as many more of them come.
			assert.equal(
				run(math.min(fps * 1.1, 60), math.min(own * 1.1, 60), cost * 0.9, 120),
				"",
				`{own} frames of {cost} ms, with less to do`
			)
		end
	end,

	["it is off unless a host turns it on, and can be turned off and on as the game runs"] = function()
		local Ease = host.new().load("roblox/client/Ease")
		Ease.reset()
		for _ = 1, 300 do
			Ease.frame(1 / 20, 0.04, 0.05)
		end
		assert.equal(Ease.level(), 0)
		local other, run = setup()
		assert.equal(run(20, 20, 45, 5), "12")
		other.MOST = 0
		assert.equal(other.level(), 0)
		assert.equal(run(20, 20, 45, 5), "")
		other.MOST = 2
		assert.equal(run(20, 20, 45, 5), "12")
		other.reset()
		other.LEAST = 2
		assert.equal(other.level(), 2)
	end,
}
