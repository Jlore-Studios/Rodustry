--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/viewport/ScreenViewport.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- A viewport where the world size is based on the size of the screen. By default 1 world unit == 1 screen pixel, but this
-- ratio can be changed.
-- @author Daniel Holderbaum
-- @author Nathan Sweet
local Camera = require("../../graphics/Camera")
local Num = require("../../../java/Num")
local Viewport = require("./Viewport")

local f32 = Num.f32

local ScreenViewport = setmetatable({}, Viewport)
ScreenViewport.__index = ScreenViewport

export type ScreenViewport = any

-- Creates a new viewport using a new Camera, or the one given.
function ScreenViewport.new(camera: any?): ScreenViewport
	local self: any = setmetatable({}, ScreenViewport)
	Viewport.construct(self)
	self.unitsPerPixel = 1
	self:setCamera(camera or Camera.new())
	return self
end

function ScreenViewport.update(self: ScreenViewport, screenWidth: number, screenHeight: number, centerCamera: boolean?)
	self:setScreenBounds(0, 0, screenWidth, screenHeight)
	self:setWorldSize(f32(screenWidth * self.unitsPerPixel), f32(screenHeight * self.unitsPerPixel))
	self:apply(centerCamera)
end

function ScreenViewport.getUnitsPerPixel(self: ScreenViewport): number
	return self.unitsPerPixel
end

-- Sets the number of pixels for each world unit. Eg, a scale of 2.5 means there are 2.5 world units for every 1 screen
-- pixel. Default is 1.
function ScreenViewport.setUnitsPerPixel(self: ScreenViewport, unitsPerPixel: number)
	self.unitsPerPixel = f32(unitsPerPixel)
end

return ScreenViewport
