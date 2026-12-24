--!strict
-- Rodustry: original file (GPL-3.0).
-- The beginning of a round of Hex PvP and of Tower Defense, played by tools/rounds' players, whose whole rounds are run by hand
-- (docs/lanes/modes.md): they get somewhere, and nothing is as it can't be (tools/rounds/Look.luau).
local assert = require("../assert")
local keep = require("../keep")
local PowerNode = require("../../src/core/world/blocks/power/PowerNode") :: any
local Round = require("../../tools/rounds/Round") :: any

local function play(options: { [string]: any }): any
	local result: any = nil
	options.rounds = 1
	options.length = 4
	options.stir = true
	options.draw = 0
	Round.play(options, function(done: any)
		result = done
	end)
	assert.equal(result.faults, {})
	return result.minutes[#result.minutes]
end

return keep({ PowerNode }, {
	["Hex PvP: three players of a small map build and go for its hexes"] = function()
		local last = play({
			mode = "hexPvp",
			styles = { "good", "sniper", "new" },
			seed = 3,
			minutes = 4,
			config = { rings = 1 },
		})
		assert.truthy(#last.players > 0)
	end,

	["Tower Defense: three players hold the first waves"] = function()
		local last = play({ mode = "towerDefense", styles = { "good", "fair", "new" }, seed = 3, minutes = 3 })
		assert.equal({ last.wave, last.core }, { 3, 3500 })
	end,
})
