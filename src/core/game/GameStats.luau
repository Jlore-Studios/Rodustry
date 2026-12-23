--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/GameStats.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Statistics for one game, shown when it's over.
local ObjectIntMap = require("../arc/struct/ObjectIntMap")

local GameStats = {}
GameStats.__index = GameStats

export type GameStats = typeof(setmetatable(
	{} :: {
		-- Enemy (red team) units destroyed.
		enemyUnitsDestroyed: number,
		-- Total waves lasted.
		wavesLasted: number,
		-- Friendly buildings fully built.
		buildingsBuilt: number,
		-- Friendly buildings fully deconstructed.
		buildingsDeconstructed: number,
		-- Friendly buildings destroyed.
		buildingsDestroyed: number,
		-- Total units created by any means.
		unitsCreated: number,
		-- Record of blocks that have been placed by count. Used for objectives only.
		placedBlockCount: ObjectIntMap.ObjectIntMap,
		-- Record of enemy blocks that have been destroyed (from any source) by count.
		destroyedBlockCount: ObjectIntMap.ObjectIntMap,
		-- Record of items that have entered the core through transport blocks. Used for tutorial objectives only.
		-- This can easily be "spoofed" with unloaders, so don't use it for anything remotely important.
		coreItemCount: ObjectIntMap.ObjectIntMap,
	},
	GameStats
))

function GameStats.new(): GameStats
	return setmetatable({
		enemyUnitsDestroyed = 0,
		wavesLasted = 0,
		buildingsBuilt = 0,
		buildingsDeconstructed = 0,
		buildingsDestroyed = 0,
		unitsCreated = 0,
		placedBlockCount = ObjectIntMap.new(),
		destroyedBlockCount = ObjectIntMap.new(),
		coreItemCount = ObjectIntMap.new(),
	}, GameStats)
end

function GameStats.getPlaced(self: GameStats, block: any): number
	return self.placedBlockCount:get(block, 0)
end

function GameStats.getDestroyed(self: GameStats, block: any): number
	return self.destroyedBlockCount:get(block, 0)
end

return GameStats
