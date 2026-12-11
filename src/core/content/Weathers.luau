--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Weathers.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the weathers' values are data, which ContentData builds.

-- The base game's weathers: rain, snow, sandstorm, sporestorm, fog and suspendParticles. Upstream's load() constructs
-- each with its values in code. Here load() has ContentData build them from the content dump (./data/weather.luau),
-- which sets these fields, upstream's names (Weathers.rain), as it goes; each is nil until load() runs.
-- ContentData.finish sets their values once every type is loaded.
local ContentData = require("./ContentData")

local Weathers: { [string]: any } = {}

function Weathers.load()
	ContentData.load("weather", "Weathers", Weathers)
end

return Weathers
