--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawFlame.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; load errors at the atlas past emitLight.

-- A pulsing flame over the block's top region, with its light. DrawBlock's header covers what is partial:
-- load sets emitLight, then errors on Core.atlas before lightClipSize grows, as Java's order leaves it.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawFlame = setmetatable({}, DrawBlock)
DrawFlame.__index = DrawFlame

export type DrawFlame = any

local function notPorted(what: string): never
	error(`DrawFlame: not yet ported ({what})`, 3)
end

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

function DrawFlame.load(_self: DrawFlame, block: any)
	block.emitLight = true
	return notPorted("Core.atlas")
end

function DrawFlame.draw(_self: DrawFlame, _build: any)
	return notPorted("rendering")
end

function DrawFlame.drawLight(_self: DrawFlame, _build: any)
	return notPorted("rendering")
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
