--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/viewport/FitViewport.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the camera is an optional argument.

-- A ScalingViewport that uses Scaling.fit so it keeps the aspect ratio by scaling the world up to fit the screen, adding
-- black bars (letterboxing) for the remaining space.
-- @author Daniel Holderbaum
-- @author Nathan Sweet
local Scaling = require("../Scaling")
local ScalingViewport = require("./ScalingViewport")

local FitViewport = setmetatable({}, ScalingViewport :: any)
FitViewport.__index = FitViewport

function FitViewport.new(worldWidth: number, worldHeight: number, camera: any?): any
	local self: any = setmetatable({}, FitViewport)
	ScalingViewport.construct(self, Scaling.fit, worldWidth, worldHeight, camera)
	return self
end

return table.freeze(FitViewport)
