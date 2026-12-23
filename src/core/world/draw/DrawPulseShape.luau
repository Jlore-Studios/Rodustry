--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPulseShape.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- A square or diamond outline pulsing outward over the block.
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Geometry = require("../../arc/math/geom/Geometry")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local f32 = Num.f32

local DrawPulseShape = setmetatable({}, DrawBlock)
DrawPulseShape.__index = DrawPulseShape

export type DrawPulseShape = any

function DrawPulseShape.construct(self: DrawPulseShape, square: boolean?)
	DrawBlock.construct(self)
	self.color = Pal.accent:cpy()
	self.stroke = 2
	self.timeScl = 100
	self.minStroke = f32(0.2)
	self.x = 0
	self.y = 0
	self.radiusScl = 1
	self.layer = -1
	self.square = true

	if square ~= nil then
		self.square = square
	end
end

function DrawPulseShape.new(square: boolean?): DrawPulseShape
	local self = setmetatable({}, DrawPulseShape)
	DrawPulseShape.construct(self, square)
	return self
end

function DrawPulseShape.draw(self: DrawPulseShape, build: any)
	local pz = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	local f = 1 - math.fmod((f32(Time.time / self.timeScl)), 1)
	local rad = build.block.size * Vars.tilesize / 2 * self.radiusScl
	Draw.color(self.color)
	Lines.stroke((self.stroke * f + self.minStroke) * build:warmup())
	if self.square then
		Lines.square(build.x + self.x, build.y + self.y, Num.min(1 + (1 - f) * rad, rad))
	else
		local r = Num.max(0, Mathf.clamp(2 - f * 2) * rad - f - f32(0.2))
		local w = Mathf.clamp(0.5 - f) * rad * 2
		Lines.beginLine()
		for i = 0, 3 do
			Lines.linePoint(
				build.x + self.x + Geometry.d4(i).x * r + Geometry.d4(i).y * w,
				build.y + self.y + Geometry.d4(i).y * r - Geometry.d4(i).x * w
			)
			if f < 0.5 then
				Lines.linePoint(
					build.x + self.x + Geometry.d4(i).x * r - Geometry.d4(i).y * w,
					build.y + self.y + Geometry.d4(i).y * r + Geometry.d4(i).x * w
				)
			end
		end
		Lines.endLine(true)
	end
	Draw.reset()
	Draw.z(pz)
end

-- Whether x is a DrawPulseShape: its class, or a superclass of its class, is DrawPulseShape.
function DrawPulseShape.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPulseShape then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPulseShape
