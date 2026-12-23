--!strict
-- Rodustry: original file (GPL-3.0).
-- TextureAtlas (src/core/arc/graphics/g2d/TextureAtlas.luau): finding regions, the error region, pack files
-- against Java's (atlas.json, tools/extract/VectorsView.java) and what isn't ported.
local assert = require("../../../../assert")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local drawn = require("../../../../drawn")
local images = require("../../../../images")
local json = require("../../../../../tools/json")
local Num = require("../../../../../src/core/java/Num")
local Pixmap = require("../../../../../src/core/arc/graphics/Pixmap")
local Reads = require("../../../../../src/core/arc/util/io/Reads")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../../../../../src/core/arc/graphics/g2d/TextureRegion")

local AtlasRegion = TextureAtlas.AtlasRegion

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/atlas.json"))

-- A Fi, as far as the atlas uses one.
local function fi(name: string, hex: string?): any
	local file = {}
	function file.name(_self: any): string
		return name
	end
	function file.child(_self: any, child: string): any
		return fi(child)
	end
	function file.parent(_self: any): any
		return fi("parent")
	end
	function file.toString(_self: any): string
		return name
	end
	function file.reads(_self: any): any
		local bytes = string.gsub(hex :: string, "..", function(pair)
			return string.char(tonumber(pair, 16) :: number)
		end)
		return Reads.new(DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring(bytes))))
	end
	return file
end

