--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/CanvasBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the image that several previews share is kept as each draw saw it.

-- A paintable canvas: a square of canvasSize pixels, each an index into
-- the palette packed at bitsPerPixel to a pixel (init works the count
-- out from the palette's length and maps each of its colors back to its
-- index). Its config is the packed pixels whole, taken only at the
-- building's own length, and logic reads and writes single pixels.
--
-- The translation: byte[].class, the config key, is Block.BYTE_ARRAY
-- (Block's header), and a byte array is a buffer, as the stream modules
-- hold one, so the handler copies buffer to buffer where upstream
-- arraycopies. Java's int palette entries are signed (Num.int32 of
-- their hex), parseInt's shifts are Integer's, and Mathf.log2 of an int
-- is log2Int, the int overload's name (CLAUDE.md, rule 3).
--
-- Several previews share one texture, which upstream redraws once the
-- batch has drawn it. A draw list keeps the image each draw saw
-- (Texture's header), so the flush is only upstream's.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Geometry = require("../../../arc/math/geom/Geometry")
local Icon: any = require("../../../gen/Icon")
local IntIntMap = require("../../../arc/struct/IntIntMap")
local Integer = require("../../../java/Integer")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pixmap = require("../../../arc/graphics/Pixmap")
local Styles: any = require("../../../ui/Styles")
local Texture = require("../../../arc/graphics/Texture")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32
local int32 = Num.int32

local CanvasBlock = setmetatable({}, Block)
CanvasBlock.__index = CanvasBlock

export type CanvasBlock = any

-- A dumped map (a plain table of pairs) back in its class, as Drill's maps are.
local function adoptCollections(self: CanvasBlock)
	local colors = self.colorToIndex
	if type(colors) == "table" and getmetatable(colors) == nil and colors["$map"] ~= nil then
		local map = IntIntMap.new()
		for _, pair in colors["$map"] do
			map:put(pair[1], pair[2])
		end
		self.colorToIndex = map
	end
end

function CanvasBlock.construct(self: CanvasBlock, name: string)
	Block.construct(self, name)
	self.padding = 0
	self.canvasSize = 8
	self.palette = {
		int32(0x362944FF),
		int32(0xC45D9FFF),
		int32(0xE39AACFF),
		int32(0xF0DAB1FF),
		int32(0x6461C2FF),
		int32(0x2BA9B4FF),
		int32(0x93D4B5FF),
		int32(0xF0F6E8FF),
	}
	self.bitsPerPixel = 0
	self.colorToIndex = IntIntMap.new()

	self.side1 = nil
	self.side2 = nil

	self.corner1 = nil
	self.corner2 = nil

	self.previewPixmap = nil -- please use only for previews
	self.previewTexture = nil
	self.tempBlend = 0

	self.configurable = true
	self.destructible = true
	self.canOverdrive = false
	self.solid = true

	self:config(Block.BYTE_ARRAY, function(build: any, bytes: buffer)
		if buffer.len(build.data) == buffer.len(bytes) then
			buffer.copy(build.data, 0, bytes, 0, buffer.len(bytes))
			build.invalidated = true
		end
	end)
end

function CanvasBlock.new(name: string): CanvasBlock
	local self = setmetatable({}, CanvasBlock)
	CanvasBlock.construct(self, name)
	return self
end

function CanvasBlock.setPaletteFromString(self: CanvasBlock, value: string)
	-- Java's split drops trailing empty pieces; an empty string stays one empty piece.
	local split: { string } = {}
	local at = 1
	while true do
		local found = string.find(value, "\n", at, true)
		if found == nil then
			table.insert(split, string.sub(value, at))
			break
		end
		table.insert(split, string.sub(value, at, found - 1))
		at = found + 1
	end
	if value ~= "" then
		while #split > 0 and split[#split] == "" do
			table.remove(split)
		end
	end
	local palette: { number } = {}
	for i, piece in split do
		palette[i] = Integer.bor(Integer.shl(Integer.parseInt(piece, 16), 8), 0xFF)
	end
	self.palette = palette
end

function CanvasBlock.init(self: CanvasBlock)
	adoptCollections(self)
	Block.init(self)

	for i, color in self.palette do
		self.colorToIndex:put(color, i - 1)
	end
	self.bitsPerPixel = Mathf.log2Int(Mathf.nextPowerOfTwo(#self.palette))

	self.clipSize = Num.max(self.clipSize, f32(self.size * 8 - self.padding))

	self.previewPixmap = Pixmap.new(self.canvasSize, self.canvasSize)
end

-- The sides that no canvas is next to, and the corners where a side ends at one.
local function drawSides(self: CanvasBlock, blending: number, x: number, y: number)
	for i = 0, 3 do
		if bit32.band(blending, bit32.lshift(1, i)) == 0 then
			local side = if i >= 2 then self.side2 else self.side1
			local corner = if i >= 2 then self.corner2 else self.corner1
			Draw.rect(side, x, y, i * 90)

			if bit32.band(blending, bit32.lshift(1, (i + 1) % 4)) ~= 0 then
				Draw.rect(corner, x, y, i * 90)
			end

			if bit32.band(blending, bit32.lshift(1, Mathf.modInt(i - 1, 4))) ~= 0 then
				Draw.yscl = -1
				Draw.rect(corner, x, y, i * 90)
				Draw.yscl = 1
			end
		end
	end
end

function CanvasBlock.drawPlanRegion(self: CanvasBlock, plan: any, list: any)
	-- only draw the preview in schematics, as it lags otherwise
	if not plan.worldContext and type(plan.config) == "buffer" then
		local pix = self:makePixmap(plan.config, self.previewPixmap)

		if self.previewTexture == nil then
			self.previewTexture = Texture.new(pix)
		else
			self.previewTexture:draw(pix)
		end

		self.tempBlend = 0

		self.findPlan(list, plan.x, plan.y, self.size + 1, function(other: any): boolean
			if other.block == self then
				for i = 0, 3 do
					if
						other.x == plan.x + Geometry.d4x(i) * self.size
						and other.y == plan.y + Geometry.d4y(i) * self.size
					then
						self.tempBlend = bit32.bor(self.tempBlend, bit32.lshift(1, i))
					end
				end
			end
			return false
		end)

		local blending = self.tempBlend

		local x, y = plan:drawx(), plan:drawy()
		Tmp.tr1:set(self.previewTexture)
		local pad = if blending == 0 then self.padding else 0

		local side = f32(self.size * Vars.tilesize - pad)
		Draw.rect(Tmp.tr1, x, y, side, side)
		Draw.flush() -- texture is reused, so flush it now

		drawSides(self, blending, x, y)
	else
		Block.drawPlanRegion(self, plan, list)
	end
end

function CanvasBlock.makePixmap(self: CanvasBlock, data: buffer, target: any): any
	local bpp, canvasSize = self.bitsPerPixel, self.canvasSize
	for i = 0, canvasSize * canvasSize - 1 do
		local pal = self:getByte(data, i * bpp)
		target:set(i % canvasSize, i // canvasSize, self.palette[math.min(pal, #self.palette) + 1])
	end
	return target
end

function CanvasBlock.getByte(self: CanvasBlock, data: buffer, bitOffset: number): number
	local result, bpp = 0, self.bitsPerPixel
	for i = 0, bpp - 1 do
		local word = Integer.ushr(i + bitOffset, 3)
		local set = Integer.band(buffer.readu8(data, word), Integer.shl(1, Integer.band(i + bitOffset, 7)))
		result = Integer.bor(result, Integer.shl(if set == 0 then 0 else 1, i))
	end
	return result
end

-- Java's CanvasBlock.CanvasBuild.
local CanvasBuild: any = setmetatable({}, Building)
CanvasBuild.__index = CanvasBuild
CanvasBlock.CanvasBuild = CanvasBuild
CanvasBlock.buildClass = CanvasBuild

function CanvasBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.texture = nil
	self.data = buffer.create(Mathf.ceil(f32(block.canvasSize * block.canvasSize * block.bitsPerPixel / 8)))
	self.blending = 0
	self.invalidated = false
end

function CanvasBuild.setPixel(self: any, pos: number, index: number)
	local block = self.block
	if pos < block.canvasSize * block.canvasSize and pos >= 0 and index >= 0 and index < #block.palette then
		self:setByte(self.data, pos * block.bitsPerPixel, index)
		self.invalidated = true
	end
end

function CanvasBuild.getPixel(self: any, pos: number): number
	local block = self.block
	if pos >= 0 and pos < block.canvasSize * block.canvasSize then
		return block:getByte(self.data, pos * block.bitsPerPixel)
	end
	return 0 / 0
end

function CanvasBuild.updateTexture(self: any)
	if Vars.headless or (self.texture ~= nil and not self.invalidated) then
		return
	end

	local pix = self.block:makePixmap(self.data, self.block.previewPixmap)
	if self.texture ~= nil then
		self.texture:draw(pix)
	else
		self.texture = Texture.new(pix)
	end

	self.invalidated = false
end

function CanvasBuild.packPixmap(self: any, pixmap: any): buffer
	local bytes = buffer.create(buffer.len(self.data))
	local block = self.block
	local canvasSize = block.canvasSize
	for i = 0, canvasSize * canvasSize - 1 do
		local color = pixmap:get(i % canvasSize, i // canvasSize)
		local palIndex = block.colorToIndex:get(color)
		self:setByte(bytes, i * block.bitsPerPixel, palIndex)
	end
	return bytes
end

function CanvasBuild.setByte(self: any, bytes: buffer, bitOffset: number, value: number)
	local bpp = self.block.bitsPerPixel
	for i = 0, bpp - 1 do
		local word = bit32.rshift(i + bitOffset, 3)
		local bit = bit32.lshift(1, bit32.band(i + bitOffset, 7))
		local old = buffer.readu8(bytes, word)

		if bit32.band(bit32.rshift(value, i), 1) == 0 then
			buffer.writeu8(bytes, word, bit32.band(old, bit32.bnot(bit)))
		else
			buffer.writeu8(bytes, word, bit32.bor(old, bit))
		end
	end
end

function CanvasBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)

	self.blending = 0
	local world: any, size = Vars.world, self.block.size
	for i = 0, 3 do
		if self:blends(world:tile(self.tile.x + Geometry.d4x(i) * size, self.tile.y + Geometry.d4y(i) * size)) then
			self.blending = bit32.bor(self.blending, bit32.lshift(1, i))
		end
	end
end

function CanvasBuild.afterPickedUp(self: any)
	Building.afterPickedUp(self)
	self.blending = 0
end

function CanvasBuild.dropped(self: any)
	Building.dropped(self)

	self:onProximityUpdate()
end

function CanvasBuild.readable(self: any, exec: any): boolean
	return self:isValid() and (exec.privileged or self.team == exec.team)
end

function CanvasBuild.readLVar(self: any, position: any, output: any)
	output:setnum(self:getPixel(position:numi()))
end

function CanvasBuild.writable(self: any, exec: any): boolean
	return self:readable(exec)
end

function CanvasBuild.writeLVar(self: any, position: any, value: any)
	self:setPixel(position:numi(), value:numi())
end

function CanvasBuild.blends(self: any, other: any): boolean
	return other ~= nil
		and other.build ~= nil
		and other.build.block == self.block
		and other.build:tileX() == other.x
		and other.build:tileY() == other.y
end

function CanvasBuild.draw(self: any)
	if not Vars.renderer.drawDisplays then
		Building.draw(self)

		return
	end

	if self.blending == 0 then
		Building.draw(self)
	end

	if self.texture == nil or self.invalidated then
		self:updateTexture()
	end

	Tmp.tr1:set(self.texture)
	local block = self.block
	local pad = if self.blending == 0 then block.padding else 0

	local side = f32(block.size * Vars.tilesize - pad)
	Draw.rect(Tmp.tr1, self.x, self.y, side, side)
	drawSides(block, self.blending, self.x, self.y)
end

function CanvasBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.displayWidth or sensor == LAccess.displayHeight then
		return self.block.canvasSize
	end
	return Building.sense(self, sensor)
end

function CanvasBuild.remove(self: any)
	Building.remove(self)
	if self.texture ~= nil then
		self.texture:dispose()
		self.texture = nil
	end
end

function CanvasBuild.buildConfiguration(self: any, table_: any)
	table_
		:button(Icon.pencil, Styles.cleari, function()
			-- the dialog requires this module
			local CanvasEditDialog = (require :: any)("../../../ui/dialogs/CanvasEditDialog")
			CanvasEditDialog.new(self):show()
		end)
		:size(40)
end

function CanvasBuild.onConfigureBuildTapped(self: any, other: any): boolean
	if self == other then
		self:deselect()
		return false
	end

	return true
end

function CanvasBuild.config(self: any): buffer
	return self.data
end

function CanvasBuild.write(self: any, write: any)
	Building.write(self, write)

	--for future canvas resizing events
	write:i(buffer.len(self.data))
	write:b(self.data)
end

function CanvasBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)

	local len = read:i()
	if buffer.len(self.data) == len then
		read:b(self.data)
	else
		read:skip(len)
	end
end

-- Whether x is a CanvasBlock: its class, or a superclass of its class, is CanvasBlock.
function CanvasBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == CanvasBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return CanvasBlock
