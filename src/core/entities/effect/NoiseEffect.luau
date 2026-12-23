--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/NoiseEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Effect that renders noise layers over the camera view.
--
-- Core.assets isn't ported, so rendering one errors "not yet ported" until its texture (tex) is set.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Effect = require("../Effect")
local Texture = require("../../arc/graphics/Texture")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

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
	self.opacity = 0.3
	self.baseSpeed = 0.4
	self.intensity = 1
	self.windX = 1
	self.windY = 0
	self.layers = 4
	self.layerSpeedMul = -1.3
	self.layerAlphaMul = 0.7
	self.layerSclMul = 0.8
	self.layerColorMul = 0.9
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
			noisescl * sscl,
			salpha * opacity,
			sspeed * baseSpeed,
			intensity,
			vwindx,
			vwindy,
			offset
		)
		sspeed *= layerSpeedM
		salpha *= layerAlphaM
		sscl *= layerSclM
		offset += 0.29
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
	local speed = baseSpeed * intensity
	local windx = vwindx * speed
	local windy = vwindy * speed
	local scale = 1 / noisescl
	local scroll = Time.time * scale + offset
	Tmp.tr1.texture = noise
	Core.camera:bounds(Tmp.r1)
	Tmp.tr1:set(
		Tmp.r1.x * scale,
		Tmp.r1.y * scale,
		(Tmp.r1.x + Tmp.r1.width) * scale,
		(Tmp.r1.y + Tmp.r1.height) * scale
	)
	Tmp.tr1:scroll(-windx * scroll, -windy * scroll)
	Draw.rect(Tmp.tr1, Core.camera.position.x, Core.camera.position.y, Core.camera.width, -Core.camera.height)
end

return NoiseEffect
