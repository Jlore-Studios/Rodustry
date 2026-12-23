--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/service/Achievement.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constants share a metatable for their methods; the dev console's rule has no exception for its author.

-- The achievements a game service can hold, some of them earned when a stat (SStat) reaches a number.
--
-- The translation:
-- - A constant is a table with its name, ordinal and own state, whose metatable holds the enum's methods
--   (Achievement.drown:complete()). They are Achievement's fields, and Achievement.all holds them in order.
-- - The private field stat shares its name with the method stat(), so it is statField.
-- - Upstream lets one user name, its author's, earn achievements with the dev console shown. There are no user names
--   here, so nobody does.
local SStat = require("./SStat")
local Vars = require("../Vars")

-- The game's service, required here since GameService requires this module.
local function service(): any
	return (require :: any)("./GameService").current()
end

local Methods = {}
Methods.__index = Methods

type Fields = {
	name: string,
	ordinal: number,
	statField: SStat.SStat?,
	statGoal: number,
	completed: boolean,
}
export type Achievement = typeof(setmetatable({} :: Fields, Methods))

local Achievement: { [string]: any } = {}

local all: { Achievement } = {}

-- Creates an achievement, one that is triggered when `stat` reaches a number if it is given.
local function achievement(name: string, ordinal: number, stat: SStat.SStat?, goal: number?): any
	local self = setmetatable({
		name = name,
		ordinal = ordinal,
		statField = stat,
		statGoal = goal or 0,
		completed = false,
	}, Methods)
	table.insert(all, self)
	return self
end

function Methods.complete(self: Achievement)
	if not self:isAchieved() then
		-- can't complete achievements with the dev console shown.
		local ui = Vars.ui
		if ui ~= nil and ui.consolefrag ~= nil and ui.consolefrag:shown() and self ~= Achievement.openConsole then
			return
		end

		service():completeAchievement(self.name)
		service():storeStats()
		self.completed = true
	end
end

function Methods.uncomplete(self: Achievement)
	if self:isAchieved() then
		service():clearAchievement(self.name)
		self.completed = false
	end
end

function Methods.checkCompletion(self: any)
	if not self:isAchieved() and self.statField ~= nil and self.statField:get() >= self.statGoal then
		self:complete()
	end
end

function Methods.stat(self: Achievement): SStat.SStat?
	return self.statField
end

function Methods.isAchieved(self: Achievement): boolean
	if self.completed then
		return true
	end
	self.completed = service():isAchieved(self.name)
	return self.completed
end

Achievement.kill1kEnemies = achievement("kill1kEnemies", 0, SStat.unitsDestroyed, 1000)
Achievement.kill100kEnemies = achievement("kill100kEnemies", 1, SStat.unitsDestroyed, 100_000)
Achievement.launch100kItems = achievement("launch100kItems", 2, SStat.itemsLaunched, 100_000)
Achievement.produce5kMin = achievement("produce5kMin", 3, SStat.maxProduction, 5000)
Achievement.produce50kMin = achievement("produce50kMin", 4, SStat.maxProduction, 50_000)
Achievement.win10Attack = achievement("win10Attack", 5, SStat.attacksWon, 10)
Achievement.win10PvP = achievement("win10PvP", 6, SStat.pvpsWon, 10)
Achievement.defeatAttack5Waves = achievement("defeatAttack5Waves", 7)
Achievement.launch30Times = achievement("launch30Times", 8, SStat.timesLaunched, 30)
Achievement.captureBackground = achievement("captureBackground", 9)
Achievement.survive100Waves = achievement("survive100Waves", 10, SStat.maxWavesSurvived, 100)
Achievement.researchAll = achievement("researchAll", 11)
Achievement.shockWetEnemy = achievement("shockWetEnemy", 12)
Achievement.killEnemyPhaseWall = achievement("killEnemyPhaseWall", 13)
Achievement.researchRouter = achievement("researchRouter", 14)
Achievement.place10kBlocks = achievement("place10kBlocks", 15, SStat.blocksBuilt, 10_000)
Achievement.destroy1kBlocks = achievement("destroy1kBlocks", 16, SStat.blocksDestroyed, 1000)
Achievement.overheatReactor = achievement("overheatReactor", 17, SStat.reactorsOverheated, 1)
Achievement.make10maps = achievement("make10maps", 18, SStat.mapsMade, 10)
Achievement.downloadMapWorkshop = achievement("downloadMapWorkshop", 19)
Achievement.publishMap = achievement("publishMap", 20, SStat.mapsPublished, 1)
Achievement.defeatBoss = achievement("defeatBoss", 21, SStat.bossesDefeated, 1)
Achievement.captureAllSectors = achievement("captureAllSectors", 22)
Achievement.control10Sectors = achievement("control10Sectors", 23, SStat.sectorsControlled, 10)
Achievement.drop10kitems = achievement("drop10kitems", 24)
Achievement.powerupImpactReactor = achievement("powerupImpactReactor", 25)
Achievement.obtainThorium = achievement("obtainThorium", 26)
Achievement.obtainTitanium = achievement("obtainTitanium", 27)
Achievement.suicideBomb = achievement("suicideBomb", 28)
Achievement.buildGroundFactory = achievement("buildGroundFactory", 29)
Achievement.issueAttackCommand = achievement("issueAttackCommand", 30)
Achievement.active100Units = achievement("active100Units", 31, SStat.maxUnitActive, 100)
Achievement.build1000Units = achievement("build1000Units", 32, SStat.unitsBuilt, 1000)
Achievement.buildAllUnits = achievement("buildAllUnits", 33, SStat.unitTypesBuilt, 50)
Achievement.buildT5 = achievement("buildT5", 34)
Achievement.pickupT5 = achievement("pickupT5", 35)
Achievement.active10Polys = achievement("active10Polys", 36)
Achievement.dieExclusion = achievement("dieExclusion", 37)
Achievement.drown = achievement("drown", 38)
Achievement.fillCoreAllCampaign = achievement("fillCoreAllCampaign", 39)
Achievement.hostServer10 = achievement("hostServer10", 40, SStat.maxPlayersServer, 10)
Achievement.buildMeltdownSpectre = achievement("buildMeltdownSpectre", 41) -- technically inaccurate
Achievement.launchItemPad = achievement("launchItemPad", 42)
Achievement.chainRouters = achievement("chainRouters", 43)
Achievement.circleConveyor = achievement("circleConveyor", 44)
Achievement.becomeRouter = achievement("becomeRouter", 45)
Achievement.create20Schematics = achievement("create20Schematics", 46, SStat.schematicsCreated, 20)
Achievement.create500Schematics = achievement("create500Schematics", 47, SStat.schematicsCreated, 500)
Achievement.survive10WavesNoBlocks = achievement("survive10WavesNoBlocks", 48)
Achievement.captureNoBlocksBroken = achievement("captureNoBlocksBroken", 49)
Achievement.useFlameAmmo = achievement("useFlameAmmo", 50)
Achievement.coolTurret = achievement("coolTurret", 51)
Achievement.enablePixelation = achievement("enablePixelation", 52)
Achievement.openWiki = achievement("openWiki", 53)
Achievement.allTransportOneMap = achievement("allTransportOneMap", 54)
Achievement.buildOverdriveProjector = achievement("buildOverdriveProjector", 55)
Achievement.buildMendProjector = achievement("buildMendProjector", 56)
Achievement.buildWexWater = achievement("buildWexWater", 57)
Achievement.have10mItems = achievement("have10mItems", 58, SStat.totalCampaignItems, 10_000_000)
Achievement.killEclipseDuo = achievement("killEclipseDuo", 59)
Achievement.killMassDriver = achievement("killMassDriver", 60)
Achievement.completeErekir = achievement("completeErekir", 61)
Achievement.completeSerpulo = achievement("completeSerpulo", 62)
Achievement.launchCoreSchematic = achievement("launchCoreSchematic", 63)
Achievement.nucleusGroundZero = achievement("nucleusGroundZero", 64)
Achievement.neoplasmWater = achievement("neoplasmWater", 65)
Achievement.blastFrozenUnit = achievement("blastFrozenUnit", 66)
Achievement.allBlocksSerpulo = achievement("allBlocksSerpulo", 67)
Achievement.allBlocksErekir = achievement("allBlocksErekir", 68)
Achievement.breakForceProjector = achievement("breakForceProjector", 69)
Achievement.researchLogic = achievement("researchLogic", 70)
Achievement.negative10kPower = achievement("negative10kPower", 71)
Achievement.positive100kPower = achievement("positive100kPower", 72)
Achievement.store1milPower = achievement("store1milPower", 73)
Achievement.blastGenerator = achievement("blastGenerator", 74)
Achievement.neoplasiaExplosion = achievement("neoplasiaExplosion", 75)
Achievement.installMod = achievement("installMod", 76)
Achievement.routerLanguage = achievement("routerLanguage", 77)
Achievement.joinCommunityServer = achievement("joinCommunityServer", 78)
Achievement.openConsole = achievement("openConsole", 79)
Achievement.controlTurret = achievement("controlTurret", 80)
Achievement.dropUnitsCoreZone = achievement("dropUnitsCoreZone", 81)
Achievement.destroyScatterFlare = achievement("destroyScatterFlare", 82)
Achievement.boostUnit = achievement("boostUnit", 83)
Achievement.boostBuildingFloor = achievement("boostBuildingFloor", 84)
Achievement.hoverUnitLiquid = achievement("hoverUnitLiquid", 85)
Achievement.break100Boulders = achievement("break100Boulders", 86, SStat.bouldersDeconstructed, 100)
Achievement.break10000Boulders = achievement("break10000Boulders", 87, SStat.bouldersDeconstructed, 10_000)
Achievement.shockwaveTowerUse = achievement("shockwaveTowerUse", 88)
Achievement.useAnimdustryEmoji = achievement("useAnimdustryEmoji", 89)

Achievement.all = table.freeze(all)

return Achievement
