--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Planets.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the planets' values are data.

-- The base game's planets. Upstream's load() constructs each with its values in code (the asteroids through
-- its private makeAsteroid). Here load() has ContentData build them from the content dump (./data/planet.luau),
-- which sets these fields, upstream's names (Planets.serpulo), as it goes; each is nil until load() runs.
-- ContentData.finish sets their values once every type is loaded.
--
-- A new Rules reads Planets.serpulo from Rules.holders, which this module fills as it loads (Rules' header says why).
local ContentData = require("./ContentData")
local Rules = require("../game/Rules")

local Planets: { [string]: any } = {}

Rules.holders.Planets = Planets

function Planets.load()
	ContentData.load("planet", "Planets", Planets)
end

return Planets
