--!strict
-- Rodustry: original file (GPL-3.0).
-- When a crowd is drawn more roughly, and when as ever again (src/view/Rough).
local assert = require("../assert")
local keep = require("../keep")
local Rough = require("../../src/view/Rough")

-- Frames that come so often, and the game's so often if not as well, of which the game has that part, for so many seconds, with so many units in view. It says how often it changed.
local function run(fps: number, part: number, seconds: number, units: number, games: number?): number
	local changes, was = 0, Rough.now
	Rough.units = units
	for _ = 1, math.round(fps * seconds) do
		Rough.frame(1 / fps, part, 1 / (games or fps))
		if Rough.now ~= was then
			was = Rough.now
			changes += 1
		end
	end
	return changes
end

return keep({ Rough }, {
	["a large crowd is rough after a second of late frames, and what comes fast enough never is"] = function()
		Rough.reset()
		assert.equal({ run(60, 0.9, 30, 400), Rough.now }, { 0, false } :: { any })
		-- Late, but not for a crowd.
		assert.equal({ run(30, 0.9, 30, 10), Rough.now }, { 0, false } :: { any })
		-- A little late, with a small one.
		assert.equal({ run(50, 0.9, 30, 30), Rough.now }, { 0, false } :: { any })
		-- A screen of 30 pictures a second, or Roblox's own work.
		assert.equal({ run(30, 0.2, 30, 400), Rough.now }, { 0, false } :: { any })
		assert.equal({ run(50, 0.8, 1.1, 60), Rough.now }, { 1, true } :: { any })
		Rough.reset()
		assert.equal({ run(30, 0.8, 1.1, 25), Rough.now }, { 1, true } :: { any })
		Rough.reset()
		-- The screen has all of its pictures, and the game a quarter as many.
		assert.equal({ run(60, 0.8, 1.1, 60, 15), Rough.now }, { 1, true } :: { any })
		assert.equal({ run(60, 0.4, 60, 60, 15), Rough.now }, { 0, true } :: { any })
		Rough.reset()
	end,

	["it stays while the crowd does, though frames are no longer late, and ends soon after it"] = function()
		Rough.reset()
		run(50, 0.8, 2, 100)
		assert.equal({ run(60, 0.7, 60, 100), Rough.now }, { 0, true } :: { any })
		-- Some fall.
		assert.equal({ run(60, 0.7, 60, 25), Rough.now }, { 0, true } :: { any })
		assert.equal({ run(60, 0.7, 4, 5), Rough.now }, { 1, false } :: { any })
		Rough.reset()
	end,

	["with room for all of it it ends too, and a wrong end is followed by twice the wait"] = function()
		Rough.reset()
		run(50, 0.8, 2, 100)
		local changes = 0
		-- What is rough fits well, and what is exact doesn't: two minutes of that.
		for _ = 1, 120 do
			changes += if Rough.now then run(60, 0.4, 1, 100) else run(50, 0.8, 1, 100)
		end
		assert.truthy(changes >= 2 and changes <= 10, `{changes} changes`)
		-- And then hardly ever.
		changes = 0
		for _ = 1, 120 do
			changes += if Rough.now then run(60, 0.4, 1, 100) else run(50, 0.8, 1, 100)
		end
		assert.truthy(changes <= 4, `{changes} changes later`)
		Rough.reset()
	end,

	["what it needs is made while a crowd takes much of the time, and not for less"] = function()
		Rough.reset()
		run(60, 0.5, 2, 100)
		assert.equal({ Rough.soon, Rough.now }, { true, false })
		run(60, 0.2, 2, 100)
		assert.equal(Rough.soon, false)
		run(60, 0.5, 2, 10)
		assert.equal(Rough.soon, false)
		Rough.reset()
	end,

	["a frame that loads doesn't count as many"] = function()
		Rough.reset()
		Rough.units = 100
		for _ = 1, 120 do
			Rough.frame(1 / 60, 0.8, 1 / 60)
		end
		-- One of ten seconds is a quarter of one.
		Rough.frame(10, 0.8, 1 / 60)
		assert.equal(Rough.now, false)
		Rough.reset()
	end,
})
