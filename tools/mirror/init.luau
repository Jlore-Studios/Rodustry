--!strict
-- Rodustry: original file (GPL-3.0).
-- Games in which what the players see is held to what the server has (Mirror.luau).
--
--   lune run tools/mirror                                       two players in survival, 6 minutes of the game
--   lune run tools/mirror mode=sandbox players=3 plain=1 plots=20 minutes=20 loss=5 delay=6
--
-- mode, maps, players, seed, minutes, length, uneven, every, round, build, zoo, plots, loss, delay, fill, steady, parts, turnover, as, sector and planets are
-- the soak's (tools/soak/init.luau). And besides:
--
-- plain     how many of the players have no screen and leave nothing out: what they have wrong as well is no fault of a client's shortcuts
-- width     and height: the screen, in pixels
-- waits     for how many ticks at most the world isn't drawn, as on a slow client: one for each player, with commas (9 and 13 are Slow's)
-- crowd     from how many units in view on they go as a crowd (src/view/CrowdUnits.FROM; the place has 40), or 0 for never
-- fog       1: the world has a fog, and what nobody has seen yet is dark
-- grown     1: after each hold, where each side has more than after the first one (grown.luau)
-- teams     1: after each hold one of the players is put into another team that has a core
-- places    how many places each one looks at in a hold
--
-- In the end it prints what the soak found, and what was seen: SEEN, what it is, how often, and the first time.
local process = require("@lune/process")
local collected = require("../tests/collected")
local Mirror = require("@self/Mirror")
local grown = require("@self/grown")

local given: { [string]: string } = {
	mode = "survival",
	maps = "",
	players = "2",
	plain = "0",
	seed = "1",
	minutes = "6",
	length = "2",
	uneven = "0",
	every = "2",
	round = "0",
	build = "1",
	zoo = "0",
	plots = "0",
	loss = "0",
	delay = "0",
	sector = "",
	planets = "",
	fill = "2000",
	width = "1280",
	height = "720",
	waits = "0",
	crowd = "0",
	places = "2",
	fog = "0",
	grown = "0",
	teams = "0",
	steady = "0",
	parts = "1",
	turnover = "5400",
	as = "native",
}
for _, arg in process.args do
	local name, value = string.match(arg, "^(%w+)=([%w_,%-%.]+)$")
	if name == nil or given[name] == nil then
		error(`{arg} is none of what this file's header lists`, 0)
	end
	given[name] = value
end
local function number(name: string): number
	return tonumber(given[name]) or error(`{name} is a number`, 0)
end

local began = os.clock()
local planet, id = string.match(given.sector, "^(%a+)%-(%d+)$")
local waits = {}
for i, ticks in string.split(given.waits, ",") do
	waits[i] = tonumber(ticks) or error("waits are numbers", 0)
end
local rules: { [string]: any } = {}
if number("build") ~= 1 then
	rules.buildSpeedMultiplier = number("build")
end
if number("fog") == 1 then
	rules.fog, rules.staticFog = true, true
end
local sides: { grown.Side } = {}
local loads = {}
if number("grown") == 1 then
	for i = 1, number("players") + 1 do
		sides[i] = grown.watch(given.as :: any)
		loads[i] = sides[i].load
	end
end
local mirror = Mirror.new({
	loads = loads,
	mode = given.mode,
	maps = given.maps,
	players = number("players"),
	plain = number("plain"),
	seed = number("seed"),
	length = number("length"),
	uneven = number("uneven") == 1,
	rules = if next(rules) ~= nil then rules else nil,
	zoo = number("zoo") == 1,
	plots = number("plots"),
	loss = number("loss"),
	delay = number("delay"),
	fill = number("fill"),
	steady = number("steady"),
	parts = number("parts"),
	turnover = number("turnover"),
	width = number("width"),
	height = number("height"),
	waits = waits,
	crowd = if tonumber(given.crowd) == 0 then nil else tonumber(given.crowd),
	places = number("places"),
	as = given.as,
	planets = if given.planets ~= "" then string.split(given.planets, ",") else nil,
	sector = if planet ~= nil
		then { planet = planet, id = tonumber(id) }
		elseif given.sector ~= "" then given.sector
		else nil,
} :: any)
local soak = mirror.soak
print(`{math.round(os.clock() - began)} s to load`)

local minutes, every, round = number("minutes"), number("every"), number("round")
local ended = 0
local firsts: { grown.Counts } = {}
while soak.ticks < minutes * 3600 do
	soak.took, soak.clientsTook = 0, 0
	local from = soak.ticks
	soak:run(every * 3600)
	local ticks = soak.ticks - from
	local server, clients = soak.took / ticks * 1000, soak.clientsTook / ticks * 1000
	local before = os.clock()
	local held = mirror:hold()
	print(
		string.format(
			"minute %.0f: round %d, a tick %.2f ms, clients %.2f ms, %.1f MB, %d buildings, %d units, wave %d, held in %.0f s%s, %d kinds",
			soak.ticks / 3600,
			soak.rounds,
			server,
			clients,
			collected() / 1024,
			soak.server.Groups.build:size(),
			soak.server.Groups.unit:size(),
			soak.server.Vars.state.wave,
			os.clock() - before,
			if held then "" else ", not compared",
			#mirror.order
		)
	)
	for i, side in sides do
		local now = grown.count(side)
		if firsts[i] == nil then
			firsts[i] = now
		else
			grown.print(if i == 1 then "the server" else `client {i - 1}`, firsts[i], now)
		end
	end
	if number("teams") == 1 then
		mirror:turncoat()
	end
	if round > 0 and soak.ticks // (round * 3600) > ended then
		ended = soak.ticks // (round * 3600)
		if given.mode == "campaign" then
			soak:travel()
		elseif ended % 2 == 0 and soak:enemy() ~= nil then
			soak:lose(soak:enemy())
		else
			soak:lose()
		end
	end
end
mirror:print()
mirror:close()
print(`{math.round(os.clock() - began)} s`)
