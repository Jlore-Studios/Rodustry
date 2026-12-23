--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/generators/FileMapGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a map from the content dump gets its file when it generates.

-- A sector preset's map, read from its file, with the launch loadout on the core it lands on.
--
-- The translation: the three constructors are new(map, preset), where map is a file's name or a Map, and new(preset).
-- load is what upstream's generate does with SaveIO, apart so a test can stand in for it.
--
-- The base game's presets come from the content dump, whose maps have everything but their file's path: new makes a Map
-- of one, and generate finds the file, since content can be made before there are any.
local Blocks = require("../../content/Blocks")
local CoreBlock = require("../../world/blocks/storage/CoreBlock")
local Files = require("../../arc/Files")
local Fi = require("../../arc/files/Fi")
local Geometry = require("../../arc/math/geom/Geometry")
local Schematics: any = require("../../game/Schematics")
local Vars = require("../../Vars")
local WorldGenerator = require("./WorldGenerator")

local FileMapGenerator = {}
FileMapGenerator.__index = FileMapGenerator

export type FileMapGenerator = any

FileMapGenerator.postGenerate = WorldGenerator.postGenerate

-- The first of a map's names that has a file in maps/, or the first of them all: <planet>/<name>, or <name> in the maps
-- folder itself, each without a mod's prefix too.
local function fileName(mapName: string, preset: any): string
	local candidates = { `{preset.planet.name}/{mapName}`, mapName }

	-- for modded maps, try loading without the mod prefix
	if preset.minfo.mod ~= nil then
		local baseName = string.sub(mapName, 1 + #preset.minfo.mod.name + 1)
		table.insert(candidates, `{preset.planet.name}/{baseName}`)
		table.insert(candidates, baseName)
	end

	for _, name in candidates do
		if Vars.tree:get(`maps/{name}.{Vars.mapExtension}`):exists() then
			return name
		end
	end
	return candidates[1]
end

local function named(mapName: string, preset: any): any?
	local maps: any = (Vars :: any).maps
	if maps == nil then
		return nil
	end
	return maps:loadInternalMap(fileName(mapName, preset))
end

-- A Map of a dumped one, whose file is the first its preset's could be.
local function fromDump(dumped: any, preset: any): any
	local tags = (require :: any)("../../arc/struct/StringMap").new()
	for _, pair in dumped.tags["$map"] do
		tags:put(pair[1], pair[2])
	end
	return (require :: any)("../Map").new(
		Fi.new(
			`maps/{preset.planet.name}/{preset.fileName or preset.name}.{Vars.mapExtension}`,
			Files.FileType.internal
		),
		dumped.width,
		dumped.height,
		tags,
		dumped.custom,
		dumped.version,
		dumped.build
	)
end

-- With a preset alone, make sure to override generate!
function FileMapGenerator.new(mapOr: any, presetOr: any?): FileMapGenerator
	local map, preset, found = mapOr, presetOr, true
	if type(mapOr) == "string" then
		map = named(mapOr, preset)
	elseif preset == nil then
		map, preset = (Vars :: any).emptyMap, mapOr
	elseif type(mapOr) == "table" and mapOr["$class"] == "mindustry.maps.Map" then
		map = fromDump(mapOr, preset)
		found = false
	end
	return setmetatable({ map = map, preset = preset, found = found }, FileMapGenerator) :: any
end

-- Loads the map's file into the world, as the sector's.
function FileMapGenerator.load(map: any, sector: any?)
	local context = (Vars :: any).world:filterContext(map)
	function context.getSector(): any?
		return sector
	end
	function context.finish()
		context.applyFilters()
		-- not the world's own end: don't call world load event twice
	end
	local SaveIO = (require :: any)("../../io/SaveIO")
	SaveIO.load(map.file, context)
end

function FileMapGenerator.generate(self: FileMapGenerator, _tiles: any, params: any)
	local map, preset = self.map, self.preset
	if map == nil then
		error("RuntimeException: Generator has null map, cannot be used.", 2)
	end

	local world: any = Vars.world
	local sector = Vars.state.rules.sector

	if not self.found then
		self.found = true
		map.file = Vars.tree:get(`maps/{fileName(preset.fileName or preset.name, preset)}.{Vars.mapExtension}`)
	end

	world:setGenerating(false)
	FileMapGenerator.load(map, sector)
	world:setGenerating(true)

	-- loading makes a new state
	local state = Vars.state
	-- make sure sector is maintained - don't reset it after map load.
	if sector ~= nil then
		state.rules.sector = sector
	end

	local tiles = world.tiles
	local rules = state.rules
	local defaultTeam = rules.defaultTeam

	local anyCores = false

	-- TODO: unsure if indexer even works at this stage
	local coreTypeToUse = if defaultTeam:cores():isEmpty() then sector.planet.defaultCore else defaultTeam:core().block

	local function startingItems(tile: any)
		if preset.addStartingItems or not preset.planet.allowLaunchLoadout then
			tile.build.items:clear()
			tile.build.items:add(rules.loadout)
		end
	end

	for _, tile in tiles do
		if tile:overlay() == Blocks.spawn then
			local rad = 10
			-- upstream asks the spawn's own overlay each time, which is no ore, so this clears nothing
			Geometry.circle(tile.x, tile.y, tiles.width, tiles.height, rad, function(_wx: number, _wy: number)
				if tile:overlay().itemDrop ~= nil then
					tile:clearOverlay()
				end
			end)
		end

		if params.corePositionOverride ~= 0 and sector ~= nil then
			if tile:pos() == params.corePositionOverride then
				if sector:allowLaunchLoadout() then
					Schematics.placeLaunchLoadout(tile.x, tile.y)
				else
					-- if there's an override and no loadout schematic is allowed, try to place a fitting core instead.
					tile:setBlock(coreTypeToUse, defaultTeam, 0)
				end
				anyCores = true

				startingItems(tile)
			elseif
				tile.build ~= nil
				and CoreBlock.instanceOf(tile.build.block)
				and tile:team() == defaultTeam
				and tile.build:pos() ~= params.corePositionOverride
			then
				-- other cores placed must be cleared; they have been overridden
				tile:remove()
			end
		elseif
			tile:isCenter()
			and CoreBlock.instanceOf(tile:block())
			and tile:team() == defaultTeam
			and not anyCores
		then
			if sector ~= nil and sector:allowLaunchLoadout() then
				Schematics.placeLaunchLoadout(tile.x, tile.y)
			end
			anyCores = true

			startingItems(tile)
		end
	end

	if not anyCores then
		error("IllegalArgumentException: All maps must have a core.", 2)
	end

	(state :: any).map = map
end

return FileMapGenerator
