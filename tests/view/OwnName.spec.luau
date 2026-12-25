--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's own name: in the texts of every language, and as the image that the main menu shows.
local assert = require("../assert")
local I18NBundle = require("../../src/core/arc/util/I18NBundle") :: any
local MenuFragment = require("../../src/core/ui/fragments/MenuFragment") :: any
local OwnName = require("../../src/view/OwnName") :: any
local Sprites = require("../../src/view/Sprites") :: any
local wordmark = require("../../tools/upload/wordmark") :: any

local function bundle(texts: { [string]: string }, parent: any?): any
	local made = I18NBundle.createEmptyBundle()
	for key, text in texts do
		made:getProperties():put(key, text)
	end
	made.parent = parent
	return made
end

return {
	["a text that says upstream's name says this game's, in a language and in the one behind it"] = function()
		local english =
			bundle({ ["host.info"] = "Mindustry, and Mindustry again", ["only"] = "in Mindustry", plain = "text" })
		local other = bundle({ ["host.info"] = "das Mindustry" }, english)
		OwnName.texts(other)
		assert.equal(other:get("host.info"), "das Rodustry")
		assert.equal(other:get("only"), "in Rodustry")
		assert.equal(other:get("plain"), "text")
		assert.equal(english:get("host.info"), "Rodustry, and Rodustry again")
	end,

	["the credits say whose game this is, and on whose it is built"] = function()
		local made =
			bundle({ ["credits.text"] = "Mindustry by Anuken", ["link.wiki.description"] = "Official Mindustry wiki" })
		OwnName.texts(made)
		local text = made:get("credits.text")
		assert.truthy(string.find(text, "Rodustry by [accent]Jlore Studios[]", 1, true), text)
		assert.truthy(string.find(text, "Built on Mindustry by [royal]Anuken[] and contributors", 1, true), text)
		-- What is upstream's own page keeps its name.
		assert.equal(made:get("link.wiki.description"), "Official Mindustry wiki")
	end,

	["the image is as large as it says, clear around the letters, and has upstream's name nowhere"] = function()
		local image = wordmark.image()
		assert.equal({ image.width, image.height }, { OwnName.WIDTH, OwnName.HEIGHT })
		assert.equal(wordmark.image(), image)
		assert.equal(OwnName.NAME, "Rodustry")
		local colors: { [number]: number } = {}
		for x = 0, image.width - 1 do
			for y = 0, image.height - 1 do
				local color = bit32.band(image:get(x, y), 0xFFFFFFFF)
				colors[color] = (colors[color] or 0) + 1
			end
		end
		-- The faces, their sides, the edge, the arrows and what is clear.
		for _, color in { 0xFFFFFFFF, 0x9A9A9AFF, 0x444444FF, 0xFFD37FFF, 0xD4816BFF, 0 } do
			assert.truthy((colors[color] or 0) > 500, string.format("%08X: %d", color, colors[color] or 0))
		end
		-- The left arrow and the right one are each other's mirror.
		for y = 0, image.height - 1, 7 do
			assert.equal(image:get(20, y), image:get(image.width - 1 - 20, y))
		end
	end,

	["the atlas has the name's region at the menu's size, and still no logo"] = function()
		local atlas = Sprites.atlas()
		local region = OwnName.region(atlas, OwnName.WIDTH, OwnName.HEIGHT)
		assert.equal(atlas:find(OwnName.SPRITE), region)
		assert.equal({ region.width, region.height, region.scale }, { 1000, 145, 0.75 })
		assert.equal(atlas:has("logo"), false)
		assert.equal(MenuFragment.nameplate, nil)
	end,
}
