--!strict
-- Rodustry: original file (GPL-3.0).
-- ColorCodes (src/core/arc/util/ColorCodes.luau): the ANSI codes, and codes and values in their map's order.
local assert = require("../../../assert")
local ColorCodes = require("../../../../src/core/arc/util/ColorCodes")

return {
	["codes and values pair each short name with its escape, in Java's order"] = function()
		assert.equal(
			table.concat(ColorCodes.codes, " "),
			"bd br bg by bb ff fr fb fi fu k lk lw r g y b p c lr lg ly lm lb lc w"
		)
		assert.equal(#ColorCodes.values, #ColorCodes.codes)
		local byName = {
			bd = ColorCodes.backDefault,
			ff = ColorCodes.flush,
			fr = ColorCodes.reset,
			lk = ColorCodes.lightBlack,
			r = ColorCodes.red,
			lc = ColorCodes.lightCyan,
			w = ColorCodes.white,
		}
		for i, code in ColorCodes.codes do
			if byName[code] ~= nil then
				assert.equal(ColorCodes.values[i], byName[code], code)
			end
		end
	end,

	["the escapes are ANSI's"] = function()
		assert.equal(ColorCodes.reset, "\27[0m")
		assert.equal(ColorCodes.flush, "\27[H\27[2J")
		assert.equal(ColorCodes.lightWhite, "\27[97m")
		assert.equal(ColorCodes.backBlue, "\27[44m")
	end,
}
