--!strict
-- Rodustry: original file (GPL-3.0).
-- The picture that parts in the world give (roblox/client/render/PartBackend, Groups, Floors), seen from straight above, as pixels: what
-- Roblox would show, but for its filtering and its perspective. And what stands where, to say what a pixel is of.
--
--   local things = paint.read(folder, uris)               what the parts in a folder show, the lowest first
--   local picture = paint.draw(things, view, pixelsOf)    their pixels: red, green and blue, a float each
--   paint.png(picture)                                    as a file's bytes
--
-- uris gives the image that a content made as the game runs stands for, by its uri. pixelsOf gives any image's pixels by its uri.
local Pixmap = require("../../src/core/arc/graphics/Pixmap") :: any
local PixmapIO = require("../../src/core/arc/graphics/PixmapIO") :: any
local Space = require("../../roblox/shared/Space")

local paint = {}

export type Pixels = { width: number, height: number, data: buffer }

-- One thing that is seen. x and y are its middle in world units, y up. along: which way its width runs, on the screen (y down).
export type Thing = {
	kind: "image" | "plain" | "wedge" | "text" | "scene",
	x: number,
	y: number,
	high: number,
	width: number,
	height: number,
	alongX: number,
	alongY: number,
	turned: boolean,
	uri: string,
	u: number,
	v: number,
	across: number,
	down: number,
	-- In world units, if the image repeats: how large one is, and how far into it the left top is.
	tile: { number }?,
	r: number,
	g: number,
	b: number,
	alpha: number,
	-- One that is filtered as well where it is shown smaller than it is: what is thinner than a pixel would be missed in parts.
	soft: boolean?,
}

export type View = { x: number, y: number, width: number, height: number, scale: number }
export type Picture = { width: number, height: number, data: buffer }

-- What isn't shown waits far below.
local BELOW = -5000
local UNIT = Space.STUDS_PER_UNIT

local function uriOf(object: any, property: string): string
	-- Lune keeps the uri and the content apart. The content is there if one was given last (Eye).
	local content = object[`{property}Content`]
	local uri = if content ~= nil then content.Uri else nil
	if uri == nil or uri == "" then
		local ok, own = pcall(function(): string
			return object[property]
		end)
		uri = if ok then own else ""
	end
	return uri or ""
end

local function label(thing: any, object: any, sizes: (uri: string) -> Pixels?)
	local uri = uriOf(object, "Image")
	local offset, size = object.ImageRectOffset, object.ImageRectSize
	local color = object.ImageColor3
	thing.kind, thing.uri = "image", uri
	thing.r, thing.g, thing.b, thing.alpha = color.R, color.G, color.B, 1 - object.ImageTransparency
	if size.X ~= 0 or size.Y ~= 0 then
		local pixels = sizes(uri)
		local wide, tall = if pixels ~= nil then pixels.width else 1, if pixels ~= nil then pixels.height else 1
		thing.u, thing.v, thing.across, thing.down = offset.X / wide, offset.Y / tall, size.X / wide, size.Y / tall
	end
end

local function blank(frame: any): any
	return {
		kind = "plain",
		x = frame.X / UNIT,
		y = -frame.Z / UNIT,
		high = frame.Y,
		width = 0,
		height = 0,
		alongX = 1,
		alongY = 0,
		turned = false,
		uri = "",
		u = 0,
		v = 0,
		across = 1,
		down = 1,
		tile = nil,
		r = 1,
		g = 1,
		b = 1,
		alpha = 1,
	}
end

