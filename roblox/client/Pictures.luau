--!strict
-- Rodustry: original file (GPL-3.0).
-- The images of upstream's core/assets that the game loads by name, apart from its atlas, and their sizes in
-- pixels. Not its logo, which isn't Rodustry's to use (LICENSES.md).
return table.freeze({
	-- The sky around the planets (PlanetRenderer's CubemapMesh).
	["cubemaps/stars/back.png"] = { 1024, 1024 },
	["cubemaps/stars/bottom.png"] = { 1024, 1024 },
	["cubemaps/stars/front.png"] = { 1024, 1024 },
	["cubemaps/stars/left.png"] = { 1024, 1024 },
	["cubemaps/stars/right.png"] = { 1024, 1024 },
	["cubemaps/stars/top.png"] = { 1024, 1024 },
	["sprites/caustics.png"] = { 256, 256 },
	["sprites/clouds.png"] = { 256, 256 },
	["sprites/distortAlpha.png"] = { 128, 128 },
	["sprites/error.png"] = { 48, 48 },
	["sprites/fog.png"] = { 256, 256 },
	["sprites/noise.png"] = { 128, 128 },
	["sprites/noiseAlpha.png"] = { 128, 128 },
	["sprites/planets/erekir.png"] = { 512, 512 },
	["sprites/planets/serpulo.png"] = { 512, 512 },
	["sprites/rays.png"] = { 512, 512 },
	["sprites/schematic-background.png"] = { 32, 32 },
	["sprites/space.png"] = { 2048, 2048 },
}) :: { [string]: { number } }
