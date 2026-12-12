--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Rules.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the timer, game over, team, ban, env and map-limit fields.

-- Defines current rules on how the game should function. Does not store game state, just configuration.
--
-- Partial (port/status.json): the fields the ported game loop reads, in upstream's order, with upstream's defaults.
-- The rest come with the systems that read them.
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Team = require("./Team")
local Time = require("../arc/util/Time")

local Rules = {}

export type Rules = {
	-- If true, blocks don't require power or resources.
	infiniteResources: boolean,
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
	-- Whether a gameover can happen at all. Set this to false to implement custom gameover conditions.
	canGameOver: boolean,
	-- If true, ghost blocks will appear upon destruction, letting builder blocks/units rebuild them.
	ghostBlocks: boolean,
	-- Whether world processors can be edited.
	allowEditWorldProcessors: boolean,
	-- If true, banned blocks are hidden from the build menu.
	hideBannedBlocks: boolean,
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
	-- If true, the map uses lighting.
	lighting: boolean,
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
}

function Rules.new(): Rules
	return {
		infiniteResources = false,
		waveTimer = true,
		waves = false,
		pvp = false,
		waitEnemies = false,
		attackMode = false,
		editor = false,
		canGameOver = true,
		ghostBlocks = true,
		allowEditWorldProcessors = false,
		hideBannedBlocks = false,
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
		lighting = false,
		borderDarkness = true,
		limitMapArea = false,
		limitX = 0,
		limitY = 0,
		limitWidth = 1,
		limitHeight = 1,
		defaultTeam = Team.sharded,
		waveTeam = Team.crux,
	}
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
