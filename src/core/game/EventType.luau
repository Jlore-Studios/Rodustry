--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/EventType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: Trigger and the events the game loop, Build and the world's tiles fire so far.

-- The game's events (arc/Events). Each event class is a table that is also its instances' metatable, which is how
-- Events keys listeners by class; triggers are JavaEnum constants. Events are frozen once built, as their final
-- fields are.
--
-- Partial (port/status.json): the rest of upstream's events come with the systems that fire them.
local JavaEnum = require("../java/JavaEnum")

local EventType = {}

EventType.Trigger = table.freeze({
	shock = JavaEnum.value("shock", 0),
	cannotUpgrade = JavaEnum.value("cannotUpgrade", 1),
	fireCreate = JavaEnum.value("fireCreate", 2),
	openConsole = JavaEnum.value("openConsole", 3),
	blastFreeze = JavaEnum.value("blastFreeze", 4),
	impactPower = JavaEnum.value("impactPower", 5),
	blastGenerator = JavaEnum.value("blastGenerator", 6),
	shockwaveTowerUse = JavaEnum.value("shockwaveTowerUse", 7),
	forceProjectorBreak = JavaEnum.value("forceProjectorBreak", 8),
	thoriumReactorOverheat = JavaEnum.value("thoriumReactorOverheat", 9),
	neoplasmReact = JavaEnum.value("neoplasmReact", 10),
	fireExtinguish = JavaEnum.value("fireExtinguish", 11),
	acceleratorUse = JavaEnum.value("acceleratorUse", 12),
	newGame = JavaEnum.value("newGame", 13),
	tutorialComplete = JavaEnum.value("tutorialComplete", 14),
	flameAmmo = JavaEnum.value("flameAmmo", 15),
	resupplyTurret = JavaEnum.value("resupplyTurret", 16),
	turretCool = JavaEnum.value("turretCool", 17),
	enablePixelation = JavaEnum.value("enablePixelation", 18),
	exclusionDeath = JavaEnum.value("exclusionDeath", 19),
	suicideBomb = JavaEnum.value("suicideBomb", 20),
	openWiki = JavaEnum.value("openWiki", 21),
	teamCoreDamage = JavaEnum.value("teamCoreDamage", 22),
	socketConfigChanged = JavaEnum.value("socketConfigChanged", 23),
	update = JavaEnum.value("update", 24),
	beforeGameUpdate = JavaEnum.value("beforeGameUpdate", 25),
	afterGameUpdate = JavaEnum.value("afterGameUpdate", 26),
	unitCommandChange = JavaEnum.value("unitCommandChange", 27),
	unitCommandPosition = JavaEnum.value("unitCommandPosition", 28),
	unitCommandAttack = JavaEnum.value("unitCommandAttack", 29),
	unitCommandBoost = JavaEnum.value("unitCommandBoost", 30),
	importMod = JavaEnum.value("importMod", 31),
	draw = JavaEnum.value("draw", 32),
	drawOver = JavaEnum.value("drawOver", 33),
	preDraw = JavaEnum.value("preDraw", 34),
	postDraw = JavaEnum.value("postDraw", 35),
	uiDrawBegin = JavaEnum.value("uiDrawBegin", 36),
	uiDrawEnd = JavaEnum.value("uiDrawEnd", 37),
	universeDrawBegin = JavaEnum.value("universeDrawBegin", 38),
	universeDraw = JavaEnum.value("universeDraw", 39),
	universeDrawEnd = JavaEnum.value("universeDrawEnd", 40),
})

local PlayEvent = {}
PlayEvent.__index = PlayEvent
export type PlayEvent = typeof(setmetatable({}, PlayEvent))
function PlayEvent.new(): PlayEvent
	return table.freeze(setmetatable({}, PlayEvent))
end
EventType.PlayEvent = PlayEvent

local ResetEvent = {}
ResetEvent.__index = ResetEvent
export type ResetEvent = typeof(setmetatable({}, ResetEvent))
function ResetEvent.new(): ResetEvent
	return table.freeze(setmetatable({}, ResetEvent))
end
EventType.ResetEvent = ResetEvent

-- Called when a game begins and the world tiles are loaded, just set `generating = false`. Entities are not yet loaded
-- at this stage.
local WorldLoadEvent = {}
WorldLoadEvent.__index = WorldLoadEvent
export type WorldLoadEvent = typeof(setmetatable({}, WorldLoadEvent))
function WorldLoadEvent.new(): WorldLoadEvent
	return table.freeze(setmetatable({}, WorldLoadEvent))
end
EventType.WorldLoadEvent = WorldLoadEvent

