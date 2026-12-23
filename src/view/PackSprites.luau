--!strict
-- Rodustry: original file (GPL-3.0).
-- The sprites of content packs (src/api/Packs) in a client's atlas. A server sends a player those the player may see, as
-- world.packs() gives them. The client adds them, before or after it has read the world, and removes them once it leaves.
-- Content whose sprite wasn't sent shows upstream's error sprite.
--
-- Like the game's own (Sprites), each is a Texture of its own that is named as the sprite, and a host shows the image it
-- has under that name.
local TextureAtlas = require("../core/arc/graphics/g2d/TextureAtlas")
local Texture = require("../core/arc/graphics/Texture")
local Vars: any = require("../core/Vars")

local PackSprites = {}

export type Sprite = { image: string, width: number, height: number }

-- Content looks for its regions as it loads: what the world's packs brought does so again, as DataManager has it do once
-- its images are packed.
local function reload()
	if Vars.state == nil then
		return
	end
	for _, asset in Vars.state.data:getContent() do
		local content = asset.content
		if content ~= nil and not content:hasErrored() then
			content:loadIcon()
			content:load()
		end
	end
end

-- Adds them to the atlas, which is Core's. Returns what takes them out again, and puts back what was there under their names.
function PackSprites.add(atlas: TextureAtlas.TextureAtlas, sprites: { [string]: Sprite }): () -> ()
	local names: { string } = {}
	for name in sprites do
		table.insert(names, name)
	end
	table.sort(names)

	local undo: { () -> () } = {}
	for _, name in names do
		local sprite = sprites[name]
		local before = if atlas:has(name) then atlas:find(name) else nil
		local texture = Texture.new(name, sprite.width, sprite.height)
		local region = TextureAtlas.AtlasRegion.new(texture, 0, 0, sprite.width, sprite.height)
		region.name = name
		atlas:getTextures():add(texture)
		atlas:mapRegion(name, region)
		atlas:getDrawables():remove(name)
		table.insert(undo, function()
			atlas:getTextures():remove(texture)
			atlas:mapRegion(name, before)
			atlas:getDrawables():remove(name)
		end)
	end
	reload()
	return function()
		for i = #undo, 1, -1 do
			undo[i]()
		end
		table.clear(undo)
		reload()
	end
end

return PackSprites
