--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawFade.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A top region breathing in and out with progress.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawFade = setmetatable({}, DrawBlock)
DrawFade.__index = DrawFade

export type DrawFade = any

function DrawFade.construct(self: DrawFade)
	DrawBlock.construct(self)
	self.suffix = "-top"
	self.alpha = f32(0.6)
	self.scale = 3
	self.x = 0
	self.y = 0
	self.region = nil
end

function DrawFade.new(): DrawFade
	local self = setmetatable({}, DrawFade)
	DrawFade.construct(self)
	return self
end

function DrawFade.draw(self: DrawFade, build: any)
	Draw.alpha(Mathf.absin(build:totalProgress(), self.scale, self.alpha) * build:warmup())
	Draw.rect(self.region, build.x + self.x, build.y + self.y)
	Draw.reset()
end

function DrawFade.load(self: DrawFade, block: any)
	self.region = Core.atlas:find(block.name .. self.suffix)
end

-- Whether x is a DrawFade: its class, or a superclass of its class, is DrawFade.
function DrawFade.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawFade then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawFade
