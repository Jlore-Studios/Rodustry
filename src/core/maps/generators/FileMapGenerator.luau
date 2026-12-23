--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/generators/FileMapGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: everything but loading the map's file.

-- A sector preset's map, read from its file, with the launch loadout on the core it lands on.
--
-- The translation: the three constructors are new(map, preset), where map is a file's name or a Map, and new(preset).
--
-- Partial (port/status.json): FileMapGenerator.load errors "not yet ported" until SaveIO and World's FilterContext land,
-- and so do a map's name once there is a Vars.maps, and new(preset), which needs Vars.emptyMap.
local Blocks = require("../../content/Blocks")
local CoreBlock = require("../../world/blocks/storage/CoreBlock")
local Geometry = require("../../arc/math/geom/Geometry")
local Schematics: any = require("../../game/Schematics")
local Vars = require("../../Vars")
local WorldGenerator = require("./WorldGenerator")

local FileMapGenerator = {}
FileMapGenerator.__index = FileMapGenerator

export type FileMapGenerator = any

FileMapGenerator.postGenerate = WorldGenerator.postGenerate

local function notPorted(what: string): never
	error(`FileMapGenerator: not yet ported ({what})`, 3)
end

-- The map of a preset's file: <planet>/<name>, or <name> in the maps folder itself, each without a mod's prefix too.
local function named(_mapName: string, _preset: any): any?
	-- if you're loading maps, Vars.maps is there; without it the generator has none, as upstream's
	if (Vars :: any).maps == nil then
		return nil
	end
	return notPorted("Maps.loadInternalMap")
end

-- With a preset alone, make sure to override generate!
function FileMapGenerator.new(mapOr: any, presetOr: any?): FileMapGenerator
	local map, preset = mapOr, presetOr
	if type(mapOr) == "string" then
		map = named(mapOr, preset)
	elseif preset == nil then
		map, preset = (Vars :: any).emptyMap, mapOr
		if map == nil then
			return notPorted("Vars.emptyMap")
		end
	end
	return setmetatable({ map = map, preset = preset }, FileMapGenerator) :: any
end

-- SaveIO.load(map.file, a FilterContext whose sector is this one, and whose end applies the map's filters and doesn't
-- fire the world's load event a second time).
function FileMapGenerator.load(_map: any, _sector: any?)
	notPorted("SaveIO")
end

function FileMapGenerator.generate(self: FileMapGenerator, _tiles: any, params: any)
	local map, preset = self.map, self.preset
	if map == nil then
		error("RuntimeException: Generator has null map, cannot be used.", 2)
	end

	local world: any = Vars.world
	local state = Vars.state
	local sector = state.rules.sector

	world:setGenerating(false)
	FileMapGenerator.load(map, sector)
	world:setGenerating(true)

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
