--!strict
-- Rodustry: original file (GPL-3.0).
-- Where a sprite's image is. The sprite manifest names every sprite (tools/sprites); an asset table, which whoever
-- uploads the images makes, gives each its Roblox image and its size in pixels. A sprite with none shows as a plain
-- rectangle, so a place without uploaded images still runs. A pack of sprites can be added while the game runs.
local Assets = {}
Assets.__index = Assets

export type Asset = {
	-- "rbxassetid://..." or any other content id.
	image: string,
	width: number,
	height: number,
}

export type Assets = typeof(setmetatable(
	{} :: {
		assets: { [string]: Asset },
		-- Counts the packs added, so that what was made without an image can look again.
		version: number,
	},
	Assets
))

function Assets.new(): Assets
	return setmetatable({ assets = {}, version = 0 }, Assets)
end

-- Adds a pack: assets by sprite name. A name that is there already takes the new image.
function Assets.add(self: Assets, pack: { [string]: Asset })
	for name, asset in pack do
		self.assets[name] = asset
	end
	self.version += 1
end

function Assets.get(self: Assets, name: string): Asset?
	return self.assets[name]
end

return Assets