return {
	["a pack file is read as Java's"] = function()
		local file = fi("sprites.aatls", vectors.file)
		local data = TextureAtlas.TextureAtlasData.new(file, fi("images"), false)
		assert.equal(data:getPages().size, #vectors.pages)
		for i, want in vectors.pages do
			local page = data:getPages():get(i - 1)
			assert.equal(
				{
					page.textureFile:name(),
					page.width,
					page.height,
					page.useMipMaps,
					page.minFilter.ordinal,
					page.magFilter.ordinal,
					page.uWrap.ordinal,
					page.vWrap.ordinal,
				} :: { any },
				want
			)
		end
		for _, case in vectors.atlases do
			local atlas = if case.flip then TextureAtlas.new(file, true) else TextureAtlas.new(data)
			assert.equal(atlas:getTextures().size, #vectors.pages)
			assert.equal(atlas:getRegions().size, #case.regions)
			for i, want in case.regions do
				local r = atlas:getRegions():get(i - 1)
				local u = want[3]
				local texture = r.texture
				assert.equal(
					{
						r.name,
						texture.name,
						{ r.u, r.v, r.u2, r.v2, r.width, r.height, r.scale },
						r.offsetX,
						r.offsetY,
						r.packedWidth,
						r.packedHeight,
						r.originalWidth,
						r.originalHeight,
						r.splits or "none",
						r.pads or "none",
					} :: { any },
					{
						want[1],
						want[2],
						{ Num.f32(u[1]), Num.f32(u[2]), Num.f32(u[3]), Num.f32(u[4]), u[5], u[6], u[7] },
						want[4],
						want[5],
						want[6],
						want[7],
						want[8],
						want[9],
						if type(want[10]) == "table" and #want[10] == 4 then want[10] else "none",
						if type(want[11]) == "table" and #want[11] == 4 then want[11] else "none",
					} :: { any },
					`region {i} of the atlas, flip {case.flip}`
				)
			end
			assert.equal(atlas:find("r0-2").texture.name, case.found, "the last region of a name is the one found")
			assert.equal(atlas:find("nothing").name, case.error)
		end
		local page = data:getPages():get(1)
		assert.truthy(page.texture:getMinFilter() == page.minFilter and page.texture:getVWrap() == page.vWrap)
	end,

	["createPatch gives Java's nine patch, or throws"] = function()
		local atlas = TextureAtlas.new(fi("sprites.aatls", vectors.file))
		for _, want in vectors.patches do
			if type(want[2]) ~= "table" or #want[2] == 0 then
				assert.errors(function()
					atlas:createPatch(want[1])
				end, `Region does not have ninepatch splits: {want[1]}`)
				continue
			end
			local p = atlas:createPatch(want[1])
			local got = {
				p:getLeftWidth(),
				p:getRightWidth(),
				p:getTopHeight(),
				p:getBottomHeight(),
				p:getMiddleWidth(),
				p:getMiddleHeight(),
				p:getTotalWidth(),
				p:getTotalHeight(),
				p:getPadLeft(),
				p:getPadRight(),
				p:getPadTop(),
				p:getPadBottom(),
			}
			for i, value in got do
				assert.truthy(drawn.near(value, want[2][i]), `{want[1]}: size {i} is {value}, not {want[2][i]}`)
			end
		end
		assert.equal(atlas:createPatch("nothing"), nil)
	end,

	["a file that isn't a pack file is refused"] = function()
		assert.errors(function()
			TextureAtlas.new(fi("x", "4141544c5400"))
		end, "ArcRuntimeException: Error reading pack file: x")
	end,

	["find gives a region, the default, the error region, or throws"] = function()
		local atlas = TextureAtlas.new()
		assert.errors(function()
			atlas:find("router")
		end, 'The region "router" does not exist!')
		assert.equal(atlas:find("error"), nil)
		assert.equal(atlas:setErrorRegion("error"), false, "there is none yet")

		local texture = Texture.new("page", 64, 64)
		local router = atlas:addRegion("router", texture, 0, 32, 32, 16)
		assert.truthy(atlas:find("router") == router)
		assert.equal(
			{ router.name, router.width, router.height, router.originalWidth, router.packedHeight } :: { any },
			{ "router", 32, 16, 32, 16 }
		)
		assert.equal(atlas:has("router"), true)
		assert.equal(atlas:has("conveyor"), false)

		local bad = atlas:addRegion("oh-no", texture, 0, 0, 1, 1)
		assert.equal(atlas:setErrorRegion("oh-no"), true)
		assert.equal(atlas:setErrorRegion("router"), false, "it is set once")
		assert.truthy(atlas:find("conveyor") == bad)
		assert.equal(atlas:isFound(bad), false)
		assert.equal(atlas:isFound(router), true)

		assert.truthy(atlas:find("conveyor", "router") == router)
		assert.truthy(atlas:find("conveyor", router) == router)
		assert.equal(atlas:find("conveyor", nil), nil, "a null default is one")
		assert.truthy(atlas:find("oh-no", router) == router, "the error region counts as none")
		assert.truthy(atlas:find("router", bad) == router)
	end,

	["regions, textures and the white pixel"] = function()
		local atlas = TextureAtlas.new()
		local texture = Texture.new("page", 64, 64)
		local white = atlas:addRegion("white", texture, 0, 0, 1, 1)
		local copy = atlas:addRegion("copy", TextureRegion.newInt(texture, 8, 4, 20, 10))
		assert.equal({ copy:getX(), copy:getY(), copy.width, copy.height }, { 8, 4, 20, 10 })
		assert.truthy(atlas:white() == white)
		assert.equal(atlas:getRegions().size, 2)
		assert.truthy(atlas:getRegionMap():get("copy") == copy)
		assert.equal(atlas:getTextures().size, 1)
		assert.truthy(atlas:texture() == texture)
		atlas:dispose()
		assert.equal(texture:isDisposed(), true)
		assert.equal(atlas:getTextures().size, 0)

		local blank = TextureAtlas.blankAtlas():white()
		assert.equal({ blank.name, blank.width, blank.height } :: { any }, { "unknown", 1, 1 })
	end,

	["a new AtlasRegion is empty"] = function()
		local r = AtlasRegion.new()
		assert.equal(
			{ r.offsetX, r.offsetY, r.packedWidth, r.packedHeight, r.originalWidth, r.originalHeight, r.rotate } :: { any },
			{ 0, 0, 0, 0, 0, 0, false }
		)
	end,

	["an AtlasRegion copies another's name and offsets"] = function()
		local region = AtlasRegion.new(Texture.new("page", 64, 64), 1, 2, 3, 4)
		region.name = "r"
		region.offsetX, region.offsetY = 5, 6
		region.splits = { 1, 2, 3, 4 }
		region.rotate = true
		local copy = AtlasRegion.new(region)
		assert.equal(
			{ copy.name, copy.offsetX, copy.offsetY, copy.packedWidth, copy.originalHeight, copy.rotate } :: { any },
			{ "r", 5, 6, 3, 4, true }
		)
		assert.truthy(copy.splits == region.splits)
		assert.equal(copy:toString(), "r")
		assert.truthy(AtlasRegion.instanceOf(copy) and TextureRegion.instanceOf(copy))
		assert.truthy(not AtlasRegion.instanceOf(TextureRegion.new()))
	end,

	["what needs a Drawable errors"] = function()
		local atlas = TextureAtlas.new()
		for name, what in
			{
				drawable = "Drawable",
				getDrawable = "Drawable",
				getDrawables = "Drawable",
			}
		do
			assert.errors(function()
				atlas[name](atlas, "x")
			end, `not yet ported ({what})`, name)
		end
	end,

	["a region's pixels are its texture's, read once"] = function()
		local atlas = TextureAtlas.new()
		local image = images.image(20, 12, 4, 0)
		local texture = Texture.new(image)
		local region = atlas:addRegion("part", texture, 3, 2, 9, 7)
		atlas:addRegion("other", texture, 0, 0, 5, 5)
		atlas:setErrorRegion("other")
		local pixmap = atlas:getPixmap("part")
		assert.equal(images.result(pixmap:crop()), images.result(image:crop(3, 2, 9, 7)))
		assert.truthy(atlas:getPixmap(region) == pixmap and region.pixmapRegion == pixmap)
		assert.truthy(atlas:getPixmap("other").pixmap == pixmap.pixmap, "one image for the texture")
		assert.truthy(atlas:getPixmap("missing") == atlas:getPixmap("other"))
		assert.equal(atlas:getPixmaps().size, 1)
		atlas:disposePixmap(texture)
		assert.equal(atlas:getPixmaps().size, 0)
		atlas:disposePixmap(texture)
		atlas:addRegion("bare", Texture.new("bare", 4, 4), 0, 0, 4, 4)
		assert.errors(function()
			atlas:getPixmap("bare")
		end, "has no pixels")
	end,

	["a Texture of pixels keeps what each load and draw gave it"] = function()
		local image = images.image(6, 5, 9, 0)
		local texture = Texture.new(image)
		assert.equal(texture.width, 6)
		assert.equal(texture.height, 5)
		local first = texture.image
		assert.truthy(first ~= image)
		image:setRaw(0, 0, 123)
		assert.truthy(first:getRaw(0, 0) ~= 123, "a copy")
		texture:draw(image)
		assert.equal(texture.image:getRaw(0, 0), 123)
		assert.truthy(first:getRaw(0, 0) ~= 123, "and one for each draw")
		local small = Pixmap.new(2, 1)
		small:fill(-1)
		texture:draw(small, 3, 4)
		assert.equal(texture.image:getRaw(3, 4), -1)
		assert.equal(texture.image:getRaw(4, 4), -1)
		assert.equal(texture.image:getRaw(5, 4), image:getRaw(5, 4))
		assert.equal(texture.width, 6)
	end,

	["a Texture's filters and wraps"] = function()
		local texture = Texture.new("t", 3, 4)
		local Filter, Wrap = Texture.TextureFilter, Texture.TextureWrap
		assert.truthy(texture:getMinFilter() == Filter.nearest and texture:getMagFilter() == Filter.nearest)
		assert.truthy(texture:getUWrap() == Wrap.clampToEdge and texture:getVWrap() == Wrap.clampToEdge)
		texture:setFilter(Filter.linear)
		assert.truthy(texture:getMinFilter() == Filter.linear and texture:getMagFilter() == Filter.linear)
		texture:setFilter(Filter.mipMapLinearLinear, Filter.nearest)
		assert.truthy(texture:getMinFilter() == Filter.mipMapLinearLinear and texture:getMagFilter() == Filter.nearest)
		texture:setWrap(Wrap["repeat"])
		assert.truthy(texture:getUWrap() == Wrap["repeat"] and texture:getVWrap() == Wrap["repeat"])
		texture:setWrap(Wrap.mirroredRepeat, Wrap.clampToEdge)
		assert.truthy(texture:getUWrap() == Wrap.mirroredRepeat and texture:getVWrap() == Wrap.clampToEdge)
		assert.equal(Texture.isMipMap(Filter.linear), false)
		assert.equal(Texture.isMipMap(Filter.mipMap), true)
		assert.equal(texture:getDepth(), 0)
		assert.equal(texture:toString(), "t")
		assert.truthy(Texture.instanceOf(texture) and not Texture.instanceOf({}))
	end,
}
