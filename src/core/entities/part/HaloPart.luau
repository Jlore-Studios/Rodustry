--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/HaloPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A ring of small shapes or triangles turning around the part's center.
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local DrawPart = require("./DrawPart")
local Fill = require("../../arc/graphics/g2d/Fill")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32
local PartProgress = DrawPart.PartProgress

local HaloPart = setmetatable({}, DrawPart)
HaloPart.__index = HaloPart

export type HaloPart = any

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

function HaloPart.draw(self: HaloPart, params: any)
	local z = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	if self.under and self.turretShading then
		Draw.z(z - 0.0001)
	end
	Draw.z(Draw.z() + self.layerOffset)
	local prog = PartProgress.getClamp(self.progress, params, self.clampProgress)
	local baseRot = f32(Time.time * self.rotateSpeed)
	local rad = if self.radiusTo < 0 then self.radius else Mathf.lerp(self.radius, self.radiusTo, prog)
	local triLen = if self.triLengthTo < 0 then self.triLength else Mathf.lerp(self.triLength, self.triLengthTo, prog)
	local str = if self.strokeTo < 0 then self.stroke else Mathf.lerp(self.stroke, self.strokeTo, prog)
	local haloRad = if self.haloRadiusTo < 0
		then self.haloRadius
		else Mathf.lerp(self.haloRadius, self.haloRadiusTo, prog)
	local len = if self.mirror and params.sideOverride == -1 then 2 else 1
	for s = 0, len - 1 do
		-- use specific side if necessary
		local i = if params.sideOverride == -1 then s else params.sideOverride
		local sign = (if i == 0 then 1 else -1) * params.sideMultiplier
		Tmp.v1:set((self.x + self.moveX * prog) * sign, self.y + self.moveY * prog):rotate(params.rotation - 90)
		local rx = params.x + Tmp.v1.x
		local ry = params.y + Tmp.v1.y
		if self.color ~= nil and self.colorTo ~= nil then
			Draw.color(self.color, self.colorTo, prog)
		elseif self.color ~= nil then
			Draw.color(self.color)
		end
		local haloRot = f32(f32(self.haloRotation + f32(self.haloRotateSpeed * Time.time)) * sign)
		for v = 0, self.shapes - 1 do
			local rot = f32(f32(haloRot + f32(v * 360 / self.shapes)) + params.rotation)
			local shapeX = Angles.trnsx(rot, haloRad) + rx
			local shapeY = Angles.trnsy(rot, haloRad) + ry
			local pointRot = f32(
				f32(f32(rot + f32(f32(self.shapeMoveRot * prog) * sign)) + f32(self.shapeRotation * sign))
					+ f32(baseRot * sign)
			)
			if self.tri then
				if rad > 0.001 and triLen > 0.001 then
					Drawf.tri(shapeX, shapeY, rad, triLen, pointRot)
				end
			elseif not self.hollow then
				if rad > 0.001 then
					Fill.poly(shapeX, shapeY, self.sides, rad, pointRot)
				end
			elseif str > 0.001 then
				Lines.stroke(str)
				Lines.poly(shapeX, shapeY, self.sides, rad, pointRot)
				Lines.stroke(1)
			end
		end
		if self.color ~= nil then
			Draw.color()
		end
	end
	Draw.z(z)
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
