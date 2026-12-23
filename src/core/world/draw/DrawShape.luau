--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawShape.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- One filled polygon turning with total progress.
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Fill = require("../../arc/graphics/g2d/Fill")
local Pal = require("../../graphics/Pal")

local DrawShape = setmetatable({}, DrawBlock)
DrawShape.__index = DrawShape

export type DrawShape = any

function DrawShape.construct(self: DrawShape)
	DrawBlock.construct(self)
	self.color = Pal.accent:cpy()
	self.sides = 4
	self.radius = 2
	self.timeScl = 1
	self.layer = -1
	self.x = 0
	self.y = 0
	self.useWarmupRadius = false
end

function DrawShape.new(): DrawShape
	local self = setmetatable({}, DrawShape)
	DrawShape.construct(self)
	return self
end

function DrawShape.draw(self: DrawShape, build: any)
	local pz = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	Draw.color(self.color)
	Fill.poly(
		build.x + self.x,
		build.y + self.y,
		self.sides,
		if self.useWarmupRadius then self.radius * build:warmup() else self.radius,
		build:totalProgress() * self.timeScl
	)
	Draw.reset()
	Draw.z(pz)
end

-- Whether x is a DrawShape: its class, or a superclass of its class, is DrawShape.
function DrawShape.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawShape then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawShape
