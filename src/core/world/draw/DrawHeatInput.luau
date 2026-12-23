--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawHeatInput.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- The heated sides of a heat consumer, glowing by side heat.
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local HeatConsumer = require("../blocks/heat/HeatConsumer")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawHeatInput = setmetatable({}, DrawBlock)
DrawHeatInput.__index = DrawHeatInput

export type DrawHeatInput = any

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

function DrawHeatInput.load(self: DrawHeatInput, block: any)
	self.heat = Core.atlas:find(block.name .. self.suffix)
end

function DrawHeatInput.draw(self: DrawHeatInput, build: any)
	Draw.z(Layer.blockAdditive)
	if build[HeatConsumer] == true then
		local hc = build
		local side = hc:sideHeat()
		for i = 0, 3 do
			if side[i + 1] > 0 then
				Draw.blend(Blending.additive)
				Draw.color(
					self.heatColor,
					side[i + 1]
						/ hc:heatRequirement()
						* (self.heatColor.a * (1 - self.heatPulse + Mathf.absin(self.heatPulseScl, self.heatPulse)))
				)
				Draw.rect(self.heat, build.x, build.y, i * 90)
				Draw.blend()
				Draw.color()
			end
		end
	end
	Draw.z(Layer.block)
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
