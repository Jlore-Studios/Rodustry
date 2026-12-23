--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/NoiseEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Effect that renders noise layers over the camera view.
--
-- Core.assets isn't ported, so rendering one errors "not yet ported" until its texture (tex) is set.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Effect = require("../Effect")
local Num = require("../../java/Num")
local Texture = require("../../arc/graphics/Texture")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local NoiseEffect = setmetatable({}, Effect)
NoiseEffect.__index = NoiseEffect

export type NoiseEffect = any

function NoiseEffect.new(): NoiseEffect
	local self: any = setmetatable(Effect.new() :: any, NoiseEffect)
	-- noise effects must not be clipped: Float.MAX_VALUE
	self.clip = 3.4028234663852886e38

	self.noisePath = "sprites/distortAlpha.png"
	self.color = nil
	self.noiseScl = 1000
	self.opacity = f32(0.3)
	self.baseSpeed = f32(0.4)
	self.intensity = 1
	self.windX = 1
	self.windY = 0
	self.layers = 4
	self.layerSpeedMul = f32(-1.3)
	self.layerAlphaMul = f32(0.7)
	self.layerSclMul = f32(0.8)
	self.layerColorMul = f32(0.9)
	self.tex = nil
	return self
end

function NoiseEffect.renderContainer(self: NoiseEffect, e: any)
	if self.tex == nil then
		self.tex = Core.assets:getOrNull(self.noisePath, Texture)
	end
	if self.tex == nil then
		return
	end
	local col = Tmp.c2:set(if self.color ~= nil then self.color else e.color):mul(1, 1, 1, e:fout())
	NoiseEffect.drawNoiseLayers(
		self.tex,
		col,
		self.noiseScl,
		self.opacity,
		self.baseSpeed,
		self.intensity,
		self.windX,
		self.windY,
		self.layers,
		self.layerSpeedMul,
		self.layerAlphaMul,
		self.layerSclMul,
		self.layerColorMul
	)
	Draw.reset()
end

function NoiseEffect.drawNoiseLayers(
	noise: any,
	color: any,
	noisescl: number,
	opacity: number,
	baseSpeed: number,
	intensity: number,
	vwindx: number,
	vwindy: number,
	layers: number,
	layerSpeedM: number,
	layerAlphaM: number,
	layerSclM: number,
	layerColorM: number
)
	local sspeed = 1
	local sscl = 1
	local salpha = 1
	local offset = 0
	local col = Tmp.c1:set(color)
	for _ = 1, layers do
		NoiseEffect.drawNoise(
			noise,
			col,
			f32(noisescl * sscl),
			f32(salpha * opacity),
			f32(sspeed * baseSpeed),
			intensity,
			vwindx,
			vwindy,
			offset
		)
		sspeed = f32(sspeed * layerSpeedM)
		salpha = f32(salpha * layerAlphaM)
		sscl = f32(sscl * layerSclM)
		offset = f32(offset + f32(0.29))
		col:mul(layerColorM)
	end
end

function NoiseEffect.drawNoise(
	noise: any,
	color: any,
	noisescl: number,
	opacity: number,
	baseSpeed: number,
	intensity: number,
	vwindx: number,
	vwindy: number,
	offset: number
)
	Draw.alpha(opacity)
	Draw.tint(color)
	-- Each layer can be many times as fast as the last, so the scroll's float rounding shows.
	local speed = f32(baseSpeed * intensity)
	local windx = f32(vwindx * speed)
	local windy = f32(vwindy * speed)
	local scale = f32(1 / noisescl)
	local scroll = f32(f32(Time.time * scale) + offset)
	Tmp.tr1.texture = noise
	Core.camera:bounds(Tmp.r1)
	Tmp.tr1:set(
		f32(Tmp.r1.x * scale),
		f32(Tmp.r1.y * scale),
		f32(f32(Tmp.r1.x + Tmp.r1.width) * scale),
		f32(f32(Tmp.r1.y + Tmp.r1.height) * scale)
	)
	Tmp.tr1:scroll(f32(-windx * scroll), f32(-windy * scroll))
	Draw.rect(Tmp.tr1, Core.camera.position.x, Core.camera.position.y, Core.camera.width, -Core.camera.height)
end

return NoiseEffect
