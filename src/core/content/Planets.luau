--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Planets.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the planets' values are data, but for their ruleSetters.

-- The base game's planets. Upstream's load() constructs each with its values in code (the asteroids through
-- its private makeAsteroid). Here load() has ContentData build them from the content dump (./data/planet.luau),
-- which sets these fields, upstream's names (Planets.serpulo), as it goes; each is nil until load() runs.
-- ContentData.finish sets their values once every type is loaded. A lambda isn't data: ruleSetters are here.
--
-- A new Rules reads Planets.serpulo from Rules.holders, which load() sets (Rules' header says why).
local ContentData = require("./ContentData")
local Rules = require("../game/Rules")
local Team = require("../game/Team") :: any

local Planets: { [string]: any } = {}

function Planets.load()
	ContentData.load("planet", "Planets", Planets)
	Rules.holders.Planets = Planets

	Planets.erekir.ruleSetter = function(r: any)
		r.waveTeam = Team.malis
		r.placeRangeCheck = false
		r.hideSpawns = false
		r.fog = true
		r.staticFog = true
		r.lighting = false
		r.coreDestroyClear = true
		r.onlyDepositCore = true
	end

	Planets.serpulo.ruleSetter = function(r: any)
		r.waveTeam = Team.crux
		r.placeRangeCheck = false
		r.hideSpawns = true
		r.derelictRepair = true
		r.coreDestroyClear = true
	end
end

return Planets
