--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/upload against a stand-in for Roblox's Assets API, which answers as its documentation says.
local serde = require("@lune/serde")
local assert = require("./assert")
local Iconc = require("../src/core/gen/Iconc")
local json = require("../tools/json")
local lib = require("../tools/upload/lib")
local Pixmap = require("../src/core/arc/graphics/Pixmap")
local PixmapIO = require("../src/core/arc/graphics/PixmapIO")
local Assets = require("../roblox/client/render/Assets")
local fs = require("@lune/fs")
local Pictures = require("../roblox/client/Pictures")

type Cloud = {
	host: lib.Host,
	requests: { lib.Request },
	waits: { number },
	saved: { { [string]: string } },
	-- What to answer first, in place of the usual.
	answers: { lib.Response },
}

local function reply(code: number, body: string, headers: { [string]: string }?): lib.Response
	return { statusCode = code, body = body, headers = headers or {} }
end

-- A file's image: a pixel's red and green are its place, its blue says which file it is.
local function pixel(file: number, x: number, y: number): number
	return bit32.bor(x, bit32.lshift(y, 8), bit32.lshift(file, 16), 0xFF000000)
end

-- The names of the files in upstream's core/assets-raw/icons.
local ICONS = " "
	.. "about add admin arrow-note book break cancel changelog chat check command-attack command-rally copy crafting "
	.. "cursor defense diagonal distribution donate dots download editor effect elevation eraser exit export eye "
	.. "eye-off fdroid file file-image file-text fill flip folder folder-parent grid hammer home host info itchio "
	.. "item line link liquid liquid-consume load load-image loading lock lock-open map menu missing mode-attack "
	.. "mode-pvp mode-survival none paste pause pencil pick planet play play-2 players power production quit redo "
	.. "refresh rename resize rotate rotate-arrow rotate-left rotate-right save save-image search settings spray "
	.. "terrain tools trash trash-16 tree turret tutorial undo units upload "

local SIZES: { [string]: { number } } = {
	["x/a.png"] = { 1, 8, 9 },
	["x/a2.png"] = { 1, 8, 9 },
	["blocks/environment/b.png"] = { 2, 30, 40 },
	["ui/c.png"] = { 3, 12, 6 },
	icon = { 9, 3, 2 },
	["x/tall.png"] = { 4, 200, 250 },
	["x/tall2.png"] = { 5, 200, 250 },
}

local function image(path: string): string
	local file, width, height = unpack(SIZES[path])
	local pixels = buffer.create(width * height * 4)
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			buffer.writeu32(pixels, (y * width + x) * 4, pixel(file, x, y))
		end
	end
	return buffer.tostring(PixmapIO.writePngBytes(Pixmap.newByteBuffer(pixels, width, height)))
end

-- An upload is done the second time it is asked about.
local function cloud(): Cloud
	local self: any = { requests = {}, waits = {}, saved = {}, answers = {} }
	local uploads = 0
	local asked: { [string]: number } = {}
	self.host = {
		request = function(request: lib.Request): lib.Response
			table.insert(self.requests, request)
			local first = table.remove(self.answers, 1)
			if first ~= nil then
				return first
			elseif request.method == "POST" then
				uploads += 1
				return reply(200, `\{"path":"operations/op{uploads}"}`)
			end
			local number = string.match(request.url, "operations/op(%d+)$") :: string
			asked[number] = (asked[number] or 0) + 1
			return reply(
				200,
				if asked[number] < 2
					then `\{"path":"operations/op{number}","done":false}`
					else `\{"path":"operations/op{number}","done":true,"response":\{"assetId":"90{number}"}}`
			)
		end,
		read = function(path: string): string
			local sprite = string.match(path, "/sprites_out/(.+)$")
			if string.match(path, "/icons/") ~= nil then
				return image("icon")
			end
			return if sprite ~= nil then image(sprite) else path
		end,
		exists = function(path: string): boolean
			local name = string.match(path, "/icons/(.+)%.png$")
			return name ~= nil and string.find(ICONS, ` {name} `, 1, true) ~= nil
		end,
		hash = function(bytes: string): string
			return serde.hash("sha256", bytes)
		end,
		wait = function(seconds: number)
			table.insert(self.waits, seconds)
		end,
		log = function() end,
		save = function(known: { [string]: string })
			table.insert(self.saved, table.clone(known))
		end,
	}
	return self
end

local ME: lib.Creator = { kind = "user", id = "42" }
local ONE: { lib.Image } = { { name = "one", png = "PNG", lines = { "one %s 8 9" } } }
local ROWS: { any } = {
	{ "a", "x/a.png", 8, 9 },
	-- The same image under another name, and a part of it.
	{ "a 2", "x/a2.png", 8, 9 },
	{ "a-part", "x/a.png", 8, 9, { 2, 3, 4, 5 } },
	{ "b", "blocks/environment/b.png", 30, 40 },
	{ "c", "ui/c.png", 12, 6, { 1, 1, 10, 4 }, { 1, 1, 1, 1 } },
}

