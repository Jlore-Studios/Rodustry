--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Weather.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the generated entity as an assembly; no drawing.

-- Weather that is happening: mindustry.gen.WeatherState, assembled from WeatherStateComp and what it depends on
-- (docs/ENTITY_COMPONENTS.md). The tracker records it under Weather's entry.
local EntityProcess = require("./EntityProcess")
local WeatherStateComp = require("./comp/WeatherStateComp")

return EntityProcess.define({
	name = "WeatherState",
	value = { WeatherStateComp },
	classId = 14,
	pooled = true,
})
