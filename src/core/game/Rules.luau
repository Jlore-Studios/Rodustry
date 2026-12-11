--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Rules.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the wave timer's, game over's and team fields so far.

-- Defines current rules on how the game should function. Does not store game state, just configuration.
--
-- Partial (port/status.json): the fields the ported game loop reads, in upstream's order, with upstream's defaults.
-- The rest come with the systems that read them.
local Team = require("./Team")
local Time = require("../arc/util/Time")

local Rules = {}

export type Rules = {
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
	-- Time between waves in ticks, a float.
	waveSpacing: number,
	-- Starting wave spacing; if <= 0, uses waveSpacing * 2. A float.
	initialWaveSpacing: number,
	-- Wave after which the player 'wins'. Use a value <= 0 to disable. An int.
	winWave: number,
	-- Sector for saves that have them. Sector is not ported yet, so this is always nil.
	sector: any,
	-- If true, fog of war is enabled. Enemy units and buildings are hidden unless in radar view.
	fog: boolean,
	-- team of the player by default.
	defaultTeam: Team.Team,
	-- team of the enemy in waves/sectors.
	waveTeam: Team.Team,
}

function Rules.new(): Rules
	return {
		waveTimer = true,
		waves = false,
		pvp = false,
		waitEnemies = false,
		attackMode = false,
		editor = false,
		canGameOver = true,
		ghostBlocks = true,
		waveSpacing = 2 * Time.toMinutes,
		initialWaveSpacing = 0,
		winWave = 0,
		sector = nil,
		fog = false,
		defaultTeam = Team.sharded,
		waveTeam = Team.crux,
	}
end

return table.freeze(Rules)
