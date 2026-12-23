--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/viewport/Viewport.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no glViewport: whoever draws reads the screen bounds.

-- Manages a Camera and determines how world coordinates are mapped to and from the screen.
-- @author Daniel Holderbaum
-- @author Nathan Sweet
--
-- An abstract class: a subclass's metatable is this one, and its new() calls Viewport.construct(self).
local Core = require("../../Core")
local ScissorStack = require("../../graphics/g2d/ScissorStack")
local Num = require("../../../java/Num")
local Vec2 = require("../../math/geom/Vec2")

local f32 = Num.f32

local Viewport = {}
Viewport.__index = Viewport

export type Viewport = any

function Viewport.construct(self: any)
	self.tmp = Vec2.new()
	self.camera = nil
	self.worldWidth = 0
	self.worldHeight = 0
	self.screenX = 0
	self.screenY = 0
	self.screenWidth = 0
	self.screenHeight = 0
end

-- Applies the viewport to the camera.
-- centerCamera: if true, the camera position is set to the center of the world. False if left out.
function Viewport.apply(self: Viewport, centerCamera: boolean?)
	local camera = self.camera
	camera.width = self.worldWidth
	camera.height = self.worldHeight
	if centerCamera then
		camera.position:set(self.worldWidth / 2, self.worldHeight / 2)
	end
	camera:update()
end

-- Configures this viewport's screen bounds using the specified screen size and calls apply(centerCamera), which is false
-- if left out. Typically called from ApplicationListener:resize(). The default implementation only calls apply.
function Viewport.update(self: Viewport, _screenWidth: number, _screenHeight: number, centerCamera: boolean?)
	self:apply(centerCamera)
end

-- Transforms the specified screen coordinate to world coordinates.
-- Returns the vector that was passed in, transformed to world coordinates.
function Viewport.unproject(self: Viewport, screenCoords: any): any
	local tmp = self.tmp
	tmp:set(screenCoords.x, screenCoords.y)
	self.camera:unproject(tmp, self.screenX, self.screenY, self.screenWidth, self.screenHeight)
	screenCoords:set(tmp.x, tmp.y)
	return screenCoords
end

-- Transforms the specified world coordinate to screen coordinates.
-- Returns the vector that was passed in, transformed to screen coordinates.
function Viewport.project(self: Viewport, worldCoords: any): any
	local tmp = self.tmp
	tmp:set(worldCoords.x, worldCoords.y)
	self.camera:project(tmp, self.screenX, self.screenY, self.screenWidth, self.screenHeight)
	worldCoords:set(tmp.x, tmp.y)
	return worldCoords
end

function Viewport.calculateScissors(self: Viewport, batchTransform: any, area: any, scissor: any)
	ScissorStack.calculateScissors(
		self.camera,
		batchTransform,
		area,
		scissor,
		self.screenX,
		self.screenY,
		self.screenWidth,
		self.screenHeight
	)
end

-- Transforms a point to real screen coordinates (as opposed to OpenGL ES window coordinates), where the origin is in the
-- top left and the y-axis is pointing downwards.
function Viewport.toScreenCoordinates(self: Viewport, worldCoords: any, transformMatrix: any): any
	local tmp = self.tmp
	tmp:set(worldCoords.x, worldCoords.y)
	tmp:mul(transformMatrix)
	self.camera:project(tmp)
	tmp.y = f32(Core.graphics:getHeight() - tmp.y)
	worldCoords.x = tmp.x
	worldCoords.y = tmp.y
	return worldCoords
end

function Viewport.getCamera(self: Viewport): any
	return self.camera
end

function Viewport.setCamera(self: Viewport, camera: any)
	self.camera = camera
end

function Viewport.getWorldWidth(self: Viewport): number
	return self.worldWidth
end

-- The virtual width of this viewport in world coordinates. This width is scaled to the viewport's screen width.
function Viewport.setWorldWidth(self: Viewport, worldWidth: number)
	self.worldWidth = worldWidth
end

function Viewport.getWorldHeight(self: Viewport): number
	return self.worldHeight
end

-- The virtual height of this viewport in world coordinates. This height is scaled to the viewport's screen height.
function Viewport.setWorldHeight(self: Viewport, worldHeight: number)
	self.worldHeight = worldHeight
end

function Viewport.setWorldSize(self: Viewport, worldWidth: number, worldHeight: number)
	self.worldWidth = worldWidth
	self.worldHeight = worldHeight
end

function Viewport.getScreenX(self: Viewport): number
	return self.screenX
end

-- Sets the viewport's offset from the left edge of the screen. This and the setters below are typically left to update.
function Viewport.setScreenX(self: Viewport, screenX: number)
	self.screenX = screenX
end

function Viewport.getScreenY(self: Viewport): number
	return self.screenY
end

-- Sets the viewport's offset from the bottom edge of the screen.
function Viewport.setScreenY(self: Viewport, screenY: number)
	self.screenY = screenY
end

function Viewport.getScreenWidth(self: Viewport): number
	return self.screenWidth
end

function Viewport.setScreenWidth(self: Viewport, screenWidth: number)
	self.screenWidth = screenWidth
end

function Viewport.getScreenHeight(self: Viewport): number
	return self.screenHeight
end

function Viewport.setScreenHeight(self: Viewport, screenHeight: number)
	self.screenHeight = screenHeight
end

function Viewport.setScreenPosition(self: Viewport, screenX: number, screenY: number)
	self.screenX = screenX
	self.screenY = screenY
end

function Viewport.setScreenSize(self: Viewport, screenWidth: number, screenHeight: number)
	self.screenWidth = screenWidth
	self.screenHeight = screenHeight
end

function Viewport.setScreenBounds(
	self: Viewport,
	screenX: number,
	screenY: number,
	screenWidth: number,
	screenHeight: number
)
	self.screenX = screenX
	self.screenY = screenY
	self.screenWidth = screenWidth
	self.screenHeight = screenHeight
end

-- The gutters are the black bars around the viewport, in screen coordinates.
function Viewport.getLeftGutterWidth(self: Viewport): number
	return self.screenX
end

function Viewport.getRightGutterX(self: Viewport): number
	return self.screenX + self.screenWidth
end

function Viewport.getRightGutterWidth(self: Viewport): number
	return Core.graphics:getWidth() - (self.screenX + self.screenWidth)
end

function Viewport.getBottomGutterHeight(self: Viewport): number
	return self.screenY
end

function Viewport.getTopGutterY(self: Viewport): number
	return self.screenY + self.screenHeight
end

function Viewport.getTopGutterHeight(self: Viewport): number
	return Core.graphics:getHeight() - (self.screenY + self.screenHeight)
end

return table.freeze(Viewport)
