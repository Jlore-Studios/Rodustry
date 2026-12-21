--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/ShapePart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering.

-- A plain polygon or circle, filled or hollow, moving with its progress. Partial: draw errors on
-- rendering. Its load does nothing upstream, as here.
local Color = require("../../arc/graphics/Color")
local DrawPart = require("./DrawPart")

local PartProgress = DrawPart.PartProgress

local ShapePart = setmetatable({}, DrawPart)
ShapePart.__index = ShapePart

export type ShapePart = any

local function notPorted(what: string): never
	error(`ShapePart: not yet ported ({what})`, 3)
end

function ShapePart.construct(self: ShapePart)
	DrawPart.construct(self)
	self.circle = false
	self.hollow = false
	self.sides = 3
	self.radius = 3
	self.radiusTo = -1
	self.stroke = 1
	self.strokeTo = -1
	self.x = 0
	self.y = 0
	self.rotation = 0
	self.moveX = 0
	self.moveY = 0
	self.moveRot = 0
	self.rotateSpeed = 0
	self.color = Color.white
	self.colorTo = nil
	self.mirror = false
	self.clampProgress = true
	self.progress = PartProgress.warmup
	self.layer = -1
	self.layerOffset = 0
end

function ShapePart.new(): ShapePart
	local self = setmetatable({}, ShapePart)
	ShapePart.construct(self)
	return self
end

function ShapePart.draw(_self: ShapePart, _params: any)
	return notPorted("rendering")
end

function ShapePart.load(_self: ShapePart, _name: string) end

-- Whether x is a ShapePart: its class, or a superclass of its class, is ShapePart.
function ShapePart.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShapePart then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShapePart
