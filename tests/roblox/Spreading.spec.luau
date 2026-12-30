--!strict
-- Rodustry: original file (GPL-3.0).
-- How much of a frame goes to what can be done by and by (roblox/client/Spreading): all who have some of it share a frame's time, and each
-- goes on in every frame.
local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local Spread = require("../../src/core/graphics/Spread") :: any

return keep({ Spread }, {
	["a frame's time is shared, and nobody waits for ever"] = function()
		local world = host.new()
		local clock, frame = 0, 1
		world.os = setmetatable({
			clock = function(): number
				return clock
			end,
		}, { __index = os }) :: any
		local Spreading = world.load("roblox/client/Spreading")
		assert.equal(Spread.on(), false)
		Spreading.install(function(): number
			return frame
		end)
		assert.equal(Spread.on(), true)
		local function work(count: number, seconds: number): () -> boolean
			return function(): boolean
				clock += seconds
				count -= 1
				return count > 0
			end
		end
		local function times(step: () -> boolean): number
			local before = clock
			Spread.each(step)
			return math.round((clock - before) * 10000)
		end
		-- A frame has room for four such steps.
		local first, second = work(9, 0.0006), work(3, 0.0006)
		assert.equal({ times(first), times(second) }, { 24, 6 })
		frame += 1
		clock += 1
		assert.equal({ times(first), times(second) }, { 24, 6 })
		frame += 1
		assert.equal({ Spread.each(first), Spread.each(second) }, { false, false })
		-- A short one leaves the rest of the frame to others.
		frame += 1
		assert.equal({ times(work(2, 0.0006)), times(work(9, 0.0006)) }, { 12, 12 })
		-- And with no end to a frame's time all is done at once.
		Spreading.SECONDS = math.huge
		assert.equal(Spread.each(work(5000, 0.0006)), false)
	end,
})
