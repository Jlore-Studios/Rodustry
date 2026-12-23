--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/g2d/PixmapPacker.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads named; no locks, as nothing here runs at the same time.

-- Packs pixmaps into one or more pages to generate an atlas of pixmap instances. Provides means to directly convert the
-- pixmap atlas to a TextureAtlas. The packer supports padding and border pixel duplication, specified during
-- construction. The packer supports incremental inserts and updates of TextureAtlases generated with this class. How bin
-- packing is performed can be customized via a pack strategy.
-- @author mzechner
-- @author Nathan Sweet
-- @author Rob Rendell
--
-- The translation:
--   - new(pageWidth, pageHeight, padding, duplicateBorder, packStrategy?) and Java's with the two stripWhitespace flags
--     before the strategy are one new.
--   - pack(image), pack(name, image) and pack(name, image, splits, pads) are one method, where an image is a Pixmap or a
--     PixmapRegion. pack(name, width, height), of an empty rectangle, is packInt.
--   - Splits and pads are Luau arrays of four ints.
--   - A PackStrategy is a table with sort(self, images) and pack(self, packer, name, rect).
local Color = require("../Color")
local OrderedMap = require("../../struct/OrderedMap")
local Pixmap = require("../Pixmap")
local PixmapRegion = require("./PixmapRegion")
local Rect = require("../../math/geom/Rect")
local Seq = require("../../struct/Seq")
local Structs = require("../../util/Structs")
local Texture = require("../Texture")
local TextureAtlas = require("./TextureAtlas")
local TextureRegion = require("./TextureRegion")

local PixmapPacker = {}
PixmapPacker.__index = PixmapPacker

export type PixmapPacker = any

local PixmapPackerRect = setmetatable({}, Rect)
PixmapPackerRect.__index = PixmapPackerRect
PixmapPacker.PixmapPackerRect = PixmapPackerRect

function PixmapPackerRect.new(
	x: number,
	y: number,
	width: number,
	height: number,
	left: number?,
	top: number?,
	originalWidth: number?,
	originalHeight: number?
): any
	return setmetatable({
		x = x,
		y = y,
		width = width,
		height = height,
		splits = nil :: { number }?,
		pads = nil :: { number }?,
		offsetX = left or 0,
		offsetY = top or 0,
		originalWidth = originalWidth or width,
		originalHeight = originalHeight or height,
	}, PixmapPackerRect)
end

-- @author mzechner
-- @author Nathan Sweet
-- @author Rob Rendell
local Page = {}
Page.__index = Page
PixmapPacker.Page = Page

local function constructPage(self: any, from: any)
	self.addedRects = Seq.new()
	self.rects = OrderedMap.new()
	self.texture = nil
	self.dirty = false
	if Pixmap.instanceOf(from) then
		self.image = from
	else
		self.image = Pixmap.new(from.pageWidth, from.pageHeight)
		local transparentColor = from:getTransparentColor()
		if transparentColor:rgba() ~= 0 then
			self.image:fill(transparentColor)
		end
	end
end

-- new(packer): a new page filled with the color provided by PixmapPacker.getTransparentColor. new(pixmap).
function Page.new(from: any): any
	local self: any = setmetatable({}, Page)
	constructPage(self, from)
	return self
end

function Page.setDirty(self: any, dirty: boolean)
	self.dirty = dirty
end

function Page.getPixmap(self: any): any
	return self.image
end

function Page.getRects(self: any): any
	return self.rects
end

-- Returns the texture for this page, or nil if the texture has not been created.
function Page.getTexture(self: any): any
	return self.texture
end

-- Creates the texture if it has not been created, else reuploads the entire page pixmap to the texture if the pixmap has
-- changed since this method was last called. Returns true if the texture was created or reuploaded.
function Page.updateTexture(self: any, minFilter: any, magFilter: any, _useMipMaps: boolean): boolean
	if self.texture ~= nil then
		if not self.dirty then
			return false
		end
		self.texture:load(self.texture:getTextureData())
	else
		local image = self.image
		local texture: any = Texture.new(image)
		function texture.dispose(this: any)
			Texture.dispose(this)
			image:dispose()
		end
		texture:setFilter(minFilter, magFilter)
		self.texture = texture
	end
	self.dirty = false
	return true
