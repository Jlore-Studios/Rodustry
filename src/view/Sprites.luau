--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's sprites as a texture atlas, from the manifest tools/sprites makes (SpriteData): every image upstream's
-- packer puts in its atlas, by name, with the size, the crop and the nine patch splits it has there.
--
-- Each sprite is a Texture of its own, named as the sprite, in place of upstream's few large pages: a host shows a
-- texture by its name (data/upstream/sprites.json says which file it is). The texture is as large as that file, and the
-- region is the part of it with something on it, as upstream's packer crops it.
local JavaEnum = require("../core/java/JavaEnum")
local SpriteData = require("./SpriteData")
local Texture = require("../core/arc/graphics/Texture")
local TextureAtlas = require("../core/arc/graphics/g2d/TextureAtlas")
local Threads = require("../core/arc/util/Threads")

local Sprites = {}

local FILTERS = JavaEnum.values(Texture.TextureFilter)
local PAGES: { [string]: string } = { ["@"] = "environment", ["$"] = "ui" }
local WRAPS = JavaEnum.values(Texture.TextureWrap)

-- What upstream's TextureAtlasData lists, with a page per sprite. SpriteData says how it is written.
function Sprites.data(): any
	local data = TextureAtlas.TextureAtlasData.new()
	local filter, wrap = FILTERS[SpriteData.filter + 1], WRAPS[SpriteData.wrap + 1]
	for line in string.gmatch(SpriteData.sprites, "[^\n]+") do
		-- There are five thousand.
		Threads.rest()
		local fields = string.split(line, " ")
		local n: { number } = {}
		for i = 2, #fields do
			n[i - 1] = tonumber(fields[i]) :: number
		end
		local pageName = PAGES[string.sub(fields[1], 1, 1)]
		local name, width, height = if pageName ~= nil then string.sub(fields[1], 2) else fields[1], n[1], n[2]
		local texture = Texture.new(name, width, height)
		texture.page = pageName
		local page = {
			width = width,
			height = height,
			useMipMaps = false,
			minFilter = filter,
			magFilter = filter,
			uWrap = wrap,
			vWrap = wrap,
			texture = texture,
		}
		local region: any = {
			page = page,
			name = name,
			left = n[3] or 0,
			top = n[4] or 0,
			width = n[5] or width,
			height = n[6] or height,
			offsetX = 0,
			offsetY = 0,
			originalWidth = 0,
			originalHeight = 0,
			rotate = false,
			flip = false,
		}
		if #n == 10 then
			-- A nine patch: its file has a border of a pixel, which says the splits and isn't shown.
			region.splits = { n[7], n[8], n[9], n[10] }
		elseif #n == 6 then
			region.offsetX = region.left
			region.offsetY = height - region.height - region.top
			region.originalWidth = width
			region.originalHeight = height
		end
		data.pages:add(page)
		data.regions:add(region)
	end
	return data
end

-- A new atlas of all of them, for Core.atlas.
function Sprites.atlas(): any
	return TextureAtlas.new(Sprites.data())
end

return Sprites
