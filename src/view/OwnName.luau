--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player reads where upstream's game says its own name: this game is Rodustry, by Jlore Studios. That it is built on Mindustry,
-- by Anuke, is what its credits say (roblox/client/Notices), and in them that name stays.
local Threads = require("../core/arc/util/Threads")
local Texture = require("../core/arc/graphics/Texture") :: any

local OwnName = {}

OwnName.NAME = "Rodustry"
OwnName.BY = "Jlore Studios"

-- The name as the main menu shows it: an image of its own, which tools/upload/wordmark draws, so many pixels large.
OwnName.SPRITE = "rodustry"
OwnName.WIDTH, OwnName.HEIGHT = 1000, 145
-- How large the menu shows a pixel of it: upstream's name is 768 wide.
OwnName.SCALE = 0.75

local UPSTREAM = "Mindustry"
-- Texts that speak of upstream's game, by the start of their keys: its credits and its own pages.
local ITS_OWN = { "credits", "link." }

local function keeps(key: string): boolean
	for _, start in ITS_OWN do
		if string.sub(key, 1, #start) == start then
			return true
		end
	end
	return false
end

-- Has the texts of a language say this game's name. bundle: Core.bundle, once it's loaded.
function OwnName.texts(bundle: any)
	local language = bundle
	while language ~= nil do
		local properties = language:getProperties()
		for _, key in language:getKeys() do
			Threads.rest()
			local text = properties:get(key)
			if type(text) == "string" and not keeps(key) and string.find(text, UPSTREAM, 1, true) ~= nil then
				properties:put(key, (string.gsub(text, UPSTREAM, OwnName.NAME)))
			end
		end
		-- The language that it takes what it lacks from.
		language = language:getParent()
	end
	bundle:getProperties():put(
		"credits.text",
		`{OwnName.NAME} by [accent]{OwnName.BY}[]\nBuilt on {UPSTREAM} by [royal]Anuken[] and contributors`
	)
end

-- Puts the name's image into the atlas, for a place that has it, and returns its region: MenuFragment.nameplate.
function OwnName.region(atlas: any, width: number, height: number): any
	local texture: any = Texture.new(OwnName.SPRITE, width, height)
	texture.page = "ui"
	local region = atlas:addRegion(OwnName.SPRITE, texture, 0, 0, width, height)
	region.scale = OwnName.SCALE
	return region
end

return OwnName
