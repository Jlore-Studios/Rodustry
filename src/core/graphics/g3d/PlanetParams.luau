--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/PlanetParams.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Planets is required on first use, since content requires Rules.

-- Parameters for rendering a solar system.
local Vec3 = require("../../arc/math/geom/Vec3")

local PlanetParams = {}
PlanetParams.__index = PlanetParams

export type PlanetParams = typeof(setmetatable(
	{} :: {
		-- Camera direction relative to the planet. Length is determined by zoom.
		camPos: Vec3.Vec3,
		-- If not nil, this is the position of the "previous" planet for smooth camera movement.
		otherCamPos: Vec3.Vec3?,
		-- Interpolation value for otherCamPos.
		otherCamAlpha: number,
		-- Camera up vector.
		camUp: Vec3.Vec3,
		-- the unit length direction vector of the camera
		camDir: Vec3.Vec3,
		-- Planet being looked at.
		planet: any,
		-- Zoom relative to planet.
		zoom: number,
		-- Alpha of orbit rings and other UI elements.
		uiAlpha: number,
		-- If false, orbit and sector grid are not drawn.
		drawUi: boolean,
		-- If true, a space skybox is drawn.
		drawSkybox: boolean,
		-- Handles drawing details. Java's transient.
		renderer: any?,
		-- Viewport size. <=0 to use screen size. Do not change in rules. Java's transient.
		viewW: number,
		viewH: number,
		-- If true, atmosphere will be drawn regardless of player options. Java's transient.
		alwaysDrawAtmosphere: boolean,
	},
	PlanetParams
))

function PlanetParams.new(): PlanetParams
	return setmetatable({
		camPos = Vec3.new(0, 0, 4),
		otherCamPos = nil :: Vec3.Vec3?,
		otherCamAlpha = 0,
		camUp = Vec3.new(0, 1, 0),
		camDir = Vec3.new(0, 0, -1),
		planet = (require :: any)("../../content/Planets").serpulo,
		zoom = 1,
		uiAlpha = 1,
		drawUi = false,
		drawSkybox = true,
		renderer = nil :: any?,
		viewW = -1,
		viewH = -1,
		alwaysDrawAtmosphere = false,
	}, PlanetParams)
end

return PlanetParams
