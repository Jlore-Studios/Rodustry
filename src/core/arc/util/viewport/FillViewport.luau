--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/viewport/FillViewport.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the camera is an optional argument.

-- A ScalingViewport that uses Scaling.fill so it keeps the aspect ratio by scaling the world up to take the whole screen
-- (some of the world may be off screen).
-- @author Daniel Holderbaum
-- @author Nathan Sweet
local Scaling = require("../Scaling")
local ScalingViewport = require("./ScalingViewport")

local FillViewport = setmetatable({}, ScalingViewport :: any)
FillViewport.__index = FillViewport

function FillViewport.new(worldWidth: number, worldHeight: number, camera: any?): any
	local self: any = setmetatable({}, FillViewport)
	ScalingViewport.construct(self, Scaling.fill, worldWidth, worldHeight, camera)
	return self
end

return table.freeze(FillViewport)
