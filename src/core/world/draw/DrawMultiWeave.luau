--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawMultiWeave.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- Two copies of a weave region turning against each other, with a pulsing additive glow pair.
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawMultiWeave = setmetatable({}, DrawBlock)
DrawMultiWeave.__index = DrawMultiWeave

export type DrawMultiWeave = any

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

function DrawMultiWeave.draw(self: DrawMultiWeave, build: any)
	Draw.color(self.weaveColor)
	if self.fadeWeave then
		Draw.alpha(build:warmup())
	end
	Draw.rect(self.weave, build.x, build.y, build:totalProgress() * self.rotateSpeed)
	Draw.rect(self.weave, build.x, build.y, build:totalProgress() * self.rotateSpeed * self.rotateSpeed2)
	Draw.blend(Blending.additive)
	Draw.color(
		self.glowColor,
		build:warmup() * (self.glowColor.a * (1 - self.pulse + Mathf.absin(self.pulseScl, self.pulse)))
	)
	Draw.rect(self.glow, build.x, build.y, build:totalProgress() * self.rotateSpeed)
	Draw.rect(self.glow, build.x, build.y, build:totalProgress() * self.rotateSpeed * self.rotateSpeed2)
	Draw.blend()
	Draw.reset()
end

function DrawMultiWeave.icons(self: DrawMultiWeave, _block: any): { any }
	return if self.fadeWeave then {} else { self.weave }
end

function DrawMultiWeave.load(self: DrawMultiWeave, block: any)
	self.weave = Core.atlas:find(block.name .. "-weave")
	self.glow = Core.atlas:find(block.name .. "-weave-glow")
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
