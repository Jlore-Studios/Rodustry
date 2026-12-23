--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPistons.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- Piston regions pumping in and out around the block, one per side.
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Mathf = require("../../arc/math/Mathf")
local Tmp = require("../../arc/util/Tmp")

local found = DrawBlock.found

local DrawPistons = setmetatable({}, DrawBlock)
DrawPistons.__index = DrawPistons

export type DrawPistons = any

function DrawPistons.construct(self: DrawPistons)
	DrawBlock.construct(self)
	self.sinMag = 4
	self.sinScl = 6
	self.sinOffset = 50
	self.sideOffset = 0
	self.lenOffset = -1
	self.horiOffset = 0
	self.angleOffset = 0
	self.x = 0
	self.y = 0
	self.sides = 4
	self.suffix = "-piston"
	self.region1 = nil
	self.region2 = nil
	self.regiont = nil
	self.iconRegion = nil
end

function DrawPistons.new(): DrawPistons
	local self = setmetatable({}, DrawPistons)
	DrawPistons.construct(self)
	return self
end

function DrawPistons.drawPlanBlock(self: DrawPistons, _block: any, plan: any, _list: any)
	if found(self.iconRegion) then
		Draw.rect(self.iconRegion, plan:drawx(), plan:drawy())
	end
end

function DrawPistons.draw(self: DrawPistons, build: any)
	for i = 0, self.sides - 1 do
		local len = Mathf.absin(
			build:totalProgress() + self.sinOffset + self.sideOffset * self.sinScl * i,
			self.sinScl,
			self.sinMag
		) + self.lenOffset
		local angle = self.angleOffset + i * 360 / self.sides
		local reg = if found(self.regiont) and (Mathf.equal(angle, 315) or Mathf.equal(angle, 135))
			then self.regiont
			else if angle >= 135 and angle < 315 then self.region2 else self.region1
		if Mathf.equal(angle, 315) then
			Draw.yscl = -1
		end
		Tmp.v1:trns(angle, len, -self.horiOffset)
		Draw.rect(reg, build.x + Tmp.v1.x + self.x, build.y + Tmp.v1.y + self.y, angle)
		Draw.yscl = 1
	end
end

function DrawPistons.load(self: DrawPistons, block: any)
	DrawBlock.load(self, block)
	self.region1 = Core.atlas:find(block.name .. self.suffix .. "0", block.name .. self.suffix)
	self.region2 = Core.atlas:find(block.name .. self.suffix .. "1", block.name .. self.suffix)
	self.regiont = Core.atlas:find(block.name .. self.suffix .. "-t")
	self.iconRegion = Core.atlas:find(block.name .. self.suffix .. "-icon")
end

function DrawPistons.icons(self: DrawPistons, _block: any): { any }
	return { self.iconRegion }
end

-- Whether x is a DrawPistons: its class, or a superclass of its class, is DrawPistons.
function DrawPistons.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPistons then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPistons
