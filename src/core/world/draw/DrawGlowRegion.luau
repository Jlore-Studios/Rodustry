--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawGlowRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the four constructors are one, told apart by their argument.

-- A pulsing additive glow over one region. A number argument is the layer constructor, a boolean the rotate one and a
-- string the suffix one, as Java's overloads split them.
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawGlowRegion = setmetatable({}, DrawBlock)
DrawGlowRegion.__index = DrawGlowRegion

export type DrawGlowRegion = any

function DrawGlowRegion.construct(self: DrawGlowRegion, arg: any?)
	DrawBlock.construct(self)
	self.blending = Blending.additive
	self.suffix = "-glow"
	self.alpha = f32(0.9)
	self.glowScale = 10
	self.glowIntensity = f32(0.5)
	self.rotateSpeed = 0
	self.layer = Layer.blockAdditive
	self.rotate = false
	self.color = Color.red:cpy()
	self.region = nil

	if type(arg) == "number" then
		self.layer = f32(arg)
	elseif type(arg) == "boolean" then
		self.rotate = arg
	elseif type(arg) == "string" then
		self.suffix = arg
	end
end

function DrawGlowRegion.new(arg: any?): DrawGlowRegion
	local self = setmetatable({}, DrawGlowRegion)
	DrawGlowRegion.construct(self, arg)
	return self
end

function DrawGlowRegion.draw(self: DrawGlowRegion, build: any)
	if build:warmup() <= f32(0.001) then
		return
	end
	local z = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	Draw.blend(self.blending)
	Draw.color(self.color)
	Draw.alpha(
		(Mathf.absin(build:totalProgress(), self.glowScale, self.alpha) * self.glowIntensity + 1 - self.glowIntensity)
			* build:warmup()
			* self.alpha
	)
	Draw.rect(
		self.region,
		build.x,
		build.y,
		build:totalProgress() * self.rotateSpeed + (if self.rotate then build:rotdeg() else 0)
	)
	Draw.reset()
	Draw.blend()
	Draw.z(z)
end

function DrawGlowRegion.load(self: DrawGlowRegion, block: any)
	self.region = Core.atlas:find(block.name .. self.suffix)
end

-- Whether x is a DrawGlowRegion: its class, or a superclass of its class, is DrawGlowRegion.
function DrawGlowRegion.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawGlowRegion then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawGlowRegion
