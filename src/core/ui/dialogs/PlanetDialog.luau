--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/PlanetDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: its statics, which the launch dialogs read.

-- The campaign's map: the planets, their sectors, and what a player launches from one to another.
local Num = require("../../java/Num")

local PlanetDialog = {}

-- For debugging.
PlanetDialog.debugSelect = false
PlanetDialog.debugSectorAttackEdit = false
PlanetDialog.debugShowNumbers = false

PlanetDialog.sectorShowDuration = Num.f32(60 * Num.f32(2.4))

-- Not yet ported: the dialog itself.
function PlanetDialog.new(): never
	error("PlanetDialog: not yet ported", 2)
end

return PlanetDialog
