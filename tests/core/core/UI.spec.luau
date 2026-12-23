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

	["formatAmount shortens from a thousand up"] = function()
		-- StatElements.spec holds its thousands and millions to Java's.
		local names = { UI.billions, UI.millions, UI.thousands }
		UI.billions, UI.millions, UI.thousands = "B", "M", "K"
		local cases: { { any } } = {
			{ 0, "0" },
			{ 999, "999" },
			{ -999, "-999" },
			{ 1000, "1.0[gray]K[]" },
			{ -1500, "-1.5[gray]K[]" },
			{ 9999, "10.0[gray]K[]" },
			{ 10000, "10[gray]K[]" },
			{ -12999, "-12[gray]K[]" },
			{ 999999, "999[gray]K[]" },
			{ 1000000, "1.0[gray]M[]" },
			{ 1000000000, "1.0[gray]B[]" },
			{ -2147483648, "-2.1[gray]B[]" },
			{ 2 ^ 63, "∞" },
			{ -2 ^ 63, "-∞" },
		}
		for _, case in cases do
			assert.equal(UI.formatAmount(case[1]), case[2], tostring(case[1]))
		end
		UI.billions, UI.millions, UI.thousands = names[1], names[2], names[3]
	end,
}
