--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/Renderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the opacities that drawing reads.

-- Draws the game. Not yet ported: the renderer itself. What is here are its statics that blocks draw with, which the
-- settings change.
local Num = require("../java/Num")

local Renderer = {}

Renderer.laserOpacity = 0.5
Renderer.unitLaserOpacity = 1
Renderer.bridgeOpacity = Num.f32(0.75)

return Renderer
