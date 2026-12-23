--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/CampaignStats.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: playtime, a long, is one number, exact to 2^53.

-- Statistics for a specific planet's campaign.
local ObjectIntMap = require("../arc/struct/ObjectIntMap")

local CampaignStats = {}
CampaignStats.__index = CampaignStats

export type CampaignStats = typeof(setmetatable(
	{} :: {
		-- Enemy units destroyed by type.
		enemyUnitsDestroyed: ObjectIntMap.ObjectIntMap,
		-- Record of enemy blocks that have been destroyed (from any source) by count.
		enemyBuildingsDestroyed: ObjectIntMap.ObjectIntMap,
		-- Player team units produced by type.
		unitsProduced: ObjectIntMap.ObjectIntMap,
		-- Player team units destroyed by type.
		unitsDestroyed: ObjectIntMap.ObjectIntMap,
		-- Record of blocks that have been placed by count.
		buildingsBuilt: ObjectIntMap.ObjectIntMap,
		-- Record of blocks that have been deconstructed by count.
		buildingsDeconstructed: ObjectIntMap.ObjectIntMap,
		-- Record of blocks that have been destroyed by count.
		buildingsDestroyed: ObjectIntMap.ObjectIntMap,
		-- Total campaign playtime in milliseconds.
		playtime: number,
		-- Total game-overs.
		sectorsLost: number,
		-- Total times a sector has been captured. If you lose (or get invaded) and re-capture something, this still
		-- counts.
		sectorsCaptured: number,
		-- Total waves lasted.
		wavesLasted: number,
	},
	CampaignStats
))

function CampaignStats.new(): CampaignStats
	return setmetatable({
		enemyUnitsDestroyed = ObjectIntMap.new(),
		enemyBuildingsDestroyed = ObjectIntMap.new(),
		unitsProduced = ObjectIntMap.new(),
		unitsDestroyed = ObjectIntMap.new(),
		buildingsBuilt = ObjectIntMap.new(),
		buildingsDeconstructed = ObjectIntMap.new(),
		buildingsDestroyed = ObjectIntMap.new(),
		playtime = 0,
		sectorsLost = 0,
		sectorsCaptured = 0,
		wavesLasted = 0,
	}, CampaignStats)
end

return CampaignStats
