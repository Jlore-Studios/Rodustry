--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/TileableLogicDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, MergeBuffer, linkDisplays and TileableLogicDisplayBuild; no drawing.

-- A display that tiles: a rectangle of these links into one screen,
-- rooted at its bottom-left building, of 32 pixels a tile inside a
-- frameSize frame, with no merged dimension past maxDisplayDimensions.
--
-- The translation: MergeBuffer, upstream's package-private holder of a
-- replaced root's old buffer and where it sat, is TileableLogicDisplay's
-- MergeBuffer, its buffer nil until the frame buffers land. The four
-- protected statics the linking walk shares are module fields, as
-- statics are. The 47 tile regions load with the atlas upstream, so
-- tileRegion stays nil, as every region does.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building's merged drawing over TileBitmask, and display (UI).
local Geometry = require("../../../arc/math/geom/Geometry")
local IntSet = require("../../../arc/struct/IntSet")
local LAccess = require("../../../logic/LAccess")
local LogicDisplay = require("./LogicDisplay")
local Building: any = require("../../../entities/Building")
local ObjectSet = require("../../../arc/struct/ObjectSet")
local Seq = require("../../../arc/struct/Seq")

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

local function notPorted(what: string): never
	error(`TileableLogicDisplay: not yet ported ({what})`, 3)
end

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

function TileableLogicDisplayBuild.display(_self: any, _table: any)
	notPorted("UI")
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

function TileableLogicDisplayBuild.draw(_self: any)
	notPorted("rendering")
end

function TileableLogicDisplayBuild.drawLongSeq(self: any, graphicsBuffer: any)
	if self:isRoot() then
		LogicDisplayBuild.drawLongSeq(self, graphicsBuffer)
	else
		self.rootDisplay:drawLongSeq(graphicsBuffer)
	end
end

function TileableLogicDisplayBuild.ensureBuffer(_self: any)
	notPorted("rendering")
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
