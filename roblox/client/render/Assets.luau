--!strict
-- Rodustry: original file (GPL-3.0).
-- Where a sprite's image is. The sprite manifest names every sprite (tools/sprites); an asset table, which whoever
-- uploads the images makes (tools/upload), gives each its Roblox image and its size in pixels. A sprite with none shows
-- as a plain rectangle, so a place without uploaded images still runs. A pack of sprites can be added while the game runs.
--
-- A skin's images are sprites too, named as what they stand in for with the skin's id behind: "dagger@gold",
-- "dagger-leg@gold". Each is as large as the sprite's own image. What a skin has no image for shows as it is.
local Assets = {}
Assets.__index = Assets

export type Asset = {
	-- "rbxassetid://..." or any other content id.
	image: string,
	width: number,
	height: number,
	-- On a page with others: where the sprite's own left top corner is, in the page's pixels. A page has only the part of a
	-- sprite the game shows, so the corner itself can be under another sprite, or outside the page.
	left: number?,
	top: number?,
	-- The page's own size in pixels, if it isn't PAGE a side.
	pageWidth: number?,
	pageHeight: number?,
}

-- How many pixels a page has to a side, as tools/upload makes them.
Assets.PAGE = 1024

export type Assets = typeof(setmetatable(
	{} :: {
		assets: { [string]: Asset },
		-- Counts the packs added, so that what was made without an image can look again.
		version: number,
		-- The colors that names have, by the id of a name style.
		names: { [string]: Color3 },
	},
	Assets
))

function Assets.new(): Assets
	return setmetatable({ assets = {}, version = 0, names = {} }, Assets)
end

-- Adds a pack: assets by sprite name. A name that is there already takes the new image.
function Assets.add(self: Assets, pack: { [string]: Asset })
	for name, asset in pack do
		self.assets[name] = asset
	end
	self.version += 1
end

-- Takes a pack out again, but for the names that another has taken since.
function Assets.remove(self: Assets, pack: { [string]: Asset })
	for name, asset in pack do
		if self.assets[name] == asset then
			self.assets[name] = nil
		end
	end
	self.version += 1
end

-- A pack from what tools/upload writes, a line to a sprite: its name, the asset's id, its width and height, and its left
-- and top if it is on a page. There are thousands, and this is among the first things that a client does: rest, if given, is called after each.
function Assets.parse(text: string, rest: (() -> ())?): { [string]: Asset }
	local pack: { [string]: Asset } = {}
	for line in string.gmatch(text, "[^\n]+") do
		local name, id, width, height, more = string.match(line, "^(.+) (%d+) (%d+) (%d+)(.*)$")
		local paged, asset, wide, tall, left, top = string.match(line, "^(.+) (%d+) (%d+) (%d+) @(%-?%d+) (%-?%d+)$")
		if paged ~= nil then
			name, id, width, height = paged, asset, wide, tall
		elseif name == nil or more ~= "" then
			error(`Assets.parse: not a sprite's line: {line}`)
		end
		pack[name :: string] = {
			image = `rbxassetid://{id}`,
			width = tonumber(width) :: number,
			height = tonumber(height) :: number,
			left = tonumber(left),
			top = tonumber(top),
		}
		if rest ~= nil then
			rest()
		end
	end
	return pack
end

function Assets.get(self: Assets, name: string): Asset?
	return self.assets[name]
end

-- The name of the image that shows a sprite in a skin, or nil if the skin has none for it.
function Assets.skinned(self: Assets, name: string, skin: string): string?
	local own = `{name}@{skin}`
	return if self:get(own) ~= nil then own else nil
end

-- Gives name styles their colors, by id.
function Assets.addNames(self: Assets, names: { [string]: Color3 })
	for id, color in names do
		self.names[id] = color
	end
end

return Assets
