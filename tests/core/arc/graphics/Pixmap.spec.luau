--!strict
-- Rodustry: original file (GPL-3.0).
-- Pixmap, Pixmaps and PixmapRegion against upstream's by pixmaps.json (tools/extract/VectorsView.java): every draw, the
-- shapes and each function that makes one image of another, on noise and on images like a sprite's.
local assert = require("../../../assert")
local Color = require("../../../../src/core/arc/graphics/Color")
local images = require("../../../images")
local json = require("../../../../tools/json")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Pixmap = require("../../../../src/core/arc/graphics/Pixmap")
local PixmapIO = require("../../../../src/core/arc/graphics/PixmapIO")
local PixmapRegion = require("../../../../src/core/arc/graphics/g2d/PixmapRegion")
local Pixmaps = require("../../../../src/core/arc/graphics/Pixmaps")
local Texture = require("../../../../src/core/arc/graphics/Texture")

local f32 = Num.f32

local OUTLINE = Color.valueOf("404049")

-- Of a case's image to draw on, the other one and its arguments: what came of it, or nothing where that is the first.
type Run = (to: any, from: any, a: { number }) -> any

local function region(from: any, a: { number }): any
	return PixmapRegion.new(from, a[1], a[2], a[3], a[4])
end

local function on(bit: number): boolean
	return bit == 1
end

