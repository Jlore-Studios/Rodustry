--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Camera.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads dispatch on arguments; floats rounded as Java's.

-- An orthographic camera. position is its center, width and height its viewport, in world units.
--
-- The translation:
--   - unproject(Vec2, viewport...), unproject(Vec2) and unproject(x, y) are one method, and project's three too: a
--     number first is the (x, y) form, which returns the same Vec2 each time.
--   - Without a viewport, the screen's size comes from Core.graphics, which a host sets.
local Core = require("../Core")
local Mat = require("../math/Mat")
local Num = require("../../java/Num")
local Rect = require("../math/geom/Rect")
local Vec2 = require("../math/geom/Vec2")

local f32 = Num.f32

local Camera = {}
Camera.__index = Camera

-- Temporary vector which is returned.
local tmpVector = Vec2.new()

type Fields = {
	-- The position of the camera.
	position: Vec2.Vec2,
	-- The view matrix.
	mat: Mat.Mat,
	-- The inverse view matrix.
	inv: Mat.Mat,
	-- The viewport width and height.
	width: number,
	height: number,
	-- The port's: how far outside the viewport what is drawn is asked for too, on each side. 0 but while a renderer draws
	-- for a frame that it doesn't draw itself (roblox/client/Stage).
	margin: number,
	-- The port's: the part of the viewport that is drawn as ever, if that isn't all of it: bounds then gives this (src/view/Overview).
	detail: Rect.Rect?,
}
export type Camera = typeof(setmetatable({} :: Fields, Camera))

function Camera.new(): Camera
	return setmetatable(
		{
			position = Vec2.new(),
			mat = Mat.new(),
			inv = Mat.new(),
			width = 0,
			height = 0,
			margin = 0,
			detail = nil :: Rect.Rect?,
		} :: Fields,
		Camera
	)
end

-- Recalculates the projection and view matrix of this camera. Use this after you've manipulated any of the
-- attributes of the camera.
function Camera.update(self: Camera)
	self.mat:setOrtho(
		f32(self.position.x - f32(self.width / 2)),
		f32(self.position.y - f32(self.height / 2)),
		self.width,
		self.height
	)
	self.inv:set(self.mat):inv()
end

function Camera.resize(self: Camera, viewportWidth: number, viewportHeight: number)
	self.width = viewportWidth
	self.height = viewportHeight
	self:update()
end

-- Translates a point given in screen coordinates to world space.
function Camera.unproject(
	self: Camera,
	a: any,
	viewportX: number?,
	viewportY: number?,
	viewportWidth: number?,
	viewportHeight: number?
): Vec2.Vec2
	local screenCoords: Vec2.Vec2
	if type(a) == "number" then
		screenCoords = tmpVector:set(a, viewportX :: number)
		viewportX, viewportY = nil, nil
	else
		screenCoords = a
	end
	local vx, vy = viewportX or 0, viewportY or 0
	local vw: number = if viewportWidth ~= nil then viewportWidth else Core.graphics:getWidth()
	local vh: number = if viewportHeight ~= nil then viewportHeight else Core.graphics:getHeight()
	local x, y = f32(screenCoords.x - vx), f32(screenCoords.y - vy)
	screenCoords.x = f32(f32(f32(2 * x) / vw) - 1)
	screenCoords.y = f32(f32(f32(2 * y) / vh) - 1)
	screenCoords:mul(self.inv)
	return screenCoords
end

-- Projects a point given in world space to screen coordinates. The screen coordinate system has its origin in the
-- bottom left, with the y-axis pointing upwards and the x-axis pointing to the right.
function Camera.project(
	self: Camera,
	a: any,
	viewportX: number?,
	viewportY: number?,
	viewportWidth: number?,
	viewportHeight: number?
): Vec2.Vec2
	local worldCoords: Vec2.Vec2
	if type(a) == "number" then
		worldCoords = tmpVector:set(a, viewportX :: number)
		viewportX, viewportY = nil, nil
	else
		worldCoords = a
	end
	local vx, vy = viewportX or 0, viewportY or 0
	local vw: number = if viewportWidth ~= nil then viewportWidth else Core.graphics:getWidth()
	local vh: number = if viewportHeight ~= nil then viewportHeight else Core.graphics:getHeight()
	worldCoords:mul(self.mat)
	worldCoords.x = f32(f32(f32(vw * f32(worldCoords.x + 1)) / 2) + vx)
	worldCoords.y = f32(f32(f32(vh * f32(worldCoords.y + 1)) / 2) + vy)
	return worldCoords
end

-- Sets the specified rectangle to this camera's bounds.
function Camera.bounds(self: Camera, out: Rect.Rect): Rect.Rect
	if self.detail ~= nil then
		return out:set(self.detail)
	end
	local beside = self.margin * 2
	return out:setSize(self.width + beside, self.height + beside):setCenter(self.position)
end

return Camera
