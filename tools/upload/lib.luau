--!strict
-- Rodustry: original file (GPL-3.0).
-- Uploads the game's images to Roblox through Open Cloud's Assets API, and writes the module that tells the client which
-- asset each sprite is. What reaches outside is given, so that tests/Upload.spec.luau can run it against a stand-in.
--
-- The sprites go up on pages, as upstream's packer has them: some thirty images in place of thousands, for whoever uploads
-- them and for every player who loads them. What the game shows whole, a cursor or a picture that repeats, is an image of
-- its own.
local icons = require("./icons")
local wordmark = require("./wordmark")
local OwnName = require("../../src/view/OwnName")
local json = require("../json")
local Pixmap = require("../../src/core/arc/graphics/Pixmap")
local PixmapIO = require("../../src/core/arc/graphics/PixmapIO")

local lib = {}

lib.CREATE = "https://apis.roblox.com/assets/v1/assets"
lib.OPERATION = "https://apis.roblox.com/assets/v1/"
lib.SPRITES = "upstream/mindustry/core/assets-raw/sprites_out"
lib.ASSETS = "upstream/mindustry/core/assets"

-- A page's sides. Roblox takes larger images, but may show them smaller, and then a sprite's place on one is off.
lib.PAGE = 1024
-- What is around a sprite on a page, its own edge again, so that a blurred edge doesn't mix with its neighbour's.
lib.PAD = 2

-- How often a request that Roblox had no room for, or that failed on its side, is made again, and how often an upload is
-- asked about before it is given up for now.
lib.TRIES = 8
lib.ASKS = 40

-- What to upload: a page of sprites, or a single one. lines are those of the module, with %s for the asset's id.
export type Image = { name: string, png: string, lines: { string } }
export type Response = { statusCode: number, body: string, headers: { [string]: string } }
export type Request = { url: string, method: "GET" | "POST", headers: { [string]: string }, body: string? }
export type Host = {
	request: (request: Request) -> Response,
	read: (path: string) -> string,
	exists: (path: string) -> boolean,
	hash: (bytes: string) -> string,
	wait: (seconds: number) -> (),
	log: (text: string) -> (),
	-- Keeps what is uploaded so far, asset ids by an image's hash.
	save: (known: { [string]: string }) -> (),
}
export type Creator = { kind: "user" | "group", id: string }

type Piece = {
	pixels: buffer,
	stride: number,
	-- The part of the image the game shows.
	left: number,
	top: number,
	width: number,
	height: number,
	-- The sprites that are this image.
	rows: { any },
}

-- Copies a piece onto a page at x, y, its edges PAD times over.
local function draw(page: buffer, piece: Piece, x: number, y: number)
	for row = -lib.PAD, piece.height + lib.PAD - 1 do
		local from = (piece.top + math.clamp(row, 0, piece.height - 1)) * piece.stride + piece.left
		local to = (y + row) * lib.PAGE + x
		buffer.copy(page, to * 4, piece.pixels, from * 4, piece.width * 4)
		local first = buffer.readu32(piece.pixels, from * 4)
		local last = buffer.readu32(piece.pixels, (from + piece.width - 1) * 4)
		for i = 1, lib.PAD do
			buffer.writeu32(page, (to - i) * 4, first)
			buffer.writeu32(page, (to + piece.width - 1 + i) * 4, last)
		end
	end
end

