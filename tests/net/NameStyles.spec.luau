--!strict
-- Rodustry: original file (GPL-3.0).
-- The name styles of a place (src/net/NameStyles): what can be one, and the colors that a name's letters have in it.
local assert = require("../assert")
local NameStyles = require("../../src/net/NameStyles")
local Pal = require("../../src/core/graphics/Pal")
local Strings = require("../../src/core/arc/util/Strings")
local Team = require("../../src/core/game/Team") :: any

-- A color's luminance, as WCAG has it.
local function luminance(hex: string): number
	local out = 0
	for i, weight in { 0.2126, 0.7152, 0.0722 } do
		local value = (tonumber(string.sub(hex, 2 * i - 1, 2 * i), 16) :: number) / 255
		out += weight * (if value <= 0.04045 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4)
	end
	return out
end

local function style(colors: { string }, moves: number?): NameStyles.Style
	return NameStyles.check({ it = { colors = colors, moves = moves } }).it
end

return {
	["what can't be a style is refused, and why"] = function()
		local fine = { "ff8800" }
		for _, case in
			{
				{ "gold", "a table by their ids, not a string" },
				{ { { colors = fine } }, "has an id of 1 to 64 letters" },
				{ { ["my style"] = { colors = fine } }, "not my style" },
				{ { it = "ff8800" }, `"it" is a table, not a string` },
				{ { it = { color = "ff8800" } }, `"it" has no "color": it has colors, and moves` },
				{ { it = {} }, `"it" needs colors, a list of 1 to 8` },
				{ { it = { colors = {} } }, "needs colors, a list of 1 to 8" },
				{ { it = { colors = "ff8800" } }, "needs colors, a list of 1 to 8" },
				{ { it = { colors = table.create(9, "ff8800") } }, "needs colors, a list of 1 to 8" },
				{ { it = { colors = { "#ff8800" } } }, `six digits as "ffd700", not #ff8800` },
				{ { it = { colors = { "ff880" } } }, "not ff880" },
				{ { it = { colors = { "ff8800", 5 } } }, "not 5" },
				{ { it = { colors = { "ff8800", nil, "ff8800" } } }, "not nil" },
				{ { it = { colors = { "ff8800", "ffee00" }, moves = 1 } }, "2 to 60, not 1" },
				{ { it = { colors = { "ff8800", "ffee00" }, moves = 0 / 0 } }, "2 to 60, not nan" },
				{ { it = { colors = { "ff8800", "ffee00" }, moves = true } }, "2 to 60, not true" },
				{ { it = { colors = fine, moves = 5 } }, "moves, and has only one color" },
				{ { it = { colors = { "ffee00", "0000ff" } } }, "the color 0000ff of the name style" },
				{ { it = { colors = { "000000" } } }, "too dark to read on every floor" },
			} :: { { any } }
		do
			assert.errors(function()
				NameStyles.check(case[1])
			end, case[2])
		end
		local many: any = {}
		for i = 1, 101 do
			many[`s{i}`] = { colors = fine }
		end
		assert.errors(function()
			NameStyles.check(many)
		end, "there can be 100 name styles, not 101")
		assert.equal(NameStyles.check({}), {})
	end,

	["a dark color comes with the nearest that can be"] = function()
		for _, dark in { "0000ff", "000000", "8000ff", "800000", "4d4e58", "0a5f12" } do
			local ok, why = pcall(style, { dark, "ffffff" })
			assert.equal(ok, false)
			local better = string.match(why :: any, "every floor: (%x+)") :: string
			style({ better, "ffffff" })
			assert.truthy(luminance(better) < 0.185, better)
		end
	end,

	["none looks like another team's name, or an admin's"] = function()
		local colors = { string.sub(Pal.adminChat:toString(), 1, 6) }
		for _, team in Team.baseTeams do
			if team ~= Team.derelict then
				table.insert(colors, string.sub(team.color:toString(), 1, 6))
			end
		end
		assert.equal(#colors, 6)
		for _, color in colors do
			-- By itself, nearly it, and twice.
			local near = string.format("%06x", bit32.bxor(tonumber(color, 16) :: number, 0x080808))
			for _, one in { { color }, { near }, { color, near } } do
				assert.errors(function()
					style(one)
				end, "would look like one of")
			end
			-- Beside another color nobody takes it for that.
			style({ color, "ffffff" })
		end
		-- Those that a place is likely to want.
		for _, color in { "ffd700", "ffffff", "ff69b4", "00ffff", "c0c0c0", "ff8800", "aaff00" } do
			style({ color })
		end
	end,

	["every letter can be read, between two colors too, and wherever they have moved to"] = function()
		-- The worst: colors just light enough, with nothing in common.
		local worst = style({ "ff0000", "008f00", "6d6dff", "e600e6", "8a7a00", "f51010", "00a0a0", "00ff00" }, 2)
		for count = 1, 40 do
			for moment = 0, 19 do
				for _, color in NameStyles.colors(worst, count, moment / 10) do
					assert.truthy(luminance(color) > 0.17, color)
				end
			end
		end
	end,

	["the colors go along the name, and once around as they move"] = function()
		local still = style({ "ff0000", "ffff00", "00ff00" })
		assert.equal(NameStyles.colors(still, 3), { "ff0000", "ffff00", "00ff00" })
		assert.equal(NameStyles.colors(still, 1), { "ff0000" })
		local five = NameStyles.colors(still, 5)
		assert.equal({ five[1], five[3], five[5] }, { "ff0000", "ffff00", "00ff00" })
		assert.equal(five[2], "ffbc00")
		-- A time changes nothing of one that stands still.
		assert.equal(NameStyles.colors(still, 5, 7), five)

		local moving = style({ "ff0000", "00ff00" }, 4)
		assert.equal(NameStyles.colors(moving, 4), { "ff0000", "bcbc00", "00ff00", "bcbc00" })
		assert.equal(NameStyles.colors(moving, 4, 1), { "bcbc00", "ff0000", "bcbc00", "00ff00" })
		assert.equal(NameStyles.colors(moving, 4, 4), NameStyles.colors(moving, 4))
		-- A tenth of a second at a time.
		assert.equal({ NameStyles.moment(1.99), NameStyles.moment(2) }, { 1.9, 2 })
	end,

	["a name is written in its style, and nothing else of it is another"] = function()
		local gold, two = style({ "ffd700" }), style({ "ff0000", "ffff00" })
		assert.equal(NameStyles.markup("Ana", gold), "[#ffd700]Ana[]")
		assert.equal(NameStyles.markup("Al", two), "[#ff0000]A[][#ffff00]l[]")
		assert.equal(NameStyles.markup("", two), "")
		-- The colors of the name itself give way.
		assert.equal(NameStyles.markup("[red]Al[]", two), "[#ff0000]A[][#ffff00]l[]")
		assert.equal(NameStyles.markup("[[a", two), "[#ff0000][[[][#ffff00]a[]")
		for _, name in { "Ana", "Zoë Müller", "名前", "😀x" } do
			assert.equal(Strings.stripColors(NameStyles.markup(name, two)), name)
		end
		-- An accent, or an emoji of several parts, is one letter.
		assert.equal(NameStyles.markup("e\u{301}a", two), "[#ff0000]e\u{301}[][#ffff00]a[]")
		assert.equal(
			NameStyles.rich("a👩\u{200D}🚀", two),
			`<font color="#ff0000">a</font><font color="#ffff00">👩\u{200D}🚀</font>`
		)
		assert.equal(NameStyles.rich("<b>&", gold), `<font color="#ffd700">&lt;b&gt;&amp;</font>`)
	end,

	["the styles are the same at the other end"] = function()
		local styles = NameStyles.check({
			gold = { colors = { "FFD700" } },
			["my:wave/1"] = { colors = { "ff8800", "ffee00" }, moves = 2.5 },
			still = { colors = { "ff8800", "ffee00", "ffffff" } },
		})
		local text = NameStyles.write(styles)
		assert.equal(text, "gold - ffd700\nmy:wave/1 2.5 ff8800,ffee00\nstill - ff8800,ffee00,ffffff")
		assert.equal(NameStyles.read(text), styles)
		assert.equal(NameStyles.read(""), {})
	end,
}
