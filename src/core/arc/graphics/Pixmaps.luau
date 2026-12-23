--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Pixmaps.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads that differ in how many arguments they take, or their classes, are one method.

-- Various pixmap utilities.
--
-- The translation:
--   - scale(pixmap, width, height, filter), scale(input, scale) and scale(input, scalex, scaley) are one method.
--   - outline(region, color, radius, padding?) and outline(input, color), of a Pixmap, are one too. Like Java's, the
--     latter reads past the image where a pixel of its last row is empty, and errors.
--   - resize takes an optional background color, and bleed an optional number of iterations: without one, it is
--     upstream's bleed(Pixmap), which goes over the image once and is not the other with 1.
local Color = require("./Color")
local Geometry = require("../math/geom/Geometry")
local IntSeq = require("../struct/IntSeq")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Pixmap = require("./Pixmap")
local Texture = require("./Texture")
local TextureRegion = require("./g2d/TextureRegion")
local Tmp = require("../util/Tmp")
local Vec2 = require("../math/geom/Vec2")

local band, byteswap, rshift = bit32.band, bit32.byteswap, bit32.rshift
local readu8, readu32, writeu8 = buffer.readu8, buffer.readu32, buffer.writeu8
local f32, toInt = Num.f32, Num.toInt

local Pixmaps = {}

local offsets = { 1, 0, 1, 1, 0, 1, -1, 1, -1, 0, -1, -1, 0, -1, 1, -1 }
local drawPixmap: any = nil
local tmpArray = IntSeq.new()

function Pixmaps.noise(w: number, h: number): Pixmap.Pixmap
	local out = Pixmap.new(w, h)
	for y = 0, h - 1 do
		for x = 0, w - 1 do
			out:set(x, y, Tmp.c1:rand())
		end
	end
	return out
end

function Pixmaps.noiseTex(w: number, h: number): Texture.Texture
	local p = Pixmaps.noise(w, h)
	local tex = Texture.new(p)
	tex:setWrap(Texture.TextureWrap["repeat"])
	p:dispose()
	return tex
end

-- Turns the pixmap upside down.
function Pixmaps.flip(pixmap: Pixmap.Pixmap)
	local flipped = pixmap:flipY()
	buffer.copy(pixmap.pixels, 0, flipped.pixels)
end

function Pixmaps.blend(source: any, over: any, alpha: number): Pixmap.Pixmap
	local out = Pixmap.new(source.width, source.height)
	local tc1, tc2 = Color.new(), Color.new()

	for y = 0, source.height - 1 do
		for x = 0, source.width - 1 do
			local val = tc1:setInt(source:getRaw(x, y)):lerp(tc2:setInt(over:getRaw(x, y)), alpha):rgba()
			out:setRaw(x, y, val)
		end
	end

	return out
end

function Pixmaps.median(input: Pixmap.Pixmap, radius: number, percentile: number, array: any?): Pixmap.Pixmap
	local tmp = array or tmpArray
	local pixmap = Pixmap.new(input.width, input.height)
	input:each(function(x, y)
		tmp:clear()
		Geometry.circle(x, y, pixmap.width, pixmap.height, radius, function(cx, cy)
			tmp:add(input:get(cx, cy))
		end)
		tmp:sort()
		pixmap:setRaw(x, y, tmp:get(Mathf.clampInt(toInt(tmp.size * percentile), 0, tmp.size - 1)))
	end)
	return pixmap
end

function Pixmaps.scale(input: Pixmap.Pixmap, a: number, b: number?, filter: boolean?): Pixmap.Pixmap
	if filter ~= nil then
		local width, height = a, b :: number
		local dest = Pixmap.new(width, height)
		dest:draw(input, 0, 0, input.width, input.height, 0, 0, width, height, filter)
		return dest
	end
	local scalex, scaley = a, b or a
	local pixmap = Pixmap.new(toInt(f32(input.width * scalex)), toInt(f32(input.height * scaley)))
	for y = 0, pixmap.height - 1 do
		for x = 0, pixmap.width - 1 do
			pixmap:setRaw(x, y, input:getRaw(toInt(f32(x / scalex)), toInt(f32(y / scaley))))
		end
	end
	return pixmap
end

