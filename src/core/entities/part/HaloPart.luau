--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/HaloPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering.

-- A ring of small shapes or triangles turning around the part's center. Partial: draw errors on
-- rendering. Its load does nothing upstream, as here.
local Color = require("../../arc/graphics/Color")
local DrawPart = require("./DrawPart")

local PartProgress = DrawPart.PartProgress

local HaloPart = setmetatable({}, DrawPart)
HaloPart.__index = HaloPart

export type HaloPart = any

local function notPorted(what: string): never
	error(`HaloPart: not yet ported ({what})`, 3)
end

function HaloPart.construct(self: HaloPart)
	DrawPart.construct(self)
	self.hollow = false
	self.tri = false
	self.shapes = 3
	self.sides = 3
	self.radius = 3
	self.radiusTo = -1
	self.stroke = 1
	self.strokeTo = -1
	self.triLength = 1
	self.triLengthTo = -1
	self.haloRadius = 10
	self.haloRadiusTo = -1
	self.x = 0
	self.y = 0
	self.shapeRotation = 0
	self.moveX = 0
	self.moveY = 0
	self.shapeMoveRot = 0
	self.haloRotateSpeed = 0
	self.haloRotation = 0
	self.rotateSpeed = 0
	self.color = Color.white
	self.colorTo = nil
	self.mirror = false
	self.clampProgress = true
	self.progress = PartProgress.warmup
	self.layer = -1
	self.layerOffset = 0
end

function HaloPart.new(): HaloPart
	local self = setmetatable({}, HaloPart)
	HaloPart.construct(self)
	return self
end

function HaloPart.draw(_self: HaloPart, _params: any)
	return notPorted("rendering")
end

function HaloPart.load(_self: HaloPart, _name: string) end

-- Whether x is a HaloPart: its class, or a superclass of its class, is HaloPart.
function HaloPart.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == HaloPart then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return HaloPart
