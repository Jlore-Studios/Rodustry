--!strict
-- Rodustry: original file (GPL-3.0).
-- UI (src/core/core/UI.luau) against UI.java's roundAmount: the rounding step at each boundary.

local assert = require("../../assert")
local UI = require("../../../src/core/core/UI")

return {
	["roundAmount rounds down to the step Java's uses"] = function()
		local cases = {
			{ 0, 0 },
			{ 9, 9 },
			{ 10, 10 },
			{ 19, 10 },
			{ 99, 90 },
			{ 100, 100 },
			{ 199, 100 },
			{ 999, 900 },
			{ 1000, 1000 },
			{ 5555, 5500 },
			{ 9999, 9900 },
			{ 10000, 10000 },
			{ 12345, 12000 },
			{ 999999, 999000 },
			{ 1000000, 1000000 },
			{ 1234567, 1200000 },
			{ 999999999, 999900000 },
			{ 1000000000, 1000000000 },
			{ 1234567890, 1200000000 },
		}
		for _, case in cases do
			assert.equal(UI.roundAmount(case[1]), case[2], tostring(case[1]))
		end
	end,
}
