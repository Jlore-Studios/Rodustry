--!strict
-- Rodustry: original file (GPL-3.0).
-- Has the images of a world here before the camera is where they are seen. The camera can be put anywhere at once (a respawn, a tap on
-- the small map), and what was never shown before takes Roblox some tenths of a second to load, for which the floor is black and a
-- turret has no base.
--
-- A world is made of some dozens of kinds of blocks. The pixels of the floors and the walls are read into Sources, which the floor's
-- images are painted from, and Roblox is asked to load the pages that the sprites of all other blocks are on. It runs beside the game
-- (Breaks.beside).
local ContentProvider = game:GetService("ContentProvider")

local Assets = require("./Assets")
local Breaks = require("../Breaks")
local Sources = require("./Sources")

local Foresight = {}

-- How many tiles to look at before a frame may go by.
local TILES = 2000
-- How deep the sprites of a block's drawer or of an array lie: a wall's are in an array of arrays, by its kind.
local DEPTH = 4

-- What the floor and the walls draw into their chunks with, by the names of their fields.
local GROUND = {
	"region",
	"variantRegions",
	"edges",
	"tilingRegions",
	"autotileRegions",
	"autotileMidRegions",
	"autotileVariantRegions",
	"sizedRegions",
	"split",
	"large",
}

-- Calls each with the regions that a value is or holds.
local function regions(value: any, depth: number, each: (region: any) -> ())
	if type(value) ~= "table" then
		return
	elseif type(value.texture) == "table" and type(value.u) == "number" then
		if value.texture.name ~= nil then
			each(value)
		end
	elseif depth > 0 and #value > 0 then
		for _, one in value do
			regions(one, depth - 1, each)
		end
	end
end

-- The kinds of blocks that a world has: those of its ground (floors, overlays and walls that lie in the floor's chunks), and the others.
function Foresight.kinds(tiles: any, isGround: (block: any) -> boolean): ({ any }, { any })
	local seen: { [any]: boolean } = {}
	local ground, others = {}, {}
	local function see(block: any)
		if block ~= nil and not seen[block] then
			seen[block] = true
			table.insert(if isGround(block) then ground else others, block)
		end
	end
	local count = 0
	for _, tile in tiles do
		see(tile:floor())
		see(tile:overlay())
		see(tile:block())
		count += 1
		if count % TILES == 0 then
			Breaks.rest()
		end
	end
	return ground, others
end

-- The parts of sprites that kinds of ground are painted with, those of one page after another.
function Foresight.parts(ground: { any }, assets: Assets.Assets): { Sources.Part }
	local parts: { Sources.Part } = {}
	local images: { [Sources.Part]: string } = {}
	for _, block in ground do
		for _, field in GROUND do
			regions(block[field], DEPTH, function(region: any)
				local asset = assets:get(region.texture.name)
				if asset ~= nil then
					local part =
						{ name = region.texture.name, u = region.u, v = region.v, u2 = region.u2, v2 = region.v2 }
					images[part] = asset.image
					table.insert(parts, part)
				end
			end)
		end
	end
	local places: { [Sources.Part]: number } = {}
	for i, part in parts do
		places[part] = i
	end
	table.sort(parts, function(a, b)
		return if images[a] ~= images[b] then images[a] < images[b] else places[a] < places[b]
	end)
	return parts
end

-- The images that the sprites of kinds of blocks are on, each once.
function Foresight.pages(blocks: { any }, assets: Assets.Assets): { string }
	local pages: { string } = {}
	local seen: { [string]: boolean } = {}
	local function see(region: any)
		local asset = assets:get(region.texture.name)
		if asset ~= nil and not seen[asset.image] then
			seen[asset.image] = true
			table.insert(pages, asset.image)
		end
	end
	for _, block in blocks do
		for name, value in block do
			-- The icons are the interface's.
			if type(name) == "string" and string.find(name, "[iI]con") == nil then
				regions(value, DEPTH, see)
			end
		end
		local drawer = block.drawer
		for _, one in if drawer == nil then {} else drawer.drawers or { drawer } do
			for _, value in one do
				regions(value, DEPTH, see)
			end
		end
	end
	table.sort(pages)
	return pages
end

-- Runs in a thread that can wait. still says whether the world is still the one that is played.
function Foresight.run(
	tiles: any,
	isGround: (block: any) -> boolean,
	assets: Assets.Assets,
	sources: Sources.Sources,
	still: () -> boolean
)
	local ground, others = Foresight.kinds(tiles, isGround)
	if not still() then
		return
	end
	local pages = Foresight.pages(others, assets)
	-- Roblox loads what an Instance shows.
	task.spawn(function()
		local decals: { Instance } = {}
		for _, page in pages do
			local decal = Instance.new("Decal")
			decal.Texture = page
			table.insert(decals, decal)
		end
		pcall(function()
			ContentProvider:PreloadAsync(decals)
		end)
		for _, decal in decals do
			decal:Destroy()
		end
	end)
	for _, part in Foresight.parts(ground, assets) do
		if not still() then
			return
		end
		sources:get(part.name, part.u, part.v, part.u2, part.v2)
		Breaks.rest()
	end
end

return Foresight
