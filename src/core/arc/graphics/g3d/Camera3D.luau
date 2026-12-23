--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/graphics/g3d/Camera3D.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step; the overloads dispatch on their arguments.

-- A camera in 3D space: where it is, where it looks, and the matrices that follow from it once update() has run.
local Core = require("../../Core")
local Frustum = require("../../math/geom/Frustum")
local Mat3D = require("../../math/geom/Mat3D")
local Num = require("../../../java/Num")
local Ray = require("../../math/geom/Ray")
local Vec3 = require("../../math/geom/Vec3")

local f32 = Num.f32

local Camera3D = {}
Camera3D.__index = Camera3D

type Fields = {
	-- field of view.
	fov: number,
	-- the near clipping plane distance, has to be positive
	near: number,
	-- the far clipping plane distance, has to be positive
	far: number,
	-- if set to true, a perspective projection is used.
	perspective: boolean,
	-- the viewport width and height
	width: number,
	height: number,
	-- the position of the camera
	position: Vec3.Vec3,
	-- the unit length direction vector of the camera
	direction: Vec3.Vec3,
	-- the unit length up vector of the camera
	up: Vec3.Vec3,
	-- the combined projection and view matrix
	combined: Mat3D.Mat3D,
	-- the projection matrix
	projection: Mat3D.Mat3D,
	-- the view matrix
	view: Mat3D.Mat3D,
	-- the inverse combined projection and view matrix
	invProjectionView: Mat3D.Mat3D,
	-- the frustum, for clipping operations
	frustum: Frustum.Frustum,
	tmpVec: Vec3.Vec3,
	ray: Ray.Ray,
}
export type Camera3D = typeof(setmetatable({} :: Fields, Camera3D))

function Camera3D.new(): Camera3D
	return setmetatable(
		{
			fov = 67,
			near = 1,
			far = 100,
			perspective = true,
			width = 0,
			height = 0,
			position = Vec3.new(),
			direction = Vec3.new(0, 0, -1),
			up = Vec3.new(0, 1, 0),
			combined = (Mat3D :: any).new(),
			projection = (Mat3D :: any).new(),
			view = (Mat3D :: any).new(),
			invProjectionView = (Mat3D :: any).new(),
			frustum = Frustum.new(),
			tmpVec = Vec3.new(),
			ray = Ray.new(Vec3.new(), Vec3.new()),
		} :: Fields,
		Camera3D
	)
end

function Camera3D.update(self: Camera3D)
	if self.perspective then
		self.projection:setToProjection(
			math.abs(self.near),
			math.abs(self.far),
			self.fov,
			f32(self.width / self.height)
		)
	else
		self.projection:setToOrtho(
			f32(-self.width / 2),
			f32(self.width / 2),
			f32(-self.height / 2),
			f32(self.height / 2),
			self.near,
			self.far
		)
	end

	self.view:setToLookAt(self.position, self.tmpVec:set(self.position):add(self.direction), self.up)
	self.combined:set(self.projection):mul(self.view)
	self.invProjectionView:set(self.combined):inv()
	self.frustum:update(self.invProjectionView)
end

function Camera3D.resize(self: Camera3D, width: number, height: number)
	self.width = width
	self.height = height
end

-- Recalculates the direction of the camera to look at the point: lookAt(x, y, z), or lookAt(target) of a Vec3.
function Camera3D.lookAt(self: Camera3D, x: any, y: number?, z: number?)
	local tmpVec, up, direction = self.tmpVec, self.up, self.direction
	tmpVec:set(x, y, z):sub(self.position):nor()
	if not tmpVec:isZero() then
		local dot = tmpVec:dot(up) -- up and direction must ALWAYS be orthonormal vectors
		if math.abs(f32(dot - 1)) < f32(0.000000001) then
			-- Collinear
			up:set(direction):scl(-1)
		elseif math.abs(f32(dot + 1)) < f32(0.000000001) then
			-- Collinear opposite
			up:set(direction)
		end
		direction:set(tmpVec)
		self:normalizeUp()
	end
end

-- Normalizes the up vector by first calculating the right vector via a cross product between direction and up, and then
-- recalculating the up vector via a cross product between right and direction.
function Camera3D.normalizeUp(self: Camera3D)
	self.tmpVec:set(self.direction):crs(self.up)
	self.up:set(self.tmpVec):crs(self.direction):nor()
end

-- Function to translate a point given in screen coordinates to world space. A z-coordinate of 0 will return a point on
-- the near plane, a z-coordinate of 1 will return a point on the far plane. unproject(screenCoords, viewportX, viewportY,
-- viewportWidth, viewportHeight), or unproject(screenCoords) with the whole screen as the viewport.
-- @return the mutated and unprojected screenCoords
function Camera3D.unproject(
	self: Camera3D,
	screenCoords: Vec3.Vec3,
	viewportX: number?,
	viewportY: number?,
	viewportWidth: number?,
	viewportHeight: number?
): Vec3.Vec3
	local left, bottom = viewportX or 0, viewportY or 0
	local width, height = viewportWidth or Core.graphics:getWidth(), viewportHeight or Core.graphics:getHeight()
	local x, y = f32(screenCoords.x - left), f32(screenCoords.y - bottom)
	screenCoords.x = f32(f32(f32(2 * x) / width) - 1)
	screenCoords.y = f32(f32(f32(2 * y) / height) - 1)
	screenCoords.z = f32(f32(2 * screenCoords.z) - 1)
	Mat3D.prj(screenCoords, self.invProjectionView)
	return screenCoords
end

-- Projects the vector given in world space to screen coordinates, with the origin in the bottom left. project(worldCoords,
-- viewportX, viewportY, viewportWidth, viewportHeight), or project(worldCoords) with the whole screen as the viewport.
-- @return the mutated and projected worldCoords
function Camera3D.project(
	self: Camera3D,
	worldCoords: Vec3.Vec3,
	viewportX: number?,
	viewportY: number?,
	viewportWidth: number?,
	viewportHeight: number?
): Vec3.Vec3
	local left, bottom = viewportX or 0, viewportY or 0
	local width, height = viewportWidth or Core.graphics:getWidth(), viewportHeight or Core.graphics:getHeight()
	Mat3D.prj(worldCoords, self.combined)
	worldCoords.x = f32(f32(f32(width * f32(worldCoords.x + 1)) / 2) + left)
	worldCoords.y = f32(f32(f32(height * f32(worldCoords.y + 1)) / 2) + bottom)
	worldCoords.z = f32(f32(worldCoords.z + 1) / 2)
	return worldCoords
end

function Camera3D.getMouseRay(self: Camera3D): Ray.Ray
	return self:getPickRay(Core.input:mouseX(), Core.input:mouseY())
end

-- Creates a picking Ray from the coordinates given in screen coordinates: getPickRay(screenX, screenY, viewportX,
-- viewportY, viewportWidth, viewportHeight), or getPickRay(screenX, screenY) with the whole screen as the viewport. The
-- returned instance is not a new instance but an internal member only accessible via this function.
function Camera3D.getPickRay(
	self: Camera3D,
	screenX: number,
	screenY: number,
	viewportX: number?,
	viewportY: number?,
	viewportWidth: number?,
	viewportHeight: number?
): Ray.Ray
	local ray = self.ray
	self:unproject(ray.origin:set(screenX, screenY, 0), viewportX, viewportY, viewportWidth, viewportHeight)
	self:unproject(ray.direction:set(screenX, screenY, 1), viewportX, viewportY, viewportWidth, viewportHeight)
	ray.direction:sub(ray.origin):nor()
	return ray
end

return Camera3D
