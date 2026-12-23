--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawWarmupRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A top region fading in with warmup, pulsing as it goes.
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawWarmupRegion = setmetatable({}, DrawBlock)
DrawWarmupRegion.__index = DrawWarmupRegion

export type DrawWarmupRegion = any

function DrawWarmupRegion.construct(self: DrawWarmupRegion)
	DrawBlock.construct(self)
	self.sinMag = f32(0.6)
	self.sinScl = 8
	self.color = Color.valueOf("ff9b59")
	self.region = nil
end

function DrawWarmupRegion.new(): DrawWarmupRegion
	local self = setmetatable({}, DrawWarmupRegion)
	DrawWarmupRegion.construct(self)
	return self
end

function DrawWarmupRegion.drawPlanBlock(_self: DrawWarmupRegion, _block: any, _plan: any, _list: any) end

function DrawWarmupRegion.load(self: DrawWarmupRegion, block: any)
	DrawBlock.load(self, block)
	self.region = Core.atlas:find(block.name .. "-top")
end

function DrawWarmupRegion.draw(self: DrawWarmupRegion, build: any)
	Draw.color(self.color)
	Draw.alpha(build:warmup() * (1 - self.sinMag) + Mathf.absin(Time.time, self.sinScl, self.sinMag) * build:warmup())
	Draw.rect(self.region, build.x, build.y)
	Draw.reset()
end

-- Whether x is a DrawWarmupRegion: its class, or a superclass of its class, is DrawWarmupRegion.
function DrawWarmupRegion.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawWarmupRegion then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawWarmupRegion
