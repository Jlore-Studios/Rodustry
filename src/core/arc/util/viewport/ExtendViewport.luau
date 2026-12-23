--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/viewport/ExtendViewport.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- A viewport that keeps the world aspect ratio by extending the world in one direction. The world is first scaled to fit
-- within the viewport, then the shorter dimension is lengthened to fill the viewport. A maximum size can be specified to
-- limit how much the world is extended and black bars (letterboxing) are used for any remaining space.
-- @author Nathan Sweet
local Camera = require("../../graphics/Camera")
local Num = require("../../../java/Num")
local Scaling = require("../Scaling")
local Viewport = require("./Viewport")

local f32 = Num.f32

local ExtendViewport = setmetatable({}, Viewport :: any)
ExtendViewport.__index = ExtendViewport

export type ExtendViewport = any

-- new(minWorldWidth, minWorldHeight, camera?), with no maximum world size, and new(minWorldWidth, minWorldHeight,
-- maxWorldWidth, maxWorldHeight, camera?), where a maximum of 0 is none.
function ExtendViewport.new(minWorldWidth: number, minWorldHeight: number, a: any, b: any, c: any): ExtendViewport
	local self: any = setmetatable({}, ExtendViewport)
	Viewport.construct(self)
	self.minWorldWidth = minWorldWidth
	self.minWorldHeight = minWorldHeight
	local sized = type(a) == "number"
	self.maxWorldWidth = if sized then a else 0
	self.maxWorldHeight = if sized then b else 0
	self:setCamera((if sized then c else a) or Camera.new())
	return self
end

function ExtendViewport.update(self: ExtendViewport, screenWidth: number, screenHeight: number, centerCamera: boolean?)
	-- Fit min size to the screen.
	local worldWidth: number = self.minWorldWidth
	local worldHeight: number = self.minWorldHeight
	local scaled = Scaling.fit:apply(worldWidth, worldHeight, screenWidth, screenHeight)

	-- Extend in the short direction.
	local viewportWidth = Num.toInt(Num.roundLong(scaled.x))
	local viewportHeight = Num.toInt(Num.roundLong(scaled.y))
	if viewportWidth < screenWidth then
		local toViewportSpace = f32(viewportHeight / worldHeight)
		local toWorldSpace = f32(worldHeight / viewportHeight)
		local lengthen = f32((screenWidth - viewportWidth) * toWorldSpace)
		if self.maxWorldWidth > 0 then
			lengthen = Num.min(lengthen, f32(self.maxWorldWidth - self.minWorldWidth))
		end
		worldWidth = f32(worldWidth + lengthen)
		viewportWidth += Num.toInt(Num.roundLong(f32(lengthen * toViewportSpace)))
	elseif viewportHeight < screenHeight then
		local toViewportSpace = f32(viewportWidth / worldWidth)
		local toWorldSpace = f32(worldWidth / viewportWidth)
		local lengthen = f32((screenHeight - viewportHeight) * toWorldSpace)
		if self.maxWorldHeight > 0 then
			lengthen = Num.min(lengthen, f32(self.maxWorldHeight - self.minWorldHeight))
		end
		worldHeight = f32(worldHeight + lengthen)
		viewportHeight += Num.toInt(Num.roundLong(f32(lengthen * toViewportSpace)))
	end

	self:setWorldSize(worldWidth, worldHeight)

	-- Center.
	self:setScreenBounds(
		Num.idiv(screenWidth - viewportWidth, 2),
		Num.idiv(screenHeight - viewportHeight, 2),
		viewportWidth,
		viewportHeight
	)

	self:apply(centerCamera)
end

function ExtendViewport.getMinWorldWidth(self: ExtendViewport): number
	return self.minWorldWidth
end

function ExtendViewport.setMinWorldWidth(self: ExtendViewport, minWorldWidth: number)
	self.minWorldWidth = minWorldWidth
end

function ExtendViewport.getMinWorldHeight(self: ExtendViewport): number
	return self.minWorldHeight
end

function ExtendViewport.setMinWorldHeight(self: ExtendViewport, minWorldHeight: number)
	self.minWorldHeight = minWorldHeight
end

function ExtendViewport.getMaxWorldWidth(self: ExtendViewport): number
	return self.maxWorldWidth
end

function ExtendViewport.setMaxWorldWidth(self: ExtendViewport, maxWorldWidth: number)
	self.maxWorldWidth = maxWorldWidth
end

function ExtendViewport.getMaxWorldHeight(self: ExtendViewport): number
	return self.maxWorldHeight
end

function ExtendViewport.setMaxWorldHeight(self: ExtendViewport, maxWorldHeight: number)
	self.maxWorldHeight = maxWorldHeight
end

return table.freeze(ExtendViewport)
