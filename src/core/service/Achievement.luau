--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/service/Achievement.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an enum whose constants hold state is a table of objects; a field that shares a method's name is renamed.

-- The achievements a game service gives.
--
-- The translation:
-- - A constant is an object, Achievement.kill1kEnemies, with its name and ordinal. Achievement.all has them in order.
-- - The stat field is statField, beside the method.
local OS = require("../arc/util/OS")
local SStat = require("./SStat")
local lazy = require("../java/lazy")

local Achievement = {}
Achievement.__index = Achievement

export type Achievement = any

-- Vars makes a GameService as it loads.
local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)

-- Each achievement, and for one that is triggered when a stat reaches a number, the stat and the number.
local constants: { { any } } = {
	{ "kill1kEnemies", SStat.unitsDestroyed, 1000 },
	{ "kill100kEnemies", SStat.unitsDestroyed, 100_000 },
	{ "launch100kItems", SStat.itemsLaunched, 100_000 },
	{ "produce5kMin", SStat.maxProduction, 5000 },
	{ "produce50kMin", SStat.maxProduction, 50_000 },
	{ "win10Attack", SStat.attacksWon, 10 },
	{ "win10PvP", SStat.pvpsWon, 10 },
	{ "defeatAttack5Waves" },
	{ "launch30Times", SStat.timesLaunched, 30 },
	{ "captureBackground" },
	{ "survive100Waves", SStat.maxWavesSurvived, 100 },
	{ "researchAll" },
	{ "shockWetEnemy" },
	{ "killEnemyPhaseWall" },
	{ "researchRouter" },
	{ "place10kBlocks", SStat.blocksBuilt, 10_000 },
	{ "destroy1kBlocks", SStat.blocksDestroyed, 1000 },
	{ "overheatReactor", SStat.reactorsOverheated, 1 },
	{ "make10maps", SStat.mapsMade, 10 },
	{ "downloadMapWorkshop" },
	{ "publishMap", SStat.mapsPublished, 1 },
	{ "defeatBoss", SStat.bossesDefeated, 1 },
	{ "captureAllSectors" },
	{ "control10Sectors", SStat.sectorsControlled, 10 },
	{ "drop10kitems" },
	{ "powerupImpactReactor" },
	{ "obtainThorium" },
	{ "obtainTitanium" },
	{ "suicideBomb" },
	{ "buildGroundFactory" },
	{ "issueAttackCommand" },
	{ "active100Units", SStat.maxUnitActive, 100 },
	{ "build1000Units", SStat.unitsBuilt, 1000 },
	{ "buildAllUnits", SStat.unitTypesBuilt, 50 },
	{ "buildT5" },
	{ "pickupT5" },
	{ "active10Polys" },
	{ "dieExclusion" },
	{ "drown" },
	{ "fillCoreAllCampaign" },
	{ "hostServer10", SStat.maxPlayersServer, 10 },
	{ "buildMeltdownSpectre" }, --technically inaccurate
	{ "launchItemPad" },
	{ "chainRouters" },
	{ "circleConveyor" },
	{ "becomeRouter" },
	{ "create20Schematics", SStat.schematicsCreated, 20 },
	{ "create500Schematics", SStat.schematicsCreated, 500 },
	{ "survive10WavesNoBlocks" },
	{ "captureNoBlocksBroken" },
	{ "useFlameAmmo" },
	{ "coolTurret" },
	{ "enablePixelation" },
	{ "openWiki" },
	{ "allTransportOneMap" },
	{ "buildOverdriveProjector" },
	{ "buildMendProjector" },
	{ "buildWexWater" },
	{ "have10mItems", SStat.totalCampaignItems, 10_000_000 },
	{ "killEclipseDuo" },
	{ "killMassDriver" },
	{ "completeErekir" },
	{ "completeSerpulo" },
	{ "launchCoreSchematic" },
	{ "nucleusGroundZero" },
	{ "neoplasmWater" },
	{ "blastFrozenUnit" },
	{ "allBlocksSerpulo" },
	{ "allBlocksErekir" },
	{ "breakForceProjector" },
	{ "researchLogic" },
	{ "negative10kPower" },
	{ "positive100kPower" },
	{ "store1milPower" },
	{ "blastGenerator" },
	{ "neoplasiaExplosion" },
	{ "installMod" },
	{ "routerLanguage" },
	{ "joinCommunityServer" },
	{ "openConsole" },
	{ "controlTurret" },
	{ "dropUnitsCoreZone" },
	{ "destroyScatterFlare" },
	{ "boostUnit" },
	{ "boostBuildingFloor" },
	{ "hoverUnitLiquid" },
	{ "break100Boulders", SStat.bouldersDeconstructed, 100 },
	{ "break10000Boulders", SStat.bouldersDeconstructed, 10_000 },
	{ "shockwaveTowerUse" },
	{ "useAnimdustryEmoji" },
}

local all: { Achievement } = {}

for i, constant in constants do
	local achievement = setmetatable({
		name = constant[1],
		ordinal = i - 1,
		statField = constant[2],
		statGoal = constant[3] or 0,
		completed = false,
	}, Achievement)
	table.insert(all, achievement);
	(Achievement :: any)[constant[1]] = achievement
end

Achievement.all = all

function Achievement.complete(self: Achievement)
	if not self:isAchieved() then
		-- can't complete achievements with the dev console shown.
		local ui = vars().ui
		if
			ui ~= nil
			and ui.consolefrag ~= nil
			and ui.consolefrag:shown()
			and OS.username ~= "anuke"
			and self ~= (Achievement :: any).openConsole
		then
			return
		end

		local service = vars().service
		service:completeAchievement(self.name)
		service:storeStats()
		self.completed = true
	end
end

function Achievement.uncomplete(self: Achievement)
	if self:isAchieved() then
		vars().service:clearAchievement(self.name)
		self.completed = false
	end
end

function Achievement.checkCompletion(self: Achievement)
	if not self:isAchieved() and self.statField ~= nil and self.statField:get() >= self.statGoal then
		self:complete()
	end
end

function Achievement.stat(self: Achievement): any?
	return self.statField
end

function Achievement.isAchieved(self: Achievement): boolean
	if self.completed then
		return true
	end
	self.completed = vars().service:isAchieved(self.name)
	return self.completed
end

return Achievement :: any
