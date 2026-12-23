--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/TriangleEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Creates a triangle with heavily customizable parameters.
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Effect = require("../Effect")
local Interp = require("../../arc/math/Interp")
local Mathf = require("../../arc/math/Mathf")
local Vec2 = require("../../arc/math/geom/Vec2")
local Num = require("../../java/Num")

local TriangleEffect = setmetatable({}, Effect)
TriangleEffect.__index = TriangleEffect

export type TriangleEffect = any

function TriangleEffect.new(): TriangleEffect
	local self: any = setmetatable(Effect.new() :: any, TriangleEffect)
	-- Triangle color.
	self.colorFrom = Color.new(Color.white)
	self.colorTo = Color.new(Color.white)
	-- Gives the effect flipping compatability like casing effects.
	self.flippable = false
	-- Triangle position interpolation. Also used as a fallback.
	self.interp = Interp.linear
	-- Width interpolation. Nil to use interp.
	self.widthInterp = nil
	-- Height interpolation. Nil to use interp.
	self.heightInterp = nil
	-- Triangle color interpolation. Nil to use interp.
	self.colorInterp = nil
	-- Controls the starting and ending positions of the triangle.
	self.startX = 0
	self.startY = 0
	self.endX = 0
	self.endY = 0
	-- Triangle light properties.
	self.lightScl = 8
	self.lightOpacityFrom = Num.f32(0.6)
	self.lightOpacityTo = 0
	-- Color of the light the triangle emits.
	self.lightColor = nil

	-- Controls the initial and final positions of each point on the triangle.
	self.widthFrom = 4
	self.widthTo = 0
	self.heightFrom = 4
	self.heightTo = 4
	-- Whether the rotation adds with the parent
	self.useRotation = true
	-- Spin in degrees/tick.
	self.spin = 0
	-- Rotation offset.
	self.offset = 0
	return self
end

function TriangleEffect.init(self: TriangleEffect)
	if self.widthInterp == nil then
		self.widthInterp = self.interp
	end
	if self.heightInterp == nil then
		self.heightInterp = self.interp
	end
	if self.colorInterp == nil then
		self.colorInterp = self.interp
	end
end

function TriangleEffect.renderContainer(self: TriangleEffect, e: any)
	local realRotation = if self.useRotation
		then if self.flippable then math.abs(e.rotation) else e.rotation
		else self.baseRotation
	local rawfin = e:fin()
	local colFin = e:finInterp(self.interp)
	local width = Interp.apply(self.widthInterp, self.widthFrom, self.widthTo, Mathf.curve(rawfin, 0, 1))
	local height = Interp.apply(self.heightInterp, self.heightFrom, self.heightTo, Mathf.curve(rawfin, 0, 1))
	local lightOpac =
		Interp.apply(self.colorInterp, self.lightOpacityFrom, self.lightOpacityTo, Mathf.curve(rawfin, 0, 1))

	local cx = Interp.apply(self.interp, self.startX, self.endX, Mathf.curve(rawfin, 0, 1))
	local cy = Interp.apply(self.interp, self.startY, self.endY, Mathf.curve(rawfin, 0, 1))
	local pos = Vec2.new(cx, cy)
	pos:rotate(realRotation)

	Draw.color(self.colorFrom, self.colorTo, colFin)
	local lightColor = if self.lightColor == nil then Draw.getColor() else self.lightColor

	Drawf.tri(pos.x + e.x, pos.y + e.y, width, height, realRotation + self.offset + e.time * self.spin)
	Drawf.light(pos.x + e.x, pos.y + e.y, self.lightScl, lightColor, Num.f32(lightOpac * Draw.getColorAlpha()))
end

return TriangleEffect
