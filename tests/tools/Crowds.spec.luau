--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/crowds: the fight of bench/crowd has as many turrets as it says and each on ground of its own, the same every time, and
-- the tool reads what tools/frame's meter prints.
local assert = require("../assert")
local crowd = require("../../bench/crowd")
local parts = require("../../tools/crowds/parts")

local PRINTED = [[
CROWD 300 units, 351 bullets, 42 in view
the crowd: 44.20 ms a frame, the middle one 39.15, 95 in 100 within 65.98, the longest 76.01
  136.7 yardsticks of 0.286 ms
  the world: 1641 commands on 1500 sprites
  with what it calls                 ms    calls
  Logic.update                    11.57      1.0
  Turns.updateUnits                4.50      0.5
  what Roblox was told, a frame:
    1726.4  parts moved
     768.3  Part.Size
]]
local FUNCTIONS = [[
the crowd: 44.20 ms a frame, the middle one 39.15, 95 in 100 within 65.98, the longest 76.01
  by own:    own     total     calls
     1.057     2.000     413.0  QuadTree.intersect
  by total:    own     total     calls
     1.057     2.000     413.0  QuadTree.intersect
]]

return {
	["the fight has what its environment says"] = function()
		local options = crowd.draw(crowd.seed)
		local counts: { [string]: number } = {}
		for _, block in options.map.blocks do
			counts[block.team] = (counts[block.team] or 0) + 1
			assert.truthy(block.x >= 0 and block.x < options.map.width, "on the map")
			assert.truthy(block.y >= 0 and block.y < options.map.height, "on the map")
		end
		assert.equal(counts.crux, 1, "a core, and no turrets")
		-- 75 turrets, a core, and a node with two batteries for each eleven turrets
		assert.truthy(counts.sharded >= 75 + 1 + 6 * 3, `{counts.sharded} of sharded`)
		assert.truthy(counts.derelict > 100, "rock")
		assert.equal(crowd.draw(crowd.seed), options, "the same each time")
	end,

	["reads what a client's frames came to"] = function()
		local run = parts.read(PRINTED, false)
		assert.equal({ run.units, run.bullets, run.seen }, { 300, 351, 42 })
		assert.equal({ run.mean, run.middle, run.most, run.longest }, { 44.2, 39.15, 65.98, 76.01 })
		assert.equal(run.parts, {
			{ name = "Logic.update", ms = 11.57, calls = 1 },
			{ name = "Turns.updateUnits", ms = 4.5, calls = 0.5 },
		})
		assert.equal(run.told["parts moved"], 1726.4)
		assert.equal(run.told["commands of the world"], 1641)
		assert.equal(parts.read("it broke", false), nil)
	end,

	["reads them by function, each once"] = function()
		assert.equal(parts.read(FUNCTIONS, true).parts, { { name = "QuadTree.intersect", ms = 1.057, calls = 413 } })
	end,

	["growth is the exponent"] = function()
		local function near(sizes: { number }, values: { number }, growth: number)
			local got = parts.growth(sizes, values) :: number
			assert.truthy(math.abs(got - growth) < 1e-9, `{got}`)
		end
		near({ 100, 800 }, { 3, 24 }, 1)
		near({ 100, 300, 800 }, { 3, 7, 3 * 64 }, 2)
		near({ 100, 800 }, { 3, 3 }, 0)
		assert.equal(parts.growth({ 100, 800 }, { 0, 3 }), nil, "nothing at first")
		assert.equal(parts.growth({ 100 }, { 3 }), nil, "one size")
	end,
}