local function readPart(object: any, things: { Thing }, sizes: (uri: string) -> Pixels?)
	local frame = object.CFrame
	if frame.Y < BELOW then
		return
	end
	local size = object.Size
	local thing = blank(frame)
	local children = object:GetChildren()
	local decal, surface: any = nil, nil
	for _, child in children do
		local class = child.ClassName
		if class == "Texture" or class == "Decal" then
			decal = child
		elseif class == "SurfaceGui" then
			surface = child
		end
	end
	if object.ClassName == "WedgePart" then
		-- As high as it gets at its back, and without height at its front.
		local along = -frame.LookVector
		thing.kind, thing.width, thing.height = "wedge", size.Z / UNIT, size.Y / UNIT
		thing.alongX, thing.alongY = along.X, along.Z
		thing.turned = along.X * frame.UpVector.Z - along.Z * frame.UpVector.X > 0
		local color = object.Color
		thing.r, thing.g, thing.b, thing.alpha = color.R, color.G, color.B, 1 - object.Transparency
	elseif decal ~= nil then
		if frame.UpVector.Y < 0 then
			-- Its picture looks down (BoardParts).
			return
		end
		local along, color = -frame.RightVector, decal.Color3
		thing.kind, thing.width, thing.height = "image", size.X / UNIT, size.Z / UNIT
		thing.alongX, thing.alongY = along.X, along.Z
		thing.uri = uriOf(decal, "Texture")
		thing.r, thing.g, thing.b, thing.alpha = color.R, color.G, color.B, 1 - decal.Transparency
		if decal.ClassName == "Texture" then
			thing.tile = {
				decal.StudsPerTileU / UNIT,
				decal.StudsPerTileV / UNIT,
				decal.OffsetStudsU / UNIT,
				decal.OffsetStudsV / UNIT,
			}
		else
			-- Lune knows none of one that wasn't set.
			local set, offset, scale = pcall(function(): (any, any)
				return decal.UVOffset, decal.UVScale
			end)
			if set and scale.X ~= 0 then
				thing.u, thing.v, thing.across, thing.down = offset.X, offset.Y, scale.X, scale.Y
			end
		end
	elseif surface ~= nil then
		local along = frame.LookVector
		thing.width, thing.height, thing.alongX, thing.alongY = size.Z / UNIT, size.X / UNIT, along.X, along.Z
		local images = {}
		for _, child in surface:GetChildren() do
			if child.ClassName == "ImageLabel" then
				table.insert(images, child)
			end
		end
		if #images > 0 and images[1].AnchorPoint.X == 0.5 then
			-- A group: each label is a thing of its own, a little above the one before.
			if not surface.Enabled then
				return
			end
			for _, one in images do
				if not one.Visible then
					continue
				end
				local position, part = one.Position, one.Size
				local dx, dy = (position.X.Scale - 0.5) * thing.width, (position.Y.Scale - 0.5) * thing.height
				local piece = blank(frame)
				piece.x += along.X * dx - along.Z * dy
				piece.y -= along.Z * dx + along.X * dy
				piece.high += one.ZIndex / 100000
				piece.width, piece.height = part.X.Scale * thing.width, part.Y.Scale * thing.height
				local angle = math.rad(one.Rotation)
				local cos, sin = math.cos(angle), math.sin(angle)
				piece.alongX, piece.alongY = along.X * cos - along.Z * sin, along.X * sin + along.Z * cos
				if one.ImageTransparency == 1 then
					local color = one.BackgroundColor3
					piece.r, piece.g, piece.b, piece.alpha = color.R, color.G, color.B, 1 - one.BackgroundTransparency
				else
					label(piece, one, sizes)
				end
				table.insert(things, piece)
			end
			return
		elseif #images > 0 then
			label(thing, images[1], sizes)
		else
			local text = surface:FindFirstChildOfClass("TextLabel")
			if text == nil then
				thing.kind = "scene"
			else
				text = text:FindFirstChildOfClass("TextLabel") or text
				local color = text.TextColor3
				thing.kind, thing.uri = "text", `glyph:{text.Text}`
				thing.r, thing.g, thing.b, thing.alpha = color.R, color.G, color.B, 1 - text.TextTransparency
			end
		end
	else
		local along, color = frame.RightVector, object.Color
		thing.width, thing.height, thing.alongX, thing.alongY = size.X / UNIT, size.Z / UNIT, along.X, along.Z
		thing.r, thing.g, thing.b, thing.alpha = color.R, color.G, color.B, 1 - object.Transparency
	end
	table.insert(things, thing)
end

