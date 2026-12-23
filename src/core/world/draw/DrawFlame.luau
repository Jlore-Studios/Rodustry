--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawFlame.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- A pulsing flame over the block's top region, with its light.
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Drawf = require("../../graphics/Drawf")
local Fill = require("../../arc/graphics/g2d/Fill")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawFlame = setmetatable({}, DrawBlock)
DrawFlame.__index = DrawFlame

export type DrawFlame = any

function DrawFlame.construct(self: DrawFlame, flameColor: any?)
	DrawBlock.construct(self)
	self.flameColor = Color.valueOf("ffc999")
	self.top = nil
	self.lightRadius = f32(60)
	self.lightAlpha = f32(0.65)
	self.lightSinScl = f32(10)
	self.lightSinMag = 5
	self.flameRadius = 3
	self.flameRadiusIn = f32(1.9)
	self.flameRadiusScl = 5
	self.flameRadiusMag = 2
	self.flameRadiusInMag = 1
	self.flameX = 0
	self.flameY = 0

	if flameColor ~= nil then
		self.flameColor = flameColor
	end
end

function DrawFlame.new(flameColor: any?): DrawFlame
	local self = setmetatable({}, DrawFlame)
	DrawFlame.construct(self, flameColor)
	return self
end

function DrawFlame.load(self: DrawFlame, block: any)
	block.emitLight = true
	self.top = Core.atlas:find(block.name .. "-top")
	block.lightClipSize = Num.max(block.lightClipSize, (self.lightRadius + self.lightSinMag) * 2 * block.size)
end

function DrawFlame.draw(self: DrawFlame, build: any)
	if build:warmup() > 0 and self.flameColor.a > f32(0.001) then
		local g = f32(0.3)
		local r = f32(0.06)
		local cr = Mathf.random(f32(0.1))
		Draw.z(Layer.block + 0.01)
		Draw.alpha(build:warmup())
		Draw.rect(self.top, build.x, build.y)
		Draw.alpha(((1 - g) + Mathf.absin(Time.time, 8, g) + Mathf.random(r) - r) * build:warmup())
		Draw.tint(self.flameColor)
		Fill.circle(
			build.x + self.flameX,
			build.y + self.flameY,
			self.flameRadius + Mathf.absin(Time.time, self.flameRadiusScl, self.flameRadiusMag) + cr
		)
		Draw.color(1, 1, 1, build:warmup())
		Fill.circle(
			build.x + self.flameX,
			build.y + self.flameY,
			self.flameRadiusIn + Mathf.absin(Time.time, self.flameRadiusScl, self.flameRadiusInMag) + cr
		)
		Draw.color()
	end
end

function DrawFlame.drawLight(self: DrawFlame, build: any)
	Drawf.light(
		build.x + self.flameX,
		build.y + self.flameY,
		(self.lightRadius + Mathf.absin(self.lightSinScl, self.lightSinMag)) * build:warmup() * build.block.size,
		self.flameColor,
		self.lightAlpha
	)
end

-- Whether x is a DrawFlame: its class, or a superclass of its class, is DrawFlame.
function DrawFlame.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawFlame then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawFlame
