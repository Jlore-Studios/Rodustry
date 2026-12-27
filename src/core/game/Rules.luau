--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Rules.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: two fields start from content through Rules.holders; a server can have blocks nowhere (Rules.nowhere); see below.

-- Defines current rules on how the game should function. Does not store game state, just configuration.
--
-- The translation:
--   - TeamRule and TeamRules are Rules.TeamRule and Rules.TeamRules. TeamRules.values is a Luau array by team id + 1,
--     with a hole for each team whose rule nothing has read yet.
--   - isBanned(UnitType) is isBannedUnitType.
--   - Two fields start from content: loadout (Items.copper) and planet (Planets.serpulo). Requiring those modules here
--     would cycle, since Vars makes a Rules as it loads and the content modules require Vars. Each of them puts its
--     table in Rules.holders in its load() instead, and Vars.init(), which starts a game over, takes them out. Before the
--     content is made both fields are nil, as Java's statics are.
--   - Rules.nowhere is the port's own: blocks that a server and its clients have in no world, whatever its rules are.
local Attributes = require("../world/blocks/Attributes")
local Color = require("../arc/graphics/Color")
local Env = require("../world/meta/Env")
local Integer = require("../java/Integer")
local ItemStack = require("../type/ItemStack")
local Json = require("../arc/util/serialization/Json")
local MapObjectives = require("./MapObjectives")
local Num = require("../java/Num")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local StringMap = require("../arc/struct/StringMap")
local Team = require("./Team")
local Time = require("../arc/util/Time")

local f32 = Num.f32

local Rules = {}
Rules.__index = Rules

-- The content modules the defaults read: Items and Planets set themselves here in load() (above).
Rules.holders = { Items = {}, Planets = {} } :: { Items: any, Planets: any }

-- The names of the blocks that nobody can build or see to build, in any world: the API's banBlocks fills it, and a client
-- hears of it from its server. By name, since content packs can make the content anew.
Rules.nowhere = {} :: { [string]: true }

-- Back to before the content is made. A process can build a game more than once (each spec does), and its first rules
-- must not hold the last game's content.
function Rules.clearHolders()
	Rules.holders.Items = {}
	Rules.holders.Planets = {}
end

local TeamRule = {}
TeamRule.__index = TeamRule
local TeamRules = {}
TeamRules.__index = TeamRules
TeamRules[Json.JsonSerializable :: any] = true

Rules.TeamRule = TeamRule
Rules.TeamRules = TeamRules

-- Vars.defaultEnv.
local defaultEnv = bit32.bor(Env.terrestrial, Env.spores, Env.groundOil, Env.groundWater, Env.oxygen)

type TeamRuleFields = {
	-- Whether, when AI is enabled, ships should be spawned from the core. TODO remove / unnecessary?
	aiCoreSpawn: boolean,
	-- Whether the core no-build radius/polygonal protection applies to this team, unprotected teams are ignored by
	-- team assigner
	protectCores: boolean,
	-- Whether the placeRangeCheck applies to this team
	checkPlacement: boolean,
	-- If true, blocks don't require power or resources.
	cheat: boolean,
	-- If true, the core is always filled to capacity with all items.
	fillItems: boolean,
	-- If true, resources are not consumed when building.
	infiniteResources: boolean,
	-- EXPERIMENTAL, DO NOT USE: Pre-built base AI. Gives the illusion of intelligent design of pre-building an
	-- attack base.
	prebuildAi: boolean,
	-- AI that builds random schematics.
	buildAi: boolean,
	-- Tier of builder AI. [0, 1]
	buildAiTier: number,
	-- Enables "RTS" unit AI.
	rtsAi: boolean,
	-- Minimum size of attack squads.
	rtsMinSquad: number,
	-- Maximum size of attack squads. Any groups of units above this size will attack targets regardless of weight.
	rtsMaxSquad: number,
	-- Minimum "advantage" needed for a squad to attack. Higher -> more cautious.
	rtsMinWeight: number,
	-- Time until unit factories activate. This is used for enemy teams in attack maps.
	unitFactoryActivationDelay: number,
	-- How fast unit factories build units.
	unitBuildSpeedMultiplier: number,
	-- How much damage units deal.
	unitDamageMultiplier: number,
	-- How much damage unit crash damage deals. (Compounds with unitDamageMultiplier)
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

-- A team-specific ruleset.
export type TeamRule = typeof(setmetatable({} :: TeamRuleFields, TeamRule))

-- A simple map for storing TeamRules in an efficient way without hashing.
export type TeamRules = typeof(setmetatable({} :: { values: { TeamRule? } }, TeamRules))

type Fields = {
	-- Allows editing the rules in-game. Essentially a cheat mode toggle.
	allowEditRules: boolean,
	-- Sandbox mode: Enables infinite resources, build range and build speed.
	infiniteResources: boolean,
	-- Allow building and deconstructing cores anywhere, as well as showing ui to change teams
	coreBuildAndConfig: boolean,
	-- Team-specific rules.
	teams: TeamRules,
	-- Whether the waves come automatically on a timer. If not, waves come when the play button is pressed.
	waveTimer: boolean,
	-- Whether the waves can be manually summoned with the play button.
	waveSending: boolean,
	-- Whether waves are spawnable at all.
	waves: boolean,
	-- Whether air units spawn at spawns instead of the edge of the map
	airUseSpawns: boolean,
	-- If true, units spawn at enemy cores in attack maps with waves enabled.
	wavesSpawnAtCores: boolean,
	-- Whether the game objective is PvP. Note that this enables automatic hosting.
	pvp: boolean,
	-- Whether is waiting for players enabled in PvP.
	pvpAutoPause: boolean,
	-- Whether pause is enabled or not in singleplayer
	pauseDisabled: boolean,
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
	-- Whether reactors can explode and damage other blocks.
	reactorExplosions: boolean,
	-- Whether to allow manual unit control.
	possessionAllowed: boolean,
	-- Whether schematics are allowed.
	schematicsAllowed: boolean,
	-- Whether friendly explosions can occur and set fire/damage other blocks.
	damageExplosions: boolean,
	-- Whether fire (and neoplasm spread) is enabled.
	fire: boolean,
	-- If true, air and ground units target random things each wave instead of only the core/generators.
	randomWaveAI: boolean,
	-- EXPERIMENTAL! If true, blocks will update in units and share power.
	unitPayloadUpdate: boolean,
	-- If true, units' payloads are destroy()ed when the unit is destroyed.
	unitPayloadsExplode: boolean,
	-- Whether cores add to unit limit
	unitCapVariable: boolean,
	-- If true, unit spawn points are hidden.
	hideSpawns: boolean,
	-- Multiplies power output of solar panels.
	solarMultiplier: number,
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
	-- Time until unit factories activate (global).
	unitFactoryActivationDelay: number,
	-- If true, ghost blocks will appear upon destruction, letting builder blocks/units rebuild them.
	ghostBlocks: boolean,
	-- If true, pings of players from other teams will be shown.
	showOtherTeamPings: boolean,
	-- Whether to allow logic to control units.
	logicUnitControl: boolean,
	-- Whether to allow units to build with logic.
	logicUnitBuild: boolean,
	-- Whether to allow units to deconstruct blocks with logic.
	logicUnitDeconstruct: boolean,
	-- If false, world processors can't link to player structures. This is used in the campaign; see issue #12091
	worldProcessorPlayerLink: boolean,
	-- If true, world processors can be edited and placed on this map.
	allowEditWorldProcessors: boolean,
	-- If true, world processors no longer update. Used for testing.
	disableWorldProcessors: boolean,
	-- How much health blocks start with.
	blockHealthMultiplier: number,
	-- How much damage blocks (turrets) deal.
	blockDamageMultiplier: number,
	-- Multiplier for buildings resource cost.
	buildCostMultiplier: number,
	-- Multiplier for building speed.
	buildSpeedMultiplier: number,
	-- Multiplier for percentage of materials refunded when deconstructing.
	deconstructRefundMultiplier: number,
	-- Multiplier for time in timer objectives.
	objectiveTimerMultiplier: number,
	-- No-build zone around enemy core radius.
	enemyCoreBuildRadius: number,
	-- If true, no-build zones are calculated based on the closest core.
	polygonCoreProtection: boolean,
	-- If true, blocks cannot be placed near blocks that are near the enemy team.
	placeRangeCheck: boolean,
	-- If true, dead teams in PvP automatically have their blocks & units converted to derelict upon death.
	cleanupDeadTeams: boolean,
	-- If true, items can only be deposited in the core.
	onlyDepositCore: boolean,
	-- If true, Serpulo unloaders can take items from the core.
	allowCoreUnloaders: boolean,
	-- Cooldown, in seconds, of item depositing for players.
	itemDepositCooldown: number,
	-- If true, every enemy block in the radius of the (enemy) core is destroyed upon death. Used for campaign maps.
	coreDestroyClear: boolean,
	-- If true, banned blocks are hidden from the build menu.
	hideBannedBlocks: boolean,
	-- If true, most blocks (including environmental walls) can be deconstructed. This is only meant to be used
	-- internally in sandbox/test maps.
	allowEnvironmentDeconstruct: boolean,
	-- If true, buildings will be constructed instantly, with no limit on blocks placed per second. This is highly
	-- experimental and may cause lag!
	instantBuild: boolean,
	-- If true, bannedBlocks becomes a whitelist.
	blockWhitelist: boolean,
	-- If true, bannedUnits becomes a whitelist.
	unitWhitelist: boolean,
	-- Radius around enemy wave drop zones.
	dropZoneRadius: number,
	-- Time between waves in ticks.
	waveSpacing: number,
	-- Starting wave spacing; if <=0, uses waveSpacing * 2.
	initialWaveSpacing: number,
	-- Wave after which the player 'wins'. Use a value <= 0 to disable.
	winWave: number,
	-- Base unit cap. Can still be increased by blocks.
	unitCap: number,
	-- If true, the unit cap is disabled.
	disableUnitCap: boolean,
	-- Environment drag multiplier.
	dragMultiplier: number,
	-- Environmental flags that dictate visuals & how blocks function.
	env: number,
	-- Attributes of the environment.
	attributes: Attributes.Attributes,
	-- Sector for saves that have them.
	sector: any,
	-- Overrides random ambient music to be played. A Seq of MusicContainer.
	ambientMusic: Seq.Seq?,
	-- Overrides music that is played in certain situations, like during boss waves or low core health. A Seq of
	-- MusicContainer.
	darkMusic: Seq.Seq?,
	-- If true, this overrides the game setting to always play ambient music.
	alwaysPlayMusic: boolean,
	-- If true, automatic music is disabled.
	disableMusic: boolean,
	-- Multiplier for music volume (max value is 1).
	musicVolume: number,
	-- Spawn layout. A Seq of SpawnGroup.
	spawns: Seq.Seq,
	-- Starting items put in cores. A Seq of ItemStack.
	loadout: Seq.Seq,
	-- Weather events that occur here. A Seq of WeatherEntry.
	weather: Seq.Seq,
	-- Block placement limits by type. A ObjectIntMap of Block.
	blockLimits: ObjectIntMap.ObjectIntMap,
	-- Blocks that cannot be placed. A ObjectSet of Block.
	bannedBlocks: ObjectSet.ObjectSet,
	-- Units that cannot be built. A ObjectSet of UnitType.
	bannedUnits: ObjectSet.ObjectSet,
	-- Reveals blocks normally hidden by build visibility. A ObjectSet of Block.
	revealedBlocks: ObjectSet.ObjectSet,
	-- Unlocked content names. Only used in multiplayer when the campaign is enabled. A ObjectSet of
	-- UnlockableContent.
	researched: ObjectSet.ObjectSet,
	-- Map objectives, run in order as each one's parents are done.
	objectives: MapObjectives.MapObjectives,
	-- Flags set by objectives. Used in world processors. A ObjectSet of String.
	objectiveFlags: ObjectSet.ObjectSet,
	-- If true, fog of war is enabled. Enemy units and buildings are hidden unless in radar view.
	fog: boolean,
	-- If fog = true, this is whether static (black) fog is enabled.
	staticFog: boolean,
	-- Color for static, undiscovered fog of war areas.
	staticColor: Color.Color,
	-- Color for discovered but un-monitored fog of war areas.
	dynamicColor: Color.Color,
	-- Whether ambient lighting is enabled.
	lighting: boolean,
	-- Ambient light color, used when lighting is enabled.
	ambientLight: Color.Color,
	-- Whether units produce light when lighting is enabled.
	unitLight: boolean,
	-- team of the player by default.
	defaultTeam: Team.Team,
	-- team of the enemy in waves/sectors.
	waveTeam: Team.Team,
	-- color of clouds that is displayed when the player is landing
	cloudColor: Color.Color,
	-- name of the custom mode that this ruleset describes, or null.
	modeName: string?,
	-- Mission string displayed instead of wave/core counter. Null to disable.
	mission: string?,
	-- Whether cores incinerate items when full, just like in the campaign.
	coreIncinerates: boolean,
	-- If false, borders fade out into darkness. Only use with custom backgrounds!
	borderDarkness: boolean,
	-- If true, the map play area is cropped based on the rectangle below.
	limitMapArea: boolean,
	-- Map area limit rectangle.
	limitX: number,
	limitY: number,
	limitWidth: number,
	limitHeight: number,
	-- If true, blocks outside the map area are disabled.
	disableOutsideArea: boolean,
	-- special tags for additional info.
	tags: StringMap.StringMap,
	-- Name of callback to call for background rendering in mods; see Renderer#addCustomBackground. Runs last.
	customBackgroundCallback: string?,
	-- path to background texture with extension (e.g. "sprites/space.png")
	backgroundTexture: string?,
	-- background texture move speed scaling - bigger numbers mean slower movement. 0 to disable.
	backgroundSpeed: number,
	-- background texture scaling factor
	backgroundScl: number,
	-- background UV offsets
	backgroundOffsetX: number,
	backgroundOffsetY: number,
	-- Parameters for planet rendered in the background. Cannot be changed once a map is loaded.
	planetBackground: any,
	-- Rules from this planet are applied. If it's {@code sun}, mixed tech is enabled.
	planet: any,
	-- If the `data` instruction is allowed for world processors
	allowLogicData: boolean,
}

export type Rules = typeof(setmetatable({} :: Fields, Rules))

-- ItemStack.list(Items.copper, 100). With no items made yet the stack's item is nil, as ItemStack's constructor
-- leaves it in Java then.
local function defaultLoadout(): Seq.Seq
	local copper = Rules.holders.Items.copper
	if copper == nil then
		return Seq.with(setmetatable({ item = nil :: any, amount = 100 }, ItemStack))
	end
	return ItemStack.list(copper, 100)
end

function Rules.new(): Rules
	return setmetatable(
		{
			allowEditRules = false,
			infiniteResources = false,
			coreBuildAndConfig = false,
			teams = TeamRules.new(),
			waveTimer = true,
			waveSending = true,
			waves = false,
			airUseSpawns = false,
			wavesSpawnAtCores = true,
			pvp = false,
			pvpAutoPause = true,
			pauseDisabled = false,
			waitEnemies = false,
			attackMode = false,
			editor = false,
			derelictRepair = true,
			canGameOver = true,
			coreCapture = false,
			reactorExplosions = true,
			possessionAllowed = true,
			schematicsAllowed = true,
			damageExplosions = true,
			fire = true,
			randomWaveAI = false,
			unitPayloadUpdate = false,
			unitPayloadsExplode = false,
			unitCapVariable = true,
			hideSpawns = true,
			solarMultiplier = 1,
			unitBuildSpeedMultiplier = 1,
			unitCostMultiplier = 1,
			unitDamageMultiplier = 1,
			unitHealthMultiplier = 1,
			unitCrashDamageMultiplier = 1,
			unitMineSpeedMultiplier = 1,
			unitFactoryActivationDelay = 0,
			ghostBlocks = true,
			showOtherTeamPings = false,
			logicUnitControl = true,
			logicUnitBuild = true,
			logicUnitDeconstruct = false,
			worldProcessorPlayerLink = true,
			allowEditWorldProcessors = false,
			disableWorldProcessors = false,
			blockHealthMultiplier = 1,
			blockDamageMultiplier = 1,
			buildCostMultiplier = 1,
			buildSpeedMultiplier = 1,
			deconstructRefundMultiplier = 0.5,
			objectiveTimerMultiplier = 1,
			enemyCoreBuildRadius = 400,
			polygonCoreProtection = false,
			placeRangeCheck = false,
			cleanupDeadTeams = true,
			onlyDepositCore = false,
			allowCoreUnloaders = true,
			itemDepositCooldown = 0.5,
			coreDestroyClear = false,
			hideBannedBlocks = false,
			allowEnvironmentDeconstruct = false,
			instantBuild = false,
			blockWhitelist = false,
			unitWhitelist = false,
			dropZoneRadius = 300,
			waveSpacing = 2 * Time.toMinutes,
			initialWaveSpacing = 0,
			winWave = 0,
			unitCap = 0,
			disableUnitCap = false,
			dragMultiplier = 1,
			env = defaultEnv,
			attributes = Attributes.new(),
			sector = nil,
			ambientMusic = nil,
			darkMusic = nil,
			alwaysPlayMusic = false,
			disableMusic = false,
			musicVolume = 1,
			spawns = Seq.new(),
			loadout = defaultLoadout(),
			weather = Seq.new(1),
			blockLimits = ObjectIntMap.new(),
			bannedBlocks = ObjectSet.new(),
			bannedUnits = ObjectSet.new(),
			revealedBlocks = ObjectSet.new(),
			researched = ObjectSet.new(),
			objectives = MapObjectives.new(),
			objectiveFlags = ObjectSet.new(),
			fog = false,
			staticFog = true,
			staticColor = Color.new(0, 0, 0, 1),
			dynamicColor = Color.new(0, 0, 0, 0.5),
			lighting = false,
			ambientLight = Color.new(f32(0.01), f32(0.01), f32(0.04), f32(0.99)),
			unitLight = true,
			defaultTeam = Team.sharded,
			waveTeam = Team.crux,
			cloudColor = Color.new(0, 0, 0, 0),
			modeName = nil,
			mission = nil,
			coreIncinerates = true,
			borderDarkness = true,
			limitMapArea = false,
			limitX = 0,
			limitY = 0,
			limitWidth = 1,
			limitHeight = 1,
			disableOutsideArea = true,
			tags = StringMap.new(),
			customBackgroundCallback = nil,
			backgroundTexture = nil,
			backgroundSpeed = 27000,
			backgroundScl = 1,
			backgroundOffsetX = f32(0.1),
			backgroundOffsetY = f32(0.1),
			planetBackground = nil,
			planet = Rules.holders.Planets.serpulo,
			allowLogicData = false,
		} :: Fields,
		Rules
	)
end

-- Copies this ruleset exactly. Not efficient at all, do not use often.
function Rules.copy(self: Rules): Rules
	return (require :: any)("../io/JsonIO").copy(self)
end

-- When a map is played, it uses rules from the rules dialog, which cannot contain patched content, since it doesn't
-- exist at that point in time. This means that any existing rules containing patched content will contain garbage or
-- empty data. This function copies original map rule data from source (obtained after map load) that may contain new
-- content into this ruleset.
function Rules.retainContentFields(self: Rules, source: Rules)
	-- these fields can't be modified in the custom rules anyway, so force-overwriting them is fine
	self.spawns = source.spawns
	self.objectives = source.objectives
	self.weather = source.weather

	-- TODO: this overwrites banned blocks/units and loadouts if someone set it in custom rules when playing; there
	-- isn't a good way to avoid this
	local function isPatchContent(content: any): boolean
		return content:isPatchContent()
	end
	if Seq.withIterable(source.bannedBlocks):containsBoolf(isPatchContent) then
		self.bannedBlocks = source.bannedBlocks
	end
	if Seq.withIterable(source.bannedUnits):containsBoolf(isPatchContent) then
		self.bannedUnits = source.bannedUnits
	end
	if source.loadout:containsBoolf(function(i: any): boolean
		return i.item:isPatchContent()
	end) then
		self.loadout = source.loadout
	end
end

-- Returns the gamemode that best fits these rules.
function Rules.mode(self: Rules): any
	-- Gamemode, on first use: it requires this module.
	local Gamemode = (require :: any)("./Gamemode")
	if self.pvp then
		return Gamemode.pvp
	elseif self.editor then
		return Gamemode.editor
	elseif self.attackMode then
		return Gamemode.attack
	elseif self.infiniteResources then
		return Gamemode.sandbox
	else
		return Gamemode.survival
	end
end

function Rules.hasEnv(self: Rules, env: number): boolean
	return bit32.band(self.env, env) ~= 0
end

function Rules.buildRadius(self: Rules, team: Team.Team): number
	return if not self.teams:get(team).protectCores
		then 0
		else f32(self.enemyCoreBuildRadius + self.teams:get(team).extraCoreBuildRadius)
end

function Rules.unitBuildSpeed(self: Rules, team: Team.Team): number
	return f32(self.unitBuildSpeedMultiplier * self.teams:get(team).unitBuildSpeedMultiplier)
end

function Rules.unitCost(self: Rules, team: Team.Team): number
	return f32(self.unitCostMultiplier * self.teams:get(team).unitCostMultiplier)
end

function Rules.unitDamage(self: Rules, team: Team.Team): number
	return f32(self.unitDamageMultiplier * self.teams:get(team).unitDamageMultiplier)
end

function Rules.unitHealth(self: Rules, team: Team.Team): number
	-- a 0 here would be a very bad idea.
	return Num.max(f32(self.unitHealthMultiplier * self.teams:get(team).unitHealthMultiplier), f32(0.000001))
end

function Rules.unitCrashDamage(self: Rules, team: Team.Team): number
	return f32(
		f32(self:unitDamage(team) * self.unitCrashDamageMultiplier) * self.teams:get(team).unitCrashDamageMultiplier
	)
end

function Rules.unitMineSpeed(self: Rules, team: Team.Team): number
	return f32(self.unitMineSpeedMultiplier * self.teams:get(team).unitMineSpeedMultiplier)
end

function Rules.blockHealth(self: Rules, team: Team.Team): number
	return f32(self.blockHealthMultiplier * self.teams:get(team).blockHealthMultiplier)
end

function Rules.blockDamage(self: Rules, team: Team.Team): number
	return f32(self.blockDamageMultiplier * self.teams:get(team).blockDamageMultiplier)
end

function Rules.buildSpeed(self: Rules, team: Team.Team): number
	return f32(self.buildSpeedMultiplier * self.teams:get(team).buildSpeedMultiplier)
end

function Rules.isBanned(self: Rules, block: any): boolean
	return Rules.nowhere[block.name] == true or self.blockWhitelist ~= self.bannedBlocks:contains(block)
end

-- isBanned(UnitType).
function Rules.isBannedUnitType(self: Rules, unit: any): boolean
	return self.unitWhitelist ~= self.bannedUnits:contains(unit)
end

function Rules.unitActivationDelay(self: Rules, team: Team.Team): number
	return f32(self.unitFactoryActivationDelay + self.teams:get(team).unitFactoryActivationDelay)
end

function Rules.isInfiniteResources(self: Rules, team: Team.Team): boolean
	return self.infiniteResources or self.teams:get(team).infiniteResources
end

-- TeamRule(), for reading from json, and TeamRule(team).
function TeamRule.new(team: Team.Team?): TeamRule
	local self = setmetatable(
		{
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
			rtsMinWeight = f32(1.2),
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
		} :: TeamRuleFields,
		TeamRule
	)
	-- build cost disabled due to technical complexity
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

function TeamRules.write(self: TeamRules, json: any)
	for _, team in Team.all do
		if self.values[team.id + 1] ~= nil then
			json:writeValueNamed(tostring(team.id), self.values[team.id + 1], TeamRule)
		end
	end
end

function TeamRules.read(self: TeamRules, json: any, jsonData: any)
	local value = jsonData:child()
	while value ~= nil do
		local id = Integer.parseInt(value:name())
		local rule = json:readValue(TeamRule, value)
		if id < 0 or id >= #Team.all then
			error(`ArrayIndexOutOfBoundsException: Index {id} out of bounds for length {#Team.all}`, 0)
		end
		self.values[id + 1] = rule
		value = value:next()
	end
end

return table.freeze(Rules)
