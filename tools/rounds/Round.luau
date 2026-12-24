--!strict
-- Rodustry: original file (GPL-3.0).
-- Whole rounds of Hex PvP or Tower Defense with players by rules (Hex, Tower), from a seed, one after another in one world.
-- Look watches each. What came out is a table for each round.
local Api = require("../../src/api")
local Groups: any = require("../../src/core/gen/Groups")
local Hex = require("./Hex")
local HexPvp: any = require("../../src/core/modes/HexPvp")
local Look = require("./Look")
local Player = require("./Player")
local Rand = require("../../src/core/arc/math/Rand")
local TowerDefense: any = require("../../src/core/modes/TowerDefense")
local Tower = require("./Tower")
local Vars: any = require("../../src/core/Vars")

local Round = {}

export type Options = {
	mode: string,
	-- A style for each player.
	styles: { string },
	seed: number,
	-- Ticks in each update.
	length: number,
	rounds: number,
	-- Minutes after which a round is left as it is.
	minutes: number,
	config: { [string]: any }?,
	map: string?,
	-- Whether players come late, go, and come back.
	stir: boolean,
	-- The minute at which the ground is printed, or 0.
	draw: number,
	-- Told each minute as it is over, and each fault the first time.
	-- With the world and its mode, for who keeps them (tools/hexserver/play).
	minute: ((minute: any, world: any, mode: any) -> ())?,
	fault: ((what: string, tick: number) -> ())?,
}

export type Minute = { minute: number, wave: number, core: number, players: { { [string]: any } } }

export type Result = {
	round: number,
	reason: string,
	-- How long it took, in ticks.
	elapsed: number,
	places: { any }?,
	waves: number?,
	faults: { [string]: number },
	-- What happened, by type and tick.
	events: { any },
	minutes: { Minute },
	refused: { [string]: number },
	-- The style of each player, by id.
	styles: { [string]: string },
	seconds: number,
	-- Of those, the world's own.
	stepped: number,
}

local function look(hands: Player.Player): { [string]: any }?
	local body = hands:body()
	if body == nil then
		return nil
	end
	local team = body.team
	local core = team:core()
	if core == nil then
		return nil
	end
	local units: { [string]: number } = {}
	for _, unit in Groups.unit do
		if unit.team == team and not unit:isPlayer() then
			units[unit.type.name] = (units[unit.type.name] or 0) + 1
		end
	end
	local items: { [string]: number } = {}
	for _, item in Vars.content:items() do
		if core.items:get(item) > 0 then
			items[item.name] = core.items:get(item)
		end
	end
	local blocks: { [string]: number } = {}
	for _, build in team:data().buildings do
		blocks[build.block.name] = (blocks[build.block.name] or 0) + 1
	end
	return { id = hands.id, team = team.name, cores = team:cores().size, units = units, items = items, blocks = blocks }
end

local LETTERS: { [string]: string } = {
	["mechanical-drill"] = "d",
	["pneumatic-drill"] = "p",
	["graphite-press"] = "G",
	["silicon-smelter"] = "S",
	["combustion-generator"] = "g",
	["solar-panel"] = "s",
	["power-node"] = "n",
	["stone-wall"] = "#",
	unloader = "u",
	junction = "+",
	router = "o",
	duo = "t",
	hail = "h",
	lancer = "l",
	ripple = "R",
	salvo = "V",
	arc = "a",
}

-- The ground around a tile, a letter for each: "." is free, and a digit an ore that is.
local function draw(cx: number, cy: number)
	for y = cy + 30, cy - 30, -1 do
		local row = {}
		for x = cx - 60, cx + 60 do
			local tile = Vars.world:tile(x, y)
			local letter = " "
			if tile ~= nil then
				local block = tile:block()
				if block.name == "conveyor" then
					letter = string.sub(">^<v", tile.build.rotation + 1, tile.build.rotation + 1)
				elseif block.name ~= "air" then
					letter = LETTERS[block.name] or "?"
				elseif tile:drop() ~= nil then
					letter = tostring(tile:drop().hardness)
				else
					letter = if tile:floor().name == "metal-floor" then "=" else "."
				end
			end
			table.insert(row, letter)
		end
		print((string.gsub(table.concat(row), "%s+$", "")))
	end
end

