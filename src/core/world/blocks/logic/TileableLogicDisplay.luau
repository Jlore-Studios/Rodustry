--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/TileableLogicDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: a screen's layer is told from others' by Obj's identity hash, spread out.

-- A display that tiles: a rectangle of these links into one screen,
-- rooted at its bottom-left building, of 32 pixels a tile inside a
-- frameSize frame, with no merged dimension past maxDisplayDimensions.
--
-- The translation: MergeBuffer, upstream's package-private holder of a
-- replaced root's old buffer and where it sat, is TileableLogicDisplay's
-- MergeBuffer. The four protected statics the linking walk shares are
-- module fields, as statics are. A screen's layer has a little of its
-- buffer's identity hash in it, so that screens don't share one. Java's
-- is arbitrary. Obj's counts from 1, which would be too little for a
-- float to tell apart, so it is spread out by the golden ratio.
local Blending = require("../../../arc/graphics/Blending")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local FrameBuffer = require("../../../arc/graphics/gl/FrameBuffer")
local Geometry = require("../../../arc/math/geom/Geometry")
local IntSet = require("../../../arc/struct/IntSet")
local Layer = require("../../../graphics/Layer")
local LAccess = require("../../../logic/LAccess")
local LogicDisplay = require("./LogicDisplay")
local Building: any = require("../../../entities/Building")
local ObjectSet = require("../../../arc/struct/ObjectSet")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Seq = require("../../../arc/struct/Seq")
local TileBitmask = require("../TileBitmask")
local Tmp = require("../../../arc/util/Tmp")
local Vars: any = require("../../../Vars")

local f32 = Num.f32

-- A millionth, times the golden ratio less 1: what an identity hash counts for in a screen's layer.
local HASH_STEP = 618_034

local TileableLogicDisplay = setmetatable({}, LogicDisplay)
TileableLogicDisplay.__index = TileableLogicDisplay

export type TileableLogicDisplay = any

TileableLogicDisplay.queue = Seq.new()
-- Hides LogicDisplay's static of the same name, as Java's does.
TileableLogicDisplay.displays = Seq.new()
TileableLogicDisplay.buffers = ObjectSet.new()
TileableLogicDisplay.processed = IntSet.new()

local MergeBuffer = {}
MergeBuffer.__index = MergeBuffer
TileableLogicDisplay.MergeBuffer = MergeBuffer

export type MergeBuffer = any

function MergeBuffer.new(buffer: any, x: number, y: number, width: number, height: number): MergeBuffer
	local self = setmetatable({}, MergeBuffer)
	self.buffer = buffer
	self.x = x
	self.y = y
	self.width = width
	self.height = height
	return self
end

function MergeBuffer.toString(self: MergeBuffer): string
	return `MergeBuffer\{x={self.x}, y={self.y}, width={self.width}, height={self.height}\}`
end
MergeBuffer.__tostring = MergeBuffer.toString

function TileableLogicDisplay.construct(self: TileableLogicDisplay, name: string)
	LogicDisplay.construct(self, name)
	--in tiles
	self.maxDisplayDimensions = 16
	self.tileRegion = nil
	self.backRegion = nil
	self.frameSize = 6

	self.displaySize = 32
	self.allowRectanglePlacement = true
end

function TileableLogicDisplay.new(name: string): TileableLogicDisplay
	local self = setmetatable({}, TileableLogicDisplay)
	TileableLogicDisplay.construct(self, name)
	return self
end

local LogicDisplayBuild = LogicDisplay.LogicDisplayBuild

-- Java's TileableLogicDisplay.TileableLogicDisplayBuild.
local TileableLogicDisplayBuild: any = setmetatable({}, LogicDisplayBuild)
TileableLogicDisplayBuild.__index = TileableLogicDisplayBuild
TileableLogicDisplay.TileableLogicDisplayBuild = TileableLogicDisplayBuild
TileableLogicDisplay.buildClass = TileableLogicDisplayBuild

function TileableLogicDisplay.linkDisplays(start: any)
	local queue, displays = TileableLogicDisplay.queue, TileableLogicDisplay.displays
	local buffers, processed = TileableLogicDisplay.buffers, TileableLogicDisplay.processed
	local root: any = nil

	local topX, topY, botX, botY = start.tile.x, start.tile.y, start.tile.x, start.tile.y

	queue:clear()
	displays:clear()
	processed:clear()

	queue:add(start)
	displays:add(start)

	while not queue:isEmpty() do
		local next = queue:pop()
		processed:add(next.id)

		--assign root based on bottom leftmost position
		if root == nil or next.tile.x < root.tile.x or next.tile.y < root.tile.y then
			root = next
		end

		topX = math.max(next.tile.x, topX)
		topY = math.max(next.tile.y, topY)
		botX = math.min(next.tile.x, botX)
		botY = math.min(next.tile.y, botY)

		for _, prox in next.proximity do
			if Building.instanceOf(prox, TileableLogicDisplayBuild) and processed:add(prox.id) then
				queue:add(prox)
				displays:add(prox)
			end
		end
	end

	if root.prevBuffers == nil then
		root.prevBuffers = Seq.new()
	end

	--add all new buffers
	buffers:clear()
	for _, member in displays do
		if member.buffer ~= nil and buffers:add(member.buffer) then
			root.prevBuffers:add(
				MergeBuffer.new(member.buffer, member.originX, member.originY, member.tilesWidth, member.tilesHeight)
			)
		end
	end

	local tilesWidth, tilesHeight = topX - botX + 1, topY - botY + 1
	local rectangular = tilesWidth * tilesHeight == displays.size

	--the new root display has been assigned
	for _, member in displays do
		member.needsUpdate = false
		member.rectangular = rectangular
		member.rootDisplay = root
		member.tilesWidth = tilesWidth
		member.tilesHeight = tilesHeight
		member.originX = botX
		member.originY = botY
		member.buffer = nil
	end
end

function TileableLogicDisplayBuild.construct(self: any, block: any)
	LogicDisplayBuild.construct(self, block)
	--size of display area
	self.tilesWidth = 1
	self.tilesHeight = 1
	self.originX = 0
	self.originY = 0
	self.prevBuffers = nil

	self.bits = 0
	self.needsUpdate = false
	self.rectangular = false
	self.frameId = -1
end

function TileableLogicDisplayBuild.sense(self: any, sensor: any): number
	-- accounts for display frame (2 * 6 pixels)
	if sensor == LAccess.displayWidth then
		return self.tilesWidth * 32 - self.block.frameSize * 2
	elseif sensor == LAccess.displayHeight then
		return self.tilesHeight * 32 - self.block.frameSize * 2
	end
	return LogicDisplayBuild.sense(self, sensor)
end

function TileableLogicDisplayBuild.display(self: any, table_: any)
	LogicDisplayBuild.display(self, table_)

	local max = self.block.maxDisplayDimensions
	if self.tilesWidth > max or self.tilesHeight > max then
		table_:row():add(Core.bundle:format("bar.displaytoolarge", { max, max })):color(Color.scarlet):growX():wrap()
	end
end

-- Whether a tile holds another display of this block and team.
local function sameDisplay(self: any, other: any): boolean
	return other ~= nil and other:block() == self.block and other:team() == self.team
end

function TileableLogicDisplayBuild.onProximityUpdate(self: any)
	LogicDisplayBuild.onProximityUpdate(self)

	self.bits = 0

	for i = 0, 7 do
		if sameDisplay(self, self.tile:nearby(Geometry.d8(i))) then
			self.bits = bit32.bor(self.bits, bit32.lshift(1, i))
		end
	end
end

local function newBuffer(self: any): any
	local frame = 2 * self.block.frameSize
	return FrameBuffer.new(32 * self.tilesWidth - frame, 32 * self.tilesHeight - frame)
end

-- The frame around this tile, which has none towards another tile of the display.
local function drawFrame(self: any)
	Draw.rect(self.block.tileRegion[TileBitmask.values[self.bits + 1] + 1], self.x, self.y)
end

local function drawFull(self: any)
	local buffer = self.rootDisplay.buffer
	if buffer ~= nil then
		local tilesize = Vars.tilesize
		local cx = f32(self.x + tilesize * (self.tilesWidth - 1 - 2 * (self.tile.x - self.originX)) / 2)
		local cy = f32(self.y + tilesize * (self.tilesHeight - 1 - 2 * (self.tile.y - self.originY)) / 2)
		local scale = f32(self.block.scaleFactor * Draw.sclField)
		Draw.rect(
			Draw.wrap(buffer:getTexture()),
			cx,
			cy,
			f32(buffer:getWidth() * scale),
			f32(-buffer:getHeight() * scale)
		)
	end
end

local function drawTile(self: any)
	local buffer = self.rootDisplay.buffer
	if buffer ~= nil then
		local rtx, rty = self.tile.x - self.originX, self.tile.y - self.originY
		local frameSize = self.block.frameSize

		-- Offset the region to account for the display frame (6 pixels)
		Tmp.tr1:set(buffer:getTexture(), rtx * 32 - frameSize, rty * 32 - frameSize, 32, 32)
		Draw.rect(Tmp.tr1, self.x, self.y, Vars.tilesize, -Vars.tilesize)
	else
		Draw.rect(self.block.backRegion, self.x, self.y)
	end
end

-- Makes a root's buffer, with what the displays that it is made of showed.
local function mergeBuffers(self: any, root: any)
	if root.buffer == nil then
		root.buffer = newBuffer(self)

		Tmp.m1:set(Draw.proj())
		Tmp.m2:set(Draw.trans())
		Draw.proj(0, 0, root.buffer:getWidth(), root.buffer:getHeight())

		--clear the buffer - some OSs leave garbage in it
		root.buffer:begin(self.block.backgroundColor)
		if root.prevBuffers ~= nil then
			for _, other in root.prevBuffers do
				local width, height = other.buffer:getWidth(), other.buffer:getHeight()
				Draw.rect(
					Draw.wrap(other.buffer:getTexture()),
					(other.x - self.originX) * 32 + width / 2,
					(other.y - self.originY) * 32 + height / 2,
					width,
					-height
				)
				Draw.flush()
			end
		end

		root.buffer:end_()
		Draw.proj(Tmp.m1)
		Draw.trans(Tmp.m2)
		Draw.reset()
	end

	if root.prevBuffers ~= nil then
		for _, other in root.prevBuffers do
			-- Upstream asks isDisposed() first, which a FrameBuffer always answers with false.
			other.buffer:dispose()
		end
		root.prevBuffers:clear()
	end
end

function TileableLogicDisplayBuild.draw(self: any)
	local block = self.block
	--don't even bother processing anything when displays are off.
	if not Vars.renderer.drawDisplays then
		Draw.rect(block.backRegion, self.x, self.y)
		drawFrame(self)
		return
	end

	local root = self.rootDisplay

	if
		root.buffer == nil
		and self.tilesWidth <= block.maxDisplayDimensions
		and self.tilesHeight <= block.maxDisplayDimensions
	then
		Draw.draw(Draw.z(), function()
			mergeBuffers(self, root)
		end)
	end

	root:processCommands()

	local offset = 0.001
	if root.buffer ~= nil then
		offset += Obj.identityHashCode(root.buffer) * HASH_STEP % 1_000_000 / 1_000_000 * 0.01
	end

	Draw.z(f32(Layer.block + offset))

	if self.rectangular and root.buffer ~= nil then
		--the first tile to be processed in this frame draws the entire buffer at once
		if root.frameId ~= Core.graphics:getFrameId() then
			root.frameId = Core.graphics:getFrameId()
			Draw.blend(Blending.disabled)
			Draw.draw(Draw.z(), function()
				drawFull(self)
			end)
			Draw.blend()
		end
	else
		Draw.blend(Blending.disabled)
		Draw.draw(Draw.z(), function()
			drawTile(self)
		end)
		Draw.blend()
	end

	if self.bits ~= 255 then
		Draw.z(f32(Layer.block + 0.02))
		drawFrame(self)
	end
end

function TileableLogicDisplayBuild.drawLongSeq(self: any, graphicsBuffer: any)
	if self:isRoot() then
		LogicDisplayBuild.drawLongSeq(self, graphicsBuffer)
	else
		self.rootDisplay:drawLongSeq(graphicsBuffer)
	end
end

function TileableLogicDisplayBuild.ensureBuffer(self: any)
	local root = self.rootDisplay
	if root.buffer == nil then
		root.buffer = newBuffer(self)
		--clear the buffer - some OSs leave garbage in it
		root.buffer:begin(self.block.backgroundColor)
		root.buffer:end_()
	end
end

function TileableLogicDisplayBuild.updateOthers(self: any)
	for i = 0, 3 do
		local other = self.tile:nearby(Geometry.d8edge(i))
		if sameDisplay(self, other) then
			other.build:onProximityUpdate()
		end
	end
end

function TileableLogicDisplayBuild.updateTile(self: any)
	if self.needsUpdate then
		self.needsUpdate = false
		TileableLogicDisplay.linkDisplays(self)
	end
end

function TileableLogicDisplayBuild.onProximityAdded(self: any)
	LogicDisplayBuild.onProximityAdded(self)

	self.needsUpdate = true

	self:updateOthers()
end

function TileableLogicDisplayBuild.onProximityRemoved(self: any)
	LogicDisplayBuild.onProximityRemoved(self)

	TileableLogicDisplay.processed:clear()

	for _, other in self.proximity do
		if
			Building.instanceOf(other, TileableLogicDisplayBuild)
			and not TileableLogicDisplay.processed:contains(other.id)
		then
			other.needsUpdate = true
		end
	end

	self:updateOthers()
end

function TileableLogicDisplayBuild.isRoot(self: any): boolean
	return self.rootDisplay == self
end

-- Whether x is a TileableLogicDisplay: its class, or a superclass of its class, is TileableLogicDisplay.
function TileableLogicDisplay.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == TileableLogicDisplay then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return TileableLogicDisplay
