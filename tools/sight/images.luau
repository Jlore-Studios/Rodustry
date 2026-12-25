--!strict
-- Rodustry: original file (GPL-3.0).
-- The pixels of all that a client shows, for tools/sight: an AssetService whose images hold them, and the sprites. Those are upstream's,
-- packed as tools/upload would, if upstream's packer has made them (sh tools/sprites/run.sh), and else made up: another color and another
-- clearness at each pixel, by the sprite's name, so that one that is another, mirrored, turned or off its place is seen as well.
--
--   local images = Images.new(world, real)     world: tests/roblox/host's. Gives it its AssetService
--   images.assets                              for the client's Assets
--   images.pixelsOf(uri)                       the pixels that an image has now, or a content that was made of one had then
--   images.nameOf(uri, u, v)                   the sprite there
local fs = require("@lune/fs")
local roblox: any = require("@lune/roblox")
local serde = require("@lune/serde") :: any

local PixmapIO = require("../../src/core/arc/graphics/PixmapIO") :: any
local lib = require("../upload/lib") :: any
local meshes = require("../../tests/roblox/meshes")
local paint = require("./paint")
local Packed = require("../play/images") :: any

local Images = {}

export type Images = {
	assets: { [string]: any },
	-- The same as tools/upload writes it, of upstream's sprites.
	text: string?,
	service: any,
	pixelsOf: (uri: string) -> paint.Pixels?,
	nameOf: (uri: string, u: number, v: number) -> string,
}

-- How large an icon is that is made up.
local ICON = 48

-- Whether upstream's packer has been run here.
function Images.packed(): boolean
	return fs.isDir(lib.SPRITES) or fs.isFile(lib.SPRITES)
end