-- Packs rows of data/upstream/sprites.json in shelves, the tallest first. A page is named for what is on it. drawn has the images of
-- those that have no file.
local function pack(host: Host, name: string, rows: { any }, out: { Image }, drawn: { [string]: Pixmap.Pixmap }?)
	local pieces: { Piece } = {}
	local known: { [string]: Piece } = {}
	for _, row in rows do
		local crop = row[5] or { 0, 0, row[3], row[4] }
		local icon = if drawn ~= nil then drawn[row[1]] else nil
		local png = if icon == nil then host.read(`{lib.SPRITES}/{row[2]}`) else ""
		local key = if icon == nil then `{host.hash(png)} {table.concat(crop, " ")}` else row[1]
		if known[key] ~= nil then
			table.insert(known[key].rows, row)
			continue
		end
		local image: Pixmap.Pixmap = icon or PixmapIO.readPNG(buffer.fromstring(png))
		if image.width ~= row[3] or image.height ~= row[4] then
			error(
				`{row[1]} is {image.width} by {image.height}, not as sprites.json says: run sh tools/sprites/run.sh`,
				0
			)
		end
		known[key] = {
			pixels = image.pixels,
			stride = image.width,
			left = crop[1],
			top = crop[2],
			width = crop[3],
			height = crop[4],
			rows = { row },
		}
		table.insert(pieces, known[key])
	end
	table.sort(pieces, function(a, b)
		if a.height ~= b.height then
			return a.height > b.height
		elseif a.width ~= b.width then
			return a.width > b.width
		end
		return a.rows[1][1] < b.rows[1][1]
	end)

	local number, page, lines = 0, nil :: buffer?, {}
	local x, y, shelf = 0, 0, 0
	local function finish()
		if page ~= nil then
			number += 1
			local png = PixmapIO.writePngBytes(Pixmap.newByteBuffer(page, lib.PAGE, lib.PAGE))
			table.insert(out, { name = `{name} {number}`, png = buffer.tostring(png), lines = lines })
		end
		page, lines, x, y, shelf = nil, {}, 0, 0, 0
	end
	for _, piece in pieces do
		local wide, tall = piece.width + 2 * lib.PAD, piece.height + 2 * lib.PAD
		if wide > lib.PAGE or tall > lib.PAGE then
			error(`{piece.rows[1][1]} is larger than a page`, 0)
		end
		if x + wide > lib.PAGE then
			x, y, shelf = 0, y + shelf, 0
		end
		if y + tall > lib.PAGE then
			finish()
		end
		page = page or buffer.create(lib.PAGE * lib.PAGE * 4)
		draw(page :: buffer, piece, x + lib.PAD, y + lib.PAD)
		for _, row in piece.rows do
			local left, top = x + lib.PAD - piece.left, y + lib.PAD - piece.top
			table.insert(lines, `{row[1]} %s {row[3]} {row[4]} @{left} {top}`)
		end
		x += wide
		shelf = math.max(shelf, tall)
	end
	finish()
end

-- What the place calls one of the pictures the game loads by name, "sprites/clouds.png": roblox/client/Textures says the
-- same.
function lib.nameOf(path: string): string
	return (string.gsub(path, "^sprites/", ""))
end

-- Everything to upload: the rows of data/upstream/sprites.json on pages, and one by one the pictures the game loads by name,
-- { width, height } by "sprites/clouds.png", and the cursors, by "hand". The icon font's characters are on the interface's
-- pages.
function lib.images(host: Host, rows: { any }, pictures: { [string]: { number } }, cursors: { string }): { Image }
	local out: { Image } = {}
	-- As upstream's packer does it, what the floor is made of is apart, and so is the interface's.
	local floor, interface, rest = {}, {}, {}
	for _, row in rows do
		local into = if string.sub(row[2], 1, 19) == "blocks/environment/"
			then floor
			elseif string.sub(row[2], 1, 3) == "ui/" then interface
			else rest
		table.insert(into, row)
	end
	local drawn: { [string]: Pixmap.Pixmap } = {}
	for _, icon in
		icons.all(function(path: string): string?
			return if host.exists(path) then host.read(path) else nil
		end)
	do
		local image = icon.image
		local name = `icon-font/{icon.name}`
		drawn[name] = image
		table.insert(interface, { name, "", image.width, image.height } :: { any })
	end
	local plate = wordmark.image()
	drawn[OwnName.SPRITE] = plate
	table.insert(interface, { OwnName.SPRITE, "", plate.width, plate.height } :: { any })
	pack(host, "environment", floor, out)
	pack(host, "ui", interface, out, drawn)
	pack(host, "sprites", rest, out)

	local names = {}
	for name in pictures do
		table.insert(names, name)
	end
	table.sort(names)
	for _, path in names do
		local name = lib.nameOf(path)
		local size = pictures[path]
		table.insert(out, {
			name = name,
			png = host.read(`{lib.ASSETS}/{path}`),
			lines = { `{name} %s {size[1]} {size[2]}` },
		})
	end
	for _, name in cursors do
		table.insert(out, {
			name = `cursor {name}`,
			png = host.read(`{lib.ASSETS}/cursors/{name}.png`),
			lines = { `cursor/{name} %s 64 64` },
		})
	end
	return out
