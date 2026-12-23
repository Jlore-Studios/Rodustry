--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawHeatOutput.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- A heat producer's top and glow, by its heat fraction. Upstream has no icons here (its note says rotation concerns),
-- so DrawBlock's empty icons stand.
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local HeatBlock = require("../blocks/heat/HeatBlock")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local found = DrawBlock.found

local DrawHeatOutput = setmetatable({}, DrawBlock)
DrawHeatOutput.__index = DrawHeatOutput

export type DrawHeatOutput = any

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

function DrawHeatOutput.draw(self: DrawHeatOutput, build: any)
	local rotdeg = (build.rotation + self.rotOffset) * 90
	Draw.rect(
		if Mathf.modInt(build.rotation + self.rotOffset, 4) > 1 then self.top2 else self.top1,
		build.x,
		build.y,
		rotdeg
	)
	if build[HeatBlock] == true and build:heat() > 0 then
		local heater = build
		Draw.z(Layer.blockAdditive)
		Draw.blend(Blending.additive)
		Draw.color(
			self.heatColor,
			heater:heatFrac()
				* (self.heatColor.a * (1 - self.heatPulse + Mathf.absin(self.heatPulseScl, self.heatPulse)))
		)
		if found(self.heat) then
			Draw.rect(self.heat, build.x, build.y, rotdeg)
		end
		Draw.color(Draw.getColor():mul(self.glowMult))
		if self.drawGlow and found(self.glow) then
			Draw.rect(self.glow, build.x, build.y)
		end
		Draw.blend()
		Draw.color()
	end
end

function DrawHeatOutput.drawPlanBlock(self: DrawHeatOutput, _block: any, plan: any, _list: any)
	Draw.rect(
		if Mathf.modInt(plan.rotation + self.rotOffset, 4) > 1 then self.top2 else self.top1,
		plan:drawx(),
		plan:drawy(),
		(plan.rotation + self.rotOffset) * 90
	)
end

function DrawHeatOutput.load(self: DrawHeatOutput, block: any)
	self.heat = Core.atlas:find(block.name .. "-heat")
	self.glow = Core.atlas:find(block.name .. "-glow")
	self.top1 = Core.atlas:find(block.name .. "-top1")
	self.top2 = Core.atlas:find(block.name .. "-top2")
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
