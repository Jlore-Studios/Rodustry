--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/viewport/ScalingViewport.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the camera is an optional argument.

-- A viewport that scales the world using a Scaling.
--
-- - Scaling.fit keeps the aspect ratio by scaling the world up to fit the screen, adding black bars (letterboxing) for the
--   remaining space.
-- - Scaling.fill keeps the aspect ratio by scaling the world up to take the whole screen (some of the world may be off
--   screen).
-- - Scaling.stretch does not keep the aspect ratio, the world is scaled to take the whole screen.
-- - Scaling.none keeps the aspect ratio by using a fixed size world (the world may not fill the screen or some of the
--   world may be off screen).
--
-- @author Daniel Holderbaum
-- @author Nathan Sweet
local Camera = require("../../graphics/Camera")
local Num = require("../../../java/Num")
local Viewport = require("./Viewport")

local ScalingViewport = setmetatable({}, Viewport :: any)
ScalingViewport.__index = ScalingViewport

export type ScalingViewport = any

function ScalingViewport.construct(self: any, scaling: any, worldWidth: number, worldHeight: number, camera: any?)
	Viewport.construct(self)
	self.scaling = scaling
	self:setWorldSize(worldWidth, worldHeight)
	self:setCamera(camera or Camera.new())
end

function ScalingViewport.new(scaling: any, worldWidth: number, worldHeight: number, camera: any?): ScalingViewport
	local self: any = setmetatable({}, ScalingViewport)
	ScalingViewport.construct(self, scaling, worldWidth, worldHeight, camera)
	return self
end

function ScalingViewport.update(
	self: ScalingViewport,
	screenWidth: number,
	screenHeight: number,
	centerCamera: boolean?
)
	local scaled = self.scaling:apply(self:getWorldWidth(), self:getWorldHeight(), screenWidth, screenHeight)
	local viewportWidth = Num.toInt(Num.roundLong(scaled.x))
	local viewportHeight = Num.toInt(Num.roundLong(scaled.y))

	-- Center.
	self:setScreenBounds(
		Num.idiv(screenWidth - viewportWidth, 2),
		Num.idiv(screenHeight - viewportHeight, 2),
		viewportWidth,
		viewportHeight
	)

	self:apply(centerCamera)
end

function ScalingViewport.getScaling(self: ScalingViewport): any
	return self.scaling
end

function ScalingViewport.setScaling(self: ScalingViewport, scaling: any)
	self.scaling = scaling
end

return table.freeze(ScalingViewport)
