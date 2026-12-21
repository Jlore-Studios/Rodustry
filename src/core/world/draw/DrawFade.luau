--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawFade.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw and load need rendering and the atlas.

-- A top region breathing in and out with progress. DrawBlock's header covers what is partial.
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawFade = setmetatable({}, DrawBlock)
DrawFade.__index = DrawFade

export type DrawFade = any

local function notPorted(what: string): never
	error(`DrawFade: not yet ported ({what})`, 3)
end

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

function DrawFade.draw(_self: DrawFade, _build: any)
	return notPorted("rendering")
end

function DrawFade.load(_self: DrawFade, _block: any)
	return notPorted("Core.atlas")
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
