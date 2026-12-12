--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/UI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: roundAmount only.

-- The game's user interface. Rodustry's own UI replaces it (src/view and the Roblox layer).
--
-- Partial (port/status.json): only the static helper the simulation uses, roundAmount (Block's research costs). The
-- rest is the client's interface, which comes with Rodustry's own.
local Mathf = require("../arc/math/Mathf")

local UI = {}

-- An int amount rounded down to a step that suits its size: 100 for 100 to 9,999, 1,000 for 10,000 up, and so on.
function UI.roundAmount(number: number): number
	if number >= 1000000000 then
		return Mathf.roundInt(number, 100000000)
	elseif number >= 1000000 then
		return Mathf.roundInt(number, 100000)
	elseif number >= 10000 then
		return Mathf.roundInt(number, 1000)
	elseif number >= 1000 then
		return Mathf.roundInt(number, 100)
	elseif number >= 100 then
		return Mathf.roundInt(number, 100)
	elseif number >= 10 then
		return Mathf.roundInt(number, 10)
	else
		return number
	end
end

return table.freeze(UI)
