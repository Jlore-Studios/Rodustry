--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/TiledDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- Draws a TextureRegion repeatedly to fill the area, instead of stretching it.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Color = require("../../graphics/Color")
local Draw = require("../../graphics/g2d/Draw")
local Num = require("../../../java/Num")
local TextureRegionDrawable = require("./TextureRegionDrawable")
local Tmp = require("../../util/Tmp")

local f32 = Num.f32
local toInt = Num.toInt

local TiledDrawable: any = setmetatable({}, TextureRegionDrawable)
TiledDrawable.__index = TiledDrawable

export type TiledDrawable = any

-- new(). new(region). new(textureRegionDrawable).
function TiledDrawable.new(from: any): TiledDrawable
	local self: any = setmetatable({}, TiledDrawable)
	self.color = Color.new(1, 1, 1, 1)
	self.tileWidth = 0
	self.tileHeight = 0
	TextureRegionDrawable.construct(self, from)
	return self
end

function TiledDrawable.setRegion(self: TiledDrawable, region: any)
	TextureRegionDrawable.setRegion(self, region)
	self.tileWidth = region.width
	self.tileHeight = region.height
end

function TiledDrawable.setTileSize(self: TiledDrawable, w: number, h: number)
	self.tileWidth = w
	self.tileHeight = h
end

-- draw(x, y, width, height). With an origin, a scale and a rotation it's an UnsupportedOperationException.
function TiledDrawable.draw(self: TiledDrawable, x: number, y: number, width: number, height: number, ...: any)
	if select("#", ...) > 0 then
		error("UnsupportedOperationException", 0)
	end
	local region = self:getRegion()
	local regionWidth, regionHeight = self.tileWidth, self.tileHeight
	local fullX, fullY = toInt(f32(width / regionWidth)), toInt(f32(height / regionHeight))
	local remainingX = f32(width - f32(regionWidth * fullX))
	local remainingY = f32(height - f32(regionHeight * fullY))
	local startX, startY = x, y

	Draw.color(self.color)
	for _ = 1, fullX do
		y = startY
		for _ = 1, fullY do
			Draw.rect(region, x, y, regionWidth, regionHeight)
			y = f32(y + regionHeight)
		end
		x = f32(x + regionWidth)
	end
	local texture = region.texture
	local tr1 = Tmp.tr1
	local u = region.u
	local v2 = region.v2
	if remainingX > 0 then
		-- Right edge.
		local u2 = f32(u + f32(remainingX / texture.width))
		local v = region.v
		y = startY
		for _ = 1, fullY do
			tr1:set(texture)
			tr1:set(u, v2, u2, v)
			Draw.rect(tr1, f32(x + f32(remainingX / 2)), f32(y + f32(remainingY / 2)), remainingX, remainingY)
			y = f32(y + regionHeight)
		end
		-- Upper right corner.
		if remainingY > 0 then
			v = f32(v2 - f32(remainingY / texture.height))
			tr1:set(texture)
			tr1:set(u, v2, u2, v)
			Draw.rect(tr1, f32(x + f32(remainingX / 2)), f32(y + f32(remainingY / 2)), remainingX, remainingY)
		end
	end
	if remainingY > 0 then
		-- Top edge.
		local u2 = region.u2
		local v = f32(v2 - f32(remainingY / texture.height))
		x = startX
		for _ = 1, fullX do
			tr1:set(texture)
			tr1:set(u, v2, u2, v)
			Draw.rect(tr1, f32(x + f32(remainingX / 2)), f32(y + f32(remainingY / 2)), remainingX, remainingY)
			x = f32(x + regionWidth)
		end
	end
end

function TiledDrawable.getColor(self: TiledDrawable): any
	return self.color
end

-- tint(color), and tint(r, g, b, a).
function TiledDrawable.tint(self: TiledDrawable, tint: any, g: number?, b: number?, a: number?): any
	if g ~= nil then
		return self:tint(Tmp.c1:set(tint, g, b, a))
	end
	local drawable = TiledDrawable.new(self)
	drawable.color:set(tint)
	drawable:setLeftWidth(self:getLeftWidth())
	drawable:setRightWidth(self:getRightWidth())
	drawable:setTopHeight(self:getTopHeight())
	drawable:setBottomHeight(self:getBottomHeight())
	return drawable
end

Class.define(TiledDrawable, {
	name = "arc.scene.style.TiledDrawable",
	kind = "class",
	super = "arc.scene.style.TextureRegionDrawable",
	make = "0",
	opaque = true,
})

return table.freeze(TiledDrawable) :: any