function paint.read(folder: any, sizes: (uri: string) -> Pixels?): { Thing }
	local things: { Thing } = {}
	for _, object in folder:GetDescendants() do
		if object:IsA("BasePart") and object.Name ~= "Ground" then
			readPart(object, things, sizes)
		end
	end
	local at: { [Thing]: number } = {}
	for i, thing in things do
		at[thing] = i
	end
	table.sort(things, function(a, b)
		return if a.high ~= b.high then a.high < b.high else at[a] < at[b]
	end)
	return things
end

-- Whether a thing covers a point of the world, and where in it: from 0 to 1 along its width and its height, from its left top.
function paint.within(thing: Thing, x: number, y: number): (boolean, number, number)
	local dx, dy = x - thing.x, thing.y - y
	local across = (dx * thing.alongX + dy * thing.alongY) / thing.width + 0.5
	local down = (dy * thing.alongX - dx * thing.alongY) / thing.height + 0.5
	if not (across >= 0 and across < 1 and down >= 0 and down < 1) then
		return false, across, down
	end
	if thing.kind == "wedge" then
		local top = if thing.turned then down else 1 - down
		if top > across then
			return false, across, down
		end
	end
	return true, across, down
end

local readu8, readf32, writef32 = buffer.readu8, buffer.readf32, buffer.writef32

-- A pixel of an image between four of its own, each weighed by its alpha.
function paint.between(pixels: Pixels, x: number, y: number): (number, number, number, number)
	local data, width, height = pixels.data, pixels.width, pixels.height
	x -= 0.5
	y -= 0.5
	local x0, y0 = math.floor(x), math.floor(y)
	local partX, partY = x - x0, y - y0
	local r, g, b, a = 0, 0, 0, 0
	for i = 0, 1 do
		local row = math.clamp(y0 + i, 0, height - 1)
		local high = if i == 0 then 1 - partY else partY
		for j = 0, 1 do
			local at = (row * width + math.clamp(x0 + j, 0, width - 1)) * 4
			local much = high * (if j == 0 then 1 - partX else partX) * readu8(data, at + 3)
			r += readu8(data, at) * much
			g += readu8(data, at + 1) * much
			b += readu8(data, at + 2) * much
			a += much
		end
	end
	if a <= 0 then
		return 0, 0, 0, 0
	end
	return r / a, g / a, b / a, a
end

