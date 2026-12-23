--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/SectorPresets.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the presets' values are data, which ContentData builds.

-- The base game's sectors that have a map of their own. Upstream's load() constructs each with its values in code. Here
-- load() has ContentData build them from the content dump (./data/sector.luau), which sets these fields, upstream's
-- names (SectorPresets.groundZero), as it goes; each is nil until load() runs. ContentData.finish sets their values once
-- every type is loaded. Between Serpulo's and Erekir's, SectorSubmissions registers the ones players made, as upstream.
local ContentData = require("./ContentData")
local SectorSubmissions = require("../maps/SectorSubmissions")

local SectorPresets: { [string]: any } = {}

-- Loads a planet's presets that a field here names. SectorSubmissions' have none.
local function loadPlanet(planet: string)
	ContentData.load("sector", "SectorPresets", SectorPresets, function(entry: any): boolean
		return entry["$field"] ~= nil and entry.planet["$ref"] == "planet/" .. planet
	end)
end

function SectorPresets.load()
	loadPlanet("serpulo")
	SectorSubmissions.registerSectors()
	loadPlanet("erekir")
end

return SectorPresets
