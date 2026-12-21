--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/TileableLogicDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and MergeBuffer; no building, linking or drawing.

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
--   - The building: TileableLogicDisplayBuild, upstream's inner class,
--     comes with the buildings, and with it linkDisplays, which walks
--     a group's proximities, and the merged drawing over TileBitmask.
local IntSet = require("../../../arc/struct/IntSet")
local LogicDisplay = require("./LogicDisplay")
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

function TileableLogicDisplay.linkDisplays(_start: any)
	notPorted("buildings")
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