local RUNS: { [string]: Run } = {
	draw = function(to, from)
		to:draw(from)
	end,
	drawBlend = function(to, from, a)
		to:draw(from, on(a[1]))
	end,
	drawAt = function(to, from, a)
		to:draw(from, a[1], a[2])
	end,
	drawAtBlend = function(to, from, a)
		to:draw(from, a[1], a[2], on(a[3]))
	end,
	drawSize = function(to, from, a)
		to:draw(from, a[1], a[2], a[3], a[4])
	end,
	drawSizeFilter = function(to, from, a)
		to:draw(from, a[1], a[2], a[3], a[4], on(a[5]))
	end,
	drawPart = function(to, from, a)
		to:draw(from, a[1], a[2], a[3], a[4], a[5], a[6])
	end,
	drawAll = function(to, from, a)
		to:draw(from, a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8])
	end,
	drawAllFilter = function(to, from, a)
		to:draw(from, a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], on(a[9]))
	end,
	drawAllBlend = function(to, from, a)
		to:draw(from, a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], on(a[9]), on(a[10]))
	end,
	drawSelf = function(to, _, a)
		to:draw(to, a[1], a[2], a[3], a[4], a[5], a[6], a[3], a[4], on(a[9]), on(a[10]))
	end,
	region = function(to, from, a)
		to:draw(region(from, a))
	end,
	regionBlend = function(to, from, a)
		to:draw(region(from, a), on(a[13]))
	end,
	regionAt = function(to, from, a)
		to:draw(region(from, a), a[5], a[6])
	end,
	regionSize = function(to, from, a)
		to:draw(region(from, a), a[5], a[6], a[7], a[8])
	end,
	regionPart = function(to, from, a)
		to:draw(region(from, a), a[5], a[6], a[7], a[8], a[9], a[10])
	end,
	regionAll = function(to, from, a)
		to:draw(region(from, a), a[7], a[8], a[9], a[10], a[5], a[6], a[11], a[12])
	end,
	regionCrop = function(_, from, a)
		return region(from, a):crop()
	end,
	regionCropPart = function(_, from, a)
		return region(from, a):crop(a[7], a[8], a[9], a[10])
	end,
	regionGet = function(_, from, a)
		local r, c = region(from, a), Color.new()
		local got = r:get(a[7], a[8], c)
		return `{r:get(a[7], a[8])} {r:getA(a[7], a[8])} {r:getRaw(0, 0)} {got} {c:rgba()}`
	end,
	drawLine = function(to, _, a)
		to:drawLine(a[1], a[2], a[3], a[4], a[5])
	end,
	drawRect = function(to, _, a)
		to:drawRect(a[1], a[2], a[3], a[4], a[5])
	end,
	fillRect = function(to, _, a)
		to:fillRect(a[1], a[2], a[3], a[4], a[5])
	end,
	drawCircle = function(to, _, a)
		to:drawCircle(a[1], a[2], a[3], a[4])
	end,
	fillCircle = function(to, _, a)
		to:fillCircle(a[1], a[2], a[3], a[4])
	end,
	read = function(to, _, a)
		local x, y = a[1], a[2]
		return `{to:get(x, y)} {to:getClamp(x, y)} {to:getA(x, y)} {to:empty(x, y)} {to:inInt(x, y)} {to:toString()}`
	end,
	blend = function(_, _, a)
		return `{Pixmap.blend(a[1], a[2])} {Pixmap.emptyInt(a[1])} {Pixmaps.empty(a[2])}`
	end,
	set = function(to, _, a)
		to:set(a[1], a[2], a[3])
		to:set(a[2], a[1], Color.new(a[3]))
	end,
	fill = function(to, _, a)
		to:fill(a[1])
	end,
	replace = function(to, _, a)
		to:replace(function(c)
			return if bit32.band(c, 1) == 0 then Num.int32(bit32.bxor(c, a[1])) else c
		end)
	end,
	crop = function(to, _, a)
		return to:crop(a[3], a[4], a[5] + 1, a[6] + 1)
	end,
	flipX = function(to)
		return to:flipX()
	end,
	flipY = function(to)
		return to:flipY()
	end,
	flip = function(to)
		Pixmaps.flip(to)
	end,
	outline = function(to, _, a)
		return to:outline(a[1], a[2])
	end,
	outlineRegion = function(to, _, a)
		return Pixmaps.outline(PixmapRegion.new(to), OUTLINE, a[1], a[2])
	end,
	outlineHole = function(to, _, a)
		to:each(function(x: number, y: number)
			local inside = x >= to.width - a[1] - a[3]
				and x < to.width - a[1]
				and y > a[2]
				and y <= a[2] + a[4]
				and y < to.height - 1
			to:setRaw(x, y, if inside then 0 else 0xff00ffff)
		end)
		return Pixmaps.outline(to, OUTLINE)
	end,
	outlinePart = function(to, _, a)
		local x, y = to.width // 3, to.height // 4
		return Pixmaps.outline(PixmapRegion.new(to, x, y, to.width - x, to.height - y), OUTLINE, a[1], 1)
	end,
	outlineOne = function(to)
		return Pixmaps.outline(to, OUTLINE)
	end,
	median = function(to, _, a)
		return Pixmaps.median(to, a[1], a[2] / 10)
	end,
	scale = function(to, _, a)
		return Pixmaps.scale(to, a[1], a[2], on(a[3]))
	end,
	scaleBy = function(to, _, a)
		return Pixmaps.scale(to, f32(a[1] / 10))
	end,
	scaleByTwo = function(to, _, a)
		return Pixmaps.scale(to, f32(a[1] / 10), f32(a[2] / 10))
	end,
	zoom = function(to, _, a)
		return Pixmaps.zoom(to, a[1])
	end,
	resize = function(to, _, a)
		return Pixmaps.resize(to, a[1], a[2])
	end,
	resizeColor = function(to, _, a)
		return Pixmaps.resize(to, a[1], a[2], a[3])
	end,
	cropPart = function(to, _, a)
		return Pixmaps.crop(to, a[3], a[4], a[5] + 1, a[6] + 1)
	end,
	rotate = function(to, _, a)
		return Pixmaps.rotate(to, a[1] / 2)
	end,
	huePixmap = function(_, _, a)
		return Pixmaps.huePixmap(a[1], a[2])
	end,
	bleed = function(to)
		return Pixmaps.bleed(to)
	end,
	bleedTimes = function(to, _, a)
		return Pixmaps.bleed(to, a[1])
	end,
	antialias = function(to)
		Pixmaps.antialias(to)
	end,
	mix = function(to, _, a)
		local other = images.image(to.width, to.height, 77, 0)
		return Pixmaps.blend(PixmapRegion.new(to), PixmapRegion.new(other), f32(a[1] / 10))
	end,
}

return {
	["every case comes out as Java's does"] = function()
		local seen: { [string]: number } = {}
		local failures: { string } = {}
		for i, case in json.decode(require("@lune/fs").readFile("data/upstream/vectors/pixmaps.json")) do
			local name = case[1]
			seen[name] = (seen[name] or 0) + 1
			local to = images.image(case[2], case[3], case[4], case[5])
			local from = images.image(case[6], case[7], case[8], case[9])
			local ok, made: any = pcall(RUNS[name], to, from, case[10])
			local got: string
			if not ok then
				got = if string.find(tostring(made), "out of bounds", 1, true)
						or string.find(tostring(made), "IndexOutOfBoundsException", 1, true)
					then "out of bounds"
					else tostring(made)
			else
				got = if type(made) == "string" then made else images.result(made or to)
			end
			local want = if type(case[11]) == "string" then case[11] else `{case[11]}, {case[12]}, {case[13]}`
			if got ~= want then
				table.insert(failures, `{i} {name}({table.concat(case[10], ", ")}): {got}, Java's {want}`)
			end
		end
		assert.equal(table.concat(failures, "\n", 1, math.min(#failures, 40)), "")
		for name in RUNS do
			assert.truthy(seen[name] ~= nil and seen[name] >= 12, `{name} has cases`)
		end
	end,

	["a disposed pixmap has no pixels, and a buffer's keeps them"] = function()
		local pixmap = Pixmap.new(2, 2)
		assert.equal(pixmap:isDisposed(), false)
		pixmap:dispose()
		assert.truthy(pixmap:isDisposed())
		assert.errors(function()
			pixmap:getRaw(0, 0)
		end)
		assert.errors(function()
			pixmap:getPixels()
		end, "Pixmap already disposed")
		pixmap:dispose()

		local pixels = buffer.create(16)
		buffer.writeu8(pixels, 4, 255)
		local wrapped = Pixmap.newByteBuffer(pixels, 2, 2)
		assert.equal(wrapped:getRaw(1, 0), Num.int32(0xff000000))
		assert.equal(wrapped:getPixels(), pixels)
		wrapped:dispose()
		assert.equal(wrapped:isDisposed(), false)
	end,

	["a pixmap reads its image from an encoded buffer, or a part of one"] = function()
		local image = images.image(5, 4, 3, 0)
		local png = PixmapIO.writePngBytes(image)
		assert.equal(images.result(Pixmap.new(png)), images.result(image))
		local longer = buffer.create(buffer.len(png) + 20)
		buffer.copy(longer, 7, png)
		assert.equal(images.result(Pixmap.new(longer, 7, buffer.len(png))), images.result(image))
	end,

	["each and copy"] = function()
		local image = images.image(3, 2, 3, 0)
		local copy, seen = image:copy(), {}
		assert.truthy(copy ~= image)
		assert.equal(images.result(copy), images.result(image))
		copy:setRaw(0, 0, 1)
		assert.truthy(images.result(copy) ~= images.result(image))
		image:each(function(x, y)
			table.insert(seen, `{x},{y}`)
		end)
		assert.equal(#seen, 6)
		assert.equal(image:getWidth(), 3)
		assert.equal(image:getHeight(), 2)
	end,

	["noise is random colors"] = function()
		Mathf.rand:setSeed(5)
		local noise = Pixmaps.noise(6, 5)
		local values = {}
		noise:each(function(x, y)
			values[noise:get(x, y)] = true
		end)
		local count = 0
		for _ in values do
			count += 1
		end
		for y = 0, 4 do
			assert.truthy(noise:getA(0, y) == 255, "every column is noise")
		end
		assert.truthy(count > 25)
		assert.equal(Pixmaps.noiseTex(4, 3).width, 4)
	end,

	["the blank and hue textures, and a pixel drawn on one"] = function()
		local blank = Pixmaps.blankPixmap()
		assert.equal(blank:toString(), "Pixmap:1x1")
		assert.equal(blank:get(0, 0), -1)
		assert.equal(Pixmaps.blankTextureRegion().texture.image:get(0, 0), -1)
		assert.equal(Pixmaps.hueTexture(20, 2).height, 2)
		local texture = Texture.new(images.image(6, 6, 1, 0))
		local before = texture.image
		Pixmaps.drawPixel(texture, 2, 3, Num.int32(0xff00ffff))
		assert.equal(texture.image:getRaw(2, 3), Num.int32(0xff00ffff))
		-- What was drawn with the old image keeps it (Texture's header).
		assert.truthy(before ~= texture.image)
		assert.equal(images.result(before), images.result(images.image(6, 6, 1, 0)))
	end,
}