-- Java's outline(PixmapRegion, Color, int, int).
local function outlineRegion(region: any, color: Color.Color, radius: number, padding: number): Pixmap.Pixmap
	local outlineColor = color:rgba()
	local out = Pixmap.new(region.width + padding * 2, region.height + padding * 2)
	out:draw(region.pixmap, padding, padding, region.x, region.y, region.width, region.height)

	local width, height = region.width, region.height
	-- Whether a pixel within the radius isn't empty.
	local function near(x: number, y: number): boolean
		for rx = math.max(-radius, -x), math.min(radius, width - 1 - x) do
			for ry = math.max(-radius, -y), math.min(radius, height - 1 - y) do
				if rx * rx + ry * ry <= radius * radius and region:getA(rx + x, ry + y) ~= 0 then
					return true
				end
			end
		end
		return false
	end

	for y = 0, height - 1 do
		for x = 0, width - 1 do
			if region:getA(x, y) < 255 and near(x, y) then
				out:set(x + padding, y + padding, outlineColor)
			end
		end
	end
	return out
end

-- outline(region, color, radius, padding?): a new pixmap of a PixmapRegion with an outline. outline(input, color):
-- outlines the input pixmap by 1 pixel.
function Pixmaps.outline(input: any, color: Color.Color, radius: number?, padding: number?): Pixmap.Pixmap
	if radius ~= nil then
		return outlineRegion(input, color, radius, padding or 0)
	end
	local pixmap = input:copy()
	local col = color:rgba()

	for y = 0, pixmap.height - 1 do
		for x = 0, pixmap.width - 1 do
			if
				input:empty(x, y)
				and (
					(not input:empty(x, y + 1) and y < pixmap.height - 1)
					or (not input:empty(x, y - 1) and y > 0)
					or (not input:empty(x - 1, y) and x > 0)
					or (not input:empty(x + 1, y) and x < pixmap.width - 1)
				)
			then
				pixmap:set(x, y, col)
			end
		end
	end
	return pixmap
end

