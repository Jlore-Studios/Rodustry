--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/FlarePart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering.

-- A spinning star flare of triangles in two colors. Partial: draw errors on rendering. Its load does
-- nothing upstream, as here.
local Color = require("../../arc/graphics/Color")
local DrawPart = require("./DrawPart")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")

local f32 = Num.f32
local PartProgress = DrawPart.PartProgress

local FlarePart = setmetatable({}, DrawPart)
FlarePart.__index = FlarePart

export type FlarePart = any

local function notPorted(what: string): never
	error(`FlarePart: not yet ported ({what})`, 3)
end

function FlarePart.construct(self: FlarePart)
	DrawPart.construct(self)
	self.sides = 4
	self.radius = 100
	self.radiusTo = -1
	self.stroke = 6
	self.innerScl = f32(0.5)
	self.innerRadScl = f32(0.33)
	self.x = 0
	self.y = 0
	self.rotation = 0
	self.rotMove = 0
	self.spinSpeed = 0
	self.followRotation = false
	self.color1 = Pal.techBlue
	self.color2 = Color.white
	self.clampProgress = true
	self.progress = PartProgress.warmup
	self.layer = Layer.effect
end

function FlarePart.new(): FlarePart
	local self = setmetatable({}, FlarePart)
	FlarePart.construct(self)
	return self
end

function FlarePart.draw(_self: FlarePart, _params: any)
	return notPorted("rendering")
end

function FlarePart.load(_self: FlarePart, _name: string) end

-- Whether x is a FlarePart: its class, or a superclass of its class, is FlarePart.
function FlarePart.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == FlarePart then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return FlarePart
