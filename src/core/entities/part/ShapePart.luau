--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/ShapePart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A plain polygon or circle, filled or hollow, moving with its progress.
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawPart = require("./DrawPart")
local Fill = require("../../arc/graphics/g2d/Fill")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32
local PartProgress = DrawPart.PartProgress

local ShapePart = setmetatable({}, DrawPart)
ShapePart.__index = ShapePart

export type ShapePart = any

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

function ShapePart.draw(self: ShapePart, params: any)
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
	local str = if self.strokeTo < 0 then self.stroke else Mathf.lerp(self.stroke, self.strokeTo, prog)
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
		if not self.hollow then
			if not self.circle then
				Fill.poly(
					rx,
					ry,
					self.sides,
					rad,
					f32(
						f32(f32(f32(self.moveRot * prog) * sign + params.rotation) - 90 * sign + self.rotation * sign)
							+ baseRot * sign
					)
				)
			else
				Fill.circle(rx, ry, rad)
			end
		elseif str > f32(0.0001) then
			Lines.stroke(str)
			if not self.circle then
				Lines.poly(
					rx,
					ry,
					self.sides,
					rad,
					f32(
						f32(f32(f32(self.moveRot * prog) * sign + params.rotation) - 90 * sign + self.rotation * sign)
							+ baseRot * sign
					)
				)
			else
				Lines.circle(rx, ry, rad)
			end
			Lines.stroke(1)
		end
		if self.color ~= nil then
			Draw.color()
		end
	end
	Draw.z(z)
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
