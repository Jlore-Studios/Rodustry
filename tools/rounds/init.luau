--!strict
-- Rodustry: original file (GPL-3.0).
-- Whole rounds of Hex PvP and Tower Defense, played by players made of simple rules (Hex.luau, Tower.luau), some well and
-- some badly. The same arguments play the same rounds.
--
--   lune run tools/rounds                                      two players of Hex PvP, one round
--   lune run tools/rounds styles=good,sniper,new,idle rounds=3
--   lune run tools/rounds players=16 seed=7 minutes=20
--
-- mode      hexPvp or towerDefense
-- styles    how each player plays, by the names in Hex.STYLES or Tower.STYLES
-- players   how many, with styles drawn from the seed, if styles isn't given
-- seed      what they do and where they are follows from it
-- rounds    how many, one after another in one world
-- minutes   after which a round is left unfinished
-- length    ticks in each update: 1 to 4
-- stir      1: some come late, lose their connection and come back
-- map       Tower Defense's first map
-- config    changes to the mode's numbers: rings:1,spacing:50
-- show      1: how everyone stands, each minute
-- draw      a minute at which to print the ground around the first player's core
--
-- For each round it prints why it ended, when, the places, and what Look found wrong.
local process = require("@lune/process")
local Hex = require("@self/Hex")
local Rand = require("../src/core/arc/math/Rand")
local Round = require("@self/Round")
local Tower = require("@self/Tower")

local given: { [string]: string } = {
	mode = "hexPvp",
	styles = "",
	players = "2",
	seed = "1",
	rounds = "1",
	minutes = "60",
	length = "4",
	stir = "0",
	map = "",
	config = "",
	show = "0",
	draw = "0",
}
for _, arg in process.args do
	local name, value = string.match(arg, "^(%w+)=([%w_,%-%.:]+)$")
	if name == nil or given[name] == nil then
		error(`{arg} is none of what this file's header lists`, 0)
	end
	given[name] = value :: string
end
local function number(name: string): number
	return tonumber(given[name]) or error(`{name} is a number`, 0)
end

local function sorted(map: { [string]: any }): { string }
	local names = {}
	for name in map do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

local function list(map: { [string]: number }): string
	local out = {}
	for _, name in sorted(map) do
		table.insert(out, `{name} {map[name]}`)
	end
	return table.concat(out, ", ")
end

local styles: { string }
if given.styles ~= "" then
	styles = string.split(given.styles, ",")
else
	styles = {}
	local rand, names =
		Rand.new(number("seed")), sorted(if given.mode == "hexPvp" then Hex.STYLES :: any else Tower.STYLES)
	for i = 1, number("players") do
		styles[i] = names[rand:randomInt(#names - 1) + 1]
	end
end

local config: { [string]: any }? = nil
if given.config ~= "" then
	local changes: { [string]: any } = {}
	for _, part in string.split(given.config, ",") do
		local field, value = string.match(part, "^(%w+):(.+)$")
		changes[field or error(`{part} is no field:value`, 0)] = if value == "true"
			then true
			elseif value == "false" then false
			else tonumber(value) or value
	end
	config = changes
end

local function clock(ticks: number): string
	return string.format("%d:%02d", ticks // 3600, ticks // 60 % 60)
end

local show = number("show") > 0
-- How everyone stands, as each minute is over.
local function told(minute: Round.Minute)
	if given.mode == "towerDefense" then
		local one = minute.players[1]
		if one ~= nil then
			print(
				`  {math.round(minute.minute)}' wave {minute.wave}, core {math.round(minute.core)} | {list(one.units)}`
					.. ` | {list(one.items)} | {list(one.blocks)}`
			)
		end
		return
	end
	for _, player in minute.players do
		print(
			`  {math.round(minute.minute)}' {player.id} {styles[tonumber(string.sub(player.id, 2)) :: number]}: `
				.. `{player.cores} | {list(player.units)} | {list(player.items)} | {list(player.blocks)}`
		)
	end
end

Round.play({
	minute = if show then told else nil,
	fault = function(what: string, tick: number)
		print(`  {clock(tick)} FAULT {what}`)
	end,
	mode = given.mode,
	styles = styles,
	seed = number("seed"),
	length = number("length"),
	rounds = number("rounds"),
	minutes = number("minutes"),
	config = config,
	map = if given.map ~= "" then given.map else nil,
	stir = number("stir") > 0,
	draw = number("draw"),
}, function(result)
	print(
		`round {result.round}: {result.reason} at {clock(result.elapsed)}`
			.. `{if result.waves ~= nil then `, {result.waves} waves` else ""} ({math.round(result.seconds)} s, {math.round(
				result.stepped
			)} of them the world's)`
	)
	for _, place in result.places or {} :: { any } do
		print(
			`  {place.place}. {place.name} {result.styles[place.name]}: {place.hexes} hexes`
				.. (if place.fell ~= nil then `, out at {clock(place.fell)}` else "")
		)
	end
	if show then
		for _, event in result.events do
			if event.type == "hexCaptured" and not (event.from == "blue" and event.tick < 130) then
				print(`  {clock(event.tick)} hex {event.hex}: {event.from} to {event.to}`)
			end
		end
	end
	for _, what in sorted(result.faults) do
		print(`  FAULT {what} ({result.faults[what]} times)`)
	end
	if show then
		print(`  refused: {list(result.refused)}`)
	end
end)
