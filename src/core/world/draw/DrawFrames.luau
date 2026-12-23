--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawFrames.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A flip-book of numbered frames, stepped or swung by total progress. icons reads the first frame, and fails before
-- load as Java's does.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")

local DrawFrames = setmetatable({}, DrawBlock)
DrawFrames.__index = DrawFrames

export type DrawFrames = any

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

function DrawFrames.draw(self: DrawFrames, build: any)
	Draw.rect(
		if self.sine
			then self.regions[Num.toInt(Mathf.absin(build:totalProgress(), self.interval, self.frames - 0.001)) + 1]
			else self.regions[Num.toInt(math.fmod((build:totalProgress() / self.interval), self.frames)) + 1],
		build.x,
		build.y
	)
end

function DrawFrames.icons(self: DrawFrames, _block: any): { any }
	return { self.regions[1] }
end

function DrawFrames.load(self: DrawFrames, block: any)
	self.regions = table.create(self.frames)
	for i = 0, self.frames - 1 do
		self.regions[i + 1] = Core.atlas:find(block.name .. "-frame" .. i)
	end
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