end

-- Does bin packing by inserting to the right or below previously packed rectangles. This is good at packing arbitrarily
-- sized images.
-- @author mzechner
-- @author Nathan Sweet
-- @author Rob Rendell
local GuillotineStrategy = {}
GuillotineStrategy.__index = GuillotineStrategy
PixmapPacker.GuillotineStrategy = GuillotineStrategy

type Node = { rect: any, leftChild: Node?, rightChild: Node?, full: boolean }

local function newNode(): Node
	return { rect = Rect.new(), leftChild = nil, rightChild = nil, full = false }
end

local GuillotinePage = setmetatable({}, Page)
GuillotinePage.__index = GuillotinePage
GuillotineStrategy.GuillotinePage = GuillotinePage

-- new(packer), or new(packer, base), whose image is a pixmap there already is.
function GuillotinePage.new(packer: PixmapPacker, base: any?): any
	local self: any = setmetatable({}, GuillotinePage)
	constructPage(self, base or packer)
	self.root = newNode()
	self.root.rect.x = packer.padding
	self.root.rect.y = packer.padding
	self.root.rect.width = packer.pageWidth - packer.padding * 2
	self.root.rect.height = packer.pageHeight - packer.padding * 2
	return self
end

function GuillotineStrategy.new(): any
	return setmetatable({}, GuillotineStrategy)
end

function GuillotineStrategy.sort(_self: any, pixmaps: any)
	pixmaps:sort(Structs.comparingInt(function(o: any): number
		return math.max(o.width, o.height)
	end))
end

local function insert(node: Node, rect: any): Node?
	if not node.full and node.leftChild ~= nil and node.rightChild ~= nil then
		return insert(node.leftChild, rect) or insert(node.rightChild, rect)
	end
	local area = node.rect
	if node.full then
		return nil
	end
	if area.width == rect.width and area.height == rect.height then
		return node
	end
	if area.width < rect.width or area.height < rect.height then
		return nil
	end

	local left, right = newNode(), newNode()
	node.leftChild = left
	node.rightChild = right

	local deltaWidth = area.width - rect.width
	local deltaHeight = area.height - rect.height
	if deltaWidth > deltaHeight then
		left.rect.x = area.x
		left.rect.y = area.y
		left.rect.width = rect.width
		left.rect.height = area.height

		right.rect.x = area.x + rect.width
		right.rect.y = area.y
		right.rect.width = area.width - rect.width
		right.rect.height = area.height
	else
		left.rect.x = area.x
		left.rect.y = area.y
		left.rect.width = area.width
		left.rect.height = rect.height

		right.rect.x = area.x
		right.rect.y = area.y + rect.height
		right.rect.width = area.width
		right.rect.height = area.height - rect.height
	end

	return insert(left, rect)
end

function GuillotineStrategy.pack(_self: any, packer: PixmapPacker, name: string?, rect: any): any
	local page
	if packer.pages.size == 0 then
		-- Add a page if empty.
		page = GuillotinePage.new(packer)
		packer.pages:add(page)
	else
		-- Always try to pack into the last page.
		page = packer.pages:peek()
	end

	local padding = packer.padding
	rect.width += padding
	rect.height += padding
	local node = insert(page.root, rect)
	if node == nil then
		if not packer.allowMultiplePages then
			error("ArcRuntimeException: Failed to fit sprites into one page", 0)
		end
		-- Didn't fit, pack into a new page.
		page = GuillotinePage.new(packer)
		packer.pages:add(page)
		node = insert(page.root, rect)
	end
	if node == nil then
		local root = page.root.rect
		error(
			`ArcRuntimeException: Failed to pack sprite '{name or "null"}' of size {rect.width}x{rect.height}`
				.. ` into page of size {root.width}x{root.height}`,
			0
		)
	end
	local found = node :: Node
	found.full = true
	rect:set(found.rect.x, found.rect.y, found.rect.width - padding, found.rect.height - padding)
	return page
end

-- Does bin packing by inserting in rows. This is good at packing images that have similar heights.
-- @author Nathan Sweet
local SkylineStrategy = {}
SkylineStrategy.__index = SkylineStrategy
PixmapPacker.SkylineStrategy = SkylineStrategy

type Row = { x: number, y: number, height: number }

local SkylinePage = setmetatable({}, Page)
SkylinePage.__index = SkylinePage
SkylineStrategy.SkylinePage = SkylinePage

function SkylinePage.new(packer: PixmapPacker): any
	local self: any = setmetatable({}, SkylinePage)
	constructPage(self, packer)
	self.rows = Seq.new()
	return self
end

function SkylineStrategy.new(): any
	return setmetatable({}, SkylineStrategy)
end

function SkylineStrategy.sort(_self: any, images: any)
	images:sort(function(o1: any, o2: any): number
		return o1.height - o2.height
	end)
end

function SkylineStrategy.pack(_self: any, packer: PixmapPacker, _name: string?, rect: any): any
	local padding = packer.padding
	local pageWidth, pageHeight = packer.pageWidth - padding * 2, packer.pageHeight - padding * 2
	local rectWidth, rectHeight = rect.width + padding, rect.height + padding
	for i = 0, packer.pages.size - 1 do
		local page = packer.pages:get(i)
		local bestRow: Row? = nil
		-- Fit in any row before the last.
		for ii = 0, page.rows.size - 2 do
			local row: Row = page.rows:get(ii)
			if row.x + rectWidth >= pageWidth or row.y + rectHeight >= pageHeight or rectHeight > row.height then
				continue
			end
			if bestRow == nil or row.height < bestRow.height then
				bestRow = row
			end
		end
		if bestRow == nil then
			-- Fit in last row, increasing height.
			local row: Row = page.rows:peek()
			if row.y + rectHeight >= pageHeight then
				continue
			end
			if row.x + rectWidth < pageWidth then
				row.height = math.max(row.height, rectHeight)
				bestRow = row
			elseif row.y + row.height + rectHeight < pageHeight then
				-- Fit in new row.
				bestRow = { x = 0, y = row.y + row.height, height = rectHeight }
				page.rows:add(bestRow)
			end
		end
		if bestRow ~= nil then
			rect.x = bestRow.x
			rect.y = bestRow.y
			bestRow.x += rectWidth
			return page
		end
	end
	-- Fit in new page.
	local page = SkylinePage.new(packer)
	packer.pages:add(page)
	page.rows:add({ x = padding + rectWidth, y = padding, height = rectHeight })
	rect.x = padding
	rect.y = padding
	return page
end

-- new(pageWidth, pageHeight, padding, duplicateBorder, packStrategy?), by default with a GuillotineStrategy.
-- new(pageWidth, pageHeight, padding, duplicateBorder, stripWhitespaceX, stripWhitespaceY, packStrategy).
--
-- Creates a new ImagePacker which will insert all supplied pixmaps into one or more pageWidth by pageHeight pixmaps using
-- the specified strategy. padding is the number of blank pixels to insert between pixmaps. duplicateBorder duplicates the
-- border pixels of the inserted images to avoid seams when rendering with bi-Linear filtering on.
function PixmapPacker.new(
	pageWidth: number,
	pageHeight: number,
	padding: number,
	duplicateBorder: boolean,
	a: any?,
	stripWhitespaceY: boolean?,
	packStrategy: any?
): PixmapPacker
	local self: any = setmetatable({}, PixmapPacker)
	self.pages = Seq.new()
	self.packToTexture = false
	self.disposed = false
	self.allowMultiplePages = true
	self.transparentColor = Color.new(0, 0, 0, 0)
	self.pageWidth = pageWidth
	self.pageHeight = pageHeight
	self.padding = padding
	self.duplicateBorder = duplicateBorder
	-- Nothing reads these two, upstream either.
	self.stripWhitespaceX = a == true
	self.stripWhitespaceY = stripWhitespaceY == true
	self.packStrategy = packStrategy or (if type(a) == "table" then a else GuillotineStrategy.new())
	return self
end

function PixmapPacker.setAllowMultiplePages(self: PixmapPacker, allowMultiplePages: boolean)
	self.allowMultiplePages = allowMultiplePages
end

-- Sorts the images to the optimal order they should be packed. Some packing strategies rely heavily on the images being
-- sorted.
function PixmapPacker.sort(self: PixmapPacker, images: any)
	self.packStrategy:sort(images)
end

local function checkSize(self: PixmapPacker, name: string?, rect: any)
	if rect.width > self.pageWidth or rect.height > self.pageHeight then
		local which = if name == nil then "." else `: {name}`
		error(`ArcRuntimeException: Page size too small for pixmap{which}`, 0)
	end
end

-- The rectangle under this name and its page, if it is as large as this, to replace it, or nil.
local function previous(self: PixmapPacker, name: string?, width: number, height: number): (any, any)
	if name == nil then
		return nil, nil
	end
	local stored = self:getRect(name)
	if stored ~= nil and stored.width == width and stored.height == height then
		return stored, self:getPage(name)
	end
	return nil, nil
end

-- Finds a place for a rectangle, and returns its page.
local function place(self: PixmapPacker, name: string?, rect: any): any
	local page = self.packStrategy:pack(self, name, rect)
	if name ~= nil then
		page.rects:put(name, rect)
		page.addedRects:add(name)
	end
	return page
end

-- Java's pack(String name, int width, int height): inserts a named empty rectangle.
function PixmapPacker.packInt(self: PixmapPacker, name: string?, width: number, height: number): any
	if self.disposed then
		return nil
	end

	local prev, prevPage = previous(self, name, width, height)

	local rect = PixmapPackerRect.new(0, 0, width, height)
	checkSize(self, name, rect)

	if prev ~= nil and prevPage ~= nil then
		rect = prev

		prevPage.dirty = true
		for y = rect.y, rect.y + rect.height - 1 do
			for x = rect.x, rect.x + rect.width - 1 do
				prevPage.image:setRaw(x, y, Color.clearRgba)
			end
		end
	else
		place(self, name, rect)
	end

	return rect
end

local function getSplitPoint(raster: any, startX: number, startY: number, startPoint: boolean, xAxis: boolean): number
	local next_ = if xAxis then startX else startY
	local stop = if xAxis then raster.width else raster.height
	local breakA = if startPoint then 255 else 0

	local x, y = startX, startY
	while next_ ~= stop do
		if xAxis then
			x = next_
		else
			y = next_
		end

		-- An image a pixel high or wide starts past its stop, and Java's then runs out of the pixels.
		local inside, alpha = pcall(raster.getA, raster, x, y)
		if not inside then
			error("IndexOutOfBoundsException", 0)
		elseif alpha == breakA then
			return next_
		end

		next_ += 1
	end

	return 0
end

local function getSplits(raster: any): { number }?
	local startX = getSplitPoint(raster, 1, 0, true, true)
	local endX = getSplitPoint(raster, startX, 0, false, true)
	local startY = getSplitPoint(raster, 0, 1, true, false)
	local endY = getSplitPoint(raster, 0, startY, false, false)

	-- Ensure pixels after the end are not invalid.
	getSplitPoint(raster, endX + 1, 0, true, true)
	getSplitPoint(raster, 0, endY + 1, true, false)

	-- No splits, or all splits.
	if startX == 0 and endX == 0 and startY == 0 and endY == 0 then
		return nil
	end

	-- Subtraction here is because the coordinates were computed before the 1px border was stripped.
	if startX ~= 0 then
		startX -= 1
		endX = raster.width - 2 - (endX - 1)
	else
		-- If no start point was ever found, we assume full stretch.
		endX = raster.width - 2
	end
	if startY ~= 0 then
		startY -= 1
		endY = raster.height - 2 - (endY - 1)
	else
		-- If no start point was ever found, we assume full stretch.
		endY = raster.height - 2
	end

	return { startX, endX, startY, endY }
end

local function getPads(raster: any, splits: { number }?): { number }?
	local bottom = raster.height - 1
	local right = raster.width - 1

	local startX = getSplitPoint(raster, 1, bottom, true, true)
	local startY = getSplitPoint(raster, right, 1, true, false)

	-- No need to hunt for the end if a start was never found.
	local endX, endY = 0, 0
	if startX ~= 0 then
		endX = getSplitPoint(raster, startX + 1, bottom, false, true)
	end
	if startY ~= 0 then
		endY = getSplitPoint(raster, right, startY + 1, false, false)
	end

	-- Ensure pixels after the end are not invalid.
	getSplitPoint(raster, endX + 1, bottom, true, true)
	getSplitPoint(raster, right, endY + 1, true, false)

	-- No pads.
	if startX == 0 and endX == 0 and startY == 0 and endY == 0 then
		return nil
	end

	-- -2 here is because the coordinates were computed before the 1px border was stripped.
	if startX == 0 and endX == 0 then
		startX = -1
		endX = -1
	elseif startX > 0 then
		startX -= 1
		endX = raster.width - 2 - (endX - 1)
	else
		-- If no start point was ever found, we assume full stretch.
		endX = raster.width - 2
	end
	if startY == 0 and endY == 0 then
		startY = -1
		endY = -1
	elseif startY > 0 then
		startY -= 1
		endY = raster.height - 2 - (endY - 1)
	else
		-- If no start point was ever found, we assume full stretch.
		endY = raster.height - 2
	end

	if splits ~= nil and startX == splits[1] and endX == splits[2] and startY == splits[3] and endY == splits[4] then
		return nil
	end

	return { startX, endX, startY, endY }
end

local function packRegion(self: PixmapPacker, name: string?, region: any, splits: { number }?, pads: { number }?): any
	if self.disposed then
		return nil
	end

	local image = region
	-- store previous rect to replace it; this saves space
	local prev, prevPage = previous(self, name, image.width, image.height)

	local isPatch = name ~= nil and string.sub(name, -2) == ".9"

	local rect
	local pixmapToDispose: any = nil
	if isPatch and splits == nil then
		rect = PixmapPackerRect.new(0, 0, image.width - 2, image.height - 2)
		pixmapToDispose = Pixmap.new(image.width - 2, image.height - 2)
		rect.splits = getSplits(image)
		rect.pads = getPads(image, rect.splits)
		pixmapToDispose:draw(image, 0, 0, 1, 1, image.width - 1, image.height - 1)
		image = PixmapRegion.new(pixmapToDispose)
	else
		rect = PixmapPackerRect.new(0, 0, image.width, image.height)
		rect.splits = splits
		rect.pads = pads
	end

	if isPatch then
		name = string.match(name :: string, "^[^.]*")
	end

	checkSize(self, name, rect)

	local page

	-- try to use the old rect if possible
	if prev ~= nil and prevPage ~= nil and not isPatch then
		page = prevPage
		rect = prev
	else
		page = place(self, name, rect)
	end

	local rectX, rectY, rectWidth, rectHeight = rect.x, rect.y, rect.width, rect.height

	if self.packToTexture and not self.duplicateBorder and page.texture ~= nil and not page.dirty then
		-- TODO this will not work correctly since the pixmap is only a region!
		page.texture:draw(Pixmap.newByteBuffer(image.pixmap.pixels, rectWidth, rectHeight), rectX, rectY)
	else
		page.dirty = true
	end

	page.image:draw(image, rectX, rectY)

	if self.duplicateBorder then
		local imageWidth, imageHeight = image.width, image.height
		local to = page.image
		-- Copy corner pixels to fill corners of the padding.
		to:draw(image, 0, 0, 1, 1, rectX - 1, rectY - 1, 1, 1)
		to:draw(image, imageWidth - 1, 0, 1, 1, rectX + rectWidth, rectY - 1, 1, 1)
		to:draw(image, 0, imageHeight - 1, 1, 1, rectX - 1, rectY + rectHeight, 1, 1)
		to:draw(image, imageWidth - 1, imageHeight - 1, 1, 1, rectX + rectWidth, rectY + rectHeight, 1, 1)
		-- Copy edge pixels into padding.
		to:draw(image, 0, 0, imageWidth, 1, rectX, rectY - 1, rectWidth, 1)
		to:draw(image, 0, imageHeight - 1, imageWidth, 1, rectX, rectY + rectHeight, rectWidth, 1)
		to:draw(image, 0, 0, 1, imageHeight, rectX - 1, rectY, 1, rectHeight)
		to:draw(image, imageWidth - 1, 0, 1, imageHeight, rectX + rectWidth, rectY, 1, rectHeight)
	end

	if pixmapToDispose ~= nil then
		pixmapToDispose:dispose()
	end

	return rect
end

-- pack(image): inserts the pixmap without a name. It cannot be looked up by name. pack(name, image, splits?, pads?): if
-- name was not nil, you can later retrieve the image's position in the output image via getRect. Duplicate names will
-- replace older rects. Returns the rectangle describing the area the pixmap was rendered to; errors in case the image did
-- not fit due to the page size being too small.
function PixmapPacker.pack(self: PixmapPacker, a: any, image: any?, splits: { number }?, pads: { number }?): any
	local name: string?, what: any = a, image
	if a ~= nil and type(a) ~= "string" then
		name, what = nil, a
	end
	return packRegion(self, name, if Pixmap.instanceOf(what) then PixmapRegion.new(what) else what, splits, pads)
end

-- Returns the Page instances created so far.
function PixmapPacker.getPages(self: PixmapPacker): any
	return self.pages
end

-- Returns the rectangle for the image in the page it's stored in or nil.
function PixmapPacker.getRect(self: PixmapPacker, name: string): any
	local page = self:getPage(name)
	return if page == nil then nil else page.rects:get(name)
end

-- Returns the newly allocated region for this name, or nil.
function PixmapPacker.getRegion(self: PixmapPacker, name: string): any
	local page = self:getPage(name)
	if page == nil then
		return nil
	end
	local rect = page.rects:get(name)
	return PixmapRegion.new(page:getPixmap(), rect.x, rect.y, rect.width, rect.height)
end

-- Returns the page the image is stored in or nil.
function PixmapPacker.getPage(self: PixmapPacker, name: string): any
	for _, page in self.pages do
		if page.rects:get(name) ~= nil then
			return page
		end
	end
	return nil
end

-- Returns the index of the page containing the given packed rectangle, or -1.
function PixmapPacker.getPageIndex(self: PixmapPacker, name: string): number
	for i = 0, self.pages.size - 1 do
		if self.pages:get(i).rects:get(name) ~= nil then
			return i
		end
	end
	return -1
end

-- Disposes any pixmap pages which don't have a texture. Page pixmaps that have a texture will not be disposed until their
-- texture is disposed.
function PixmapPacker.dispose(self: PixmapPacker)
	for _, page in self.pages do
		if page.texture == nil then
			page.image:dispose()
		end
	end
	self.disposed = true
end

-- Disposable's default.
function PixmapPacker.isDisposed(_self: PixmapPacker): boolean
	return false
end

-- Disposes all images, regardless of whether they have a texture.
function PixmapPacker.forceDispose(self: PixmapPacker)
	for _, page in self.pages do
		page.image:dispose()
	end
	self.disposed = true
end

