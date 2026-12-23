--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/WaveEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Effect that renders a basic shockwave.
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Effect = require("../Effect")
local Interp = require("../../arc/math/Interp")
local Lines = require("../../arc/graphics/g2d/Lines")
local Num = require("../../java/Num")

local WaveEffect = setmetatable({}, Effect)
WaveEffect.__index = WaveEffect

export type WaveEffect = any

function WaveEffect.new(): WaveEffect
	local self: any = setmetatable(Effect.new() :: any, WaveEffect)
	self.colorFrom = Color.new(Color.white)
	self.colorTo = Color.new(Color.white)
	self.lightColor = nil
	self.sizeFrom = 0
	self.sizeTo = 100
	self.lightScl = 3
	self.lightOpacity = Num.f32(0.8)
	self.sides = -1
	self.rotation = 0
	self.strokeFrom = 2
	self.strokeTo = 0
	self.interp = Interp.linear
	self.lightInterp = Interp.reverse
	self.offsetX = 0
	self.offsetY = 0
	return self
end

function WaveEffect.init(self: WaveEffect)
	self.clip =
		Num.max(self.clip, Num.f32(Num.max(self.sizeFrom, self.sizeTo) + Num.max(self.strokeFrom, self.strokeTo)))
end

function WaveEffect.renderContainer(self: WaveEffect, e: any)
	local fin = e:fin()
	local ifin = e:finInterp(self.interp)
	local ox = e.x + Angles.trnsx(e.rotation, self.offsetX, self.offsetY)
	local oy = e.y + Angles.trnsy(e.rotation, self.offsetX, self.offsetY)

	Draw.color(self.colorFrom, self.colorTo, ifin)
	Lines.stroke(Interp.apply(self.interp, self.strokeFrom, self.strokeTo, fin))

	local rad = Interp.apply(self.interp, self.sizeFrom, self.sizeTo, fin)
	Lines.poly(
		ox,
		oy,
		if self.sides <= 0 then Lines.circleVertices(rad) else self.sides,
		rad,
		self.rotation + e.rotation
	)

	Drawf.light(
		ox,
		oy,
		rad * self.lightScl,
		if self.lightColor == nil then Draw.getColor() else self.lightColor,
		Num.f32(self.lightOpacity * e:finInterp(self.lightInterp))
	)
end

return WaveEffect
