--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawMultiWeave.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and icons; draw and load need rendering and the atlas.

-- Two copies of a weave region turning against each other, with a pulsing additive glow pair.
-- DrawBlock's header covers what is partial.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawMultiWeave = setmetatable({}, DrawBlock)
DrawMultiWeave.__index = DrawMultiWeave

export type DrawMultiWeave = any

local function notPorted(what: string): never
	error(`DrawMultiWeave: not yet ported ({what})`, 3)
end

function DrawMultiWeave.construct(self: DrawMultiWeave)
	DrawBlock.construct(self)
	self.weave = nil
	self.glow = nil
	self.rotateSpeed = 1
	self.rotateSpeed2 = f32(-0.9)
	self.fadeWeave = false
	self.glowColor = Color.new(1, f32(0.4), f32(0.4), f32(0.8))
	self.weaveColor = Color.white:cpy()
	self.pulse = f32(0.3)
	self.pulseScl = 10
end

function DrawMultiWeave.new(): DrawMultiWeave
	local self = setmetatable({}, DrawMultiWeave)
	DrawMultiWeave.construct(self)
	return self
end

function DrawMultiWeave.draw(_self: DrawMultiWeave, _build: any)
	return notPorted("rendering")
end

function DrawMultiWeave.icons(self: DrawMultiWeave, _block: any): { any }
	return if self.fadeWeave then {} else { self.weave }
end

function DrawMultiWeave.load(_self: DrawMultiWeave, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawMultiWeave: its class, or a superclass of its class, is DrawMultiWeave.
function DrawMultiWeave.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawMultiWeave then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawMultiWeave
