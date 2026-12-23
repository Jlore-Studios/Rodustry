--!strict
-- Rodustry: original file (GPL-3.0).
-- PixmapPacker against upstream's by packers.json (tools/extract/VectorsView.java): scripts of packs with both
-- strategies, with and without a border, and the pages, places, splits, pads and pixels they end with. Also the atlas
-- a packer fills, and MultiPacker, which keeps one a page type.
local assert = require("../../../../assert")
local Color = require("../../../../../src/core/arc/graphics/Color")
local Core = require("../../../../../src/core/arc/Core")
local images = require("../../../../images")
local json = require("../../../../../tools/json")
local MultiPacker = require("../../../../../src/core/graphics/MultiPacker")
local Pixmap = require("../../../../../src/core/arc/graphics/Pixmap")
local PixmapPacker = require("../../../../../src/core/arc/graphics/g2d/PixmapPacker")
local PixmapRegion = require("../../../../../src/core/arc/graphics/g2d/PixmapRegion")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../../src/core/arc/graphics/g2d/TextureAtlas")

local nearest, linear = Texture.TextureFilter.nearest, Texture.TextureFilter.linear

-- VectorsView.ninePatch.
local function ninePatch(width: number, height: number, seed: number, marks: { number }): any
	local out = images.image(width, height, seed, 0)
	for x = 0, width - 1 do
		out:setRaw(x, 0, if x >= marks[1] and x < marks[2] then 255 else 0)
		out:setRaw(x, height - 1, if x >= marks[3] and x < marks[4] then 255 else 0)
	end
	for y = 0, height - 1 do
		out:setRaw(0, y, if y >= marks[5] and y < marks[6] then 255 else 0)
		out:setRaw(width - 1, y, if y >= marks[7] and y < marks[8] then 255 else 0)
	end
	return out
end

local function list(numbers: { number }?): string
	return if numbers == nil then "null" else table.concat(numbers, ", ")
end

local function run(case: any): any
	local strategy = if case.skyline then PixmapPacker.SkylineStrategy.new() else PixmapPacker.GuillotineStrategy.new()
	return PixmapPacker.new(case.size, case.size + 10, case.padding, case.border, strategy)
end

return {
	["every script packs as Java's does"] = function()
		for i, case in json.decode(require("@lune/fs").readFile("data/upstream/vectors/packers.json")) do
			local packer = run(case)
			local sorted = Seq.new()
			for j, step in case.steps do
				local kind, name, w, h, seed = step[1], step[2], step[3], step[4], step[5]
				if kind == 1 then
					packer:packInt(name, w, h)
				elseif kind == 2 then
					local ok, why: any = pcall(packer.pack, packer, name, ninePatch(w, h, seed, step[6]))
					assert.equal(ok, step[7] == nil, `script {i}, step {j}: {why}`)
				elseif kind == 3 then
					local image = PixmapRegion.new(images.image(w + 4, h + 4, seed, 1), 1, 2, w, h)
					packer:pack(name, image, { 1, 2, 3, 4 }, { 5, 6, 7, 8 })
				elseif kind == 4 then
					packer:pack(images.image(w, h, seed, 1))
				else
					packer:pack(name, images.image(w, h, seed, 1))
				end
				sorted:add(PixmapRegion.new(packer:getPages():first().image, 0, 0, w, h))
			end
			local pages = packer:getPages()
			assert.equal(pages.size, #case.pages, `script {i}: pages`)
			for j, want in case.pages do
				local page = pages:get(j - 1)
				local got, wanted = {}, {}
				for _, entry in page:getRects() do
					local r: any = entry.value
					table.insert(
						got,
						`{entry.key}: {r.x}, {r.y}, {r.width}, {r.height}, {list(r.splits)}, {list(r.pads)}`
					)
				end
				for k, r in want.rects do
					wanted[k] = `{r[1]}: {r[2]}, {r[3]}, {r[4]}, {r[5]}, {list(r[6])}, {list(r[7])}`
				end
				assert.equal(table.concat(got, "\n"), table.concat(wanted, "\n"), `script {i}, page {j}`)
				assert.equal(images.result(page:getPixmap()), table.concat(want.image, ", "), `script {i}, page {j}`)
			end
			packer:sort(sorted)
			local order = {}
			for _, region in sorted do
				table.insert(order, region.width)
				table.insert(order, region.height)
			end
			assert.equal(order, case.order, `script {i}: the order`)
			for j = 0, 25 do
				local r = packer:getRegion("r" .. j)
				local want = case.found[j * 2 + 2]
				assert.equal(packer:getPageIndex("r" .. j), case.found[j * 2 + 1])
				assert.equal(if r == nil then nil else { r.x, r.y, r.width, r.height }, want, `script {i}: r{j}`)
				assert.equal(packer:getRect("r" .. j) ~= nil, want ~= nil)
				assert.equal(packer:getPage("r" .. j) ~= nil, want ~= nil)
			end
		end
	end,

	["an image that no page can hold errors, and a disposed packer packs nothing"] = function()
		local packer = PixmapPacker.new(16, 16, 1, false)
		assert.errors(function()
			packer:pack("big", Pixmap.new(17, 4))
		end, "ArcRuntimeException: Page size too small for pixmap: big")
		assert.errors(function()
			packer:pack(Pixmap.new(4, 17))
		end, "ArcRuntimeException: Page size too small for pixmap.")
		assert.errors(function()
			packer:packInt("wide", 17, 2)
		end, "ArcRuntimeException: Page size too small for pixmap: wide")
		packer:pack("small", Pixmap.new(4, 4))
		packer:dispose()
		assert.equal(packer:pack("other", Pixmap.new(4, 4)), nil)
		assert.equal(packer:packInt("other", 4, 4), nil)
	end,

	["a packer's settings"] = function()
		local packer = PixmapPacker.new(20, 30, 2, true)
		assert.equal(packer:getPageWidth(), 20)
		assert.equal(packer:getPageHeight(), 30)
		assert.equal(packer:getPadding(), 2)
		assert.equal(packer:getDuplicateBorder(), true)
		assert.equal(packer:getPackToTexture(), false)
		packer:setPageWidth(40)
		packer:setPageHeight(50)
		packer:setPadding(3)
		packer:setDuplicateBorder(false)
		packer:setPackToTexture(true)
		packer:setTransparentColor(Color.red)
		assert.equal(packer:getPageWidth(), 40)
		assert.equal(packer:getPageHeight(), 50)
		assert.equal(packer:getPadding(), 3)
		assert.equal(packer:getDuplicateBorder(), false)
		assert.equal(packer:getPackToTexture(), true)
		assert.equal(packer:getTransparentColor():rgba(), Color.red:rgba())
		packer:pack("a", Pixmap.new(3, 3))
		assert.equal(packer:getPages():first().image:get(39, 49), Color.red:rgba())
	end,

	["the atlas a packer fills finds each region on its page's texture"] = function()
		local packer = PixmapPacker.new(32, 32, 1, false)
		local first, second = images.image(20, 20, 1, 1), images.image(18, 25, 2, 1)
		packer:pack("first", first)
		packer:pack("second", second)
		packer:pack("panel.9", ninePatch(8, 8, 3, { 2, 5, 1, 6, 3, 6, 2, 7 }))
		local atlas = packer:generateTextureAtlas(nearest, nearest, false)
		assert.equal(atlas:getTextures().size, packer:getPages().size)
		for name, image in { first = first, second = second } do
			local region = atlas:find(name)
			assert.truthy(atlas:has(name), name)
			assert.equal({ region.width, region.height }, { image.width, image.height })
			local pixels = region.texture.image:crop(region:getX(), region:getY(), region.width, region.height)
			assert.equal(images.result(pixels), images.result(image), name)
		end
		local panel = atlas:find("panel")
		assert.truthy(panel.splits ~= nil and panel.pads ~= nil)

		-- A second flush adds what is new, and gives the texture the page's new pixels.
		local small = images.image(4, 4, 9, 1)
		packer:pack("small", small)
		packer:updateTextureAtlas(atlas, linear, linear, false)
		local region = atlas:find("small")
		local pixels = region.texture.image:crop(region:getX(), region:getY(), 4, 4)
		assert.equal(images.result(pixels), images.result(small))
		packer:forceDispose()
		assert.truthy(packer:getPages():first().image:isDisposed())
		assert.equal(packer:pack("late", Pixmap.new(2, 2)), nil, "a disposed packer packs nothing")
	end,

	["a region's offsets are what its image was stripped of, from below"] = function()
		local packer = PixmapPacker.new(32, 32, 1, false)
		packer:pack("a", images.image(5, 6, 1, 1))
		local rect = packer:getRect("a") :: any
		rect.offsetX, rect.offsetY, rect.originalWidth, rect.originalHeight = 2, 3, 9, 14
		local region = packer:generateTextureAtlas(nearest, nearest, false):find("a")
		assert.equal(
			{ region.offsetX, region.offsetY, region.originalWidth, region.originalHeight },
			{ 2, 14 - 6 - 3, 9, 14 }
		)
	end,

	["a second mark on a nine-patch's side changes nothing, as in Arc, which looks for it and does no more"] = function()
		local packer = PixmapPacker.new(64, 64, 1, false)
		local function splitsOf(image: any): { any }
			packer:pack("patch.9", image)
			local rect = packer:getRect("patch") :: any
			local result = { rect.splits, rect.pads }
			packer = PixmapPacker.new(64, 64, 1, false)
			return result
		end
		local marks = { 2, 4, 1, 5, 2, 4, 3, 5 }
		local want = splitsOf(ninePatch(9, 9, 3, marks))
		assert.truthy(want[1] ~= nil and want[2] ~= nil)
		for _, at in { { 6, 0 }, { 0, 6 }, { 6, 8 }, { 8, 6 } } do
			local image = ninePatch(9, 9, 3, marks)
			image:setRaw(at[1], at[2], 255)
			assert.equal(splitsOf(image), want)
		end
	end,

	["MultiPacker keeps a packer for each type of page"] = function()
		local packer = MultiPacker.new()
		local PageType = MultiPacker.PageType
		local image = images.image(9, 7, 5, 1)
		assert.equal(packer:has("a"), false)
		packer:add(PageType.ui, "a", image)
		packer:add(PageType.main, "b", PixmapRegion.new(image, 2, 1, 4, 5))
		assert.equal(packer:has("a"), true)
		assert.equal(packer:has(PageType.ui, "a"), true)
		assert.equal(packer:has(PageType.main, "a"), false)
		assert.equal(images.result(packer:getPacked("a"):crop()), images.result(image))
		assert.equal(images.result(packer:getPacked("b"):crop()), images.result(image:crop(2, 1, 4, 5)))
		assert.equal(packer:getPacked("c"), nil)
		assert.equal(packer:registerOutlined("a"), true)
		assert.equal(packer:registerOutlined("a"), false)
		assert.equal(packer:isOutlined("a"), true)
		assert.equal(packer:isOutlined("b"), false)
		packer:printStats()

		local atlas = packer:flush(nearest, TextureAtlas.new())
		assert.truthy(atlas:has("a") and atlas:has("b"))
		assert.truthy(atlas:find("a").texture ~= atlas:find("b").texture)
		local before = Core.atlas
		Core.atlas = atlas
		assert.equal(images.result(packer:get("a"):crop()), images.result(image))
		assert.equal(images.result(packer:get(atlas:find("b")):crop()), images.result(image:crop(2, 1, 4, 5)))
		Core.atlas = before
		packer:dispose()
	end,
}