-- Plays the rounds, and calls done with each as it is over.
function Round.play(options: Options, done: (result: Result) -> ())
	-- The mode itself, for Look and what the players read: the world keeps it to itself.
	local class = if options.mode == "hexPvp" then HexPvp else TowerDefense
	local make, mode = class.new, nil :: any
	class.new = function(...: any): any
		mode = make(...)
		return mode
	end
	local made, world: any = pcall(
		Api.createWorld,
		{
			mode = options.mode,
			seed = options.seed,
			config = options.config,
			round = options.map,
		} :: any
	)
	class.new = make
	if not made then
		error(world, 0)
	end
	local rand = Rand.new(options.seed)
	local brains: { any } = {}
	local styles: { [string]: string } = {}
	for i, style in options.styles do
		local id = `p{i}`
		styles[id] = style
		local hands = Player.new(world, id, options.seed * 100 + i)
		brains[i] = if options.mode == "hexPvp" then Hex.new(hands, style) else Tower.new(hands, style, i)
	end
	local here: { [string]: boolean } = {}
	local function join(id: string)
		local ok, why = world:join({ id = id, name = id })
		if not ok then
			error(`{id} can't join: {why}`)
		end
		here[id] = true
	end

	for round = 1, options.rounds do
		if round > 1 then
			world:startRound()
		end
		local result: Result = {
			round = round,
			reason = "cut",
			elapsed = 0,
			faults = {},
			events = {},
			minutes = {},
			refused = {},
			styles = styles,
			seconds = 0,
			stepped = 0,
		}
		local tick, over = 0, false
		local function say(what: string)
			if result.faults[what] == nil and options.fault ~= nil then
				options.fault(what, tick)
			end
			result.faults[what] = (result.faults[what] or 0) + 1
		end
		-- When each comes: most at the start, and with stir some later.
		local comes: { [string]: number } = {}
		for i, brain in brains do
			local id = brain.hands.id
			if not here[id] then
				comes[id] = if options.stir
						and i > 2
						and rand:randomInt(3) == 0
					then rand:randomInt(8 * 3600)
					else rand:randomInt(120)
			end
		end
		local marks: Look.Marks = {}
		local began = os.clock()
		local EVERY = math.max(Player.EVERY // options.length, 1)
		local updates = 0
		while not over and tick < options.minutes * 3600 do
			for id, at in comes do
				if at <= tick then
					comes[id] = nil
					join(id)
				end
			end
			local before = os.clock()
			world:step(options.length, options.length)
			result.stepped += os.clock() - before
			tick += options.length
			updates += 1
			local hexes: any = nil
			for i, brain in brains do
				if (updates + i) % EVERY == 0 and here[brain.hands.id] then
					hexes = hexes or if options.mode == "hexPvp" then world:hexes() else mode
					if brain:think(tick, round, hexes) then
						world:leave(brain.hands.id)
						here[brain.hands.id] = nil
						if rand:randomInt(1) == 0 then
							comes[brain.hands.id] = tick + 600 + rand:randomInt(3600)
						end
					else
						brain.hands:act(tick)
					end
				end
			end
			for _, event in world:events() :: { any } do
				if options.mode == "towerDefense" then
					for _, brain in brains do
						brain:hear(event)
					end
				end
				if event.type == "hexRoundOver" or event.type == "towerRoundOver" then
					over = true
					result.reason = event.reason or "coreLost"
					result.places, result.waves = event.placements, event.waves
					if event.placements ~= nil then
						Look.places(event, event.placements, say)
					end
				end
				table.insert(result.events, event)
			end
			if options.stir and tick % 1800 < options.length and rand:randomInt(9) == 0 then
				-- Somebody's connection drops.
				local brain = brains[rand:randomInt(#brains - 1) + 1]
				local id = brain.hands.id
				if here[id] then
					world:leave(id)
					here[id] = nil
					comes[id] = tick + 300 + rand:randomInt(1800)
				end
			end
			if tick % 60 < options.length then
				if options.mode == "hexPvp" then
					Look.hex(mode, say)
				else
					Look.tower(mode, tick, marks, say)
				end
			end
			if options.draw > 0 and tick == options.draw * 3600 then
				local body = brains[1].hands:body()
				local core = if body == nil then nil else body.team:core()
				if core ~= nil then
					draw(core.tile.x, core.tile.y)
				end
			end
			if tick % 3600 < options.length or over then
				local minute: Minute = { minute = tick / 3600, wave = 0, core = 0, players = {} }
				for _, brain in brains do
					local seen = look(brain.hands)
					if seen ~= nil then
						table.insert(minute.players, seen)
					end
				end
				minute.wave = Vars.state.wave - 1
				local core = Vars.state.rules.defaultTeam:core()
				minute.core = if core == nil then 0 else core.health
				table.insert(result.minutes, minute)
				if options.minute ~= nil then
					options.minute(minute, world, mode)
				end
			end
		end
		result.elapsed = tick
		result.seconds = os.clock() - began
		for _, brain in brains do
			for why, count in brain.hands.refused do
				result.refused[why] = (result.refused[why] or 0) + count
			end
			table.clear(brain.hands.refused)
		end
		done(result)
	end
	world:close()
end

return Round
