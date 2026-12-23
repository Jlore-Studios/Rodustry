--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/CampaignRules.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Groups is required on first use.

-- The rules a player picks for a planet's campaign, laid over each sector's.
local Difficulty = require("./Difficulty")
local Num = require("../java/Num")
local Rules = require("./Rules")
local Vars = require("../Vars")

local CampaignRules = {}
CampaignRules.__index = CampaignRules

export type CampaignRules = typeof(setmetatable(
	{} :: {
		difficulty: Difficulty.Difficulty,
		fog: boolean,
		hideSpawns: boolean,
		sectorInvasion: boolean,
		randomWaveAI: boolean,
		legacyLaunchPads: boolean,
		rtsAI: boolean,
		clearSectorOnLose: boolean,
		pauseDisabled: boolean,
	},
	CampaignRules
))

function CampaignRules.new(): CampaignRules
	return setmetatable({
		difficulty = Difficulty.normal,
		fog = false,
		hideSpawns = false,
		sectorInvasion = false,
		randomWaveAI = false,
		legacyLaunchPads = false,
		rtsAI = false,
		clearSectorOnLose = false,
		pauseDisabled = false,
	}, CampaignRules)
end

function CampaignRules.apply(self: CampaignRules, planet: any, rules: Rules.Rules)
	rules.fog = self.fog
	rules.staticFog = self.fog
	rules.hideSpawns = self.hideSpawns
	rules.randomWaveAI = self.randomWaveAI
	rules.pauseDisabled = self.pauseDisabled
	rules.objectiveTimerMultiplier = self.difficulty.waveTimeMultiplier
	local waveRules = rules.teams:get(rules.waveTeam)
	if planet.showRtsAIRule then
		-- if attackMode becomes false (waves enabled), turn off RTS AI
		local enabled = self.rtsAI and rules.attackMode
		local swapped = waveRules.rtsAi ~= enabled

		waveRules.rtsAi = enabled
		waveRules.rtsMaxSquad = 15

		if swapped and Vars.state:isGame() then
			for _, u in (require :: any)("../gen/Groups").unit do
				if u.team == rules.waveTeam and not u:isPlayer() then
					u:resetController()
				end
			end
		end
	end
	waveRules.blockHealthMultiplier = self.difficulty.enemyHealthMultiplier
	waveRules.unitHealthMultiplier = self.difficulty.enemyHealthMultiplier
	waveRules.unitCostMultiplier = Num.f32(1 / self.difficulty.enemySpawnMultiplier)
	waveRules.unitBuildSpeedMultiplier = self.difficulty.enemySpawnMultiplier
end

return CampaignRules
