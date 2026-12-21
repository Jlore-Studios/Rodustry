--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawBlurSpin.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and icons; draw and load need rendering and the atlas.

-- A spinning region that swaps to its blurred twin past a warmup threshold. DrawBlock's header covers
-- what is partial.
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawBlurSpin = setmetatable({}, DrawBlock)
DrawBlurSpin.__index = DrawBlurSpin

export type DrawBlurSpin = any

local function notPorted(what: string): never
	error(`DrawBlurSpin: not yet ported ({what})`, 3)
end

function DrawBlurSpin.construct(self: DrawBlurSpin, suffix: string?, speed: number?)
	DrawBlock.construct(self)
	self.region = nil
	self.blurRegion = nil
	self.suffix = ""
	self.rotateSpeed = 1
	self.x = 0
	self.y = 0
	self.blurThresh = f32(0.7)

	if suffix ~= nil then
		self.suffix = suffix
		self.rotateSpeed = f32(speed :: number)
	end
end

function DrawBlurSpin.new(suffix: string?, speed: number?): DrawBlurSpin
	local self = setmetatable({}, DrawBlurSpin)
	DrawBlurSpin.construct(self, suffix, speed)
	return self
end

function DrawBlurSpin.draw(_self: DrawBlurSpin, _build: any)
	return notPorted("rendering")
end

function DrawBlurSpin.icons(self: DrawBlurSpin, _block: any): { any }
	return { self.region }
end

function DrawBlurSpin.load(_self: DrawBlurSpin, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawBlurSpin: its class, or a superclass of its class, is DrawBlurSpin.
function DrawBlurSpin.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawBlurSpin then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawBlurSpin
