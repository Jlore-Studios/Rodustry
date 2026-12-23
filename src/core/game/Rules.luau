--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Rules.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the timer, game over, team, ban, env, unit-multiplier, build-placement and map-limit fields, plus the TeamRule/TeamRules data the team methods read.

-- Defines current rules on how the game should function. Does not store game state, just configuration.
--
-- Partial (port/status.json): the fields the ported game loop reads, in upstream's order, with upstream's defaults.
-- The rest come with the systems that read them.
local Color = require("../arc/graphics/Color")
local Num = require("../java/Num")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Team = require("./Team")
local Time = require("../arc/util/Time")

local Rules = {}

local TeamRule = {}
local TeamRules = {}
TeamRules.__index = TeamRules

Rules.TeamRule = TeamRule
Rules.TeamRules = TeamRules

export type TeamRule = {
	-- Whether, when AI is enabled, ships should be spawned from the core.
	aiCoreSpawn: boolean,
	-- Whether the core no-build radius/polygonal protection applies to this team.
	protectCores: boolean,
	-- Whether the placeRangeCheck applies to this team.
	checkPlacement: boolean,
	-- If true, blocks don't require power or resources.
	cheat: boolean,
	-- If true, the core is always filled to capacity with all items.
	fillItems: boolean,
	-- If true, resources are not consumed when building.
	infiniteResources: boolean,
	-- EXPERIMENTAL: pre-built base AI.
	prebuildAi: boolean,
	-- AI that builds random schematics.
	buildAi: boolean,
	-- Tier of builder AI. [0, 1]
	buildAiTier: number,
	-- Enables "RTS" unit AI.
	rtsAi: boolean,
	-- Minimum size of attack squads.
	rtsMinSquad: number,
	-- Maximum size of attack squads.
	rtsMaxSquad: number,
	-- Minimum "advantage" needed for a squad to attack.
	rtsMinWeight: number,
	-- Time until unit factories activate.
	unitFactoryActivationDelay: number,
	-- How fast unit factories build units.
	unitBuildSpeedMultiplier: number,
	-- How much damage units deal.
	unitDamageMultiplier: number,
	-- How much damage unit crash damage deals.
	unitCrashDamageMultiplier: number,
	-- How fast units can mine.
	unitMineSpeedMultiplier: number,
	-- Multiplier of resources that units take to build.
	unitCostMultiplier: number,
	-- How much health units start with.
	unitHealthMultiplier: number,
	-- How much health blocks start with.
	blockHealthMultiplier: number,
	-- How much damage blocks (turrets) deal.
	blockDamageMultiplier: number,
	-- Multiplier for building speed.
	buildSpeedMultiplier: number,
	-- Extra spacing added to the no-build zone around the core.
	extraCoreBuildRadius: number,
}

export type TeamRules = typeof(setmetatable({} :: { values: { TeamRule? } }, TeamRules))

export type Rules = {
	-- If true, blocks don't require power or resources.
	infiniteResources: boolean,
	-- Allow building and deconstructing cores anywhere, as well as showing ui to change teams
	coreBuildAndConfig: boolean,
	-- Whether the waves come automatically on a timer. If not, waves come when the play button is pressed.
	waveTimer: boolean,
	-- Whether waves are spawnable at all.
	waves: boolean,
	-- Whether the game objective is PvP. Note that this enables automatic hosting.
	pvp: boolean,
	-- Whether to pause the wave timer until all enemies are destroyed.
	waitEnemies: boolean,
	-- Determines if gamemode is attack mode.
	attackMode: boolean,
	-- Whether this is the editor gamemode.
	editor: boolean,
	-- Whether blocks can be repaired by clicking them.
	derelictRepair: boolean,
	-- Whether a gameover can happen at all. Set this to false to implement custom gameover conditions.
	canGameOver: boolean,
	-- Whether cores change teams when they are destroyed.
	coreCapture: boolean,
	-- Whether reactors melt down and explosive items in blocks explode.
	reactorExplosions: boolean,
	-- Whether fire (and neoplasm spread) is enabled.
	fire: boolean,
	-- If true, air and ground units target random things each wave instead of only the core/generators.
	randomWaveAI: boolean,
	-- EXPERIMENTAL! If true, blocks will update in units and share power.
	unitPayloadUpdate: boolean,
	-- How fast unit factories build units.
	unitBuildSpeedMultiplier: number,
	-- Multiplier of resources that units take to build.
	unitCostMultiplier: number,
	-- How much damage units deal.
	unitDamageMultiplier: number,
	-- How much health units start with.
	unitHealthMultiplier: number,
	-- How much damage unit crash damage deals. (Compounds with unitDamageMultiplier)
	unitCrashDamageMultiplier: number,
	-- How fast units can mine.
	unitMineSpeedMultiplier: number,
	-- Time until unit factories activate (global). A float.
	unitFactoryActivationDelay: number,
	-- If true, ghost blocks will appear upon destruction, letting builder blocks/units rebuild them.
	ghostBlocks: boolean,
	-- Whether world processors can be edited.
	allowEditWorldProcessors: boolean,
	-- Multiplier for buildings resource cost. A float.
	buildCostMultiplier: number,
	-- No-build zone around enemy core radius. A float.
	enemyCoreBuildRadius: number,
	-- If true, no-build zones are calculated based on the closest core.
	polygonCoreProtection: boolean,
	-- If true, blocks cannot be placed near blocks that are near the enemy team.
	placeRangeCheck: boolean,
	-- If true, banned blocks are hidden from the build menu.
	hideBannedBlocks: boolean,
	-- If true, most blocks (including environmental walls) can be deconstructed.
	allowEnvironmentDeconstruct: boolean,
	-- If a block whitelist is used, the tech tree is disabled.
	blockWhitelist: boolean,
	-- If a unit whitelist is used, the tech tree is disabled.
	unitWhitelist: boolean,
	-- Time between waves in ticks, a float.
	waveSpacing: number,
	-- Starting wave spacing; if <= 0, uses waveSpacing * 2. A float.
	initialWaveSpacing: number,
	-- Wave after which the player 'wins'. Use a value <= 0 to disable. An int.
	winWave: number,
	-- The environment of the map: Env flags or'd together. An int.
	env: number,
	-- Sector for saves that have them. Sector is not ported yet, so this is always nil.
	sector: any,
	-- Maximum amount of a block a team can place, by block. An ObjectIntMap.
	blockLimits: ObjectIntMap.ObjectIntMap,
	-- Blocks that can't be placed. An ObjectSet.
	bannedBlocks: ObjectSet.ObjectSet,
	-- Units that can't be built. An ObjectSet.
	bannedUnits: ObjectSet.ObjectSet,
	-- Blocks revealed in the fog of war, shown in the build menu even without visibility. An ObjectSet.
	revealedBlocks: ObjectSet.ObjectSet,
	-- If true, fog of war is enabled. Enemy units and buildings are hidden unless in radar view.
	fog: boolean,
	-- If fog is on, whether static (black) fog is enabled.
	staticFog: boolean,
	-- If true, the map uses lighting.
	lighting: boolean,
	-- Ambient light color, used when lighting is enabled.
	ambientLight: Color.Color,
	-- Whether units produce light when lighting is enabled.
	unitLight: boolean,
	-- Whether the waves can be manually summoned with the play button.
	waveSending: boolean,
	-- Whether pause is enabled or not in singleplayer
	pauseDisabled: boolean,
	-- Radius around enemy wave drop zones. A float.
	dropZoneRadius: number,
	-- Base unit cap. Can still be increased by blocks. An int.
	unitCap: number,
	-- Multiplies power output of solar panels. A float.
	solarMultiplier: number,
	-- Environment drag multiplier. A float.
	dragMultiplier: number,
	-- Multiplier for music volume (max value is 1). A float.
	musicVolume: number,
	-- Whether to allow logic to control units.
	logicUnitControl: boolean,
	-- Whether to allow units to build with logic.
	logicUnitBuild: boolean,
	-- Whether to allow units to deconstruct blocks with logic.
	logicUnitDeconstruct: boolean,
	-- If the `data` instruction is allowed for world processors
	allowLogicData: boolean,
	-- Flags set by objectives. Used in world processors. An ObjectSet of strings.
	objectiveFlags: ObjectSet.ObjectSet,
	-- Mission string displayed instead of wave/core counter. Nil to disable.
	mission: string?,
	-- If true, the map uses border darkness.
	borderDarkness: boolean,
	-- If true, the map is limited to a rectangle.
	limitMapArea: boolean,
	-- The limited map rectangle. Width and height default to 1.
	limitX: number,
	limitY: number,
	limitWidth: number,
	limitHeight: number,
	-- team of the player by default.
	defaultTeam: Team.Team,
	-- team of the enemy in waves/sectors.
	waveTeam: Team.Team,
	-- The planet this map is on, for rules that read it. Upstream's Planets.serpulo until a sector says
	-- otherwise; nil until the content has made the planets, as upstream's holder field is then.
	planet: any,
	-- Per-team rules, by team.
	teams: TeamRules,
}

function TeamRule.new(team: Team.Team?): TeamRule
	local self: TeamRule = {
		aiCoreSpawn = true,
		protectCores = true,
		checkPlacement = true,
		cheat = false,
		fillItems = false,
		infiniteResources = false,
		prebuildAi = false,
		buildAi = false,
		buildAiTier = 1,
		rtsAi = false,
		rtsMinSquad = 4,
		rtsMaxSquad = 50,
		rtsMinWeight = Num.f32(1.2),
		unitFactoryActivationDelay = 0,
		unitBuildSpeedMultiplier = 1,
		unitDamageMultiplier = 1,
		unitCrashDamageMultiplier = 1,
		unitMineSpeedMultiplier = 1,
		unitCostMultiplier = 1,
		unitHealthMultiplier = 1,
		blockHealthMultiplier = 1,
		blockDamageMultiplier = 1,
		buildSpeedMultiplier = 1,
		extraCoreBuildRadius = 0,
	}
	if team == Team.derelict then
		self.protectCores = false
		self.checkPlacement = false
	end
	return self
end

function TeamRules.new(): TeamRules
	return setmetatable({ values = {} }, TeamRules)
end

function TeamRules.get(self: TeamRules, team: Team.Team): TeamRule
	local out = self.values[team.id + 1]
	if out ~= nil then
		return out
	end
	local made = TeamRule.new(team)
	self.values[team.id + 1] = made
	return made
end

function Rules.new(): Rules
	return {
		infiniteResources = false,
		coreBuildAndConfig = false,
		waveTimer = true,
		waves = false,
		pvp = false,
		waitEnemies = false,
		attackMode = false,
		editor = false,
		derelictRepair = true,
		canGameOver = true,
		coreCapture = false,
		reactorExplosions = true,
		fire = true,
		randomWaveAI = false,
		unitPayloadUpdate = false,
		unitBuildSpeedMultiplier = 1,
		unitCostMultiplier = 1,
		unitDamageMultiplier = 1,
		unitHealthMultiplier = 1,
		unitCrashDamageMultiplier = 1,
		unitMineSpeedMultiplier = 1,
		unitFactoryActivationDelay = 0,
		ghostBlocks = true,
		allowEditWorldProcessors = false,
		buildCostMultiplier = 1,
		enemyCoreBuildRadius = Num.f32(400),
		polygonCoreProtection = false,
		placeRangeCheck = false,
		hideBannedBlocks = false,
		allowEnvironmentDeconstruct = false,
		blockWhitelist = false,
		unitWhitelist = false,
		waveSpacing = 2 * Time.toMinutes,
		initialWaveSpacing = 0,
		winWave = 0,
		env = 233,
		sector = nil,
		blockLimits = ObjectIntMap.new(),
		bannedBlocks = ObjectSet.new(),
		bannedUnits = ObjectSet.new(),
		revealedBlocks = ObjectSet.new(),
		fog = false,
		staticFog = true,
		lighting = false,
		ambientLight = Color.new(Num.f32(0.01), Num.f32(0.01), Num.f32(0.04), Num.f32(0.99)),
		unitLight = true,
		waveSending = true,
		pauseDisabled = false,
		dropZoneRadius = 300,
		unitCap = 0,
		solarMultiplier = 1,
		dragMultiplier = 1,
		musicVolume = 1,
		logicUnitControl = true,
		logicUnitBuild = true,
		logicUnitDeconstruct = false,
		allowLogicData = false,
		objectiveFlags = ObjectSet.new(),
		mission = nil,
		borderDarkness = true,
		limitMapArea = false,
		limitX = 0,
		limitY = 0,
		limitWidth = 1,
		limitHeight = 1,
		defaultTeam = Team.sharded,
		waveTeam = Team.crux,
		-- Upstream's initializer reads Planets.serpulo. That holder loads through ContentData, which requires
		-- Vars, which makes the first Rules as it loads, so reading it here would cycle. It is nil here, as
		-- upstream's field is for that first Rules (made before the planets), and whoever loads a sector or a
		-- map sets it, as World and Map do upstream.
		planet = nil,
		teams = TeamRules.new(),
	}
end

function Rules.hasEnv(self: Rules, env: number): boolean
	return bit32.band(self.env, env) ~= 0
end

function Rules.buildRadius(self: Rules, team: Team.Team): number
	if not self.teams:get(team).protectCores then
		return 0
	end
	return Num.f32(self.enemyCoreBuildRadius + self.teams:get(team).extraCoreBuildRadius)
end

function Rules.unitBuildSpeed(self: Rules, team: Team.Team): number
	return Num.f32(self.unitBuildSpeedMultiplier * self.teams:get(team).unitBuildSpeedMultiplier)
end

function Rules.unitCost(self: Rules, team: Team.Team): number
	return Num.f32(self.unitCostMultiplier * self.teams:get(team).unitCostMultiplier)
end

function Rules.unitDamage(self: Rules, team: Team.Team): number
	return Num.f32(self.unitDamageMultiplier * self.teams:get(team).unitDamageMultiplier)
end

function Rules.unitHealth(self: Rules, team: Team.Team): number
	-- a 0 here would be a very bad idea.
	return Num.max(Num.f32(self.unitHealthMultiplier * self.teams:get(team).unitHealthMultiplier), Num.f32(0.000001))
end

function Rules.unitCrashDamage(self: Rules, team: Team.Team): number
	return Num.f32(
		Num.f32(Rules.unitDamage(self, team) * self.unitCrashDamageMultiplier)
			* self.teams:get(team).unitCrashDamageMultiplier
	)
end

function Rules.unitMineSpeed(self: Rules, team: Team.Team): number
	return Num.f32(self.unitMineSpeedMultiplier * self.teams:get(team).unitMineSpeedMultiplier)
end

function Rules.unitActivationDelay(self: Rules, team: Team.Team): number
	return Num.f32(self.unitFactoryActivationDelay + self.teams:get(team).unitFactoryActivationDelay)
end

-- Whether the block may be placed: banned unless the whitelist says otherwise.
function Rules.isBanned(self: Rules, block: any): boolean
	return self.blockWhitelist ~= self.bannedBlocks:contains(block)
end

-- Whether the unit type may be built: banned unless the whitelist says otherwise.
function Rules.isBannedUnitType(self: Rules, unit: any): boolean
	return self.unitWhitelist ~= self.bannedUnits:contains(unit)
end

return table.freeze(Rules)
