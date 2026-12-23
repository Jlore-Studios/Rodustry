--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Damage.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: applyArmor.

-- Damaging units and buildings in an area.
--
-- Partial (port/status.json): only applyArmor so far, which every hit on a unit or a building goes through.
local Num = require("../java/Num")

local f32 = Num.f32

local Damage = {}

-- Vars, on first use: it loads the content, which loads this module.
local function vars(): any
	return (require :: any)("../Vars")
end

-- Returns resulting armor calculated based off of damage.
function Damage.applyArmor(damage: number, armor: number): number
	return Num.max(f32(damage - armor), f32(vars().minArmorDamage * damage))
end

return Damage