function paint.draw(things: { Thing }, view: View, pixelsOf: (uri: string) -> Pixels?): Picture
	local width, height, scale = view.width, view.height, view.scale
	local data = buffer.create(width * height * 12)
	local left, top = view.x - width / scale / 2, view.y + height / scale / 2
	for _, thing in things do
		if thing.alpha <= 0.001 or thing.width <= 0 or thing.height <= 0 or thing.kind == "scene" then
			continue
		end
		if thing.tile == nil and math.min(thing.width, thing.height) * scale < 1 then
			-- Thinner than a pixel, it covers a part of one, and not only those whose middle is on it.
			thing = table.clone(thing)
			for _, side in { "width", "height" } do
				local size = (thing :: any)[side] * scale
				if size < 1 then
					(thing :: any)[side] = 1 / scale
					thing.alpha *= size
				end
			end
		end
		local halfX = (math.abs(thing.alongX) * thing.width + math.abs(thing.alongY) * thing.height) / 2
		local halfY = (math.abs(thing.alongY) * thing.width + math.abs(thing.alongX) * thing.height) / 2
		local fromX = math.max(0, math.floor((thing.x - halfX - left) * scale))
		local toX = math.min(width - 1, math.ceil((thing.x + halfX - left) * scale))
		local fromY = math.max(0, math.floor((top - thing.y - halfY) * scale))
		local toY = math.min(height - 1, math.ceil((top - thing.y + halfY) * scale))
		if fromX > toX or fromY > toY then
			continue
		end
		local pixels: Pixels? = nil
		if thing.kind == "image" or thing.kind == "text" then
			pixels = pixelsOf(thing.uri)
		end
		local missing = pixels == nil and (thing.kind == "image" or thing.kind == "text")
		local red, green, blue, alpha = thing.r * 255, thing.g * 255, thing.b * 255, thing.alpha
		if missing then
			red, green, blue = 255, 0, 255
		end
		local tile = thing.tile
		local stepAcross, stepDown = thing.alongX / scale / thing.width, -thing.alongY / scale / thing.height
		local wedge, turned = thing.kind == "wedge", thing.turned
		local wide, tall = if pixels ~= nil then pixels.width else 1, if pixels ~= nil then pixels.height else 1
		-- Smoothed where it is shown larger than it is.
		local smooth = false
		if pixels ~= nil then
			local shown = if tile ~= nil then tile[1] else thing.width / math.abs(thing.across)
			smooth = shown * scale > wide * 1.4 or thing.soft == true and shown * scale < wide * 0.99
		end
		for row = fromY, toY do
			local dy = thing.y - (top - (row + 0.5) / scale)
			local dx = left + (fromX + 0.5) / scale - thing.x
			local across = (dx * thing.alongX + dy * thing.alongY) / thing.width + 0.5
			local down = (dy * thing.alongX - dx * thing.alongY) / thing.height + 0.5
			for column = fromX, toX do
				local a, d = across, down
				across += stepAcross
				down += stepDown
				if a < 0 or a >= 1 or d < 0 or d >= 1 then
					continue
				end
				if wedge and (if turned then d else 1 - d) > a then
					continue
				end
				local r, g, b, own = red, green, blue, alpha
				if pixels ~= nil then
					local u, v
					if tile ~= nil then
						u, v = (a * thing.width + tile[3]) / tile[1] % 1, (d * thing.height + tile[4]) / tile[2] % 1
					else
						u, v = thing.u + a * thing.across, thing.v + d * thing.down
					end
					if u < 0 or v < 0 or u >= 1 or v >= 1 then
						continue
					end
					local pr, pg, pb, pa
					if smooth then
						pr, pg, pb, pa = paint.between(pixels, u * wide, v * tall)
					else
						local at = (math.floor(v * tall) * wide + math.floor(u * wide)) * 4
						pa = readu8(pixels.data, at + 3)
						if pa == 0 then
							continue
						end
						pr, pg, pb = readu8(pixels.data, at), readu8(pixels.data, at + 1), readu8(pixels.data, at + 2)
					end
					r, g, b, own = pr * thing.r, pg * thing.g, pb * thing.b, alpha * pa / 255
				end
				local at = (row * width + column) * 12
				local rest = 1 - own
				writef32(data, at, readf32(data, at) * rest + r * own)
				writef32(data, at + 4, readf32(data, at + 4) * rest + g * own)
				writef32(data, at + 8, readf32(data, at + 8) * rest + b * own)
			end
		end
	end
	return { width = width, height = height, data = data }
end

-- Pictures of one height beside each other, as a PNG.
function paint.png(...: Picture): buffer
	local pictures = { ... }
	local wide = 0
	for _, picture in pictures do
		wide += picture.width
	end
	local out = Pixmap.new(wide, pictures[1].height)
	local from = 0
	for _, picture in pictures do
		for y = 0, picture.height - 1 do
			for x = 0, picture.width - 1 do
				local at, to = (y * picture.width + x) * 12, (y * wide + from + x) * 4
				for n = 0, 2 do
					buffer.writeu8(
						out.pixels,
						to + n,
						math.clamp(math.round(readf32(picture.data, at + n * 4)), 0, 255)
					)
				end
				buffer.writeu8(out.pixels, to + 3, 255)
			end
		end
		from += picture.width
	end
	return PixmapIO.writePngBytes(out)
end

-- A part of a picture, each of its pixels so many times as large. x and y are its middle, in pixels.
function paint.crop(picture: Picture, x: number, y: number, side: number, times: number): Picture
	local out = buffer.create(side * side * times * times * 12)
	for row = 0, side * times - 1 do
		for column = 0, side * times - 1 do
			local fromX, fromY = x - side // 2 + column // times, y - side // 2 + row // times
			if fromX >= 0 and fromY >= 0 and fromX < picture.width and fromY < picture.height then
				buffer.copy(
					out,
					(row * side * times + column) * 12,
					picture.data,
					(fromY * picture.width + fromX) * 12,
					12
				)
			end
		end
	end
	return { width = side * times, height = side * times, data = out }
end

return paint
