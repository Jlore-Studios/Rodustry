--!strict
-- Rodustry: original file (GPL-3.0).
-- The presets of the public API (docs/API.md): Rodustry's own modes, src/core/modes, on a world's server. A mode makes
-- its maps itself and plays round after round. This turns the options into one, tells what happens as plain events, and
-- says how the round stands.
local Events = require("../core/arc/Events")
local Files = require("./Files")
local HexConfig = require("../core/modes/HexConfig")
local HexPvp = require("../core/modes/HexPvp")
local ModeEvents = require("../core/modes/ModeEvents")
local ModeServer = require("../core/modes/ModeServer")
local Show = require("../core/modes/Show")
local ShowConfig = require("../core/modes/ShowConfig")
local Team = require("../core/game/Team")
local TowerConfig = require("../core/modes/TowerConfig")
local TowerDefense = require("../core/modes/TowerDefense")
local TowerMaps = require("../core/modes/TowerMaps")
local Vars: any = require("../core/Vars")

local Rounds = {}

export type HexPlace = { player: string, name: string, team: string, place: number, hexes: number, fell: number? }

export type Event =
	{ type: "roundStart", tick: number, round: number, mode: string, seed: number?, map: string? }
	| { type: "hexCaptured", tick: number, hex: number, from: string, to: string }
	| { type: "playerOut", tick: number, player: string, team: string, hexes: number }
	| {
		type: "hexRoundOver",
		tick: number,
		round: number,
		reason: string,
		elapsed: number,
		placements: { HexPlace },
	}
	| { type: "coreReached", tick: number, unit: number, unitType: string, damage: number }
	| { type: "breakVote", tick: number, player: string, x: number, y: number, needed: number }
	| { type: "breakVoteOver", tick: number, player: string, x: number, y: number, passed: boolean }
	| {
		type: "towerRoundOver",
		tick: number,
		round: number,
		map: string,
		elapsed: number,
		waves: number,
		players: { string },
	}

export type Status = {
	mode: string,
	-- how many rounds have begun
	number: number,
	-- false once it is over, until the next one starts
	running: boolean,
	-- ticks so far
	elapsed: number,
	-- "hexPvp": ticks left on the timer
	left: number?,
	-- "towerDefense": the map's name, and the waves that are over
	map: string?,
	cleared: number?,
}

-- A hex: its middle tile, and the team that holds it.
export type Hex = { x: number, y: number, team: string }

export type View = Show.View
-- A part of the world that somebody sees: its middle, its width and its height, in tiles.
export type Place = Show.Place

export type Round = {
	name: string,
	mode: any,
	server: any,
	number: number,
	setRules: (rules: any) -> (),
}

type Push = (event: any) -> ()

local function fail(message: string): never
	error(`World: {message}`, 0)
end

--#region options

local function number(what: string, value: any, min: number, max: number)
	if type(value) ~= "number" or value % 1 ~= 0 or value < min or value > max then
		fail(`{what} is a whole number from {min} to {max}, not {value}`)
	end
end

-- The mode's config with these changes. What a list in it holds is the mode's to read.
local function configOf(from: any, changes: any): any
	if changes == nil then
		return from.with()
	elseif type(changes) ~= "table" then
		fail("config is a table")
	end
	local defaults = from.with()
	local names: { string } = {}
	for name in changes do
		table.insert(names, tostring(name))
	end
	table.sort(names)
	for _, name in names do
		local value, was = changes[name], defaults[name]
		if was == nil then
			fail(`config has no "{name}"`)
		elseif type(value) ~= type(was) then
			fail(
				`{name} in config is a {type(was)}, not {if type(value) == "table" then "a table" else tostring(value)}`
			)
		elseif type(value) == "number" and not (value >= 0 and value < math.huge) then
			fail(`{name} in config is a number from 0, not {value}`)
		end
	end
	return from.with(changes)
end

local MAP =
	{ name = "string", width = "number", height = "number", floor = "string", path = "table", patches = "table" }

local function checkMaps(maps: any): any
	if type(maps) ~= "table" or #maps == 0 then
		fail("maps is a list of one map or more")
	end
	local names: { [string]: boolean } = {}
	for i, map in maps do
		for field, kind in MAP do
			if type(map) ~= "table" or type(map[field]) ~= kind then
				fail(`maps[{i}] is a table with a {field}, a {kind}`)
			end
		end
		number(`{map.name}'s width`, map.width, 3, Files.MAX_SIZE)
		number(`{map.name}'s height`, map.height, 3, Files.MAX_SIZE)
		if names[map.name] then
			fail(`two maps are called "{map.name}"`)
		elseif #map.path < 2 then
			fail(`{map.name}'s path has two corners or more`)
		end
		names[map.name] = true
		for at, corner in map.path do
			if type(corner) ~= "table" then
				fail(`{map.name}'s path is a list of \{ x, y }`)
			end
			number(`the x of corner {at} of {map.name}'s path`, corner[1], 1, map.width - 2)
			number(`the y of corner {at} of {map.name}'s path`, corner[2], 1, map.height - 2)
			local before = map.path[at - 1]
			if before ~= nil and before[1] == corner[1] and before[2] == corner[2] then
				fail(`corners {at - 1} and {at} of {map.name}'s path are the same tile`)
			end
		end
	end
	return maps
end

--#endregion

function Rounds.isPreset(name: any): boolean
	return name == HexPvp.name or name == TowerDefense.name or name == Show.name
end

-- Puts a preset on the server there is now. In each round, before its map is made, loadPacks brings the content that the
-- mode's rules can name, for the config's planet, and setRules changes the rules once the mode has set them.
function Rounds.new(options: any, loadPacks: (planet: string) -> (), setRules: (rules: any) -> ()): Round
	local name, mode: any = options.mode, nil
	if name == HexPvp.name then
		if options.maps ~= nil then
			fail(`"{name}" makes its own maps`)
		end
		local config = configOf(HexConfig, options.config)
		number("rings in config", config.rings, 0, 20)
		number("spacing in config", config.spacing, 1, Files.MAX_SIZE)
		mode = HexPvp.new(Vars.logic, config)
		if mode.grid.size > Files.MAX_SIZE then
			mode:stop()
			fail(`the hexes make a map of {mode.grid.size} tiles a side, and {Files.MAX_SIZE} is the most`)
		end
	elseif name == Show.name then
		if options.maps ~= nil then
			fail(`"{name}" makes its own map`)
		end
		mode = Show.new(Vars.logic, configOf(ShowConfig, options.config))
	else
		local config = configOf(TowerConfig, options.config)
		mode = TowerDefense.new(Vars.logic, config, checkMaps(options.maps or TowerMaps))
	end
	local applyRules = mode.applyRules
	local planet = mode.config.planet
	mode.applyRules = function(self: any, rules: any)
		-- A patch's requiredPlanets asks the rules' planet.
		rules.planet = Vars.content:planet(planet)
		loadPacks(planet)
		applyRules(self, rules)
		setRules(rules)
	end
	return { name = name, mode = mode, server = ModeServer.new(mode), number = 0, setRules = setRules }
end

-- What ModeServer.start takes for a round's `which`: a seed, or a map's name.
local function whichOf(round: Round, which: any): number?
	if which == nil then
		return nil
	elseif round.name ~= TowerDefense.name then
		number("a round's seed", which, -2147483648, 2147483647)
		return which
	end
	for i, map in round.mode.maps do
		if map.name == which then
			return i
		end
	end
	return fail(`no map "{which}"`)
end

function Rounds.start(round: Round, which: any)
	local chosen = whichOf(round, which)
	round.number += 1
	round.server:start(chosen)
end

function Rounds.stop(round: Round)
	round.server:stop()
end

-- Listens for what the mode tells; now() is the world's tick. Whoever calls this collects the listeners.
function Rounds.listen(round: Round, now: () -> number, push: Push)
	Events.on(ModeEvents.RoundStartEvent, function(e: any)
		push({
			type = "roundStart",
			tick = now(),
			round = round.number,
			mode = e.mode,
			seed = e.seed,
			map = if round.name == TowerDefense.name then round.mode:map().name else nil,
		})
	end)
	Events.on(ModeEvents.HexCaptureEvent, function(e: any)
		push({ type = "hexCaptured", tick = now(), hex = e.hex, from = e.from.name, to = e.to.name })
	end)
	Events.on(ModeEvents.PlayerEliminatedEvent, function(e: any)
		push({
			type = "playerOut",
			tick = now(),
			player = e.player:uuid(),
			team = e.team.name,
			hexes = e.hexes,
		})
	end)
	Events.on(ModeEvents.CoreReachedEvent, function(e: any)
		push({
			type = "coreReached",
			tick = now(),
			unit = e.unit.id,
			unitType = e.unit.type.name,
			damage = e.damage,
		})
	end)
	Events.on(ModeEvents.BreakVoteStartEvent, function(e: any)
		push({ type = "breakVote", tick = now(), player = e.uuid, x = e.x, y = e.y, needed = e.needed })
	end)
	Events.on(ModeEvents.BreakVoteEndEvent, function(e: any)
		push({ type = "breakVoteOver", tick = now(), player = e.uuid, x = e.x, y = e.y, passed = e.passed })
	end)
	Events.on(ModeEvents.RoundEndEvent, function(e: any)
		if round.name == HexPvp.name then
			local placements: { HexPlace } = {}
			for i, row in e.placements do
				placements[i] = table.freeze({
					player = row.uuid,
					name = row.name,
					team = (Team :: any).get(row.team).name,
					place = row.place,
					hexes = row.hexes,
					fell = row.fell,
				})
			end
			push({
				type = "hexRoundOver",
				tick = now(),
				round = round.number,
				reason = e.reason,
				elapsed = e.elapsed,
				placements = table.freeze(placements),
			})
			return
		end
		local players: { string } = {}
		for i, row in e.placements do
			players[i] = row.uuid
		end
		push({
			type = "towerRoundOver",
			tick = now(),
			round = round.number,
			map = e.map,
			elapsed = e.elapsed,
			waves = e.waves,
			players = table.freeze(players),
		})
	end)
end

function Rounds.status(round: Round): Status
	local mode = round.mode
	local status: Status = {
		mode = round.name,
		number = round.number,
		running = mode.running,
		elapsed = mode.elapsed,
	}
	if round.name == HexPvp.name then
		status.left = math.max(mode.config.roundTicks - mode.elapsed, 0)
	elseif round.name == TowerDefense.name then
		status.map = mode:map().name
		status.cleared = mode.cleared
	end
	return table.freeze(status)
end

-- Every hex, in the order of their numbers: hex 0, the middle one, is the first.
function Rounds.hexes(round: Round): { Hex }
	local out: { Hex } = {}
	if round.name == HexPvp.name then
		local grid = round.mode.grid
		for hex = 0, grid.count - 1 do
			local x, y = grid:middle(hex)
			out[hex + 1] = table.freeze({ x = x, y = y, team = round.mode:owner(hex).name })
		end
	end
	return table.freeze(out)
end

-- Where each scene of a "show" is to be seen.
function Rounds.views(round: Round): { View }
	return if round.name == Show.name then round.mode:views() else table.freeze({})
end

-- Says where in the world somebody looks, or nil if that isn't known.
function Rounds.look(round: Round, places: { Place }?)
	if round.name == Show.name then
		round.mode:look(places)
	end
end

-- Why a vote can't be called or cast, as BuildGuard says it, in words.
local VOTES = {
	notPlaying = "the player isn't in the round",
	voteRunning = "another vote is on",
	noBlock = "no building is there",
	allowed = "the player may take it down without a vote",
	unbreakable = "nobody can take this down",
}

-- Calls a vote to let anyone take down the building at a tile. Returns why it can't be, or nil.
function Rounds.callVote(round: Round, player: string, x: number, y: number): string?
	local problem = round.mode.guard:callVote(player, x, y)
	return if problem == nil then nil else VOTES[problem] or problem
end

function Rounds.castVote(round: Round, player: string, yes: boolean): string?
	return if round.mode.guard:castVote(player, yes) then nil else "there is no vote the player can take part in"
end

--#region hash

-- A table's keys in order: numbers, or strings.
local function sorted(map: { [any]: any }): { any }
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local function writeRand(out: any, rand: any)
	out:l(rand.seed0hi, rand.seed0lo)
	out:l(rand.seed1hi, rand.seed1lo)
end

local function writeGuard(out: any, guard: any)
	out:d(guard.now)
	out:i(#guard.present)
	for _, uuid in guard.present do
		out:str(uuid)
	end
	for _, pos in sorted(guard.builders) do
		out:i(pos)
		out:str(guard.builders[pos])
	end
	local opened: { [number]: boolean } = {}
	for build in guard.open do
		opened[build.tile:pos()] = true
	end
	for _, pos in sorted(opened) do
		out:i(pos)
	end
	for _, times in { guard.placed, guard.broken } do
		for _, uuid in sorted(times) do
			out:str(uuid)
			for _, when in times[uuid] do
				out:d(when)
			end
		end
	end
	out:i(#guard.over)
	for _, unit in guard.over do
		out:i(unit.id)
	end
	local vote = guard.vote
	out:bool(vote ~= nil)
	if vote ~= nil then
		out:str(vote.uuid)
		out:i(vote.build.tile:pos())
		out:d(vote.ends)
		for _, uuid in sorted(vote.votes) do
			out:str(uuid)
			out:bool(vote.votes[uuid])
		end
	end
end

-- Writes what the mode keeps of the round, for World.hash.
function Rounds.write(round: Round, out: any)
	local mode = round.mode
	out:i(round.number)
	out:bool(mode.running)
	out:d(mode.elapsed)
	out:i(#mode.players)
	for _, player in mode.players do
		out:str(player:uuid())
	end
	if round.name == HexPvp.name then
		writeRand(out, mode.rand)
		for _, owner in mode.owners do
			out:i(owner.id)
		end
		for _, hex in sorted(mode.taken) do
			out:i(hex)
			out:i(mode.taken[hex].id)
		end
		for _, entry in mode.entries do
			out:str(entry.uuid)
			out:i(entry.team.id)
			out:d(entry.fell or -1)
		end
		return
	elseif round.name == Show.name then
		writeRand(out, mode.rand)
		out:d(mode.kept)
		for _, wave in mode.waves do
			out:d(wave.next)
			out:i(wave.turn)
			for _, one in wave.living do
				out:i(one.unit.id)
				out:d(one.born)
			end
		end
		if mode.told then
			for _, stage in mode.stages do
				out:d(stage.elapsed)
				out:i(if stage.resting ~= nil then #stage.resting else -1)
			end
		end
		return
	end
	out:i(mode.mapIndex)
	out:i(mode.cleared)
	for _, enemy in mode.enemies do
		out:i(enemy.unit.id)
		out:i(enemy.wave)
		local ai = enemy.unit.controller
		out:d(ai.along or -1)
		out:d(ai.mark or -1)
		out:d(ai.stuck or -1)
	end
	writeGuard(out, mode.guard)
end

--#endregion

return table.freeze(Rounds)
