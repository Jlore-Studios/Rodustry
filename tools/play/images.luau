--!strict
-- Rodustry: original file (GPL-3.0).
-- What tools/upload would put on Roblox, for tools/play. Packing it takes ten seconds, so what was packed last stays in
-- build/play/images, until the sprites or what packs them are others.
local fs = require("@lune/fs")
local serde = require("@lune/serde") :: any

local json = require("../json") :: any
local lib = require("../upload/lib") :: any

local images = {}

local FOLDER = "build/play/images"
-- What the images are made by and of.
local FROM = {
	"data/upstream/sprites.json",
	"roblox/client/Pictures.luau",
	"src/core/arc/graphics/Pixmap.luau",
	"src/core/arc/graphics/PixmapIO.luau",
	"tools/upload/icons.luau",
	"tools/upload/lib.luau",
}

-- host and pictures: lib.images'.
function images.get(host: any, pictures: { [string]: { number } }): { any }
	local hashes = {}
	for i, path in FROM do
		hashes[i] = host.hash(fs.readFile(path))
	end
	-- The sprites are made by upstream's packer, and a new run of it writes this too.
	local sprites = fs.metadata(lib.SPRITES).modifiedAt
	table.insert(hashes, if sprites ~= nil then tostring(sprites.unixTimestamp) else "")
	local key = table.concat(hashes, " ")
	local list = `{FOLDER}/list.json`
	if fs.isFile(list) then
		local kept = json.decode(fs.readFile(list))
		if kept.key == key then
			for i, image in kept.images do
				image.png = fs.readFile(`{FOLDER}/{i}.png`)
			end
			return kept.images
		end
	end
	local made = lib.images(host, json.decode(fs.readFile("data/upstream/sprites.json")), pictures, { "hand" })
	fs.writeDir(FOLDER)
	-- Without the list, what is there isn't whole.
	if fs.isFile(list) then
		fs.removeFile(list)
	end
	local rows = {}
	for i, image in made do
		fs.writeFile(`{FOLDER}/{i}.png`, image.png)
		rows[i] = { name = image.name, lines = image.lines }
	end
	fs.writeFile(list, serde.encode("json", { key = key, images = rows }))
	return made
end

return images
