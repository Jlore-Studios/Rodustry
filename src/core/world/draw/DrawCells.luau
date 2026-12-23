--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawCells.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A liquid middle with cells drifting inside it while the block is warm.
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Drawf = require("../../graphics/Drawf")
local Fill = require("../../arc/graphics/g2d/Fill")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawCells = setmetatable({}, DrawBlock)
DrawCells.__index = DrawCells

export type DrawCells = any

function DrawCells.construct(self: DrawCells)
	DrawBlock.construct(self)
	self.middle = nil
	self.color = Color.white:cpy()
	self.particleColorFrom = Color.black:cpy()
	self.particleColorTo = Color.black:cpy()
	self.particles = 12
	self.range = 4
	self.recurrence = 2
	self.radius = f32(1.8)
	self.lifetime = f32(60 * 3)
end

function DrawCells.new(): DrawCells
	local self = setmetatable({}, DrawCells)
	DrawCells.construct(self)
	return self
end

function DrawCells.draw(self: DrawCells, build: any)
	Drawf.liquid(self.middle, build.x, build.y, build:warmup(), self.color)
	if build:warmup() > f32(0.001) then
		DrawBlock.rand:setSeed(build.id)
		for _ = 0, self.particles - 1 do
			local offset = f32(DrawBlock.rand:nextFloat() * 999999)
			local x = DrawBlock.rand:range(self.range)
			local y = DrawBlock.rand:range(self.range)
			local fin = 1 - math.fmod(f32(f32(Time.time + offset) / self.lifetime), self.recurrence)
			local ca = DrawBlock.rand:random(f32(0.1), 1)
			local fslope = Mathf.slope(fin)
			if fin > 0 then
				Draw.color(self.particleColorFrom, self.particleColorTo, ca)
				Draw.alpha(build:warmup())
				Fill.circle(build.x + x, build.y + y, fslope * self.radius)
			end
		end
	end
	Draw.color()
end

function DrawCells.load(self: DrawCells, block: any)
	self.middle = Core.atlas:find(block.name .. "-middle")
end

-- Whether x is a DrawCells: its class, or a superclass of its class, is DrawCells.
function DrawCells.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawCells then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawCells
