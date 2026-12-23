--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/WorldContext.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: an interface's default methods, for contexts to copy.

-- Where map and save loading puts the tiles it reads: the live world is one, and so are the
-- preview and editor contexts. A class that provides a context defines tile, resize,
-- create, isGenerating, begin and end, and copies the default methods it doesn't define
-- itself (context.isMap = WorldContext.isMap), as Position's classes copy its defaults.
-- Java's end() is a Luau keyword, so it is finish. A context's functions close over the world
-- they fill and take no self: context.tile(i), context.finish().
local WorldContext = {}

export type WorldContext = {
	-- Return a tile in the tile array.
	tile: (index: number) -> any,
	-- Create the tile array.
	resize: (width: number, height: number) -> (),
	-- This should create a tile and put it into the tile array, then return it.
	create: (x: number, y: number, floorID: number, overlayID: number, wallID: number) -> any,
	-- Returns whether the world is already generating.
	isGenerating: () -> boolean,
	-- Begins generating.
	begin: () -> (),
	-- End generating, prepares tiles. Java's end().
	finish: () -> (),
	onReadBuilding: () -> (),
	onReadTileData: () -> (),
	getSector: () -> any?,
	isMap: () -> boolean,
}

-- Called when a building is finished reading.
function WorldContext.onReadBuilding() end

-- Called when data finishes reading for a tile.
function WorldContext.onReadTileData() end

function WorldContext.getSector(): any?
	return nil
end

-- Whether the SaveLoadEvent fired after the end should be counted as a new map load.
function WorldContext.isMap(): boolean
	return false
end

return WorldContext
