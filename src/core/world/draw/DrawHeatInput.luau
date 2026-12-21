--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawHeatInput.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the empty plan; draw and load need rendering and the atlas.

-- The heated sides of a heat consumer, glowing by side heat. DrawBlock's header covers what is partial.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawHeatInput = setmetatable({}, DrawBlock)
DrawHeatInput.__index = DrawHeatInput

export type DrawHeatInput = any

local function notPorted(what: string): never
	error(`DrawHeatInput: not yet ported ({what})`, 3)
end

function DrawHeatInput.construct(self: DrawHeatInput, suffix: string?)
	DrawBlock.construct(self)
	self.suffix = "-heat"
	self.heatColor = Color.new(1, f32(0.22), f32(0.22), f32(0.8))
	self.heatPulse = f32(0.3)
	self.heatPulseScl = f32(10)

	self.heat = nil

	if suffix ~= nil then
		self.suffix = suffix
	end
end

function DrawHeatInput.new(suffix: string?): DrawHeatInput
	local self = setmetatable({}, DrawHeatInput)
	DrawHeatInput.construct(self, suffix)
	return self
end

function DrawHeatInput.drawPlanBlock(_self: DrawHeatInput, _block: any, _plan: any, _list: any) end

function DrawHeatInput.draw(_self: DrawHeatInput, _build: any)
	return notPorted("rendering")
end

function DrawHeatInput.load(_self: DrawHeatInput, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawHeatInput: its class, or a superclass of its class, is DrawHeatInput.
function DrawHeatInput.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawHeatInput then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawHeatInput
