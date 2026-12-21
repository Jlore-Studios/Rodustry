--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/WorldParams.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none.

-- Parameters for loading or generating a world, handed to World's load calls.
local WorldParams = {}
WorldParams.__index = WorldParams

type Fields = {
	-- For sectors: World generator seed offset.
	seedOffset: number,
	-- For sectors: Whether to save the info once the map is generated. A value of 'false' is used for editor generation.
	saveInfo: boolean,
	-- Position in packed x/y format - not array format. Overrides the core position when generating with a
	-- FileMapGenerator. 0 to disable.
	corePositionOverride: number,
}

export type WorldParams = typeof(setmetatable({} :: Fields, WorldParams))

function WorldParams.new(): WorldParams
	return setmetatable({ seedOffset = 0, saveInfo = true, corePositionOverride = 0 } :: Fields, WorldParams)
end

return WorldParams
