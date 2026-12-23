--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/Lod.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- How much detail to draw, by how far the camera is zoomed out: l1 and l2 say whether small details are drawn, and
-- alpha1 and alpha2 how opaque they are.
local Core = require("../arc/Core")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")

local f32 = Num.f32

local Lod = {}

local threshold1, threshold2 = f32(1.4), f32(0.8)
local fade = f32(0.2)

Lod.disable = false

Lod.l1 = true
Lod.alpha1 = 1

Lod.l2 = true
Lod.alpha2 = 1

function Lod.update()
	if Lod.disable then
		Lod.l1 = true
		Lod.l2 = true
		Lod.alpha1 = 1
		Lod.alpha2 = 1
		return
	end
	local scale = f32(Core.graphics:getWidth() / Core.camera.width)

	Lod.alpha1 = Mathf.clamp(f32(f32(scale - threshold1) / fade))
	Lod.alpha2 = Mathf.clamp(f32(f32(scale - threshold2) / fade))
	Lod.l1 = Lod.alpha1 >= f32(1 / 255)
	Lod.l2 = Lod.alpha2 >= f32(1 / 255)
end

return Lod
