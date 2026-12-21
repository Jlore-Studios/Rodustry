--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawFrames.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and icons; draw and load need rendering and the atlas.

-- A flip-book of numbered frames, stepped or swung by total progress. DrawBlock's header covers what
-- is partial. icons reads the first frame, as Java's does (and fails as Java's does before load).
local DrawBlock = require("./DrawBlock")

local DrawFrames = setmetatable({}, DrawBlock)
DrawFrames.__index = DrawFrames

export type DrawFrames = any

local function notPorted(what: string): never
	error(`DrawFrames: not yet ported ({what})`, 3)
end

function DrawFrames.construct(self: DrawFrames)
	DrawBlock.construct(self)
	-- Number of frames to draw.
	self.frames = 3
	-- Ticks between frames.
	self.interval = 5
	-- If true, frames alternate back and forth in a sine wave.
	self.sine = true
	self.regions = nil
end

function DrawFrames.new(): DrawFrames
	local self = setmetatable({}, DrawFrames)
	DrawFrames.construct(self)
	return self
end

function DrawFrames.draw(_self: DrawFrames, _build: any)
	return notPorted("rendering")
end

function DrawFrames.icons(self: DrawFrames, _block: any): { any }
	return { self.regions[1] }
end

function DrawFrames.load(_self: DrawFrames, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawFrames: its class, or a superclass of its class, is DrawFrames.
function DrawFrames.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawFrames then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawFrames
