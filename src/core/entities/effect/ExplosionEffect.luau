--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/ExplosionEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A ring, smoke and sparks.
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Effect = require("../Effect")
local Fill = require("../../arc/graphics/g2d/Fill")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Pal = require("../../graphics/Pal")

local ExplosionEffect = setmetatable({}, Effect)
ExplosionEffect.__index = ExplosionEffect

export type ExplosionEffect = any

function ExplosionEffect.new(): ExplosionEffect
	local self: any = setmetatable(Effect.new() :: any, ExplosionEffect)
	self.waveColor = Pal.missileYellow
	self.smokeColor = Color.gray
	self.sparkColor = Pal.missileYellowBack
	self.waveLife = 6
	self.waveStroke = 3
	self.waveRad = 15
	self.waveRadBase = 2
	self.sparkStroke = 1
	self.sparkRad = 23
	self.sparkLen = 3
	self.smokeSize = 4
	self.smokeSizeBase = 0.5
	self.smokeRad = 23
	self.smokes = 5
	self.sparks = 4

	self.clip = 100
	self.lifetime = 22

	self.renderer = function(e: any)
		Draw.color(self.waveColor)

		e:scaled(self.waveLife, function(i: any)
			Lines.stroke(self.waveStroke * i:fout())
			Lines.circle(e.x, e.y, self.waveRadBase + i:fin() * self.waveRad)
		end)

		Draw.color(self.smokeColor)

		if self.smokeSize > 0 then
			Angles.randLenVectors(e.id, self.smokes, 2 + self.smokeRad * e:finpow(), function(x: number, y: number)
				Fill.circle(e.x + x, e.y + y, e:fout() * self.smokeSize + self.smokeSizeBase)
			end)
		end

		Draw.color(self.sparkColor)
		Lines.stroke(e:fout() * self.sparkStroke)

		Angles.randLenVectors(e.id + 1, self.sparks, 1 + self.sparkRad * e:finpow(), function(x: number, y: number)
			Lines.lineAngle(e.x + x, e.y + y, Mathf.angle(x, y), 1 + e:fout() * self.sparkLen)
			Drawf.light(e.x + x, e.y + y, e:fout() * self.sparkLen * 4, self.sparkColor, 0.7)
		end)
	end
	return self
end

return ExplosionEffect