-- What stands for a sprite's pixels, and nothing beyond a round edge. Only the part from left, top on so wide and high has any: what is
-- drawn from sheets goes by where upstream's have.
local function madeUp(
	name: string,
	wide: number,
	high: number,
	left: number,
	top: number,
	across: number,
	down: number
): buffer
	local seed = 0
	for i = 1, #name do
		seed = (seed * 31 + string.byte(name, i)) % 251
	end
	local soft = string.find(name, "particle") ~= nil or string.find(name, "shadow") ~= nil
	local data = buffer.create(wide * high * 4)
	for y = 0, down - 1 do
		for x = 0, across - 1 do
			local fromX, fromY = (x + 0.5) / across * 2 - 1, (y + 0.5) / down * 2 - 1
			local far = fromX * fromX + fromY * fromY
			local at = ((y + top) * wide + x + left) * 4
			buffer.writeu8(data, at, (seed + x * 90 // across) % 256)
			buffer.writeu8(data, at + 1, (seed * 3 + y * 90 // down) % 256)
			buffer.writeu8(data, at + 2, (seed * 7 + x * 40 // across + y * 40 // down) % 256)
			buffer.writeu8(
				data,
				at + 3,
				if far > 1.4 then 0 elseif soft then math.floor(200 * (1 - far / 1.4)) else 255
			)
		end
	end
	return data
end

-- What stands for an image that isn't of the atlas (roblox/client/Pictures). Most repeat: it goes on over its edges, nearly white, as
-- clouds are, and nowhere the same as at its other side.
local function endless(name: string, wide: number, high: number): buffer
	local data = buffer.create(wide * high * 4)
	local turn = math.pi * 2
	for y = 0, high - 1 do
		for x = 0, wide - 1 do
			local a, b = x / wide * turn, y / high * turn
			local at = (y * wide + x) * 4
			local much = 0.5 + (math.sin(a + #name) + math.cos(b * 2 + a) + math.sin(b)) / 6
			buffer.writeu8(data, at, 215 + math.floor(40 * much))
			buffer.writeu8(data, at + 1, 215 + math.floor(40 * much))
			buffer.writeu8(data, at + 2, 215 + math.floor(40 * much))
			buffer.writeu8(data, at + 3, math.floor(255 * much))
		end
	end
	return data
end

-- Draws an image into another, its middle at a pixel, turned clockwise, over what is there (BlendSourceOver).
local function stamp(into: any, at: any, scale: any, turn: number, source: any)
	local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	local wide, tall = source.Size.X, source.Size.Y
	local width, height = into.Size.X, into.Size.Y
	local reachX = (math.abs(cos) * wide * scale.X + math.abs(sin) * tall * scale.Y) / 2
	local reachY = (math.abs(sin) * wide * scale.X + math.abs(cos) * tall * scale.Y) / 2
	local from, to = source.data, into.data
	for y = math.max(0, math.floor(at.Y - reachY)), math.min(height - 1, math.ceil(at.Y + reachY)) do
		for x = math.max(0, math.floor(at.X - reachX)), math.min(width - 1, math.ceil(at.X + reachX)) do
			local dx, dy = x + 0.5 - at.X, y + 0.5 - at.Y
			local u = math.floor((dx * cos + dy * sin) / scale.X + wide / 2 + 1e-6)
			local v = math.floor((dy * cos - dx * sin) / scale.Y + tall / 2 + 1e-6)
			if u < 0 or v < 0 or u >= wide or v >= tall then
				continue
			end
			local i, o = (v * wide + u) * 4, (y * width + x) * 4
			local alpha = buffer.readu8(from, i + 3) / 255
			if alpha == 1 then
				buffer.writeu32(to, o, buffer.readu32(from, i))
			elseif alpha > 0 then
				local under = buffer.readu8(to, o + 3) / 255 * (1 - alpha)
				for n = 0, 2 do
					local mixed = buffer.readu8(from, i + n) * alpha + buffer.readu8(to, o + n) * under
					buffer.writeu8(to, o + n, math.round(mixed / (alpha + under)))
				end
				buffer.writeu8(to, o + 3, math.round((alpha + under) * 255))
			end
		end
	end
end

-- One image drawn half as large over all of another, smoothly: the mean of four pixels for each, by how clear they are.
local function halve(into: any, source: any)
	local wide, from, to = source.Size.X, source.data, into.data
	local width, height = into.Size.X, into.Size.Y
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			local i, o = (2 * y * wide + 2 * x) * 4, (y * width + x) * 4
			local r, g, b, alpha = 0, 0, 0, 0
			for _, at in { i, i + 4, i + wide * 4, i + wide * 4 + 4 } do
				local a = buffer.readu8(from, at + 3)
				r += buffer.readu8(from, at) * a
				g += buffer.readu8(from, at + 1) * a
				b += buffer.readu8(from, at + 2) * a
				alpha += a
			end
			if alpha > 0 then
				buffer.writeu8(to, o, math.round(r / alpha))
				buffer.writeu8(to, o + 1, math.round(g / alpha))
				buffer.writeu8(to, o + 2, math.round(b / alpha))
			end
			buffer.writeu8(to, o + 3, math.round(alpha / 4))
		end
	end
end

function Images.new(world: any, real: boolean): Images
	local self: any = { assets = {}, blank = false }
	local service = meshes.service(world.contents)
	-- What a client has for all that can be edited.
	service.holds = 80
	self.service = service
	world.services.AssetService = service

	-- By uri: how to have the pixels of one of the sprites' images, and those that were asked for.
	local loaders: { [string]: () -> paint.Pixels } = {}
	local loaded: { [string]: paint.Pixels } = {}
	local pages: { [string]: { any } } = {}
	if real then
		local host = {
			read = fs.readFile,
			exists = fs.isFile,
			hash = function(bytes: string): string
				return serde.hash("sha256", bytes)
			end,
		}
		local packed = Packed.get(host, world.load("roblox/client/Pictures"))
		local ids: { [string]: string } = {}
		for i, image in packed do
			ids[host.hash(image.png)] = tostring(i)
			loaders[`rbxassetid://{i}`] = function(): paint.Pixels
				local pixmap = PixmapIO.readPNG(buffer.fromstring(image.png))
				return { width = pixmap.width, height = pixmap.height, data = pixmap.pixels }
			end
		end
		local text = string.match((lib.module(host, packed, ids)), "%[%[\n(.*)%]%]")
		self.assets = world.load("roblox/client/render/Assets").parse(text)
		self.text = text
		for name, asset in self.assets do
			pages[asset.image] = pages[asset.image] or {}
			table.insert(pages[asset.image], { name = name, asset = asset })
		end
	else
		local SpriteData = require("../../src/view/Sprites") :: any
		local atlas = SpriteData.atlas()
		local files = world.load("roblox/client/Pictures")
		self.assets = setmetatable({}, {
			__index = function(all: any, name: any): any
				local uri = `rbxasset://{name}`
				if string.sub(name, 1, 10) == "icon-font/" then
					-- An icon of the font, which the packer draws as large as it is.
					loaders[uri] = function(): paint.Pixels
						return { width = ICON, height = ICON, data = madeUp(name, ICON, ICON, 0, 0, ICON, ICON) }
					end
					local asset = { image = uri, width = ICON, height = ICON }
					rawset(all, name, asset)
					return asset
				end
				local size = files[`sprites/{name}`]
				if size ~= nil then
					local wide, high = size[1], size[2]
					loaders[uri] = function(): paint.Pixels
						return { width = wide, height = high, data = endless(name, wide, high) }
					end
					local asset = { image = uri, width = wide, height = high }
					rawset(all, name, asset)
					return asset
				end
				local region = atlas:find(name)
				if region == nil or region.texture.name ~= name then
					return nil
				end
				local width, height = region.texture.width, region.texture.height
				loaders[uri] = function(): paint.Pixels
					local left, top = math.round(region.u * width), math.round(region.v * height)
					local right, bottom = math.round(region.u2 * width), math.round(region.v2 * height)
					local data = madeUp(name, width, height, left, top, right - left, bottom - top)
					return { width = width, height = height, data = data }
				end
				local asset = { image = uri, width = width, height = height }
				rawset(all, name, asset)
				return asset
			end,
		})
	end
	local function spriteOf(uri: string): paint.Pixels?
		local pixels = loaded[uri]
		if pixels == nil and loaders[uri] ~= nil then
			pixels = loaders[uri]()
			loaded[uri] = pixels
		end
		return pixels
	end

	local make = service.CreateEditableImage
	function service.CreateEditableImage(own: any, options: any): any
		local image = make(own, options)
		if image ~= nil then
			image.DrawImageTransformed = function(_image: any, at: any, scale: any, turn: number, source: any, how: any)
				if self.blank then
					return
				elseif how.SamplingMode.Name == "Default" and scale.X == 0.5 and source.Size == image.Size * 2 then
					halve(image, source)
				else
					stamp(image, at, scale, turn, source)
				end
			end
			-- Nobody looks at what was drawn into it but by its pixels.
			local draw = image.DrawRectangle
			image.DrawRectangle = function(...: any)
				draw(...)
				table.clear(image.drawn)
			end
		end
		return image
	end
	function service.CreateEditableImageAsync(own: any, content: any): any
		if service.slow ~= nil then
			service.slow()
		end
		local pixels = spriteOf(content.Uri)
		if pixels == nil then
			error(`no image {content.Uri}`)
		end
		local size = roblox.Vector2.new(pixels.width, pixels.height)
		local image = make(own, { Size = size })
		buffer.copy(image.data, 0, pixels.data)
		return image
	end
	-- A content that can't be edited stays as its image was.
	local fixed: { [string]: paint.Pixels } = {}
	local settle = service.CreateDataModelContentAsync
	function service.CreateDataModelContentAsync(own: any, content: any): (any, any)
		local result, made = settle(own, content)
		if made ~= nil then
			for image, of in world.contents do
				if of == content then
					local data = buffer.create(buffer.len(image.data))
					buffer.copy(data, 0, image.data)
					fixed[made.Uri] = { width = image.Size.X, height = image.Size.Y, data = data }
				end
			end
		end
		return result, made
	end

	function self.pixelsOf(uri: string): paint.Pixels?
		if string.sub(uri, 1, 7) == "object:" then
			for image, of in world.contents do
				if of.Uri == uri then
					return { width = image.Size.X, height = image.Size.Y, data = image.data }
				end
			end
			return nil
		elseif string.sub(uri, 1, 6) == "glyph:" then
			loaded[uri] = loaded[uri] or { width = 24, height = 32, data = madeUp(uri, 24, 32, 0, 0, 24, 32) }
			return loaded[uri]
		end
		return fixed[uri] or spriteOf(uri)
	end
	function self.nameOf(uri: string, u: number, v: number): string
		local page = pages[uri]
		if page ~= nil then
			local pixels = spriteOf(uri) :: paint.Pixels
			local x, y = u * pixels.width, v * pixels.height
			for _, one in page do
				local asset = one.asset
				local left, top = asset.left or 0, asset.top or 0
				if x >= left and x < left + asset.width and y >= top and y < top + asset.height then
					return one.name
				end
			end
		end
		return uri
	end
	return self
end

return Images
