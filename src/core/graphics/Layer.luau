--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/Layer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: floats rounded to 32 bits; end is Layer["end"].

-- The layers things draw on, lowest first. Each is a Java float, rounded to 32 bits (Num.f32). The field end is a Luau
-- keyword: Layer["end"].
local Num = require("../java/Num")

local f32 = Num.f32

local Layer = table.freeze({
	-- min layer
	min = -11,

	-- background, which may be planets or an image or nothing at all
	background = -10,

	-- floor tiles
	floor = 0,

	-- scorch marks on the floor
	scorch = 10,

	-- things such as spent casings or rubble
	debris = 20,

	-- stuff under blocks, like connections of conveyors/conduits
	blockUnder = 29.5,

	-- base block layer - most blocks go here
	block = 30,

	-- layer for cracks over blocks, batched to prevent excessive texture swaps
	blockCracks = f32(30 + f32(0.1)),

	-- some blocks need to draw stuff after cracks
	blockAfterCracks = f32(30 + f32(0.2)),

	-- informal layer used for additive blending overlay, grouped together to reduce draw calls
	blockAdditive = 31,

	-- props such as boulders
	blockProp = 32,

	-- things drawn over blocks (intermediate layer)
	blockOver = 35,

	-- blocks currently in progress *shaders used*
	blockBuilding = 40,

	-- turrets
	turret = 50,

	-- special layer for turret additive blending heat stuff
	turretHeat = f32(50.1),

	-- ground units
	groundUnit = 60,

	-- power lines
	power = 70,

	-- certain multi-legged units
	legUnit = 75,

	-- darkness over block clusters
	darkness = 80,

	-- building plans
	plans = 85,

	-- flying units (low altitude)
	flyingUnitLow = 90,

	-- bullets *bloom begin*
	bullet = 100,

	-- effects *bloom end*
	effect = 110,

	-- flying units
	flyingUnit = 115,

	-- overlaid UI, like block config guides
	overlayUI = 120,

	-- build beam effects
	buildBeam = 122,

	-- shield effects
	shields = 125,

	-- weather effects, e.g. rain and snow
	weather = 130,

	-- light rendering *shaders used*
	light = 140,

	-- names of players in the game
	playerName = 150,

	-- fog of war effect, if applicable
	fogOfWar = 155,

	-- space effects, currently only the land and launch effects
	space = 160,

	-- the end of all layers
	["end"] = 200,

	-- things after pixelation - used for text
	endPixeled = 210,

	-- max layer
	max = 220,
})

return Layer
