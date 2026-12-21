--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawHeatOutput.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw and load need rendering and the atlas.

-- A heat producer's top and glow, by its heat fraction. DrawBlock's header covers what is partial.
-- Upstream has no icons here (its note says rotation concerns), so DrawBlock's empty icons stand.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawHeatOutput = setmetatable({}, DrawBlock)
DrawHeatOutput.__index = DrawHeatOutput

export type DrawHeatOutput = any

local function notPorted(what: string): never
	error(`DrawHeatOutput: not yet ported ({what})`, 3)
end

function DrawHeatOutput.construct(self: DrawHeatOutput, rotOffset: number?, drawGlow: boolean?)
	DrawBlock.construct(self)
	self.heat = nil
	self.glow = nil
	self.top1 = nil
	self.top2 = nil

	self.heatColor = Color.new(1, f32(0.22), f32(0.22), f32(0.8))
	self.heatPulse = f32(0.3)
	self.heatPulseScl = f32(10)
	self.glowMult = f32(1.2)

	self.rotOffset = 0
	self.drawGlow = true

	if rotOffset ~= nil then
		self.rotOffset = rotOffset
		self.drawGlow = drawGlow :: boolean
	end
end

function DrawHeatOutput.new(rotOffset: number?, drawGlow: boolean?): DrawHeatOutput
	local self = setmetatable({}, DrawHeatOutput)
	DrawHeatOutput.construct(self, rotOffset, drawGlow)
	return self
end

function DrawHeatOutput.draw(_self: DrawHeatOutput, _build: any)
	return notPorted("rendering")
end

function DrawHeatOutput.drawPlanBlock(_self: DrawHeatOutput, _block: any, _plan: any, _list: any)
	return notPorted("rendering")
end

function DrawHeatOutput.load(_self: DrawHeatOutput, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawHeatOutput: its class, or a superclass of its class, is DrawHeatOutput.
function DrawHeatOutput.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawHeatOutput then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawHeatOutput
