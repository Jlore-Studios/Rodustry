--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/FlarePart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A spinning star flare of triangles in two colors.
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local DrawPart = require("./DrawPart")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32
local PartProgress = DrawPart.PartProgress

local FlarePart = setmetatable({}, DrawPart)
FlarePart.__index = FlarePart

export type FlarePart = any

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

function FlarePart.draw(self: FlarePart, params: any)
	local z = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	local prog = PartProgress.getClamp(self.progress, params, self.clampProgress)
	local i = if params.sideOverride == -1 then 0 else params.sideOverride
	local sign = (if i == 0 then 1 else -1) * params.sideMultiplier
	Tmp.v1:set(self.x * sign, self.y):rotate(params.rotation - 90)
	local rx = params.x + Tmp.v1.x
	local ry = params.y + Tmp.v1.y
	local rot = f32(
		f32((if self.followRotation then params.rotation else 0) + f32(self.rotMove * prog) + self.rotation)
			+ f32(Time.time * self.spinSpeed)
	)
	local rad = if self.radiusTo < 0 then self.radius else Mathf.lerp(self.radius, self.radiusTo, prog)
	Draw.color(self.color1)
	for j = 0, self.sides - 1 do
		Drawf.tri(rx, ry, self.stroke, rad, j * 360 / self.sides + rot)
	end
	Draw.color(self.color2)
	for j = 0, self.sides - 1 do
		Drawf.tri(rx, ry, self.stroke * self.innerScl, rad * self.innerRadScl, j * 360 / self.sides + rot)
	end
	Draw.color()
	Draw.z(z)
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
