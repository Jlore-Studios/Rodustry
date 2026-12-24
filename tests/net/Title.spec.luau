--!strict
-- Rodustry: original file (GPL-3.0).
-- The titles behind players' names (src/net/Title): what can be one, and that it shows as it was written.
local assert = require("../assert")
local Title = require("../../src/net/Title")

return {
	["a title is a short word that can be read"] = function()
		for _, fine in
			{
				"VIP",
				"a",
				"Level 20",
				"[VIP]",
				"Größe",
				"首领",
				"1234567890123456",
				"ääääääääääääääää",
			}
		do
			assert.equal(Title.wrong(fine), nil)
		end
		for _, case in
			{
				{ "", "1 to 16 letters" },
				{ "12345678901234567", "1 to 16 letters" },
				{ 5, "1 to 16 letters" },
				{ true, "1 to 16 letters" },
				{ "\255", "1 to 16 letters" },
				{ " VIP", "a space before it or behind it" },
				{ "VIP ", "a space before it or behind it" },
				{ " ", "a space before it or behind it" },
				{ "a\nb", "U+000A" },
				{ "a\tb", "U+0009" },
				{ "a\127b", "U+007F" },
				{ `a{utf8.char(0x202e)}b`, "U+202E" },
				{ `a{utf8.char(0x200b)}b`, "U+200B" },
				{ utf8.char(0xe811), "U+E811" },
			} :: { { any } }
		do
			local wrong = Title.wrong(case[1])
			assert.truthy(wrong ~= nil and string.find(wrong, case[2], 1, true), `{case[1]}: {wrong}`)
		end
	end,

	["it shows as it was written"] = function()
		assert.equal(Title.markup("VIP"), "[#bfbfbf]VIP[]")
		assert.equal(Title.markup("[red]"), "[#bfbfbf][[red][]")
		assert.equal(Title.rich("<b>&"), '<font color="#bfbfbf">&lt;b&gt;&amp;</font>')
	end,
}
