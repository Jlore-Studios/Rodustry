--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawWarmupRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the empty plan; draw and load need rendering and the atlas.

-- A top region fading in with warmup, pulsing as it goes. DrawBlock's header covers what is partial.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawWarmupRegion = setmetatable({}, DrawBlock)
DrawWarmupRegion.__index = DrawWarmupRegion

export type DrawWarmupRegion = any

local function notPorted(what: string): never
	error(`DrawWarmupRegion: not yet ported ({what})`, 3)
end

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

function DrawWarmupRegion.draw(_self: DrawWarmupRegion, _build: any)
	return notPorted("rendering")
end

function DrawWarmupRegion.load(self: DrawWarmupRegion, block: any)
	DrawBlock.load(self, block)
	return notPorted("Core.atlas")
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
