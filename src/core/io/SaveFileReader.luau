--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/SaveFileReader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: the renamed-content maps and mapFallback.

-- The base of every save version's reader and writer.
--
-- Partial (port/status.json): the region and chunk readers and writers (readRegion, writeChunk, readStringMap and the
-- rest) come with the save format (M9), over the ported data streams. They error "not yet ported" until then.
local ObjectMap = require("../arc/struct/ObjectMap")

local SaveFileReader = {}
SaveFileReader.__index = SaveFileReader

-- The current names of renamed content, by their old names, for saves that hold the old ones.
SaveFileReader.fallback = ObjectMap.of(
	"dart-mech-pad",
	"legacy-mech-pad",
	"dart-ship-pad",
	"legacy-mech-pad",
	"javelin-ship-pad",
	"legacy-mech-pad",
	"trident-ship-pad",
	"legacy-mech-pad",
	"glaive-ship-pad",
	"legacy-mech-pad",
	"alpha-mech-pad",
	"legacy-mech-pad",
	"tau-mech-pad",
	"legacy-mech-pad",
	"omega-mech-pad",
	"legacy-mech-pad",
	"delta-mech-pad",
	"legacy-mech-pad",

	"draug-factory",
	"legacy-unit-factory",
	"spirit-factory",
	"legacy-unit-factory",
	"phantom-factory",
	"legacy-unit-factory",
	"wraith-factory",
	"legacy-unit-factory",
	"ghoul-factory",
	"legacy-unit-factory-air",
	"revenant-factory",
	"legacy-unit-factory-air",
	"dagger-factory",
	"legacy-unit-factory",
	"crawler-factory",
	"legacy-unit-factory",
	"titan-factory",
	"legacy-unit-factory-ground",
	"fortress-factory",
	"legacy-unit-factory-ground",

	"mass-conveyor",
	"payload-conveyor",
	"vestige",
	"scepter",
	"turbine-generator",
	"steam-generator",

	"rocks",
	"stone-wall",
	"sporerocks",
	"spore-wall",
	"icerocks",
	"ice-wall",
	"dunerocks",
	"dune-wall",
	"sandrocks",
	"sand-wall",
	"shalerocks",
	"shale-wall",
	"snowrocks",
	"snow-wall",
	"saltrocks",
	"salt-wall",
	"dirtwall",
	"dirt-wall",

	"ignarock",
	"basalt",
	"holostone",
	"dacite",
	"holostone-wall",
	"dacite-wall",
	"rock",
	"boulder",
	"snowrock",
	"snow-boulder",
	"cliffs",
	"stone-wall",
	"craters",
	"crater-stone",
	"deepwater",
	"deep-water",
	"water",
	"shallow-water",
	"sand",
	"sand-floor",
	"slag",
	"molten-slag",

	"cryofluidmixer",
	"cryofluid-mixer",
	"block-forge",
	"constructor",
	"block-unloader",
	"payload-unloader",
	"block-loader",
	"payload-loader",
	"thermal-pump",
	"impulse-pump",
	"alloy-smelter",
	"surge-smelter",
	"steam-vent",
	"rhyolite-vent",
	"fabricator",
	"tank-fabricator",
	"basic-reconstructor",
	"refabricator"
)

-- The current names of renamed blocks, by their old names, for mods that refer to the old ones.
SaveFileReader.modContentNameMap =
	ObjectMap.of("craters", "crater-stone", "deepwater", "deep-water", "water", "shallow-water", "slag", "molten-slag")

function SaveFileReader.mapFallback(name: string): string
	return SaveFileReader.fallback:get(name, name)
end

local function notPorted(what: string): never
	error(`SaveFileReader: not yet ported ({what})`, 3)
end

for _, method in
	{
		"readRegion",
		"writeRegion",
		"writeChunk",
		"readChunk",
		"readChunkReads",
		"skipChunk",
		"readLegacyShortChunk",
		"skipLegacyShortChunk",
		"writeStringMap",
		"readStringMap",
	}
do
	(SaveFileReader :: any)[method] = function()
		notPorted(`{method}: the save format`)
	end
end

return SaveFileReader