-- Generates a new TextureAtlas from the pixmaps inserted so far. After calling this method, disposing the packer will no
-- longer dispose the page pixmaps.
function PixmapPacker.generateTextureAtlas(self: PixmapPacker, minFilter: any, magFilter: any, useMipMaps: boolean): any
	local atlas = TextureAtlas.new()
	self:updateTextureAtlas(atlas, minFilter, magFilter, useMipMaps, true)
	return atlas
end

-- Updates the TextureAtlas, adding any new Pixmap instances packed since the last call to this method. After calling this
-- method, disposing the packer will no longer dispose the page pixmaps. clearRects is true without one.
function PixmapPacker.updateTextureAtlas(
	self: PixmapPacker,
	atlas: any,
	minFilter: any,
	magFilter: any,
	useMipMaps: boolean,
	clearRects: boolean?
)
	self:updatePageTextures(minFilter, magFilter, useMipMaps)

	for _, page in self.pages do
		if page.addedRects.size > 0 then
			for _, name in page.addedRects do
				local rect = page.rects:get(name)
				local region = TextureAtlas.AtlasRegion.new(page.texture, rect.x, rect.y, rect.width, rect.height)

				if rect.splits ~= nil then
					region.splits = rect.splits
					region.pads = rect.pads
				end

				region.name = name
				region.offsetX = rect.offsetX
				region.offsetY = rect.originalHeight - rect.height - rect.offsetY
				region.originalWidth = rect.originalWidth
				region.originalHeight = rect.originalHeight

				atlas:putRegion(region)
			end
			if clearRects ~= false then
				page.addedRects:clear()
			end
			atlas:getTextures():add(page.texture)
		end
	end
end

-- Calls Page.updateTexture for each page and adds a region to the specified array for each page texture.
function PixmapPacker.updateTextureRegions(
	self: PixmapPacker,
	regions: any,
	minFilter: any,
	magFilter: any,
	useMipMaps: boolean
)
	self:updatePageTextures(minFilter, magFilter, useMipMaps)
	while regions.size < self.pages.size do
		regions:add(TextureRegion.new(self.pages:get(regions.size).texture))
	end
end

-- Calls Page.updateTexture for each page.
function PixmapPacker.updatePageTextures(self: PixmapPacker, minFilter: any, magFilter: any, useMipMaps: boolean)
	for _, page in self.pages do
		page:updateTexture(minFilter, magFilter, useMipMaps)
	end
end

function PixmapPacker.getPageWidth(self: PixmapPacker): number
	return self.pageWidth
end

function PixmapPacker.setPageWidth(self: PixmapPacker, pageWidth: number)
	self.pageWidth = pageWidth
end

function PixmapPacker.getPageHeight(self: PixmapPacker): number
	return self.pageHeight
end

function PixmapPacker.setPageHeight(self: PixmapPacker, pageHeight: number)
	self.pageHeight = pageHeight
end

function PixmapPacker.getPadding(self: PixmapPacker): number
	return self.padding
end

function PixmapPacker.setPadding(self: PixmapPacker, padding: number)
	self.padding = padding
end

function PixmapPacker.getDuplicateBorder(self: PixmapPacker): boolean
	return self.duplicateBorder
end

function PixmapPacker.setDuplicateBorder(self: PixmapPacker, duplicateBorder: boolean)
	self.duplicateBorder = duplicateBorder
end

function PixmapPacker.getPackToTexture(self: PixmapPacker): boolean
	return self.packToTexture
end

-- If true, when a pixmap is packed to a page that has a texture, the portion of the texture where the pixmap was packed is
-- updated. This setting is ignored if getDuplicateBorder() is true.
function PixmapPacker.setPackToTexture(self: PixmapPacker, packToTexture: boolean)
	self.packToTexture = packToTexture
end

function PixmapPacker.getTransparentColor(self: PixmapPacker): any
	return self.transparentColor
end

-- Sets the default color of the whole page when a new one created. Helps to avoid texture bleeding or to highlight the
-- page for debugging.
function PixmapPacker.setTransparentColor(self: PixmapPacker, color: any)
	self.transparentColor:set(color)
end

return PixmapPacker
