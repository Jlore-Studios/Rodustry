--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawGlowRegion.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; the four constructors are one, told apart by their argument.

-- A pulsing additive glow over one region. DrawBlock's header covers what is partial: draw's warmup
-- guard is live, and past it the drawing errors on rendering. A number argument is the layer
-- constructor, a boolean the rotate one and a string the suffix one, as Java's overloads split them.
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawGlowRegion = setmetatable({}, DrawBlock)
DrawGlowRegion.__index = DrawGlowRegion

export type DrawGlowRegion = any

local function notPorted(what: string): never
	error(`DrawGlowRegion: not yet ported ({what})`, 3)
end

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

function DrawGlowRegion.draw(_self: DrawGlowRegion, build: any)
	if build:warmup() <= f32(0.001) then
		return
	end
	return notPorted("rendering")
end

function DrawGlowRegion.load(_self: DrawGlowRegion, _block: any)
	return notPorted("Core.atlas")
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
