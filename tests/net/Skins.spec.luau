--!strict
-- Rodustry: original file (GPL-3.0).
-- The skins that a place gives (src/net/Skins): what one may be, and that clients read what the server wrote.
local Skins = require("../../src/net/Skins")
local assert = require("../assert")

local LAVA = { colors = { "0b0708", "a58A80" }, pattern = "cracks", paint = { "ff5418", "ffd24a" }, glows = true }

return {
	["a skin comes to clients as it was given"] = function()
		local skins = Skins.check({ lava = LAVA, ["units/plain"] = { colors = { "000000", "808080", "ffffff" } } })
		assert.equal(skins.lava, {
			colors = { { 11, 7, 8 }, { 165, 138, 128 } },
			pattern = "cracks",
			paint = { { 255, 84, 24 }, { 255, 210, 74 } },
			glows = true,
		})
		assert.equal(
			skins["units/plain"],
			{ colors = { { 0, 0, 0 }, { 128, 128, 128 }, { 255, 255, 255 } }, paint = {}, glows = false }
		)
		assert.equal(Skins.read(Skins.write(skins)), skins)
		assert.equal(Skins.read(Skins.write({})), {})
		assert.equal(Skins.read("no skin at all"), {})
	end,

	["what can't be one is an error that says why"] = function()
		local two = { "000000", "ffffff" }
		for _, wrong in
			{
				{ 5, "a table by their ids" },
				{ { ["a b"] = LAVA }, "a skin has an id" },
				{ { a = "red" }, "is a table, not a string" },
				{ { a = {} }, "needs colors, a list of 2 to 6" },
				{ { a = { colors = { "000000" } } }, "needs colors, a list of 2 to 6" },
				{ { a = { colors = { "000000", "white" } } }, "six digits" },
				{ { a = { colors = { one = "000000", two = "ffffff" } } }, "needs colors" },
				{ { a = { colors = two, pattern = "dots", paint = two } }, "one of camo, circuit" },
				{ { a = { colors = two, pattern = "camo" } }, "either a pattern and the colors of its paint" },
				{ { a = { colors = two, paint = two } }, "either a pattern and the colors of its paint" },
				{ { a = { colors = two, pattern = "camo", paint = {} } }, "needs paint, a list of 1 to 3" },
				{ { a = { colors = two, glows = 1 } }, "glows" },
				{ { a = { colors = two, shiny = true } }, `has no "shiny"` },
			} :: { any }
		do
			assert.errors(function()
				Skins.check(wrong[1])
			end, wrong[2])
		end
		local many = {}
		for i = 1, 101 do
			many[`s{i}`] = LAVA
		end
		assert.errors(function()
			Skins.check(many)
		end, "there can be 100 skins, not 101")
	end,
}
