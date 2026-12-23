--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/Planets.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the planets' values are data; their mesh loaders and ruleSetters are here.

-- The base game's planets. Upstream's load() constructs each with its values in code (the asteroids through
-- its private makeAsteroid). Here load() has ContentData build them from the content dump (./data/planet.luau),
-- which sets these fields, upstream's names (Planets.serpulo), as it goes; each is nil until load() runs.
-- ContentData.finish sets their values once every type is loaded. The loaders of their meshes and their ruleSetters are
-- code, which the dump only names: load() sets those, and finish leaves them.
--
-- A new Rules reads Planets.serpulo from Rules.holders, which load() sets (Rules' header says why).
local Color = require("../arc/graphics/Color")
local ContentData = require("./ContentData")
local HexMesh = require("../graphics/g3d/HexMesh")
local HexSkyMesh = require("../graphics/g3d/HexSkyMesh")
local Mat3D = require("../arc/math/geom/Mat3D")
local MatMesh = require("../graphics/g3d/MatMesh")
local MultiMesh = require("../graphics/g3d/MultiMesh")
local NoiseMesh = require("../graphics/g3d/NoiseMesh")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Rand = require("../arc/math/Rand")
local Rules = require("../game/Rules")
local SunMesh = require("../graphics/g3d/SunMesh")
local Team = require("../game/Team")
local Tmp = require("../arc/util/Tmp")

local f32 = Num.f32

local Planets: { [string]: any } = {}

local function setLoaders()
	local sun, erekir, tantros, serpulo = Planets.sun, Planets.erekir, Planets.tantros, Planets.serpulo

	sun.meshLoader = function(): any
		return SunMesh.new(sun, 4, 5, 0.3, 1.7, 1.2, 1, f32(1.1), {
			Color.valueOf("ff7a38"),
			Color.valueOf("ff9638"),
			Color.valueOf("ffc64c"),
			Color.valueOf("ffc64c"),
			Color.valueOf("ffe371"),
			Color.valueOf("f4ee8e"),
		})
	end

	erekir.meshLoader = function(): any
		return HexMesh.new(erekir, 5)
	end
	-- stylua: ignore
	erekir.cloudMeshLoader = function(): any
		return MultiMesh.new({
			HexSkyMesh.new(erekir, 2, f32(0.15), f32(0.14), 5, Color.valueOf("eba768"):aFloat(0.75), 2, f32(0.42), 1, f32(0.43)),
			HexSkyMesh.new(erekir, 3, f32(0.6), f32(0.15), 5, Color.valueOf("eea293"):aFloat(0.75), 2, f32(0.42), f32(1.2), f32(0.45)),
		})
	end

	tantros.meshLoader = function(): any
		return HexMesh.new(tantros, 4)
	end

	serpulo.meshLoader = function(): any
		return HexMesh.new(serpulo, 6)
	end
	-- stylua: ignore
	serpulo.cloudMeshLoader = function(): any
		return MultiMesh.new({
			HexSkyMesh.new(serpulo, 11, f32(0.15), f32(0.13), 5, Color.new():set(Pal.spore):mul(f32(0.9)):aFloat(0.75), 2, f32(0.45), f32(0.9), f32(0.38)),
			HexSkyMesh.new(serpulo, 1, f32(0.6), f32(0.16), 5, Color.white:cpy():lerp(Pal.spore, f32(0.55)):aFloat(0.75), 2, f32(0.45), 1, f32(0.41)),
		})
	end
end

local function setRuleSetters()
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

-- makeAsteroid's loader: a rock of blocks' map colors, with smaller ones around it. The blocks are named, since they are
-- loaded after the planets are made.
local function setAsteroidLoader(
	planet: any,
	baseName: string,
	tintName: string,
	seed: number,
	tintThresh: number,
	pieces: number,
	scale: number
)
	planet.meshLoader = function(): any
		local Blocks = (require :: any)("./Blocks")
		local base, tint = Blocks[baseName], Blocks[tintName]
		planet.iconColor = tint.mapColor
		local tinted = tint.mapColor:cpy():aFloat(f32(1 - tint.mapColor.a))
		local meshes = {}
		local color = base.mapColor
		local rand = Rand.new(planet.id + 2)

		-- stylua: ignore
		table.insert(meshes, NoiseMesh.new(
			planet, seed, 2, planet.radius, 2, f32(0.55), f32(0.45), 14,
			color, tinted, 3, f32(0.6), f32(0.38), tintThresh
		))

		for j = 0, pieces - 1 do
			-- stylua: ignore
			local piece = NoiseMesh.new(
				planet, seed + j + 1, 1, f32(f32(0.022) + f32(rand:random(f32(0.039)) * scale)), 2, f32(0.6), f32(0.38), 20,
				color, tinted, 3, f32(0.6), f32(0.38), tintThresh
			)
			local at = Tmp.v31:setToRandomDirection(rand):setLength(f32(rand:random(f32(0.44), f32(1.4)) * scale))
			table.insert(meshes, MatMesh.new(piece, (Mat3D :: any).new():setToTranslation(at)))
		end

		return MultiMesh.new(meshes)
	end
end

function Planets.load()
	ContentData.load("planet", "Planets", Planets)
	setLoaders()
	setRuleSetters()
	setAsteroidLoader(Planets.gier, "ferricStoneWall", "carbonWall", -5, f32(0.4), 7, 1)
	setAsteroidLoader(Planets.notva, "ferricStoneWall", "beryllicStoneWall", -4, f32(0.55), 9, f32(1.3))
	setAsteroidLoader(Planets.verilus, "stoneWall", "iceWall", -1, 0.5, 12, 2)
	Rules.holders.Planets = Planets
end

return Planets