end

-- An upload's body, as multipart/form-data. The boundary must not be in the image.
function lib.body(creator: Creator, name: string, png: string, boundary: string): string
	local field = if creator.kind == "group" then "groupId" else "userId"
	local request = `\{"assetType":"Image","displayName":"{string.sub(name, 1, 50)}","description":"Rodustry's {name}, `
		.. `from Mindustry (GPL-3.0, Anuke and contributors).",`
		.. `"creationContext":\{"creator":\{"{field}":"{creator.id}"}}}`
	return `--{boundary}\r\nContent-Disposition: form-data; name="request"\r\n\r\n{request}\r\n`
		.. `--{boundary}\r\nContent-Disposition: form-data; name="fileContent"; filename="image.png"\r\n`
		.. `Content-Type: image/png\r\n\r\n{png}\r\n--{boundary}--\r\n`
end

-- Makes a request, again when there was no room for it. Errors on what trying again won't change. tools/sounds asks by it too.
function lib.ask(host: Host, request: Request): any
	for try = 1, lib.TRIES do
		local response = host.request(request)
		local code = response.statusCode
		if code >= 200 and code < 300 then
			return json.decode(response.body)
		elseif code == 401 or code == 403 then
			error(`Roblox refused the key ({code}): it needs assets, Read and Write, for this creator`, 0)
		elseif code ~= 429 and code < 500 then
			error(`Roblox answered {code}: {response.body}`, 0)
		end
		if try < lib.TRIES then
			host.wait(tonumber(response.headers["retry-after"]) or math.min(60, 2 ^ try))
		end
	end
	return error("Roblox has no room for more now: run this again later, and it goes on from here", 0)
end

-- Uploads one image. Returns its asset's id, or nil and why Roblox won't have it.
function lib.upload(host: Host, key: string, creator: Creator, name: string, png: string): (string?, string?)
	local boundary = `rodustry-{host.hash(png)}`
	local operation = lib.ask(host, {
		url = lib.CREATE,
		method = "POST",
		headers = { ["x-api-key"] = key, ["content-type"] = `multipart/form-data; boundary={boundary}` },
		body = lib.body(creator, name, png, boundary),
	})
	for _ = 1, lib.ASKS do
		if operation.done then
			local response = operation.response
			if response ~= nil and response.assetId ~= nil then
				return tostring(response.assetId), nil
			end
			local why = operation.error or operation.status
			return nil, if why ~= nil and why.message ~= nil then why.message else "no reason given"
		end
		host.wait(1)
		operation =
			lib.ask(host, { url = lib.OPERATION .. operation.path, method = "GET", headers = { ["x-api-key"] = key } })
	end
	return nil, "Roblox is still at it: run this again"
end

-- Uploads every image that known has no id for. Returns how many it uploaded, and what Roblox wouldn't have. An error
-- leaves what is done saved.
function lib.run(
	host: Host,
	key: string,
	creator: Creator,
	images: { Image },
	known: { [string]: string }
): (number, { string })
	local count, refused = 0, {}
	for i, image in images do
		local hash = host.hash(image.png)
		if known[hash] ~= nil then
			continue
		end
		local id, why = lib.upload(host, key, creator, image.name, image.png)
		if id == nil then
			table.insert(refused, `{image.name}: {why}`)
			host.log(`{i} of {#images}, {image.name}: {why}`)
			continue
		end
		known[hash] = id
		host.save(known)
		count += 1
		host.log(`{i} of {#images}, {image.name}: {id}`)
	end
	return count, refused
end

-- The module for the place, which the client's Assets.parse reads, and how many of the images are in it.
function lib.module(host: Host, images: { Image }, known: { [string]: string }): (string, number)
	local lines, named = {}, 0
	for _, image in images do
		local id = known[host.hash(image.png)]
		if id ~= nil then
			named += 1
			for _, line in image.lines do
				table.insert(lines, string.format(line, id))
			end
		end
	end
	return `--!strict\n-- Rodustry: original file (GPL-3.0).\n-- Generated by tools/upload: which Roblox asset each sprite is on.\n`
		.. `return [[\n{table.concat(lines, "\n")}\n]]\n`,
		named
end

return lib
