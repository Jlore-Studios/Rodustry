--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/generators/FileMapGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one new; find is apart from it; a host may rest between rows (Threads.rest).

-- A sector preset's map, read from its file, with the launch loadout on the core it lands on.
--
-- The translation: the three constructors are new(map, preset), where map is a file's name or a Map, and new(preset).
-- Which file a name is, find says, since SectorPreset asks for a dumped map's too.
local Blocks = require("../../content/Blocks")
local CoreBlock = require("../../world/blocks/storage/CoreBlock")
local Geometry = require("../../arc/math/geom/Geometry")
local Schematics: any = require("../../game/Schematics")
local Threads = require("../../arc/util/Threads")
local Vars = require("../../Vars")
local WorldGenerator = require("./WorldGenerator")

local FileMapGenerator = {}
FileMapGenerator.__index = FileMapGenerator

export type FileMapGenerator = any

-- On first use: saves have content in them, which has this in it.
local saveIO: any = nil
local function SaveIO(): any
	if saveIO == nil then
		saveIO = (require :: any)("../../io/SaveIO")
	end
	return saveIO
end

FileMapGenerator.postGenerate = WorldGenerator.postGenerate

-- The name of a preset's map in the maps folder: the first whose file is there, or else the first of them all.
function FileMapGenerator.find(mapName: string, preset: any): string
	-- <planetname>/<mapname>.msav, then <mapname>.msav (directly in maps folder)
	local candidates = { preset.planet.name .. "/" .. mapName, mapName }

	-- for modded maps, try loading without the mod prefix
	if preset.minfo.mod ~= nil then
		local baseName = string.sub(mapName, 2 + #preset.minfo.mod.name)

		table.insert(candidates, preset.planet.name .. "/" .. baseName)
		table.insert(candidates, baseName)
	end

	-- find the first matching candidate to load
	for _, name in candidates do
		if Vars.tree:get("maps/" .. name .. "." .. Vars.mapExtension):exists() then
			return name
		end
	end
	return candidates[1]
end

-- With a preset alone, make sure to override generate!
function FileMapGenerator.new(mapOr: any, presetOr: any?): FileMapGenerator
	local map, preset = mapOr, presetOr
	if type(mapOr) == "string" then
		local maps = Vars.maps
		map = if maps == nil then nil else maps:loadInternalMap(FileMapGenerator.find(mapOr, preset))
	elseif preset == nil then
		map, preset = Vars.emptyMap, mapOr
	end
	return setmetatable({ map = map, preset = preset }, FileMapGenerator) :: any
end

function FileMapGenerator.generate(self: FileMapGenerator, _tiles: any, params: any)
	local map, preset = self.map, self.preset
	if map == nil then
		error("RuntimeException: Generator has null map, cannot be used.", 2)
	end

	local world: any = Vars.world
	local sector = Vars.state.rules.sector

	world:setGenerating(false)
	local context = world:filterContext(map)
	function context.getSector(): any
		return sector
	end
	-- no super.end(), don't call world load event twice
	context.finish = context.applyFilters
	SaveIO().load(map.file, context)
	world:setGenerating(true)

	-- loading made a new state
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
		if tile.x == 0 then
			Threads.rest()
		end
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