function Pixmaps.zoom(input: Pixmap.Pixmap, scale: number): Pixmap.Pixmap
	local pixmap = Pixmap.new(input.width, input.height)
	for x = 0, pixmap.width - 1 do
		for y = 0, pixmap.height - 1 do
			pixmap:set(
				x,
				y,
				input:get(x // scale + pixmap.width // 2 // scale, y // scale + pixmap.height // 2 // scale)
			)
		end
	end
	return pixmap
end

function Pixmaps.resize(input: Pixmap.Pixmap, width: number, height: number, backgroundColor: number?): Pixmap.Pixmap
	local pixmap = Pixmap.new(width, height)
	if backgroundColor ~= nil then
		pixmap:fill(backgroundColor)
	end
	pixmap:draw(input, width // 2 - input.width // 2, height // 2 - input.height // 2)

	return pixmap
end

function Pixmaps.crop(input: Pixmap.Pixmap, x: number, y: number, width: number, height: number): Pixmap.Pixmap
	if input:isDisposed() then
		error("IllegalStateException: input is disposed.", 2)
	end
	local pixmap = Pixmap.new(width, height)
	pixmap:draw(input, 0, 0, x, y, width, height)
	return pixmap
end

function Pixmaps.rotate(input: Pixmap.Pixmap, angle: number): Pixmap.Pixmap
	local vector = Vec2.new()
	local pixmap = Pixmap.new(input.height, input.width)
	local halfWidth, halfHeight = input.width / 2, input.height / 2
	local nudge = f32(0.01)

	for y = 0, input.height - 1 do
		for x = 0, input.width - 1 do
			vector:set(x - halfWidth + 0.5, y - halfHeight)
			vector:rotate(-angle)
			local px = toInt(f32(f32(vector.x + halfWidth) + nudge))
			local py = toInt(f32(f32(vector.y + halfHeight) + nudge))
			pixmap:set(
				px - input.width // 2 + pixmap.width // 2,
				py - input.height // 2 + pixmap.height // 2,
				input:get(x, y)
			)
		end
	end

	return pixmap
end

function Pixmaps.empty(i: number): boolean
	return band(i, 0x000000ff) == 0
end

function Pixmaps.huePixmap(width: number, height: number): Pixmap.Pixmap
	local pixmap = Pixmap.new(width, height)
	local color = Color.new(1, 1, 1, 1)

	for x = 0, width - 1 do
		color:fromHsv(f32(f32(x / width) * 360), 1, 1)
		local rgba = color:rgba()
		for y = 0, height - 1 do
			pixmap:set(x, y, rgba)
		end
	end
	return pixmap
end

function Pixmaps.hueTexture(width: number, height: number): Texture.Texture
	return Texture.new(Pixmaps.huePixmap(width, height))
end

function Pixmaps.blankPixmap(): Pixmap.Pixmap
	local pixmap = Pixmap.new(1, 1)
	pixmap:fill(Color.whiteRgba)
	return pixmap
end

function Pixmaps.blankTexture(): Texture.Texture
	local texture = Texture.new(Pixmaps.blankPixmap())
	texture:setWrap(Texture.TextureWrap["repeat"], Texture.TextureWrap["repeat"])
	return texture
end

function Pixmaps.blankTextureRegion(): TextureRegion.TextureRegion
	return TextureRegion.new(Pixmaps.blankTexture())
end

function Pixmaps.drawPixel(texture: any, x: number, y: number, color: number)
	if drawPixmap == nil then
		drawPixmap = Pixmap.new(1, 1)
	end

	drawPixmap:setRaw(0, 0, color)
	texture:draw(drawPixmap, Mathf.clampInt(x, 0, texture.width - 1), Mathf.clampInt(y, 0, texture.height - 1))
end

-- bleed(image): applies alpha bleeding to the target pixmap, but with only one iteration. This is faster than standard
-- iterative bleeding.
local function bleedOnce(image: Pixmap.Pixmap): Pixmap.Pixmap
	local w, h = image.width, image.height
	local pixels = image.pixels

	for y = 0, h - 1 do
		for x = 0, w - 1 do
			local pi = (x + y * w) * 4
			if readu8(pixels, pi + 3) == 0 then
				local r, g, b, count = 0, 0, 0, 0

				-- grab for each direction
				for i = 1, 16, 2 do
					local nx = x + offsets[i]
					local ny = y + offsets[i + 1]
					local index = (ny * w + nx) * 4
					if nx >= 0 and ny >= 0 and nx < w and ny < h and readu8(pixels, index + 3) ~= 0 then
						r += readu8(pixels, index)
						g += readu8(pixels, index + 1)
						b += readu8(pixels, index + 2)
						count += 1
					end
				end

				if count > 0 then
					writeu8(pixels, pi, r // count)
					writeu8(pixels, pi + 1, g // count)
					writeu8(pixels, pi + 2, b // count)
				end
			end
		end
	end
	return image
end

-- A color's channels as floats from 0 to 1.
local function floats(val: number): (number, number, number, number)
	return f32(rshift(val, 24) / 255),
		f32(band(rshift(val, 16), 0xff) / 255),
		f32(band(rshift(val, 8), 0xff) / 255),
		f32(band(val, 0xff) / 255)
end

-- The color of a pixel made of nine: antialias's last part.
local function average(p: { number }): number
	local sumr, sumg, sumb, suma = 0, 0, 0, 0

	for _, val in p do
		local r, g, b, a = floats(val)

		sumr = f32(sumr + f32(r * a))
		sumg = f32(sumg + f32(g * a))
		sumb = f32(sumb + f32(b * a))
		suma = f32(suma + a)
	end

	local fm = if suma <= f32(0.001) then 0 else f32(1 / suma)
	sumr = f32(sumr * fm)
	sumg = f32(sumg * fm)
	sumb = f32(sumb * fm)

	local total = 0
	local tr, tg, tb, ta = 0, 0, 0, 0

	for _, val in p do
		local r, g, b, a = floats(val)

		local t = f32(1 - a)

		r = f32(r + f32(t * f32(sumr - r)))
		g = f32(g + f32(t * f32(sumg - g)))
		b = f32(b + f32(t * f32(sumb - b)))

		tr = f32(tr + r)
		tg = f32(tg + g)
		tb = f32(tb + b)
		ta = f32(ta + a)
		total += 1
	end

	fm = f32(1 / total)
	return Color.rgba8888(f32(tr * fm), f32(tg * fm), f32(tb * fm), f32(ta * fm))
end

function Pixmaps.antialias(pixmap: Pixmap.Pixmap)
	local prev = pixmap:copy()
	local width, height, pixels = prev.width, prev.height, prev.pixels

	-- prev.getClamp(x, y), read here since it is asked nine times a pixel.
	local function get(x: number, y: number): number
		local cx = if x < 0 then 0 elseif x >= width then width - 1 else x
		local cy = if y < 0 then 0 elseif y >= height then height - 1 else y
		return byteswap(readu32(pixels, (cx + cy * width) * 4))
	end

	local p: { number } = table.create(9, 0)
	local plain: { [number]: number } = {}

	for y = 0, height - 1 do
		for x = 0, width - 1 do
			local A = get(x - 1, y + 1)
			local B = get(x, y + 1)
			local C = get(x + 1, y + 1)
			local D = get(x - 1, y)
			local E = get(x, y)
			local F = get(x + 1, y)
			local G = get(x - 1, y - 1)
			local H = get(x, y - 1)
			local I = get(x + 1, y - 1)

			for i = 1, 9 do
				p[i] = E
			end

			if D == B and D ~= H and B ~= F then
				p[1] = D
			end
			if (D == B and D ~= H and B ~= F and E ~= C) or (B == F and B ~= D and F ~= H and E ~= A) then
				p[2] = B
			end
			if B == F and B ~= D and F ~= H then
				p[3] = F
			end
			if (H == D and H ~= F and D ~= B and E ~= A) or (D == B and D ~= H and B ~= F and E ~= G) then
				p[4] = D
			end
			if (B == F and B ~= D and F ~= H and E ~= I) or (F == H and F ~= B and H ~= D and E ~= C) then
				p[6] = F
			end
			if H == D and H ~= F and D ~= B then
				p[7] = D
			end
			if (F == H and F ~= B and H ~= D and E ~= G) or (H == D and H ~= F and D ~= B and E ~= I) then
				p[8] = H
			end
			if F == H and F ~= B and H ~= D then
				p[9] = F
			end

			-- Most pixels are nine of their own color, which come out the same for each of that color.
			local same = true
			for i = 1, 9 do
				if p[i] ~= E then
					same = false
					break
				end
			end
			local color: number? = if same then plain[E] else nil
			if color == nil then
				color = average(p)
				if same then
					plain[E] = color :: number
				end
			end
			pixmap:setRaw(x, y, color :: number)
		end
	end

	prev:dispose()
end

-- Applies alpha bleeding to the target pixmap. Returns the input pixmap with its pixels modified.
function Pixmaps.bleed(image: Pixmap.Pixmap, maxIterations: number?): Pixmap.Pixmap
	if maxIterations == nil then
		return bleedOnce(image)
	end
	local width, height = image.width, image.height
	local total = width * height
	local pixels = image.pixels

	-- Which pixels have a color by now, and the ones that don't, both by the pixel's index from 0.
	local data: { boolean } = table.create(total, false)
	local pending: { number } = {}
	local changing: { number } = {}
	local pendingSize, changingSize = 0, 0

	for i = 0, total - 1 do
		if readu8(pixels, i * 4 + 3) == 0 then
			pendingSize += 1
			pending[pendingSize] = i
		else
			data[i + 1] = true
		end
	end

	local iterations = 0
	local lastPending = -1
	while pendingSize > 0 and pendingSize ~= lastPending and iterations < maxIterations do
		lastPending = pendingSize
		local index = 0

		while index < pendingSize do
			local pixelIndex = pending[index + 1]
			index += 1
			local x = pixelIndex % width
			local y = pixelIndex // width
			local r, g, b = 0, 0, 0
			local count = 0

			for i = 1, 16, 2 do
				local nx = x + offsets[i]
				local ny = y + offsets[i + 1]

				if nx < 0 or nx >= width or ny < 0 or ny >= height then
					continue
				end

				local currentPixelIndex = ny * width + nx
				if data[currentPixelIndex + 1] then
					local si = currentPixelIndex * 4
					r += readu8(pixels, si)
					g += readu8(pixels, si + 1)
					b += readu8(pixels, si + 2)
					count += 1
				end
			end

			if count ~= 0 then
				local idx = pixelIndex * 4
				writeu8(pixels, idx, r // count)
				writeu8(pixels, idx + 1, g // count)
				writeu8(pixels, idx + 2, b // count)

				index -= 1
				pending[index + 1] = pending[pendingSize]
				pendingSize -= 1
				changingSize += 1
				changing[changingSize] = pixelIndex
			end
		end

		for i = 1, changingSize do
			data[changing[i] + 1] = true
		end
		changingSize = 0
		iterations += 1
	end

	return image
end

return Pixmaps