local WaveEvent = {}
WaveEvent.__index = WaveEvent
export type WaveEvent = typeof(setmetatable({}, WaveEvent))
function WaveEvent.new(): WaveEvent
	return table.freeze(setmetatable({}, WaveEvent))
end
EventType.WaveEvent = WaveEvent

local StateChangeEvent = {}
StateChangeEvent.__index = StateChangeEvent
export type StateChangeEvent =
	typeof(setmetatable({} :: { from: JavaEnum.Value, to: JavaEnum.Value }, StateChangeEvent))
function StateChangeEvent.new(from: JavaEnum.Value, to: JavaEnum.Value): StateChangeEvent
	return table.freeze(setmetatable({ from = from, to = to }, StateChangeEvent))
end
EventType.StateChangeEvent = StateChangeEvent

local BlockBuildBeginEvent = {}
BlockBuildBeginEvent.__index = BlockBuildBeginEvent
export type BlockBuildBeginEvent = typeof(setmetatable(
	{} :: { tile: any, team: any, unit: any, breaking: boolean },
	BlockBuildBeginEvent
))
function BlockBuildBeginEvent.new(tile: any, team: any, unit: any, breaking: boolean): BlockBuildBeginEvent
	return table.freeze(
		setmetatable({ tile = tile, team = team, unit = unit, breaking = breaking }, BlockBuildBeginEvent)
	)
end
EventType.BlockBuildBeginEvent = BlockBuildBeginEvent

local BlockBuildEndEvent = {}
BlockBuildEndEvent.__index = BlockBuildEndEvent
export type BlockBuildEndEvent = typeof(setmetatable(
	{} :: { tile: any, team: any, unit: any, breaking: boolean, config: any },
	BlockBuildEndEvent
))
-- Upstream's argument order is (tile, unit, team, breaking, config), not the begin event's.
function BlockBuildEndEvent.new(tile: any, unit: any, team: any, breaking: boolean, config: any): BlockBuildEndEvent
	return table.freeze(
		setmetatable(
			{ tile = tile, team = team, unit = unit, breaking = breaking, config = config },
			BlockBuildEndEvent
		)
	)
end
EventType.BlockBuildEndEvent = BlockBuildEndEvent

local BuildRotateEvent = {}
BuildRotateEvent.__index = BuildRotateEvent
export type BuildRotateEvent = typeof(setmetatable({} :: { build: any, unit: any, previous: number }, BuildRotateEvent))
function BuildRotateEvent.new(build: any, unit: any, previous: number): BuildRotateEvent
	return table.freeze(setmetatable({ build = build, unit = unit, previous = previous }, BuildRotateEvent))
end
EventType.BuildRotateEvent = BuildRotateEvent

-- Called *before* a tile has changed.
-- WARNING! This event is special: its instance is reused! Do not cache or use with a timer.
-- Do not modify any tiles inside listeners that use this tile.
local TilePreChangeEvent = {}
TilePreChangeEvent.__index = TilePreChangeEvent
export type TilePreChangeEvent = typeof(setmetatable({} :: { tile: any }, TilePreChangeEvent))
function TilePreChangeEvent.new(): TilePreChangeEvent
	return setmetatable({ tile = nil :: any }, TilePreChangeEvent)
end
function TilePreChangeEvent.set(self: TilePreChangeEvent, tile: any): TilePreChangeEvent
	self.tile = tile
	return self
end
EventType.TilePreChangeEvent = TilePreChangeEvent

-- Called *after* a tile has changed.
-- WARNING! This event is special: its instance is reused! Do not cache or use with a timer.
-- Do not modify any tiles inside listener code.
local TileChangeEvent = {}
TileChangeEvent.__index = TileChangeEvent
export type TileChangeEvent = typeof(setmetatable({} :: { tile: any }, TileChangeEvent))
function TileChangeEvent.new(): TileChangeEvent
	return setmetatable({ tile = nil :: any }, TileChangeEvent)
end
function TileChangeEvent.set(self: TileChangeEvent, tile: any): TileChangeEvent
	self.tile = tile
	return self
end
EventType.TileChangeEvent = TileChangeEvent

-- Called when a neoplasia (or other pressure-based block, from mods) reactor explodes due to pressure.
local GeneratorPressureExplodeEvent = {}
GeneratorPressureExplodeEvent.__index = GeneratorPressureExplodeEvent
export type GeneratorPressureExplodeEvent = typeof(setmetatable({} :: { build: any }, GeneratorPressureExplodeEvent))
function GeneratorPressureExplodeEvent.new(build: any): GeneratorPressureExplodeEvent
	return table.freeze(setmetatable({ build = build }, GeneratorPressureExplodeEvent))
end
EventType.GeneratorPressureExplodeEvent = GeneratorPressureExplodeEvent

return table.freeze(EventType)
