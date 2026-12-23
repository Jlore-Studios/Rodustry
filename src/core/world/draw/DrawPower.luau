--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPower.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- The battery light: a region shaded from the empty color to the full one by stored power (or a fade over two regions
-- when mixcol is off).
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Fill = require("../../arc/graphics/g2d/Fill")
local Vars = require("../../Vars")

local found = DrawBlock.found

local DrawPower = setmetatable({}, DrawBlock)
DrawPower.__index = DrawPower

export type DrawPower = any

function DrawPower.construct(self: DrawPower, suffix: string?)
	DrawBlock.construct(self)
	self.emptyRegion = nil
	self.fullRegion = nil
	self.suffix = "-power"

	self.drawPlan = true
	-- If false, fades between emptyRegion and fullRegion instead of mixcol between empty and full colors.
	self.mixcol = true
	self.emptyLightColor = Color.valueOf("f8c266")
	self.fullLightColor = Color.valueOf("fb9567")

	-- Any number <= 0 disables layer changes.
	self.layer = -1

	if suffix ~= nil then
		self.suffix = suffix
	end
end

function DrawPower.new(suffix: string?): DrawPower
	local self = setmetatable({}, DrawPower)
	DrawPower.construct(self, suffix)
	return self
end

function DrawPower.draw(self: DrawPower, build: any)
	local z = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	if self.mixcol then
		Draw.color(self.emptyLightColor, self.fullLightColor, build.power.status)
		if found(self.emptyRegion) then
			Draw.rect(self.emptyRegion, build.x, build.y)
		else
			Fill.square(build.x, build.y, (Vars.tilesize * build.block.size / 2 - 1) * Draw.xscl)
		end
	else
		Draw.rect(self.emptyRegion, build.x, build.y)
		Draw.alpha(build.power.status)
		Draw.rect(self.fullRegion, build.x, build.y)
	end
	Draw.color()
	Draw.z(z)
end

function DrawPower.drawPlanBlock(self: DrawPower, _block: any, plan: any, _list: any)
	if not self.drawPlan or self.mixcol or not found(self.emptyRegion) then
		return
	end
	Draw.rect(self.emptyRegion, plan:drawx(), plan:drawy())
end

function DrawPower.icons(self: DrawPower, _block: any): { any }
	if not self.mixcol and found(self.emptyRegion) then
		return { self.emptyRegion }
	end
	return {}
end

function DrawPower.load(self: DrawPower, block: any)
	if self.mixcol then
		self.emptyRegion = Core.atlas:find(block.name .. self.suffix)
	else
		self.emptyRegion = Core.atlas:find(block.name .. self.suffix .. "-empty")
		self.fullRegion = Core.atlas:find(block.name .. self.suffix .. "-full")
	end
end

-- Whether x is a DrawPower: its class, or a superclass of its class, is DrawPower.
function DrawPower.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPower then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPower
