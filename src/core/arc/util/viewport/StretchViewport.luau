--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/viewport/StretchViewport.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the camera is an optional argument.

-- A ScalingViewport that uses Scaling.stretch so it does not keep the aspect ratio, the world is scaled to take the whole
-- screen.
-- @author Daniel Holderbaum
-- @author Nathan Sweet
local Scaling = require("../Scaling")
local ScalingViewport = require("./ScalingViewport")

local StretchViewport = setmetatable({}, ScalingViewport :: any)
StretchViewport.__index = StretchViewport

function StretchViewport.new(worldWidth: number, worldHeight: number, camera: any?): any
	local self: any = setmetatable({}, StretchViewport)
	ScalingViewport.construct(self, Scaling.stretch, worldWidth, worldHeight, camera)
	return self
end

return table.freeze(StretchViewport)
