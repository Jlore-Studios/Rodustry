--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/GameState.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the wave and play state so far.

-- Partial (port/status.json): the fields and methods the ported game loop uses. Left for later: map, stats, markers,
-- mapLocales, data, playtestingMap, boss() and hasSpawns(), which need the world and the campaign.
local Events = require("../arc/Events")
local JavaEnum = require("../java/JavaEnum")
local Attributes = require("../world/blocks/Attributes")
local EventType = require("../game/EventType")
local Rules = require("../game/Rules")
local Teams = require("../game/Teams")

local GameState = {}
GameState.__index = GameState

GameState.State = table.freeze({
	paused = JavaEnum.value("paused", 0),
	playing = JavaEnum.value("playing", 1),
	menu = JavaEnum.value("menu", 2),
})

type Fields = {
	-- Current wave number, can be anything in non-wave modes. An int.
	wave: number,
	-- Wave countdown in ticks, a float.
	wavetime: number,
	-- Logic tick, a double.
	tick: number,
	-- Continuously ticks up every non-paused update.
	updateId: number,
	-- Whether the game is in game over state.
	gameOver: boolean,
	-- Whether the player's team won the match.
	won: boolean,
	afterGameOver: boolean,
	-- Server ticks per second. Only valid in multiplayer.
	serverTps: number,
	-- Current game rules.
	rules: Rules.Rules,
	-- Environmental attributes: the rules' and the weather's, which Logic sums every update.
	envAttrs: Attributes.Attributes,
	-- The teams playing.
	teams: Teams.Teams,
	-- Number of enemies in the game; only used clientside in servers.
	enemies: number,
	-- Current game state.
	state: JavaEnum.Value,
}

export type GameState = typeof(setmetatable({} :: Fields, GameState))

function GameState.new(): GameState
	return setmetatable(
		{
			wave = 1,
			wavetime = 0,
			tick = 0,
			updateId = 0,
			gameOver = false,
			afterGameOver = false,
			won = false,
			serverTps = -1,
			rules = Rules.new(),
			envAttrs = Attributes.new(),
			teams = Teams.new(),
			enemies = 0,
			state = GameState.State.menu,
		} :: Fields,
		GameState
	)
end

function GameState.set(self: GameState, astate: JavaEnum.Value)
	if self.state == astate then
		return
	end

	Events.fire(EventType.StateChangeEvent.new(self.state, astate))
	self.state = astate
end

function GameState.isCampaign(self: GameState): boolean
	return self.rules.sector ~= nil
end

function GameState.hasSector(self: GameState): boolean
	return self.rules.sector ~= nil
end

function GameState.getSector(self: GameState): any
	return self.rules.sector
end

function GameState.getPlanet(self: GameState): any
	if self.rules.sector ~= nil then
		return self.rules.sector.planet
	end
	return self.rules.planet
end

function GameState.isEditor(self: GameState): boolean
	return self.rules.editor
end

function GameState.isPaused(self: GameState): boolean
	return self.state == GameState.State.paused
end

function GameState.isPlaying(self: GameState): boolean
	return self.state == GameState.State.playing
end

-- Whether the current state is not the menu.
function GameState.isGame(self: GameState): boolean
	return self.state ~= GameState.State.menu
end

function GameState.isMenu(self: GameState): boolean
	return self.state == GameState.State.menu
end

function GameState.is(self: GameState, astate: JavaEnum.Value): boolean
	return self.state == astate
end

function GameState.getState(self: GameState): JavaEnum.Value
	return self.state
end

return GameState