return {
	["an image that repeats is on no page: the game loads each by its own name, and none is a sprite too"] = function()
		-- Roblox repeats all of an image, so on a page it would repeat its neighbours.
		local roblox = cloud()
		local images = lib.images(roblox.host, {}, Pictures, {})
		local own: { [string]: boolean } = {}
		for _, one in images do
			if #one.lines == 1 and string.find(one.lines[1], "@", 1, true) == nil then
				own[one.name] = true
			end
		end
		-- Those that upstream sets to repeat, or loads so: the clouds of a landing, what weather and the air scroll, and
		-- what is behind a schematic. And a map's background.
		for _, name in
			{ "clouds.png", "noiseAlpha.png", "distortAlpha.png", "fog.png", "schematic-background.png", "space.png" }
		do
			assert.truthy(own[name], name)
		end
		local sprites = json.decode(fs.readFile("data/upstream/sprites.json")) :: any
		assert.truthy(#sprites > 1000)
		for _, row in sprites do
			assert.equal(own[row[1]], nil, row[1])
			assert.equal(own[row[2]], nil, row[2])
		end
	end,

	["each sprite is on a page, its edges around it, and the pictures and cursors are images of their own"] = function()
		local roblox = cloud()
		local images = lib.images(roblox.host, ROWS, { ["sprites/clouds.png"] = { 256, 128 } }, { "hand" })
		local names = {}
		for i, one in images do
			names[i] = one.name
		end
		assert.equal(names, { "environment 1", "ui 1", "sprites 1", "clouds.png", "cursor hand" })
		assert.equal(images[4].png, "upstream/mindustry/core/assets/sprites/clouds.png")
		assert.equal(images[5].png, "upstream/mindustry/core/assets/cursors/hand.png")

		local known: { [string]: string } = {}
		for i, one in images do
			known[roblox.host.hash(one.png)] = tostring(100 + i)
		end
		local module, named = lib.module(roblox.host, images, known)
		assert.equal(named, 5)
		local pack = Assets.parse(string.match(module, "%[%[\n(.*)%]%]") :: string)
		-- A client rests between two sprites. The upload, which has no Roblox, gives no rest.
		local sprites, rests = 0, 0
		for _ in pack do
			sprites += 1
		end
		Assets.parse(string.match(module, "%[%[\n(.*)%]%]") :: string, function()
			rests += 1
		end)
		assert.equal(rests, sprites)
		assert.equal(pack["clouds.png"], { image = "rbxassetid://104", width = 256, height = 128 } :: any)
		assert.equal(pack["cursor/hand"], { image = "rbxassetid://105", width = 64, height = 64 } :: any)
		-- The icon font's characters are on the interface's page, each larger than it was drawn.
		local function icon(name: string, x: number, y: number): number
			local asset = pack[`icon-font/{name}`]
			local page = PixmapIO.readPNG(buffer.fromstring(images[2].png))
			assert.equal(asset.image, "rbxassetid://102")
			return buffer.readu32(
				page.pixels,
				(((asset.top :: number) + y) * lib.PAGE + (asset.left :: number) + x) * 4
			)
		end
		for name in Iconc.codes do
			assert.truthy(pack[`icon-font/{name}`] ~= nil, name)
		end
		assert.equal({ pack["icon-font/play"].width, pack["icon-font/play"].height }, { 12, 8 })
		assert.equal({ icon("play", 3, 4), icon("play", 11, 7) }, { pixel(9, 0, 1), pixel(9, 2, 1) })
		-- Arrows are one drawing, turned: their tips are left, right, up and down.
		local white, clear = 0xFFFFFFFF, 0
		assert.equal(pack["icon-font/left"].width, 56)
		assert.equal({ icon("left", 0, 27), icon("left", 55, 27) }, { white, clear })
		assert.equal({ icon("right", 55, 27), icon("right", 0, 27) }, { white, clear })
		assert.equal({ icon("up", 27, 0), icon("up", 27, 55) }, { white, clear })
		assert.equal({ icon("down", 27, 55), icon("down", 27, 0) }, { white, clear })

		-- One image, once.
		assert.equal(pack["a 2"], pack.a)
		for _, row in ROWS do
			local asset = pack[row[1]]
			assert.equal({ asset.width, asset.height }, { row[3], row[4] })
			local id = tonumber(string.match(asset.image, "%d+$")) :: number
			local page = PixmapIO.readPNG(buffer.fromstring(images[id - 100].png))
			assert.equal({ page.width, page.height }, { lib.PAGE, lib.PAGE })
			local crop = row[5] or { 0, 0, row[3], row[4] }
			for y = crop[2] - lib.PAD, crop[2] + crop[4] + lib.PAD - 1 do
				for x = crop[1] - lib.PAD, crop[1] + crop[3] + lib.PAD - 1 do
					local want = pixel(
						SIZES[row[2]][1],
						math.clamp(x, crop[1], crop[1] + crop[3] - 1),
						math.clamp(y, crop[2], crop[2] + crop[4] - 1)
					)
					local at = (((asset.top :: number) + y) * lib.PAGE + (asset.left :: number) + x) * 4
					assert.equal(buffer.readu32(page.pixels, at), want, `{row[1]} at {x}, {y}`)
				end
			end
		end
	end,

	["what doesn't fit goes on another page"] = function()
		local rows: { any } = {}
		for i = 1, 21 do
			-- Two images, and parts of them no two of which are the same: five to a shelf, and four shelves.
			table.insert(
				rows,
				{ `t{i}`, `x/tall{if i % 2 == 0 then "2" else ""}.png`, 200, 250, { 0, 0, 200, 250 - i // 2 } }
			)
		end
		local images = lib.images(cloud().host, rows, {}, {})
		assert.equal({ #images, #images[2].lines, #images[3].lines }, { 3, 20, 1 })
		-- The tallest is first, inside its edges, and the smallest begins the next page.
		assert.equal(images[2].lines[1], "t1 %s 200 250 @2 2")
		assert.equal(string.match(images[3].lines[1], "@.*$"), "@2 2")
	end,

	["an image is uploaded once, as the documentation has it"] = function()
		local roblox = cloud()
		local images: { lib.Image } =
			{ ONE[1], { name = "two", png = "PNG2", lines = { "two %s 1 1", "three %s 1 1" } } }
		local known: { [string]: string } = {}
		local count, refused = lib.run(roblox.host, "secret", ME, images, known)
		assert.equal({ count, #refused }, { 2, 0 })
		local first, second = roblox.host.hash("PNG"), roblox.host.hash("PNG2")
		assert.equal(known, { [first] = "901", [second] = "902" })
		assert.equal(roblox.saved, { { [first] = "901" }, { [first] = "901", [second] = "902" } })

		local request = roblox.requests[1]
		assert.equal(request.url, "https://apis.roblox.com/assets/v1/assets")
		assert.equal(request.headers["content-type"], `multipart/form-data; boundary=rodustry-{first}`)
		local parts = string.split(request.body :: string, `--rodustry-{first}`)
		assert.equal({ #parts, parts[1], parts[4] }, { 4, "", "--\r\n" } :: { any })
		local head, asked = string.match(parts[2], "^\r\n(.-)\r\n\r\n(.*)\r\n$")
		assert.equal(head, 'Content-Disposition: form-data; name="request"')
		assert.equal(json.decode(asked :: string), {
			assetType = "Image",
			displayName = "one",
			description = "Rodustry's one, from Mindustry (GPL-3.0, Anuke and contributors).",
			creationContext = { creator = { userId = "42" } },
		})
		assert.equal(
			parts[3],
			'\r\nContent-Disposition: form-data; name="fileContent"; filename="image.png"\r\n'
				.. "Content-Type: image/png\r\n\r\nPNG\r\n"
		)
		-- The key goes to Roblox, and nowhere that is kept.
		for _, one in roblox.requests do
			assert.equal(string.sub(one.url, 1, 24), "https://apis.roblox.com/")
			assert.equal(one.headers["x-api-key"], "secret")
			assert.equal(string.find(one.body or "", "secret", 1, true), nil)
		end
		local module = lib.module(roblox.host, images, known)
		assert.truthy(string.find(module, "[[\none 901 8 9\ntwo 902 1 1\nthree 902 1 1\n]]", 1, true) ~= nil)

		-- A second run has nothing to do.
		local before = #roblox.requests
		assert.equal((lib.run(roblox.host, "secret", ME, images, known)), 0)
		assert.equal(#roblox.requests, before)
	end,

	["it waits while Roblox is busy, and stops for what waiting won't change"] = function()
		local roblox = cloud()
		roblox.answers = { reply(429, "", { ["retry-after"] = "7" }), reply(503, "") }
		lib.run(roblox.host, "k", { kind = "group", id = "5" }, ONE, {})
		-- Two waits for room, and one for the upload.
		assert.equal(roblox.waits, { 7, 4, 1, 1 })
		assert.truthy(string.find(roblox.requests[1].body :: string, '{"groupId":"5"}', 1, true) ~= nil)

		local function stops(answers: { lib.Response }, why: string)
			roblox.answers = answers
			local known = {}
			assert.errors(function()
				lib.run(roblox.host, "k", ME, ONE, known)
			end, why)
			assert.equal(known, {})
		end
		stops({ reply(401, "") }, "Roblox refused the key (401)")
		stops({ reply(400, "too big") }, "Roblox answered 400: too big")
		stops(table.create(lib.TRIES, reply(429, "")), "run this again later")
	end,

	["an image Roblox won't have is told of, and the rest go on"] = function()
		local roblox = cloud()
		roblox.answers = {
			reply(200, '{"path":"operations/x"}'),
			reply(200, '{"path":"operations/x","done":true,"error":{"code":3,"message":"moderated"}}'),
		}
		local images: { lib.Image } = { ONE[1], { name = "two", png = "PNG2", lines = { "two %s 1 1" } } }
		local known: { [string]: string } = {}
		local count, refused = lib.run(roblox.host, "k", ME, images, known)
		assert.equal({ count, refused[1], #refused }, { 1, "one: moderated", 1 } :: { any })
		-- Only what is there is named.
		local module, named = lib.module(roblox.host, images, known)
		assert.equal({ named, string.find(module, "one ", 1, true) }, { 1 } :: { any })
	end,
}
