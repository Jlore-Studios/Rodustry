--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/maps/generators/WorldGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface's default method, for its classes to copy.

-- Whatever fills a world: generate(tiles, params). A class that implements it defines generate and copies the rest.
local WorldGenerator = {}

-- Do not modify tiles here. This is only for specialized configuration.
function WorldGenerator.postGenerate(_self: any, _tiles: any) end

return table.freeze(WorldGenerator)
