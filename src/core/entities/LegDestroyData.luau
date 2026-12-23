--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/LegDestroyData.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- What the effect of a destroyed leg draws: a texture region between two points.
local LegDestroyData = {}
LegDestroyData.__index = LegDestroyData

export type LegDestroyData = typeof(setmetatable({} :: { a: any, b: any, region: any }, LegDestroyData))

function LegDestroyData.new(a: any, b: any, region: any): LegDestroyData
	return setmetatable({ a = a, b = b, region = region }, LegDestroyData)
end

return LegDestroyData
